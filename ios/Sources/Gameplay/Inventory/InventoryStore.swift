import Foundation

public enum MWItemCategory: String, Codable, Sendable {
    case material
    case consumable
    case weapon
    case armor
    case quest
    case cosmetic
}

public struct MWItemDefinition: Codable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    public let category: MWItemCategory
    public let stackLimit: Int
    public let weight: Double
    public let equipmentSlot: String?

    public init(id: String, displayName: String, category: MWItemCategory, stackLimit: Int, weight: Double, equipmentSlot: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.category = category
        self.stackLimit = max(1, stackLimit)
        self.weight = max(0, weight)
        self.equipmentSlot = equipmentSlot
    }
}

public struct MWInventorySnapshot: Codable, Sendable {
    public let quantities: [String: Int]
    public let equipped: [String: String]
    public let totalWeight: Double
    public let maximumWeight: Double
}

public enum InventoryError: Error, LocalizedError {
    case unknownItem(String)
    case invalidQuantity
    case stackLimitExceeded(String)
    case insufficientQuantity(String)
    case weightLimitExceeded
    case invalidEquipmentSlot

    public var errorDescription: String? {
        switch self {
        case .unknownItem(let id): return "Unknown item: \(id)."
        case .invalidQuantity: return "Item quantity must be greater than zero."
        case .stackLimitExceeded(let id): return "Stack limit exceeded for \(id)."
        case .insufficientQuantity(let id): return "Not enough quantity of \(id)."
        case .weightLimitExceeded: return "Inventory weight limit would be exceeded."
        case .invalidEquipmentSlot: return "This item cannot be equipped in that slot."
        }
    }
}

public actor InventoryStore {
    private let definitions: [String: MWItemDefinition]
    private let maximumWeight: Double
    private var quantities: [String: Int]
    private var equipped: [String: String] = [:]

    public init(
        definitions: [MWItemDefinition],
        maximumWeight: Double = 60,
        initialQuantities: [String: Int] = [:]
    ) {
        self.definitions = Dictionary(uniqueKeysWithValues: definitions.map { ($0.id, $0) })
        self.maximumWeight = max(0, maximumWeight)
        self.quantities = initialQuantities.filter { $0.value > 0 }
    }

    public func add(itemID: String, quantity: Int = 1) throws -> MWInventorySnapshot {
        guard quantity > 0 else { throw InventoryError.invalidQuantity }
        guard let definition = definitions[itemID] else { throw InventoryError.unknownItem(itemID) }
        let updatedQuantity = quantities[itemID, default: 0] + quantity
        guard updatedQuantity <= definition.stackLimit else {
            throw InventoryError.stackLimitExceeded(itemID)
        }
        let addedWeight = Double(quantity) * definition.weight
        guard totalWeight + addedWeight <= maximumWeight else {
            throw InventoryError.weightLimitExceeded
        }
        quantities[itemID] = updatedQuantity
        return snapshot()
    }

    public func remove(itemID: String, quantity: Int = 1) throws -> MWInventorySnapshot {
        guard quantity > 0 else { throw InventoryError.invalidQuantity }
        guard let current = quantities[itemID], current >= quantity else {
            throw InventoryError.insufficientQuantity(itemID)
        }
        let remaining = current - quantity
        if remaining == 0 {
            quantities[itemID] = nil
            let slotsToClear = equipped.filter { $0.value == itemID }.map(\.key)
            for slot in slotsToClear { equipped[slot] = nil }
        } else {
            quantities[itemID] = remaining
        }
        return snapshot()
    }

    public func equip(itemID: String, slot: String) throws -> MWInventorySnapshot {
        guard let definition = definitions[itemID], quantities[itemID, default: 0] > 0 else {
            throw InventoryError.unknownItem(itemID)
        }
        guard definition.equipmentSlot == slot else {
            throw InventoryError.invalidEquipmentSlot
        }
        equipped[slot] = itemID
        return snapshot()
    }

    public func unequip(slot: String) -> MWInventorySnapshot {
        equipped[slot] = nil
        return snapshot()
    }


    /// Replaces inventory from a validated save snapshot. Invalid item IDs,
    /// stack counts, equipment slots and overweight saves are rejected atomically.
    public func restore(_ saved: MWInventorySave) throws -> MWInventorySnapshot {
        var restored: [String: Int] = [:]
        for (itemID, quantity) in saved.itemCounts {
            guard quantity >= 0 else { throw InventoryError.invalidQuantity }
            if quantity == 0 { continue }
            guard let definition = definitions[itemID] else {
                throw InventoryError.unknownItem(itemID)
            }
            guard quantity <= definition.stackLimit else {
                throw InventoryError.stackLimitExceeded(itemID)
            }
            restored[itemID] = quantity
        }
        let restoredWeight = restored.reduce(0.0) { total, entry in
            total + Double(entry.value) * (definitions[entry.key]?.weight ?? 0)
        }
        guard restoredWeight <= maximumWeight else { throw InventoryError.weightLimitExceeded }
        for (slot, itemID) in saved.equippedItemIDs {
            guard let definition = definitions[itemID],
                  definition.equipmentSlot == slot,
                  restored[itemID, default: 0] > 0 else {
                throw InventoryError.invalidEquipmentSlot
            }
        }
        quantities = restored
        equipped = saved.equippedItemIDs
        return snapshot()
    }

    public func snapshot() -> MWInventorySnapshot {
        let weight = quantities.reduce(0.0) { partial, entry in
            partial + Double(entry.value) * (definitions[entry.key]?.weight ?? 0)
        }
        return MWInventorySnapshot(
            quantities: quantities,
            equipped: equipped,
            totalWeight: weight,
            maximumWeight: maximumWeight
        )
    }

    private var totalWeight: Double {
        quantities.reduce(0.0) { partial, entry in
            partial + Double(entry.value) * (definitions[entry.key]?.weight ?? 0)
        }
    }
}
