import Foundation

public struct MWQuestObjective: Codable, Hashable, Sendable {
    public let id: String
    public let description: String
    public let requiredCount: Int

    public init(id: String, description: String, requiredCount: Int = 1) {
        self.id = id
        self.description = description
        self.requiredCount = max(1, requiredCount)
    }
}

public struct MWQuestDefinition: Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let description: String
    public let prerequisiteQuestIDs: [String]
    public let objectives: [MWQuestObjective]
    public let rewardItemIDs: [String]
    public let experienceReward: Int

    public init(
        id: String,
        title: String,
        description: String,
        prerequisiteQuestIDs: [String] = [],
        objectives: [MWQuestObjective],
        rewardItemIDs: [String] = [],
        experienceReward: Int = 0
    ) {
        self.id = id
        self.title = title
        self.description = description
        self.prerequisiteQuestIDs = prerequisiteQuestIDs
        self.objectives = objectives
        self.rewardItemIDs = rewardItemIDs
        self.experienceReward = max(0, experienceReward)
    }
}

public enum MWQuestStatus: String, Codable, Sendable {
    case locked
    case available
    case active
    case completed
    case failed
}

public struct MWQuestProgress: Codable, Sendable {
    public let questID: String
    public var status: MWQuestStatus
    public var objectiveCounts: [String: Int]
    public var startedAt: Date?
    public var completedAt: Date?
}

public enum QuestError: Error, LocalizedError {
    case unknownQuest(String)
    case prerequisitesIncomplete(String)
    case questNotActive(String)
    case invalidObjective(String)

    public var errorDescription: String? {
        switch self {
        case .unknownQuest(let id): return "Unknown quest: \(id)."
        case .prerequisitesIncomplete(let id): return "Quest prerequisites are not complete: \(id)."
        case .questNotActive(let id): return "Quest is not active: \(id)."
        case .invalidObjective(let id): return "Objective does not belong to quest: \(id)."
        }
    }
}

public actor QuestManager {
    private let definitions: [String: MWQuestDefinition]
    private var progress: [String: MWQuestProgress] = [:]

    public init(definitions: [MWQuestDefinition]) {
        self.definitions = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
        for definition in definitions {
            progress[definition.id] = MWQuestProgress(
                questID: definition.id,
                status: definition.prerequisiteQuestIDs.isEmpty ? .available : .locked,
                objectiveCounts: [:],
                startedAt: nil,
                completedAt: nil
            )
        }
    }

    public func begin(_ questID: String) throws -> MWQuestProgress {
        guard let definition = definitions[questID], var state = progress[questID] else {
            throw QuestError.unknownQuest(questID)
        }
        let prerequisitesMet = definition.prerequisiteQuestIDs.allSatisfy {
            progress[$0]?.status == .completed
        }
        guard prerequisitesMet else { throw QuestError.prerequisitesIncomplete(questID) }
        // Beginning an active quest is idempotent. Preserve objective counts and
        // the original start time so scene reloads cannot silently reset progress.
        if state.status == .completed || state.status == .active {
            return state
        }
        state.status = .active
        state.startedAt = state.startedAt ?? Date()
        progress[questID] = state
        return state
    }

    public func advance(questID: String, objectiveID: String, by amount: Int = 1) throws -> MWQuestProgress {
        guard amount > 0 else { throw QuestError.invalidObjective(objectiveID) }
        guard let definition = definitions[questID], var state = progress[questID] else {
            throw QuestError.unknownQuest(questID)
        }
        guard state.status == .active else { throw QuestError.questNotActive(questID) }
        guard let objective = definition.objectives.first(where: { $0.id == objectiveID }) else {
            throw QuestError.invalidObjective(objectiveID)
        }
        let updated = min(objective.requiredCount, state.objectiveCounts[objectiveID, default: 0] + amount)
        state.objectiveCounts[objectiveID] = updated
        if definition.objectives.allSatisfy({
            state.objectiveCounts[$0.id, default: 0] >= $0.requiredCount
        }) {
            state.status = .completed
            state.completedAt = Date()
        }
        progress[questID] = state
        return state
    }

    public func fail(_ questID: String) throws {
        guard var state = progress[questID] else { throw QuestError.unknownQuest(questID) }
        guard state.status == .active else { throw QuestError.questNotActive(questID) }
        state.status = .failed
        progress[questID] = state
    }

    public func snapshot() -> [String: MWQuestProgress] {
        progress
    }
}
