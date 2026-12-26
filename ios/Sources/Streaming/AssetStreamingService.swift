import CryptoKit
import Foundation

public struct AssetProgress: Sendable {
    public let assetID: String
    public let bytesReceived: Int64
    public let totalBytes: Int64
    public let fractionCompleted: Double
    public let isComplete: Bool
}

public enum AssetStreamingError: Error, LocalizedError {
    case manifestUnavailable
    case invalidHTTPResponse
    case httpStatus(Int)
    case byteCountMismatch(String)
    case checksumMismatch(String)
    case cacheWriteFailed

    public var errorDescription: String? {
        switch self {
        case .manifestUnavailable: return "No verified remote asset manifest is installed."
        case .invalidHTTPResponse: return "The asset server returned an invalid response."
        case .httpStatus(let status): return "Asset download failed with HTTP status \(status)."
        case .byteCountMismatch(let id): return "Downloaded size does not match the manifest for \(id)."
        case .checksumMismatch(let id): return "Downloaded SHA-256 does not match the manifest for \(id)."
        case .cacheWriteFailed: return "The downloaded asset could not be committed to the local cache."
        }
    }
}

/// Actor-owned asset pipeline. Only verified files are exposed to SceneKit.
/// The app must install a signed manifest before requesting any content.
public actor AssetStreamingService {
    private let cacheDirectory: URL
    private let manifestCacheURL: URL
    private let verifier: any AssetManifestSignatureVerifying
    private var manifest: RemoteAssetManifest?
    private var inFlight: [String: Task<URL, Error>] = [:]
    private var progressObservers: [String: [UUID: AsyncStream<AssetProgress>.Continuation]] = [:]

    public init(
        cacheDirectory: URL? = nil,
        verifier: any AssetManifestSignatureVerifying
    ) throws {
        self.verifier = verifier
        if let cacheDirectory {
            self.cacheDirectory = cacheDirectory
        } else {
            let support = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            self.cacheDirectory = support.appendingPathComponent("MWRemoteAssets", isDirectory: true)
        }
        manifestCacheURL = self.cacheDirectory.appendingPathComponent("signed-manifest.json")
        try FileManager.default.createDirectory(
            at: self.cacheDirectory,
            withIntermediateDirectories: true
        )
    }

    /// Restores the last signed manifest for offline launches. Cached bytes are
    /// re-verified every time; a cache file is never trusted merely because it exists.
    @discardableResult
    public func loadCachedManifest() throws -> Int {
        let data = try Data(contentsOf: manifestCacheURL)
        let restored = try verifiedManifest(from: data)
        manifest = restored
        return restored.contentVersion
    }

    public func refreshManifest(from url: URL) async throws {
        guard url.scheme?.lowercased() == "https" else {
            throw AssetManifestError.insecureOrIncompleteMetadata("manifest")
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AssetStreamingError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AssetStreamingError.httpStatus(http.statusCode)
        }

        let refreshed = try verifiedManifest(from: data)
        if let current = manifest, refreshed.contentVersion < current.contentVersion {
            throw AssetManifestError.unsupportedVersion
        }
        // Persist only after signature and schema validation have both passed.
        try data.write(to: manifestCacheURL, options: .atomic)
        manifest = refreshed
    }


    private func verifiedManifest(from data: Data) throws -> RemoteAssetManifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let envelope = try decoder.decode(SignedAssetManifest.self, from: data)
        guard let signature = Data(base64Encoded: envelope.signatureBase64) else {
            throw AssetManifestError.invalidSignatureEncoding
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        let signedBytes = try encoder.encode(envelope.manifest)
        guard verifier.verify(signature: signature, message: signedBytes) else {
            throw AssetManifestError.invalidSignature
        }
        try envelope.manifest.validate()
        return envelope.manifest
    }

    public func progress(for assetID: String) -> AsyncStream<AssetProgress> {
        AsyncStream { continuation in
            let token = UUID()
            Task { await self.addObserver(continuation, for: assetID, token: token) }
            continuation.onTermination = { @Sendable _ in
                Task { await self.removeObserver(for: assetID, token: token) }
            }
        }
    }

    public func localURL(for assetID: String) async -> URL? {
        guard let record = manifest?.asset(id: assetID) else { return nil }
        let url = cacheURL(for: record)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard (attributes[.size] as? NSNumber)?.int64Value == record.byteCount else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            guard try Self.sha256(fileAt: url) == record.sha256.lowercased() else {
                try? FileManager.default.removeItem(at: url)
                return nil
            }
            return url
        } catch {
            NSLog("[MWAssets] Cache verification failed for %@: %@", assetID, error.localizedDescription)
            return nil
        }
    }

    public func ensureAvailable(_ assetIDs: [String], priority: AssetPriority) async throws {
        guard manifest != nil else { throw AssetStreamingError.manifestUnavailable }
        // Download independent assets concurrently, but cap fan-out so a fast
        // drive through a new district cannot exhaust memory or connections.
        let uniqueIDs = Array(Set(assetIDs)).sorted()
        try await withThrowingTaskGroup(of: Void.self) { group in
            var pending = uniqueIDs.makeIterator()
            for _ in 0..<min(3, uniqueIDs.count) {
                guard let id = pending.next() else { break }
                group.addTask {
                    try await self.ensureAvailable(id, inheritedPriority: priority, visiting: [])
                }
            }
            while try await group.next() != nil {
                if let id = pending.next() {
                    group.addTask {
                        try await self.ensureAvailable(id, inheritedPriority: priority, visiting: [])
                    }
                }
            }
        }
    }

    private func ensureAvailable(
        _ id: String,
        inheritedPriority: AssetPriority,
        visiting: Set<String>
    ) async throws {
        guard let record = manifest?.asset(id: id) else {
            throw AssetManifestError.assetNotFound(id)
        }
        guard !visiting.contains(id) else { throw AssetManifestError.dependencyCycle(id) }

        if await localURL(for: id) != nil { return }

        var nextVisiting = visiting
        nextVisiting.insert(id)
        for dependency in record.dependencies {
            try await ensureAvailable(
                dependency,
                inheritedPriority: max(inheritedPriority, record.priority),
                visiting: nextVisiting
            )
        }
        _ = try await download(record)
    }

    private func download(_ record: RemoteAssetRecord) async throws -> URL {
        if let task = inFlight[record.id] {
            return try await task.value
        }
        let task = Task { try await self.performDownload(record) }
        inFlight[record.id] = task
        do {
            let result = try await task.value
            inFlight[record.id] = nil
            return result
        } catch {
            inFlight[record.id] = nil
            throw error
        }
    }

    private func performDownload(_ record: RemoteAssetRecord) async throws -> URL {
        var request = URLRequest(url: record.url)
        request.timeoutInterval = 120
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AssetStreamingError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AssetStreamingError.httpStatus(http.statusCode)
        }

        let temporaryURL = cacheDirectory.appendingPathComponent(
            ".\(record.id).\(UUID().uuidString).partial"
        )
        guard FileManager.default.createFile(atPath: temporaryURL.path, contents: nil) else {
            throw AssetStreamingError.cacheWriteFailed
        }
        let handle = try FileHandle(forWritingTo: temporaryURL)
        defer {
            try? handle.close()
            try? FileManager.default.removeItem(at: temporaryURL)
        }

        var hasher = SHA256()
        var buffer = Data()
        buffer.reserveCapacity(64 * 1024)
        var received: Int64 = 0

        for try await byte in bytes {
            try Task.checkCancellation()
            buffer.append(byte)
            if buffer.count >= 64 * 1024 {
                try handle.write(contentsOf: buffer)
                hasher.update(data: buffer)
                received += Int64(buffer.count)
                publishProgress(record, received: received, complete: false)
                buffer.removeAll(keepingCapacity: true)
            }
        }

        if !buffer.isEmpty {
            try handle.write(contentsOf: buffer)
            hasher.update(data: buffer)
            received += Int64(buffer.count)
        }
        try handle.synchronize()
        try handle.close()

        guard received == record.byteCount else {
            throw AssetStreamingError.byteCountMismatch(record.id)
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == record.sha256.lowercased() else {
            throw AssetStreamingError.checksumMismatch(record.id)
        }

        let destination = cacheURL(for: record)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        do {
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
        } catch {
            throw AssetStreamingError.cacheWriteFailed
        }
        publishProgress(record, received: received, complete: true)
        return destination
    }

    private func cacheURL(for record: RemoteAssetRecord) -> URL {
        cacheDirectory
            .appendingPathComponent("v\(record.version)", isDirectory: true)
            .appendingPathComponent(record.id + ".asset")
    }

    private func addObserver(
        _ continuation: AsyncStream<AssetProgress>.Continuation,
        for id: String,
        token: UUID
    ) {
        progressObservers[id, default: [:]][token] = continuation
    }

    private func removeObserver(for id: String, token: UUID) {
        progressObservers[id]?.removeValue(forKey: token)
        if progressObservers[id]?.isEmpty == true {
            progressObservers[id] = nil
        }
    }

    private func publishProgress(
        _ record: RemoteAssetRecord,
        received: Int64,
        complete: Bool
    ) {
        let fraction = record.byteCount > 0
            ? min(1, Double(received) / Double(record.byteCount))
            : 0
        let value = AssetProgress(
            assetID: record.id,
            bytesReceived: received,
            totalBytes: record.byteCount,
            fractionCompleted: fraction,
            isComplete: complete
        )
        if let observers = progressObservers[record.id] {
            for continuation in observers.values { continuation.yield(value) }
        }
    }

    private static func sha256(fileAt url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
