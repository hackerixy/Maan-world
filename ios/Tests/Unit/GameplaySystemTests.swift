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

    func testBeginningAnActiveQuestDoesNotResetProgress() async throws {
        let quest = MWQuestDefinition(
            id: "repeat-safe",
            title: "Repeat Safe",
            description: "Activation must be idempotent.",
            objectives: [MWQuestObjective(id: "visit", description: "Visit once", requiredCount: 2)]
        )
        let manager = QuestManager(definitions: [quest])

        _ = try await manager.begin("repeat-safe")
        _ = try await manager.advance(questID: "repeat-safe", objectiveID: "visit")
        let restarted = try await manager.begin("repeat-safe")

        XCTAssertEqual(restarted.status, .active)
        XCTAssertEqual(restarted.objectiveCounts["visit"], 1)
        XCTAssertNotNil(restarted.startedAt)
    }

    func testInventoryConsumableCanBeUsedAndCannotGoNegative() async throws {
        let medkit = MWItemDefinition(
            id: "field_medkit",
            displayName: "Field medkit",
            category: .consumable,
            stackLimit: 3,
            weight: 0.5
        )
        let inventory = InventoryStore(definitions: [medkit], initialQuantities: ["field_medkit": 2])

        _ = try await inventory.remove(itemID: "field_medkit")
        let afterUse = await inventory.snapshot()
        XCTAssertEqual(afterUse.quantities["field_medkit"], 1)

        _ = try await inventory.remove(itemID: "field_medkit")
        do {
            _ = try await inventory.remove(itemID: "field_medkit")
            XCTFail("A consumed medkit must not be usable twice.")
        } catch InventoryError.insufficientQuantity {
            // Expected: the inventory rejects use after the stack is empty.
        }
    }


    func testInventoryRestoreValidatesAndReplacesSnapshot() async throws {
        let medkit = MWItemDefinition(
            id: "field_medkit",
            displayName: "Field medkit",
            category: .consumable,
            stackLimit: 5,
            weight: 0.5
        )
        let inventory = InventoryStore(definitions: [medkit], initialQuantities: ["field_medkit": 1])
        let restored = try await inventory.restore(
            MWInventorySave(itemCounts: ["field_medkit": 3])
        )
        XCTAssertEqual(restored.quantities["field_medkit"], 3)

        do {
            _ = try await inventory.restore(MWInventorySave(itemCounts: ["unknown_item": 1]))
            XCTFail("Unknown saved item IDs must be rejected.")
        } catch InventoryError.unknownItem("unknown_item") {
            // Expected: invalid save does not replace the current inventory.
        }
        let afterRejectedRestore = await inventory.snapshot()
        XCTAssertEqual(afterRejectedRestore.quantities["field_medkit"], 3)
    }

    func testSaveRepositoryRoundTripsPlayerAndInventory() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MaanWorldTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = try SaveRepository(directory: directory)
        let expected = SaveGame(
            player: MWPlayerSave(
                position: [12.5, 0.015, -44.0],
                yaw: 1.25,
                health: 72,
                stamina: 90,
                level: 3,
                experience: 1_000
            ),
            inventory: MWInventorySave(itemCounts: ["field_medkit": 2]),
            questFlags: ["currentLocation": "Medical Quarter"],
            discoveredPOIIDs: ["Central Plaza", "Medical Quarter"],
            worldTimeSeconds: 43_200
        )

        try await repository.save(expected)
        let restored = try await repository.loadLatest()
        XCTAssertEqual(restored?.player.position, expected.player.position)
        XCTAssertEqual(restored?.player.experience, 1_000)
        XCTAssertEqual(restored?.inventory.itemCounts["field_medkit"], 2)
        XCTAssertEqual(restored?.questFlags["currentLocation"], "Medical Quarter")
    }

}
