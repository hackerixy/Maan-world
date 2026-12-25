import Foundation

public enum MWNPCDisposition: String, Codable, Sendable {
    case civilian
    case securityGuard = "guard"
    case hostile
    case wildlife
    case companion
}

public enum MWNPCState: String, Codable, Sendable {
    case scheduled
    case wandering
    case investigating
    case greeting
    case fleeing
    case hostile
    case combat
    case following
}

public struct MWNPCScheduleBlock: Codable, Hashable, Sendable {
    public let startHour: Int
    public let endHour: Int
    public let activity: String
    public let anchorID: String

    public init(startHour: Int, endHour: Int, activity: String, anchorID: String) {
        self.startHour = min(23, max(0, startHour))
        self.endHour = min(24, max(0, endHour))
        self.activity = activity
        self.anchorID = anchorID
    }

    public func contains(hour: Int) -> Bool {
        if startHour <= endHour { return hour >= startHour && hour < endHour }
        return hour >= startHour || hour < endHour
    }
}

public struct MWNPCArchetype: Codable, Hashable, Sendable {
    public let id: String
    public let factionID: String
    public let disposition: MWNPCDisposition
    public let perceptionRadius: Double
    public let hearingRadius: Double
    public let fleeReputationThreshold: Int
    public let hostileReputationThreshold: Int
    public let schedule: [MWNPCScheduleBlock]
    public let dialogueGraphID: String?

    public init(
        id: String,
        factionID: String,
        disposition: MWNPCDisposition,
        perceptionRadius: Double = 24,
        hearingRadius: Double = 18,
        fleeReputationThreshold: Int = -25,
        hostileReputationThreshold: Int = -65,
        schedule: [MWNPCScheduleBlock] = [],
        dialogueGraphID: String? = nil
    ) {
        self.id = id
        self.factionID = factionID
        self.disposition = disposition
        self.perceptionRadius = max(1, perceptionRadius)
        self.hearingRadius = max(1, hearingRadius)
        self.fleeReputationThreshold = fleeReputationThreshold
        self.hostileReputationThreshold = hostileReputationThreshold
        self.schedule = schedule
        self.dialogueGraphID = dialogueGraphID
    }
}

public struct MWNPCSnapshot: Codable, Sendable {
    public let id: String
    public var position: MWWorldCoordinate
    public var state: MWNPCState
    public var currentActivity: String
    public var targetPosition: MWWorldCoordinate?
    public var lastReactionTime: Double
}

public struct MWNPCPerception: Sendable {
    public let playerPosition: MWWorldCoordinate
    public let playerNoise: Double
    public let playerIsAttacking: Bool
    public let worldHour: Int
    public let worldTime: Double
    public let factionReputation: [String: Int]
}

public actor MWNPCSimulation {
    private let archetypes: [String: MWNPCArchetype]
    private var agents: [String: MWNPCSnapshot] = [:]
    private let activeSimulationRadius: Double

    public init(archetypes: [MWNPCArchetype], activeSimulationRadius: Double = 120) {
        self.archetypes = Dictionary(uniqueKeysWithValues: archetypes.map { ($0.id, $0) })
        self.activeSimulationRadius = max(20, activeSimulationRadius)
    }

    public func register(
        npcID: String,
        at position: MWWorldCoordinate
    ) throws {
        guard let archetype = archetypes[npcID] else { throw NPCSimulationError.unknownNPC(npcID) }
        let schedule = archetype.schedule.first { $0.contains(hour: 8) }
        agents[npcID] = MWNPCSnapshot(
            id: npcID,
            position: position,
            state: .scheduled,
            currentActivity: schedule?.activity ?? "idle",
            targetPosition: nil,
            lastReactionTime: 0
        )
    }

    /// Returns intent snapshots. SceneKit movement and navigation are applied by
    /// the world scene owner, never by this actor.
    public func update(perception: MWNPCPerception) -> [MWNPCSnapshot] {
        let agentIDs = Array(agents.keys)
        for id in agentIDs {
            guard var agent = agents[id], let archetype = archetypes[id] else { continue }
            let distance = Self.distance(agent.position, perception.playerPosition)
            guard distance <= activeSimulationRadius else {
                agent.state = .scheduled
                agent.targetPosition = nil
                agents[id] = agent
                continue
            }

            let reputation = perception.factionReputation[archetype.factionID, default: 0]
            let canSeePlayer = distance <= archetype.perceptionRadius
            let hearsPlayer = distance <= archetype.hearingRadius && perception.playerNoise > 0.25

            if archetype.disposition == .companion {
                agent.state = .following
                agent.targetPosition = perception.playerPosition
            } else if reputation <= archetype.hostileReputationThreshold && canSeePlayer {
                agent.state = .hostile
                agent.targetPosition = perception.playerPosition
                agent.lastReactionTime = perception.worldTime
            } else if perception.playerIsAttacking && canSeePlayer {
                agent.state = archetype.disposition == .civilian ? .fleeing : .combat
                agent.targetPosition = perception.playerPosition
                agent.lastReactionTime = perception.worldTime
            } else if archetype.disposition == .civilian,
                      reputation <= archetype.fleeReputationThreshold,
                      canSeePlayer {
                agent.state = .fleeing
                agent.targetPosition = nil
                agent.lastReactionTime = perception.worldTime
            } else if hearsPlayer {
                agent.state = .investigating
                agent.targetPosition = perception.playerPosition
                agent.lastReactionTime = perception.worldTime
            } else if canSeePlayer && distance < 3.5 && archetype.disposition == .civilian {
                agent.state = .greeting
                agent.targetPosition = nil
            } else {
                let schedule = archetype.schedule.first { $0.contains(hour: perception.worldHour) }
                agent.state = schedule == nil ? .wandering : .scheduled
                agent.currentActivity = schedule?.activity ?? "wander"
                agent.targetPosition = nil
            }
            agents[id] = agent
        }
        return agents.values.sorted { $0.id < $1.id }
    }

    public func snapshot() -> [MWNPCSnapshot] {
        agents.values.sorted { $0.id < $1.id }
    }

    private static func distance(_ lhs: MWWorldCoordinate, _ rhs: MWWorldCoordinate) -> Double {
        hypot(lhs.x - rhs.x, lhs.z - rhs.z)
    }
}

