import XCTest
@testable import MaanWorld

final class GameplaySystemTests: XCTestCase {
    func testInventoryEnforcesWeightLimitAndUpdatesSnapshot() async throws {
        let wood = MWItemDefinition(
            id: "wood",
            displayName: "Wood",
            category: .material,
            stackLimit: 20,
            weight: 1
        )
        let inventory = InventoryStore(definitions: [wood], maximumWeight: 3)

        _ = try await inventory.add(itemID: "wood", quantity: 2)
        let snapshot = await inventory.snapshot()
        XCTAssertEqual(snapshot.quantities["wood"], 2)
        XCTAssertEqual(snapshot.totalWeight, 2, accuracy: 0.001)

        do {
            _ = try await inventory.add(itemID: "wood", quantity: 2)
            XCTFail("Expected inventory weight limit to reject the transaction.")
        } catch InventoryError.weightLimitExceeded {
            // Expected: failed transaction must leave the previous snapshot intact.
        }

        let afterFailure = await inventory.snapshot()
        XCTAssertEqual(afterFailure.quantities["wood"], 2)
    }

    func testQuestCompletesOnlyAfterAllObjectiveCountsAreMet() async throws {
        let quest = MWQuestDefinition(
            id: "first-patrol",
            title: "First Patrol",
            description: "Complete the patrol.",
            objectives: [
                MWQuestObjective(id: "visit-gate", description: "Visit the gate"),
                MWQuestObjective(id: "talk-guard", description: "Talk to the guard")
            ]
        )
        let manager = QuestManager(definitions: [quest])

        _ = try await manager.begin("first-patrol")
        _ = try await manager.advance(questID: "first-patrol", objectiveID: "visit-gate")
        let afterFirstObjective = await manager.snapshot()
        XCTAssertEqual(afterFirstObjective["first-patrol"]?.status, .active)

        _ = try await manager.advance(questID: "first-patrol", objectiveID: "talk-guard")
        let afterSecondObjective = await manager.snapshot()
        XCTAssertEqual(afterSecondObjective["first-patrol"]?.status, .completed)
    }
}
