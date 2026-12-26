import Foundation

public struct MWWorldCoordinate: Codable, Hashable, Sendable {
    public var x: Double
    public var z: Double

    public init(x: Double, z: Double) {
        self.x = x
        self.z = z
    }
}

public struct MWChunkID: Codable, Hashable, Sendable, CustomStringConvertible {
    public let x: Int
    public let z: Int

    public init(x: Int, z: Int) {
        self.x = x
        self.z = z
    }

    public var description: String { "\(x)_\(z)" }
}

public enum MWBiome: String, Codable, CaseIterable, Sendable {
    case urbanCore
    case oldTown
    case coast
    case desert
    case parkland
    case industrial
    case highland
}

public struct MWPointOfInterest: Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let chunkID: MWChunkID
    public let localPosition: MWWorldCoordinate
    public let discoveryRewardIDs: [String]
    public let unlocksFastTravel: Bool
}

public struct MWWorldChunkDescriptor: Codable, Sendable {
    public let id: MWChunkID
    public let biome: MWBiome
    public let origin: MWWorldCoordinate
    public let sizeMeters: Double
    public let assetIDs: [String]
    public let collisionAssetIDs: [String]
    public let navigationAssetIDs: [String]
    public let pointOfInterestIDs: [String]

    public init(
        id: MWChunkID,
        biome: MWBiome,
        origin: MWWorldCoordinate,
        sizeMeters: Double = 256,
        assetIDs: [String],
        collisionAssetIDs: [String],
        navigationAssetIDs: [String],
        pointOfInterestIDs: [String] = []
    ) {
        self.id = id
        self.biome = biome
        self.origin = origin
        self.sizeMeters = max(1, sizeMeters)
        self.assetIDs = Array(Set(assetIDs)).sorted()
        self.collisionAssetIDs = Array(Set(collisionAssetIDs)).sorted()
        self.navigationAssetIDs = Array(Set(navigationAssetIDs)).sorted()
        self.pointOfInterestIDs = pointOfInterestIDs
    }
}

public struct MWChunkActivation: Sendable {
    public let descriptor: MWWorldChunkDescriptor
    public let assetURLs: [String: URL]
}

/// Computes the active chunk neighborhood and makes its content available
/// before the scene owner is allowed to activate collision or render nodes.
public actor WorldStreamer {
    private let assets: AssetStreamingService
    private let descriptors: [MWChunkID: MWWorldChunkDescriptor]
    private var resident: Set<MWChunkID> = []
    private let radius: Int

    public init(
        descriptors: [MWWorldChunkDescriptor],
        assets: AssetStreamingService,
        neighborhoodRadius: Int = 1
    ) {
        self.descriptors = Dictionary(uniqueKeysWithValues: descriptors.map { ($0.id, $0) })
        self.assets = assets
        radius = max(1, neighborhoodRadius)
    }

    public func loadNeighborhood(
        around position: MWWorldCoordinate,
        velocity: MWWorldCoordinate = MWWorldCoordinate(x: 0, z: 0)
    ) async throws -> [MWChunkActivation] {
        let chunkSize = descriptors.values.first?.sizeMeters ?? 256
        let center = MWChunkID(
            x: Int(floor(position.x / chunkSize)),
            z: Int(floor(position.z / chunkSize))
        )
        let leadX = abs(velocity.x) > 0.5 ? (velocity.x > 0 ? 1 : -1) : 0
        let leadZ = abs(velocity.z) > 0.5 ? (velocity.z > 0 ? 1 : -1) : 0

        var desired = Set<MWChunkID>()
        for x in -radius...radius {
            for z in -radius...radius {
                desired.insert(MWChunkID(x: center.x + x, z: center.z + z))
            }
        }
        desired.insert(MWChunkID(x: center.x + leadX, z: center.z + leadZ))

        let ordered = desired.compactMap { descriptors[$0] }.sorted {
            let lhs = hypot(Double($0.id.x - center.x), Double($0.id.z - center.z))
            let rhs = hypot(Double($1.id.x - center.x), Double($1.id.z - center.z))
            return lhs < rhs
        }

        var activations: [MWChunkActivation] = []
        for descriptor in ordered {
            let priority: AssetPriority = descriptor.id == center ? .startingWorld : .nearbyWorld
            let requiredIDs = Array(Set(
                descriptor.assetIDs +
                descriptor.collisionAssetIDs +
                descriptor.navigationAssetIDs
            )).sorted()
            try await assets.ensureAvailable(requiredIDs, priority: priority)

            var urls: [String: URL] = [:]
            for id in requiredIDs {
                if let url = await assets.localURL(for: id) { urls[id] = url }
            }
            guard urls.count == requiredIDs.count else {
                throw AssetStreamingError.manifestUnavailable
            }
            resident.insert(descriptor.id)
            activations.append(MWChunkActivation(descriptor: descriptor, assetURLs: urls))
        }
        return activations
    }

    public func chunksToEvict(keeping desired: Set<MWChunkID>) -> Set<MWChunkID> {
        let stale = resident.subtracting(desired)
        resident.subtract(stale)
        return stale
    }

    public func residentChunkIDs() -> Set<MWChunkID> {
        resident
    }
}