public enum MWFactionStanding: String, Codable, Sendable {
    case hostile
    case disliked
    case neutral
    case respected
    case allied
}

public actor MWFactionReputationStore {
    private var values: [String: Int]

    public init(initialValues: [String: Int] = [:]) {
        values = initialValues.mapValues { min(100, max(-100, $0)) }
    }

    @discardableResult
    public func apply(_ change: Int, to factionID: String) -> Int {
        let updated = min(100, max(-100, values[factionID, default: 0] + change))
        values[factionID] = updated
        return updated
    }

    public func value(for factionID: String) -> Int {
        values[factionID, default: 0]
    }

    public func standing(for factionID: String) -> MWFactionStanding {
        let value = values[factionID, default: 0]
        switch value {
        case ..<(-60): return .hostile
        case -60..<(-20): return .disliked
        case -20..<30: return .neutral
        case 30..<70: return .respected
        default: return .allied
        }
    }

    public func snapshot() -> [String: Int] { values }
}

public struct MWDialogueChoice: Codable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let nextNodeID: String?
    public let requiredReputation: [String: Int]
    public let reputationChanges: [String: Int]
    public let questFlag: String?

    public init(
        id: String,
        text: String,
        nextNodeID: String?,
        requiredReputation: [String: Int] = [:],
        reputationChanges: [String: Int] = [:],
        questFlag: String? = nil
    ) {
        self.id = id
        self.text = text
        self.nextNodeID = nextNodeID
        self.requiredReputation = requiredReputation
        self.reputationChanges = reputationChanges
        self.questFlag = questFlag
    }
}

public struct MWDialogueNode: Codable, Hashable, Sendable {
    public let id: String
    public let speaker: String
    public let text: String
    public let choices: [MWDialogueChoice]
}

public struct MWDialogueGraph: Codable, Sendable {
    public let id: String
    public let entryNodeID: String
    public let nodes: [String: MWDialogueNode]

    public func validate() throws {
        guard nodes[entryNodeID] != nil else { throw DialogueError.missingEntryNode }
        for node in nodes.values {
            for choice in node.choices {
                if let next = choice.nextNodeID, nodes[next] == nil {
                    throw DialogueError.missingNode(next)
                }
            }
        }
    }
}

public enum DialogueError: Error, LocalizedError {
    case missingEntryNode
    case missingNode(String)
    case choiceUnavailable(String)

    public var errorDescription: String? {
        switch self {
        case .missingEntryNode: return "Dialogue graph entry node is missing."
        case .missingNode(let id): return "Dialogue graph references missing node \(id)."
        case .choiceUnavailable(let id): return "Dialogue choice is unavailable: \(id)."
        }
    }
}

public enum NPCSimulationError: Error {
    case unknownNPC(String)
}
