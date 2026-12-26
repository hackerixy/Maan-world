import CryptoKit
import Foundation

public struct MWPlayerSave: Codable, Sendable {
    public var position: [Double]
    public var yaw: Double
    public var health: Double
    public var stamina: Double
    public var level: Int
    public var experience: Int

    public init(position: [Double], yaw: Double, health: Double, stamina: Double, level: Int, experience: Int) {
        self.position = position
        self.yaw = yaw
        self.health = health
        self.stamina = stamina
        self.level = level
        self.experience = experience
    }
}

public struct MWInventorySave: Codable, Sendable {
    public var itemCounts: [String: Int]
    public var equippedItemIDs: [String: String]

    public init(itemCounts: [String: Int] = [:], equippedItemIDs: [String: String] = [:]) {
        self.itemCounts = itemCounts
        self.equippedItemIDs = equippedItemIDs
    }
}

public struct SaveGame: Codable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var saveID: UUID
    public var updatedAt: Date
    public var player: MWPlayerSave
    public var inventory: MWInventorySave
    public var questFlags: [String: String]
    public var factionReputation: [String: Int]
    public var discoveredPOIIDs: Set<String>
    public var worldTimeSeconds: Double
    public var worldEventCooldowns: [String: Date]

    public init(
        player: MWPlayerSave,
        inventory: MWInventorySave = MWInventorySave(),
        questFlags: [String: String] = [:],
        factionReputation: [String: Int] = [:],
        discoveredPOIIDs: Set<String> = [],
        worldTimeSeconds: Double = 28_800,
        worldEventCooldowns: [String: Date] = [:]
    ) {
        version = Self.currentVersion
        saveID = UUID()
        updatedAt = Date()
        self.player = player
        self.inventory = inventory
        self.questFlags = questFlags
        self.factionReputation = factionReputation
        self.discoveredPOIIDs = discoveredPOIIDs
        self.worldTimeSeconds = worldTimeSeconds
        self.worldEventCooldowns = worldEventCooldowns
    }
}

private struct SaveEnvelope: Codable {
    let payload: SaveGame
    let sha256: String
}

public enum SaveRepositoryError: Error, LocalizedError {
    case unsupportedVersion(Int)
    case checksumMismatch
    case noValidSave

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version): return "Save version \(version) is not supported."
        case .checksumMismatch: return "The save file failed its integrity check."
        case .noValidSave: return "No valid save or backup was found."
        }
    }
}

/// Serializes save writes, validates every read and preserves a last-known-good backup.
public actor SaveRepository {
    private let directory: URL
    private let currentURL: URL
    private let backupURL: URL

    public init(directory: URL? = nil) throws {
        let saveDirectory: URL
        if let directory {
            saveDirectory = directory
        } else {
            let support = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            saveDirectory = support.appendingPathComponent("MWSaves", isDirectory: true)
        }
        self.directory = saveDirectory
        currentURL = saveDirectory.appendingPathComponent("autosave.mw")
        backupURL = saveDirectory.appendingPathComponent("autosave.backup.mw")
        try FileManager.default.createDirectory(at: saveDirectory, withIntermediateDirectories: true)
    }

    public func save(_ snapshot: SaveGame) throws {
        guard snapshot.version == SaveGame.currentVersion else {
            throw SaveRepositoryError.unsupportedVersion(snapshot.version)
        }
        var updated = snapshot
        updated.updatedAt = Date()
        let payloadData = try Self.encoder().encode(updated)
        let digest = Self.digest(payloadData)
        let envelopeData = try Self.encoder().encode(SaveEnvelope(payload: updated, sha256: digest))
        let temporary = directory.appendingPathComponent(".save-\(UUID().uuidString).tmp")

        try envelopeData.write(to: temporary, options: .atomic)
        defer { try? FileManager.default.removeItem(at: temporary) }

        if FileManager.default.fileExists(atPath: currentURL.path) {
            try? FileManager.default.removeItem(at: backupURL)
            try FileManager.default.copyItem(at: currentURL, to: backupURL)
        }
        if FileManager.default.fileExists(atPath: currentURL.path) {
            try FileManager.default.removeItem(at: currentURL)
        }
        try FileManager.default.moveItem(at: temporary, to: currentURL)
    }

    public func loadLatest() throws -> SaveGame? {
        for url in [currentURL, backupURL] where FileManager.default.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                let envelope = try Self.decoder().decode(SaveEnvelope.self, from: data)
                let payloadData = try Self.encoder().encode(envelope.payload)
                guard Self.digest(payloadData) == envelope.sha256 else {
                    throw SaveRepositoryError.checksumMismatch
                }
                guard envelope.payload.version == SaveGame.currentVersion else {
                    throw SaveRepositoryError.unsupportedVersion(envelope.payload.version)
                }
                return envelope.payload
            } catch {
                NSLog("[MWSave] Rejected %@: %@", url.lastPathComponent, error.localizedDescription)
            }
        }
        return nil
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