public struct MWWorldClock: Codable, Sendable {
    public private(set) var secondsSinceMidnight: Double
    public let realSecondsPerWorldDay: Double

    public init(secondsSinceMidnight: Double = 28_800, realSecondsPerWorldDay: Double = 1_800) {
        self.secondsSinceMidnight = secondsSinceMidnight.truncatingRemainder(dividingBy: 86_400)
        self.realSecondsPerWorldDay = max(60, realSecondsPerWorldDay)
    }

    public mutating func advance(realDelta: Double) {
        guard realDelta.isFinite, realDelta > 0 else { return }
        secondsSinceMidnight = (secondsSinceMidnight + realDelta * 86_400 / realSecondsPerWorldDay)
            .truncatingRemainder(dividingBy: 86_400)
    }

    public var dayFraction: Double { secondsSinceMidnight / 86_400 }
    public var hour: Int { Int(secondsSinceMidnight / 3_600) }
    public var minute: Int { Int((secondsSinceMidnight.truncatingRemainder(dividingBy: 3_600)) / 60) }
}

public enum MWWeatherKind: String, Codable, CaseIterable, Sendable {
    case clear
    case overcast
    case rain
    case storm
    case fog
    case heatHaze
    case dust
}

public struct MWWeatherState: Codable, Sendable {
    public let kind: MWWeatherKind
    public let intensity: Double
    public let windSpeed: Double
    public let visibilityMeters: Double
    public let nextTransitionAtWorldTime: Double
}

public struct MWWeatherDirector: Codable, Sendable {
    public private(set) var state: MWWeatherState
    private var seed: UInt64

    public init(seed: UInt64 = 0x4D57574F524C44) {
        self.seed = seed == 0 ? 1 : seed
        state = MWWeatherState(
            kind: .clear,
            intensity: 0,
            windSpeed: 2,
            visibilityMeters: 20_000,
            nextTransitionAtWorldTime: 0
        )
    }

    @discardableResult
    public mutating func update(worldTime: Double, biome: MWBiome) -> MWWeatherState {
        guard worldTime >= state.nextTransitionAtWorldTime else { return state }
        let choices = Self.weights(for: biome)
        let roll = randomUnit()
        var cumulative = 0.0
        var selected = MWWeatherKind.clear
        for (kind, weight) in choices {
            cumulative += weight
            if roll <= cumulative {
                selected = kind
                break
            }
        }
        let intensity = selected == .clear ? 0 : 0.25 + randomUnit() * 0.75
        let duration = 180 + randomUnit() * 420
        let visibility: Double
        switch selected {
        case .fog: visibility = 120 + (1 - intensity) * 1_000
        case .storm, .dust: visibility = 250 + (1 - intensity) * 1_500
        case .rain: visibility = 900 + (1 - intensity) * 4_000
        default: visibility = 20_000
        }
        state = MWWeatherState(
            kind: selected,
            intensity: intensity,
            windSpeed: 1.5 + randomUnit() * (selected == .storm || selected == .dust ? 16 : 6),
            visibilityMeters: visibility,
            nextTransitionAtWorldTime: worldTime + duration
        )
        return state
    }

