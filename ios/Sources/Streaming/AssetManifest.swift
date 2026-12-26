import CryptoKit
import Foundation

public enum AssetPriority: Int, Codable, Comparable, Sendable {
    case optional = 0
    case nearbyWorld = 10
    case startingWorld = 20
    case playerCharacter = 30
    case bootCritical = 40

    public static func < (lhs: AssetPriority, rhs: AssetPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum AssetLicenseKind: String, Codable, Sendable {
    case cc0_1_0 = "CC0-1.0"
    case freeCommercialUse = "FREE-COMMERCIAL-USE"
}

public struct AssetLicenseMetadata: Codable, Hashable, Sendable {
    public let kind: AssetLicenseKind
    public let creator: String
    public let licenseURL: URL

    public init(kind: AssetLicenseKind, creator: String, licenseURL: URL) {
        self.kind = kind
        self.creator = creator
        self.licenseURL = licenseURL
    }
}

public struct RemoteAssetRecord: Codable, Hashable, Sendable {
    public let id: String
    public let version: Int
    public let url: URL
    public let byteCount: Int64
    public let sha256: String
    public let contentType: String
    public let license: AssetLicenseMetadata
    public let dependencies: [String]
    public let priority: AssetPriority

    public init(
        id: String, version: Int, url: URL, byteCount: Int64, sha256: String,
        contentType: String, license: AssetLicenseMetadata, dependencies: [String],
        priority: AssetPriority
    ) {
        self.id = id
        self.version = version
        self.url = url
        self.byteCount = byteCount
        self.sha256 = sha256
        self.contentType = contentType
        self.license = license
        self.dependencies = dependencies
        self.priority = priority
    }
}

public struct RemoteAssetManifest: Codable, Sendable {
    public let schemaVersion: Int
    public let contentVersion: Int
    public let generatedAt: Date
    public let assets: [RemoteAssetRecord]

    public init(schemaVersion: Int, contentVersion: Int, generatedAt: Date, assets: [RemoteAssetRecord]) {
        self.schemaVersion = schemaVersion
        self.contentVersion = contentVersion
        self.generatedAt = generatedAt
        self.assets = assets
    }

    public func validate() throws {
        guard schemaVersion == 1, contentVersion > 0, !assets.isEmpty else {
            throw AssetManifestError.unsupportedVersion
        }

        let identifiers = assets.map(\.id)
        guard Set(identifiers).count == identifiers.count else {
            throw AssetManifestError.duplicateAssetID
        }

        let knownIDs = Set(identifiers)
        for asset in assets {
            guard asset.id.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else {
                throw AssetManifestError.invalidAssetID(asset.id)
            }
            guard asset.version > 0, asset.byteCount > 0,
                  asset.sha256.range(of: "^[a-fA-F0-9]{64}$", options: .regularExpression) != nil else {
                throw AssetManifestError.invalidIntegrityMetadata(asset.id)
            }
            guard asset.url.scheme?.lowercased() == "https",
                  asset.license.licenseURL.scheme?.lowercased() == "https",
                  !asset.license.creator.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AssetManifestError.insecureOrIncompleteMetadata(asset.id)
            }
            guard asset.dependencies.allSatisfy(knownIDs.contains) else {
                throw AssetManifestError.missingDependency(asset.id)
            }
        }

        var visiting = Set<String>()
        var visited = Set<String>()
        let byID = Dictionary(uniqueKeysWithValues: assets.map { ($0.id, $0) })

        func visit(_ id: String) throws {
            if visiting.contains(id) { throw AssetManifestError.dependencyCycle(id) }
            if visited.contains(id) { return }
            visiting.insert(id)
            for dependency in byID[id]?.dependencies ?? [] {
                try visit(dependency)
            }
            visiting.remove(id)
            visited.insert(id)
        }

        for id in identifiers { try visit(id) }
    }

    public func asset(id: String) -> RemoteAssetRecord? {
        assets.first { $0.id == id }
    }
}

public struct SignedAssetManifest: Codable, Sendable {
    public let manifest: RemoteAssetManifest
    public let signatureBase64: String

    public init(manifest: RemoteAssetManifest, signatureBase64: String) {
        self.manifest = manifest
        self.signatureBase64 = signatureBase64
    }
}

public protocol AssetManifestSignatureVerifying: Sendable {
    func verify(signature: Data, message: Data) -> Bool
}

public struct Ed25519ManifestVerifier: AssetManifestSignatureVerifying {
    private let publicKey: Curve25519.Signing.PublicKey

    public init(rawPublicKey: Data) throws {
        publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: rawPublicKey)
    }

    public func verify(signature: Data, message: Data) -> Bool {
        publicKey.isValidSignature(signature, for: message)
    }
}

public enum AssetManifestError: Error, LocalizedError {
    case unsupportedVersion
    case duplicateAssetID
    case invalidAssetID(String)
    case invalidIntegrityMetadata(String)
    case insecureOrIncompleteMetadata(String)
    case missingDependency(String)
    case dependencyCycle(String)
    case invalidSignature
    case invalidSignatureEncoding
    case assetNotFound(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion: return "The asset manifest version is not supported."
        case .duplicateAssetID: return "The asset manifest contains duplicate IDs."
        case .invalidAssetID(let id): return "Invalid asset identifier: \(id)."
        case .invalidIntegrityMetadata(let id): return "Invalid size or SHA-256 metadata for \(id)."
        case .insecureOrIncompleteMetadata(let id): return "Asset \(id) has an insecure URL or incomplete license metadata."
        case .missingDependency(let id): return "Asset \(id) references a missing dependency."
        case .dependencyCycle(let id): return "Asset dependency cycle detected at \(id)."
        case .invalidSignature: return "The asset manifest signature is invalid."
        case .invalidSignatureEncoding: return "The asset manifest signature is not valid Base64."
        case .assetNotFound(let id): return "Asset \(id) is not present in the active manifest."
        }
    }
}