    private static func weights(for biome: MWBiome) -> [(MWWeatherKind, Double)] {
        switch biome {
        case .desert:
            return [(.clear, 0.62), (.heatHaze, 0.2), (.dust, 0.15), (.storm, 0.03)]
        case .coast:
            return [(.clear, 0.48), (.overcast, 0.25), (.rain, 0.16), (.storm, 0.08), (.fog, 0.03)]
        case .highland:
            return [(.clear, 0.4), (.overcast, 0.25), (.rain, 0.18), (.fog, 0.12), (.storm, 0.05)]
        default:
            return [(.clear, 0.55), (.overcast, 0.22), (.rain, 0.14), (.storm, 0.04), (.fog, 0.05)]
        }
    }

    private mutating func randomUnit() -> Double {
        seed = 2_862_933_555_777_941_757 &* seed &+ 3_037_000_493
        return Double(seed >> 11) / Double(1 << 53)
    }
}

public struct MWWorldEventDefinition: Codable, Sendable {
    public let id: String
    public let allowedBiomes: Set<MWBiome>
    public let earliestWorldHour: Int
    public let latestWorldHour: Int
    public let minimumReputation: [String: Int]
    public let cooldownWorldSeconds: Double
    public let assetIDs: [String]
}

public struct MWWorldEventContext: Sendable {
    public let biome: MWBiome
    public let worldHour: Int
    public let factionReputation: [String: Int]
    public let activeChunkID: MWChunkID
}

public actor MWWorldEventDirector {
    private let definitions: [MWWorldEventDefinition]
    private var cooldowns: [String: Double] = [:]
    private var activeEventIDs: Set<String> = []

    public init(definitions: [MWWorldEventDefinition]) {
        self.definitions = definitions
    }

    public func eligibleEvents(
        context: MWWorldEventContext,
        worldTime: Double
    ) -> [MWWorldEventDefinition] {
        definitions.filter { event in
            guard !activeEventIDs.contains(event.id),
                  worldTime >= cooldowns[event.id, default: 0],
                  event.allowedBiomes.isEmpty || event.allowedBiomes.contains(context.biome),
                  context.worldHour >= event.earliestWorldHour,
                  context.worldHour <= event.latestWorldHour else { return false }
            return event.minimumReputation.allSatisfy {
                context.factionReputation[$0.key, default: 0] >= $0.value
            }
        }
    }

    public func markStarted(_ eventID: String) {
        activeEventIDs.insert(eventID)
    }

    public func markFinished(_ eventID: String, at worldTime: Double) {
        activeEventIDs.remove(eventID)
        guard let definition = definitions.first(where: { $0.id == eventID }) else { return }
        cooldowns[eventID] = worldTime + max(0, definition.cooldownWorldSeconds)
    }
}


/// Builds the verified streaming pipeline from deployment-provided configuration.
/// The public key is supplied by the app configuration; no private signing key
/// or unverified manifest URL is embedded in the client.
public enum MWStreamingBootstrap {
    public static func makeStreamer(
        manifestURL: URL,
        publicKeyBase64: String,
        descriptors: [MWWorldChunkDescriptor],
        cacheDirectory: URL? = nil,
        neighborhoodRadius: Int = 1
    ) async throws -> WorldStreamer {
        guard let publicKey = Data(base64Encoded: publicKeyBase64) else {
            throw AssetManifestError.invalidSignatureEncoding
        }
        let verifier = try Ed25519ManifestVerifier(rawPublicKey: publicKey)
        let assets = try AssetStreamingService(cacheDirectory: cacheDirectory, verifier: verifier)
        do {
            try await assets.refreshManifest(from: manifestURL)
        } catch let refreshError {
            // A previously signed manifest permits offline use. If there is no
            // valid cache, preserve the original refresh error for diagnostics.
            do {
                _ = try await assets.loadCachedManifest()
            } catch {
                throw refreshError
            }
        }
        return WorldStreamer(
            descriptors: descriptors,
            assets: assets,
            neighborhoodRadius: neighborhoodRadius
        )
    }
}
