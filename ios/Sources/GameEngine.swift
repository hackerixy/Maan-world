import SceneKit
import QuartzCore
import Metal
import UIKit
import Combine
import GLTFSceneKit

private final class TrafficVehicle {
    let node: SCNNode
    let speed: Float
    init(node: SCNNode, speed: Float) { self.node = node; self.speed = speed }
}

final class GameEngine: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let camera = SCNNode()
    let player = SCNNode()
    let car = SCNNode()
    @Published var inCar = false
    @Published private(set) var characterReady = false
    @Published private(set) var characterLoadError: String?
    @Published var currentLocation: String = UserDefaults.standard.string(forKey: "maanworld.currentLocation") ?? "Central Plaza" {
        didSet { UserDefaults.standard.set(currentLocation, forKey: "maanworld.currentLocation") }
    }
    @Published var visitedLocations: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "maanworld.visitedLocations") ?? ["Central Plaza"]) {
        didSet { UserDefaults.standard.set(Array(visitedLocations), forKey: "maanworld.visitedLocations") }
    }
    @Published var sprinting = false
    @Published private(set) var explorationStops: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "maanworld.explorationStops") ?? [])
    @Published private(set) var explorationReward = UserDefaults.standard.bool(forKey: "maanworld.explorationReward")
    @Published private(set) var inventoryItems: [String: Int] = [:]
    @Published private(set) var playerHealth: Double = UserDefaults.standard.object(forKey: "maanworld.playerHealth") as? Double ?? 100
    @Published private(set) var npcSpeaker: String?
    @Published private(set) var npcDialogue: String?
    @Published private(set) var hostileHealth: Double = 100
    @Published private(set) var combatMessage: String?
    @Published private(set) var questProgress: MWQuestProgress?
    @Published private(set) var combatQuestProgress: MWQuestProgress?
    @Published private(set) var hostileNearby = false
    @Published private(set) var experience: Int = UserDefaults.standard.integer(forKey: "maanworld.experience")
    var playerLevel: Int { max(1, experience / 500 + 1) }
    private let questManager = QuestManager(definitions: [
        MWQuestDefinition(
            id: "city_scout",
            title: "Know Your City",
            description: "Explore Central Plaza, Medical Quarter and Civic Centre.",
            objectives: [MWQuestObjective(id: "visit_district", description: "Discover the three starter districts", requiredCount: 3)],
            rewardItemIDs: ["city_token"],
            experienceReward: 150
        ),
        MWQuestDefinition(
            id: "industrial_patrol",
            title: "Industrial Security",
            description: "Defeat the hostile in the Industrial Quarter.",
            prerequisiteQuestIDs: ["city_scout"],
            objectives: [MWQuestObjective(id: "defeat_raider", description: "Defeat the industrial raider", requiredCount: 1)],
            rewardItemIDs: ["salvage"],
            experienceReward: 250
        )
    ])
    private let inventory = InventoryStore(definitions: [
        MWItemDefinition(id: "explorer_badge", displayName: "Explorer badge", category: .quest, stackLimit: 1, weight: 0),
        MWItemDefinition(id: "city_token", displayName: "City token", category: .quest, stackLimit: 1, weight: 0),
        MWItemDefinition(id: "field_medkit", displayName: "Field medkit", category: .consumable, stackLimit: 5, weight: 0.5),
        MWItemDefinition(id: "salvage", displayName: "Salvage", category: .material, stackLimit: 99, weight: 0.2)
    ], initialQuantities: [
        "explorer_badge": UserDefaults.standard.bool(forKey: "maanworld.explorationReward") ? 1 : 0,
        "city_token": UserDefaults.standard.bool(forKey: "maanworld.cityScoutReward") ? 1 : 0,
        "field_medkit": UserDefaults.standard.object(forKey: "maanworld.fieldMedkits") == nil
            ? 2 : UserDefaults.standard.integer(forKey: "maanworld.fieldMedkits"),
        "salvage": UserDefaults.standard.integer(forKey: "maanworld.salvage")
    ])
    private let explorationTargets: Set<String> = ["Central Plaza", "Medical Quarter", "Civic Centre"]

    var explorationCount: Int { explorationStops.intersection(explorationTargets).count }
    private func recordExploration(_ location: String) {
        guard explorationTargets.contains(location), !explorationStops.contains(location) else { return }
        explorationStops.insert(location)
        UserDefaults.standard.set(Array(explorationStops), forKey: "maanworld.explorationStops")
        Task { [weak self] in
            guard let self else { return }
            do {
                if self.questProgress == nil {
                    self.questProgress = try await self.questManager.begin("city_scout")
                }
                self.questProgress = try await self.questManager.advance(
                    questID: "city_scout", objectiveID: "visit_district"
                )
                if self.questProgress?.status == .completed {
                    self.combatQuestProgress = try await self.questManager.begin("industrial_patrol")
                    if UserDefaults.standard.bool(forKey: "maanworld.raiderDefeated") {
                        self.combatQuestProgress = try await self.questManager.advance(
                            questID: "industrial_patrol", objectiveID: "defeat_raider"
                        )
                        self.grantIndustrialQuestExperienceIfNeeded()
                    }
                    let current = await self.inventory.snapshot()
                    if current.quantities["city_token", default: 0] == 0 {
                        let rewarded = try await self.inventory.add(itemID: "city_token")
                        self.inventoryItems = rewarded.quantities
                        UserDefaults.standard.set(true, forKey: "maanworld.cityScoutReward")
                    }
                    if !UserDefaults.standard.bool(forKey: "maanworld.cityScoutXPGranted") {
                        self.experience += 150
                        UserDefaults.standard.set(self.experience, forKey: "maanworld.experience")
                        UserDefaults.standard.set(true, forKey: "maanworld.cityScoutXPGranted")
                    }
                }
            } catch {
                NSLog("[MaanWorld] Quest progression failed: %@", error.localizedDescription)
            }
        }
        if explorationCount == explorationTargets.count {
            explorationReward = true
            UserDefaults.standard.set(true, forKey: "maanworld.explorationReward")
            Task { [weak self] in
                guard let self else { return }
                _ = try? await self.inventory.add(itemID: "explorer_badge")
                let snapshot = await self.inventory.snapshot()
                self.inventoryItems = snapshot.quantities
                UserDefaults.standard.set(snapshot.quantities["city_token", default: 0] > 0, forKey: "maanworld.cityScoutReward")
                do {
                    self.questProgress = try await self.questManager.begin("city_scout")
                    for _ in self.explorationStops.intersection(self.explorationTargets) {
                        self.questProgress = try await self.questManager.advance(questID: "city_scout", objectiveID: "visit_district")
                    }
                    if self.questProgress?.status == .completed, snapshot.quantities["city_token", default: 0] == 0 {
                        let rewarded = try await self.inventory.add(itemID: "city_token")
                        self.inventoryItems = rewarded.quantities
                        UserDefaults.standard.set(true, forKey: "maanworld.cityScoutReward")
                    }
                } catch {
                    NSLog("[MaanWorld] Starter quest restore failed: %@", error.localizedDescription)
                }
            }
        }
    }
    let worldLocations: [(name: String, x: Float, z: Float)] = [
        ("Central Plaza", 0, 20), ("Airport District", 0, -210), ("Medical Quarter", -210, 0),
        ("Civic Centre", 210, 0), ("South Market", 0, 352), ("North Heights", -352, -352),
        ("West Parklands", -400, 0), ("East Business Park", 400, 0),
        ("Industrial Quarter", 352, 352), ("Southwest Outskirts", -352, 352), ("University Campus", 0, 424),
        ("Old Town", -352, -192), ("Technology Park", 352, -192), ("Lakeside Park", 192, 352),
        ("Harbourfront", -424, 424), ("Coastal Resort", 424, -424)
    ]
    @Published var firstPerson = false {
        didSet { characterNode?.isHidden = firstPerson }
    }
    var input = SCNVector3Zero
    private var yaw: Float = 0
    private var last: TimeInterval = 0
    private var running = false
    @Published var graphicsPreset = UserDefaults.standard.string(forKey: "mw.settings.graphics") ?? UserDefaults.standard.string(forKey: "maanworld.graphicsPreset") ?? "Auto"
    @Published var timeOfDay = UserDefaults.standard.string(forKey: "maanworld.timeOfDay") ?? "Day"
    @Published var trafficEnabled = UserDefaults.standard.object(forKey: "maanworld.trafficEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(trafficEnabled, forKey: "maanworld.trafficEnabled") }
    }
    private var sunNode: SCNNode?
    private var ambientNode: SCNNode?
    private var trafficVehicles: [TrafficVehicle] = []
    private var planarVelocity = SCNVector3Zero
    private var jumpHeight: Float = 0
    private var jumpSpeed: Float = 0
    private let renderer = SCNRenderer(device: nil, options: nil)
    private var timer: AnyCancellable?
    private var obstacles: [CGRect] = []
    @MainActor private var streamedScene: MWStreamedScene?
    @Published private(set) var worldEventMessage: String?
    @Published private(set) var environmentLabel = "Day • Clear"
    private let eventDirector = MWWorldEventDirector(definitions: [
        MWWorldEventDefinition(id: "plaza_market", allowedBiomes: [.urbanCore],
            earliestWorldHour: 8, latestWorldHour: 18, minimumReputation: [:],
            cooldownWorldSeconds: 3600, assetIDs: [])
    ])
    private var eventCheck: Double = 0
    private var eventTime: Double = 0
    private var eventEnds: Double = 0
    private var activeEvent: String?
    private var eventRequestPending = false
    private let pedestrians = MWAmbientPedestrians()
    private var worldClock = MWWorldClock()
    private var weatherDirector = MWWeatherDirector()
    private var weatherParticles: SCNNode?
    private var worldElapsed: Double = 0
    private var environmentUpdate: Double = 0
    private var automaticEnvironment = false
    private var characterNode: SCNNode?
    private var characterWalking = false
    private var characterRunning = false
    private var characterLoadPending = false
    private var characterLoadRequest = UUID()
    private var hostileNode: SCNNode?
    private var playerAttackCooldown: TimeInterval = 0
    private var hostileAttackCooldown: TimeInterval = 0
    private var hostileRespawnGeneration = 0
    private var hostileWalking = false
    private var lastStreamingUpdate: TimeInterval = 0
    private var lastStreamingChunk: MWChunkID?
    private let saveRepository: SaveRepository?
    private var saveAccumulator: TimeInterval = 0
    override init() {
        saveRepository = try? SaveRepository()
        super.init()
        let sky = makeSkyTexture()
        scene.background.contents = sky
        scene.lightingEnvironment.contents = AssetDownload.file("Textures/urban_street_02_1k.hdr") ?? sky
        scene.lightingEnvironment.intensity = 0.65
        scene.fogStartDistance = 125; scene.fogEndDistance = 420
        scene.fogDensityExponent = 1.4
        scene.fogColor = UIColor(red: 0.66, green: 0.73, blue: 0.78, alpha: 1)
        camera.camera = SCNCamera()
        camera.camera?.zFar = 500
        camera.camera?.fieldOfView = 65
        camera.camera?.wantsHDR = true
        camera.camera?.wantsExposureAdaptation = true
        camera.camera?.bloomIntensity = 0.08
        camera.camera?.vignettingIntensity = 0.12
        scene.rootNode.addChildNode(camera)
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional
        sun.light?.intensity = 1200; sun.light?.castsShadow = true
        sun.light?.shadowRadius = 3; sun.light?.shadowSampleCount = 8
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.light?.color = UIColor(red: 1, green: 0.91, blue: 0.78, alpha: 1); sun.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        scene.rootNode.addChildNode(sun)
        sunNode = sun
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient
        ambient.light?.intensity = 250; scene.rootNode.addChildNode(ambient)
        ambientNode = ambient
        addCityRoadGrid()
        addOuterDistricts()
        let buildingModels = ["city_building", "modern_apartment", "apartment_tower", "commercial_building", "glass_office", "brick_apartment", "city_hall"]
        var buildingIndex = 0
        let blockCenters: [Float] = [-160, -96, -32, 32, 96, 160]
        for x in blockCenters {
            for z in blockCenters {
                let h = Float(22 + Int(abs(x + z)) % 26)
                placeAsset(buildingModels[buildingIndex % buildingModels.count], x: x, z: z, height: h)
                buildingIndex += 1
                obstacles.append(CGRect(x: CGFloat(x)-10, y: CGFloat(z)-10, width: 20, height: 20))
            }
        }
        placeAsset("airport_terminal", x: 84, z: -260, height: 18)
        placeAsset("hospital", x: -232, z: 0, height: 22)
        placeAsset("police_station", x: 232, z: 0, height: 22)
        placeAsset("city_hall", x: 240, z: -96, height: 30)
        placeAsset("gas_station", x: 0, z: 232, height: 15)
        obstacles.append(CGRect(x: -18, y: -248, width: 36, height: 32))
        obstacles.append(CGRect(x: -248, y: -18, width: 32, height: 36))
        obstacles.append(CGRect(x: 216, y: -18, width: 32, height: 36))
        obstacles.append(CGRect(x: -18, y: 216, width: 36, height: 32))
        let savedSpawn = worldLocations.first(where: { $0.name == currentLocation }) ?? worldLocations[0]
        let spawn = SCNVector3(savedSpawn.x, 0.015, savedSpawn.z)
        scene.rootNode.addChildNode(player)
        player.position = SCNVector3(spawn.x, groundHeight(x: spawn.x, z: spawn.z), spawn.z)
        visitedLocations.insert(savedSpawn.name)
        placeCharacter()
        scene.rootNode.addChildNode(car)
        car.position = SCNVector3(spawn.x + 3, groundHeight(x: spawn.x + 3, z: spawn.z - 3), spawn.z - 3)
        placeAsset("modern_sedan", parent: car, height: 1.65)
        addStreetFurniture()
        addOuterStreetFurniture()
        addCityProps()
        addTrafficFleet()
        pedestrians.install(in: scene.rootNode)
        loadHostileEncounter()
        updateCamera()
        setGraphicsPreset(graphicsPreset)
        setTimeOfDay(timeOfDay)
        setAutomaticEnvironment(true)
        WorldAssetLoader.preload(["city_building", "modern_apartment", "apartment_tower", "commercial_building", "glass_office", "city_hall", "brick_apartment", "airport_terminal", "hospital", "police_station", "gas_station", "palm_tree", "eucalyptus_tree", "modern_sedan", "street_light", "park_bench", "trash_bin", "casual_walker", "polyhaven_Barrel_01", "polyhaven_Barrel_02", "polyhaven_wooden_crate_01", "polyhaven_wooden_crate_02", "polyhaven_modular_chainlink_fence", "polyhaven_plastic_crate_01", "polyhaven_plastic_crate_02"]) { loaded, total in
            NSLog("[MaanWorld] Offline world asset cache: %d/%d models ready", loaded, total)
        }
        timer = Timer.publish(every: 1/30, on: .main, in: .common).autoconnect().sink { [weak self] date in self?.tick(date.timeIntervalSinceReferenceDate) }
        Task { @MainActor [weak self] in
            await self?.restoreAndInitializeProgress()
        }
    }
    private func box(_ w: Float, _ h: Float, _ d: Float, _ color: UIColor, _ x: Float, _ y: Float, _ z: Float, _ parent: SCNNode) {
        let g = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: 0.04)
        let material = SCNMaterial()
        material.diffuse.contents = color
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.72
        material.metalness.contents = 0.08
        g.materials = [material]
        let n = SCNNode(geometry: g); n.position = SCNVector3(x,y,z); parent.addChildNode(n)
    }
    private func makeSkyTexture(_ mode: String = "Day") -> UIImage {
        let size = CGSize(width: 2048, height: 1024)
        return UIGraphicsImageRenderer(size: size).image { context in
            let palette: [UIColor]
            switch mode {
            case "Night":
                palette = [UIColor(red: 0.008, green: 0.018, blue: 0.05, alpha: 1), UIColor(red: 0.025, green: 0.055, blue: 0.12, alpha: 1), UIColor(red: 0.12, green: 0.10, blue: 0.16, alpha: 1)]
            case "Sunset":
                palette = [UIColor(red: 0.10, green: 0.19, blue: 0.34, alpha: 1), UIColor(red: 0.63, green: 0.35, blue: 0.28, alpha: 1), UIColor(red: 0.98, green: 0.57, blue: 0.28, alpha: 1)]
            default:
                palette = [UIColor(red: 0.12, green: 0.29, blue: 0.48, alpha: 1), UIColor(red: 0.43, green: 0.65, blue: 0.78, alpha: 1), UIColor(red: 0.91, green: 0.69, blue: 0.48, alpha: 1)]
            }
            let colors = palette.map { $0.cgColor } as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.58, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            context.cgContext.setBlendMode(.screen)
            context.cgContext.setFillColor(UIColor(red: 1, green: 0.78, blue: 0.48, alpha: mode == "Night" ? 0.10 : 0.55).cgColor)
            context.cgContext.fillEllipse(in: CGRect(x: 1520, y: 200, width: 120, height: 120))
        }
    }
    /// Matches the authored grid: asphalt at 1.5 cm, pavement at 4 cm,
    /// and the underlying terrain at -8 cm. Coordinates are world-space.
    private func groundHeight(x: Float, z: Float) -> Float {
        func distanceToStreet(_ value: Float) -> Float {
            let nearest = ((value + 448) / 64).rounded() * 64 - 448
            return abs(value - nearest)
        }
        let dx = distanceToStreet(x)
        let dz = distanceToStreet(z)
        if dx <= 7 || dz <= 7 { return 0.015 }
        if (dx <= 9.3 && dz >= 9.1) || (dz <= 9.3 && dx >= 9.1) {
            return 0.04
        }
        return -0.08
    }

    private func addCityRoadGrid() {
        let markings = SCNNode()
        addTexturedSurface("grass_ground", width: 1000, depth: 1000, y: -0.08, repeats: 80)
        let roads: [Float] = Array(stride(from: -448, through: 448, by: 64)).map { Float($0) }
        // Horizontal streets form intersections; vertical streets stop at their
        // edges so coplanar asphalt and curbs never overlap at crossings.
        for offset in roads {
            addTexturedSurface("asphalt_02", width: 1000, depth: 14, y: 0.015, repeats: 70, z: offset)
            for side: Float in [-1, 1] {
                for x in roads {
                    let center = x + 32
                    guard center < 480 else { continue }
                    addTexturedSurface("concrete_pavement_02", width: 49.8, depth: 2.2, y: 0.04, repeats: 4, x: center, z: offset + side * 8.2)
                    box(49.8, 0.12, 0.18, UIColor(white: 0.58, alpha: 1), center, 0.06, offset + side * 7.05, markings)
                }
            }
            for z in roads {
                let center = z + 32
                guard center < 480 else { continue }
                addTexturedSurface("asphalt_02", width: 14, depth: 50, y: 0.015, repeats: 4, x: offset, z: center)
                for side: Float in [-1, 1] {
                    addTexturedSurface("concrete_pavement_02", width: 2.2, depth: 49.8, y: 0.04, repeats: 4, x: offset + side * 8.2, z: center)
                    box(0.18, 0.12, 49.8, UIColor(white: 0.58, alpha: 1), offset + side * 7.05, 0.06, center, markings)
                }
                for step in stride(from: -18, through: 18, by: 9) {
                    let along = center + Float(step)
                    box(0.12, 0.018, 4.5, UIColor(red: 0.91, green: 0.72, blue: 0.23, alpha: 1), offset, 0.045, along, markings)
                    box(4.5, 0.018, 0.12, UIColor(red: 0.91, green: 0.72, blue: 0.23, alpha: 1), along, 0.045, offset, markings)
                }
            }
        }
        scene.rootNode.addChildNode(markings.flattenedClone())
    }

    private func addOuterDistricts() {
        let districts: [(Float, Float, [String])] = [
            (-352, -352, ["modern_apartment", "apartment_tower", "city_building", "commercial_building"]),
            (352, -352, ["glass_office", "commercial_building", "city_building", "modern_apartment"]),
            (-352, 352, ["city_building", "modern_apartment", "commercial_building", "apartment_tower"]),
            (352, 352, ["commercial_building", "glass_office", "modern_apartment", "city_building"])
        ]
        for (cx, cz, models) in districts {
            for (index, model) in models.enumerated() {
                let x = cx + Float(index % 2) * 30 - 15
                let z = cz + Float(index / 2) * 34 - 17
                placeAsset(model, x: x, z: z, height: Float(24 + index * 7))
                obstacles.append(CGRect(x: CGFloat(x) - 10, y: CGFloat(z) - 10, width: 20, height: 20))
            }
        }
        for i in 0..<12 {
            let offset = Float(i) * 13 - 72
            placeAsset(i.isMultiple(of: 2) ? "palm_tree" : "eucalyptus_tree", x: -408, z: offset, height: 8)
            placeAsset(i.isMultiple(of: 2) ? "eucalyptus_tree" : "palm_tree", x: 408, z: offset, height: 8)
        }
        for i in 0..<8 {
            let offset = Float(i) * 18 - 63
            placeAsset("park_bench", x: -372 + offset, z: 410, height: 1.05)
            placeAsset("street_light", x: -372 + offset, z: 422, height: 6)
        }
        placeAsset("gas_station", x: 420, z: 0, height: 15)
        placeAsset("airport_terminal", x: 0, z: -440, height: 24)
        placeAsset("hospital", x: -440, z: 0, height: 22)
        placeAsset("police_station", x: 440, z: 0, height: 22)
        // South Market and University Campus are separate walkable neighbourhoods.
        let marketSites: [(String, Float, Float, Float)] = [
            ("commercial_building", -30, 330, 28), ("modern_apartment", 30, 330, 30),
            ("city_building", -30, 370, 24), ("commercial_building", 30, 370, 26)
        ]
        for (model, x, z, height) in marketSites {
            placeAsset(model, x: x, z: z, height: height)
            obstacles.append(CGRect(x: CGFloat(x) - 10, y: CGFloat(z) - 10, width: 20, height: 20))
        }
        placeAsset("apartment_tower", x: -24, z: 424, height: 34)
        placeAsset("glass_office", x: 24, z: 424, height: 30)
        // Five additional explorable districts, built from imported building and landscape models.
        let oldTownSites: [(String, Float, Float, Float)] = [
            ("modern_apartment", -384, -220, 25), ("city_building", -320, -220, 23),
            ("commercial_building", -384, -164, 22), ("brick_apartment", -320, -164, 26)
        ]
        let techParkSites: [(String, Float, Float, Float)] = [
            ("glass_office", 320, -220, 38), ("commercial_building", 384, -220, 27),
            ("city_building", 320, -164, 30), ("glass_office", 384, -164, 42)
        ]
        let harbourSites: [(String, Float, Float, Float)] = [
            ("commercial_building", -460, 388, 22), ("modern_apartment", -388, 388, 25),
            ("city_building", -460, 452, 24), ("commercial_building", -388, 452, 23)
        ]
        let resortSites: [(String, Float, Float, Float)] = [
            ("modern_apartment", 388, -460, 30), ("glass_office", 460, -460, 34),
            ("commercial_building", 388, -388, 24), ("modern_apartment", 460, -388, 29)
        ]
        for site in oldTownSites + techParkSites + harbourSites + resortSites {
            placeAsset(site.0, x: site.1, z: site.2, height: site.3)
            obstacles.append(CGRect(x: CGFloat(site.1) - 10, y: CGFloat(site.2) - 10, width: 20, height: 20))
        }
        // Lakeside Park uses imported trees, benches and street furniture.
        for i in 0..<8 {
            let offset = Float(i) * 9
            placeAsset(i.isMultiple(of: 2) ? "palm_tree" : "eucalyptus_tree", x: 160 + offset, z: 374, height: 8)
            placeAsset("park_bench", x: 164 + offset, z: 348, height: 1.05)
        }
        // Imported, human-authored CC0 props dress the industrial loading yard.
        for i in 0..<4 {
            let x = 390 + Float(i % 2) * 5
            let z = 380 + Float(i / 2) * 5
            placeAsset(i.isMultiple(of: 2) ? "polyhaven_Barrel_01" : "polyhaven_Barrel_02", x: x, z: z, height: 1.1)
            placeAsset(i.isMultiple(of: 2) ? "polyhaven_wooden_crate_01" : "polyhaven_wooden_crate_02", x: x + 7, z: z, height: 1.2)
            placeAsset(i.isMultiple(of: 2) ? "polyhaven_plastic_crate_01" : "polyhaven_plastic_crate_02", x: x + 12, z: z + 2, height: 0.9)
        }
        // Real modular chain-link fence segments enclose the industrial yard.
        placeAsset("polyhaven_modular_chainlink_fence", x: 352, z: 310, height: 2.1)
        placeAsset("polyhaven_modular_chainlink_fence", x: 352, z: 394, height: 2.1)
        placeAsset("polyhaven_modular_chainlink_fence", x: 310, z: 352, height: 2.1, rotation: .pi / 2)
        placeAsset("polyhaven_modular_chainlink_fence", x: 394, z: 352, height: 2.1, rotation: .pi / 2)
    }

    private func addOuterStreetFurniture() {
        for i in -24...24 where i.isMultiple(of: 2) {
            let z = Float(i) * 18
            placeAsset("street_light", x: -24, z: z, height: 6)
            placeAsset("street_light", x: 24, z: z + 9, height: 6)
        }
        for (x, z) in [(-420.0, -24.0), (420.0, 24.0), (-24.0, 420.0), (24.0, -420.0)] {
            placeAsset("park_bench", x: Float(x), z: Float(z), height: 1.05)
            placeAsset("trash_bin", x: Float(x + 3), z: Float(z), height: 0.9)
        }
    }

    func travel(to locationName: String) {
        guard let destination = worldLocations.first(where: { $0.name == locationName }) else { return }
        // A teleport must not carry movement or jump momentum into the new district.
        stopInput()
        planarVelocity = SCNVector3Zero
        jumpHeight = 0
        jumpSpeed = 0
        player.position = SCNVector3(destination.x, groundHeight(x: destination.x, z: destination.z), destination.z)
        car.position = SCNVector3(destination.x + 3, groundHeight(x: destination.x + 3, z: destination.z - 3), destination.z - 3)
        player.isHidden = inCar
        currentLocation = destination.name
        visitedLocations.insert(destination.name)
        recordExploration(destination.name)
        updateCamera()
    }

    private func addCityProps() {
        for (x, z) in [(-9.0, -9.0), (9.0, -9.0), (-9.0, 9.0), (9.0, 9.0)] {
            addTrafficSignal(x: Float(x), z: Float(z))
        }
        for (x, z) in [(-15.0, -86.0), (15.0, 86.0), (-143.0, 34.0), (143.0, -34.0)] {
            addBusShelter(x: Float(x), z: Float(z))
        }
        for z in stride(from: -180, through: 180, by: 48) {
            addHydrant(x: -9.2, z: Float(z))
            addHydrant(x: 9.2, z: Float(z + 18))
        }
        for (x, z) in [(-10.0, -76.0), (10.0, 76.0), (-76.0, 10.0), (76.0, -10.0)] {
            addStopSign(x: Float(x), z: Float(z))
        }
        for (x, z) in [(-20.0, -24.0), (20.0, 24.0), (-20.0, 88.0), (20.0, -88.0), (-148.0, -96.0), (148.0, 96.0)] {
            placeAsset("trash_bin", x: Float(x), z: Float(z), height: 0.95)
        }
    }

    private func addTrafficSignal(x: Float, z: Float) {
        let pole = SCNNode(geometry: SCNCylinder(radius: 0.09, height: 6.0))
        pole.geometry?.firstMaterial?.diffuse.contents = UIColor(white: 0.12, alpha: 1)
        pole.position = SCNVector3(x, 3, z)
        scene.rootNode.addChildNode(pole)
        let housing = SCNNode(geometry: SCNBox(width: 0.58, height: 1.55, length: 0.42, chamferRadius: 0.08))
        housing.geometry?.firstMaterial?.diffuse.contents = UIColor(white: 0.08, alpha: 1)
        housing.position = SCNVector3(x, 5.15, z)
        scene.rootNode.addChildNode(housing)
        let lamps: [(UIColor, Float)] = [(.systemRed, 5.62), (.systemYellow, 5.15), (.systemGreen, 4.68)]
        for (color, y) in lamps {
            let lens = SCNNode(geometry: SCNSphere(radius: 0.16))
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.emission.contents = color
            material.lightingModel = .physicallyBased
            lens.geometry?.firstMaterial = material
            lens.position = SCNVector3(x, y, z + 0.23)
            scene.rootNode.addChildNode(lens)
        }
    }

    private func addBusShelter(x: Float, z: Float) {
        let metal = UIColor(white: 0.16, alpha: 1)
        box(4.8, 0.16, 1.8, metal, x, 3.0, z, scene.rootNode)
        for dx: Float in [-2.2, 2.2] {
            for dz: Float in [-0.78, 0.78] {
                box(0.12, 2.8, 0.12, metal, x + dx, 1.4, z + dz, scene.rootNode)
            }
        }
        let glass = SCNBox(width: 4.3, height: 2.25, length: 0.035, chamferRadius: 0)
        let glassMaterial = SCNMaterial()
        glassMaterial.diffuse.contents = UIColor(red: 0.55, green: 0.72, blue: 0.78, alpha: 0.24)
        glassMaterial.transparency = 0.24
        glassMaterial.isDoubleSided = true
        glass.materials = [glassMaterial]
        let panel = SCNNode(geometry: glass)
        panel.position = SCNVector3(x, 1.45, z - 0.78)
        scene.rootNode.addChildNode(panel)
        placeAsset("park_bench", x: x, z: z + 0.25, height: 1.05)
    }

    private func addHydrant(x: Float, z: Float) {
        let red = UIColor(red: 0.72, green: 0.08, blue: 0.045, alpha: 1)
        let body = SCNNode(geometry: SCNCylinder(radius: 0.18, height: 0.62))
        body.geometry?.firstMaterial?.diffuse.contents = red
        body.position = SCNVector3(x, 0.34, z)
        scene.rootNode.addChildNode(body)
        let cap = SCNNode(geometry: SCNSphere(radius: 0.18))
        cap.geometry?.firstMaterial?.diffuse.contents = red
        cap.position = SCNVector3(x, 0.68, z)
        scene.rootNode.addChildNode(cap)
        let side = SCNNode(geometry: SCNCylinder(radius: 0.09, height: 0.22))
        side.geometry?.firstMaterial?.diffuse.contents = red
        side.eulerAngles.z = .pi / 2
        side.position = SCNVector3(x + 0.18, 0.40, z)
        scene.rootNode.addChildNode(side)
    }

    private func addStopSign(x: Float, z: Float) {
        let pole = SCNNode(geometry: SCNCylinder(radius: 0.045, height: 2.5))
        pole.geometry?.firstMaterial?.diffuse.contents = UIColor(white: 0.35, alpha: 1)
        pole.position = SCNVector3(x, 1.25, z)
        scene.rootNode.addChildNode(pole)
        let signGeometry = SCNCylinder(radius: 0.48, height: 0.12)
        signGeometry.radialSegmentCount = 8
        let sign = SCNNode(geometry: signGeometry)
        sign.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.78, green: 0.04, blue: 0.035, alpha: 1)
        sign.eulerAngles.x = .pi / 2
        sign.position = SCNVector3(x, 2.2, z)
        scene.rootNode.addChildNode(sign)
    }

    private func addTrafficFleet() {
        let fleet: [(Float, Float, Float)] = [
            (-3.8, -210, 10), (3.8, 165, -9), (-3.8, -95, 8),
            (3.8, 40, -11), (-3.8, 85, 9), (3.8, -165, -8),
            (-3.8, -420, 12), (3.8, 310, -10), (-3.8, 245, 9),
            (3.8, -330, -12), (-3.8, -15, 8), (3.8, 12, -8)
        ]
        for (lane, startZ, speed) in fleet {
            placeAsset("modern_sedan", parent: scene.rootNode, height: 1.65) { node in
                node.position = SCNVector3(lane, 0.015, startZ)
                // The imported vehicle faces local -Z, so +Z travel needs a half turn.
                node.eulerAngles.y = speed > 0 ? .pi : 0
                self.trafficVehicles.append(TrafficVehicle(node: node, speed: speed))
            }
        }
        for z in [-112.0, -104.0, -96.0, -88.0] {
            placeAsset("modern_sedan", parent: scene.rootNode, height: 1.65) { node in
                node.position = SCNVector3(17.5, 0.04, Float(z))
                node.eulerAngles.y = .pi / 2
            }
        }
    }

    private func addStreetFurniture() {
        for i in -14...14 {
            let offset = Float(i) * 12
            let treeModel = i.isMultiple(of: 2) ? "palm_tree" : "eucalyptus_tree"
            placeAsset(treeModel, x: -16, z: offset, height: 8)
            placeAsset(treeModel, x: 16, z: offset + 5, height: 8)
        }
        for i in stride(from: -10, through: 10, by: 2) {
            placeAsset("street_light", x: -12, z: Float(i) * 16, height: 6)
            placeAsset("street_light", x: 12, z: Float(i) * 16 + 8, height: 6)
        }
        for (x, z) in [(-24.0, -42.0), (24.0, 42.0), (-24.0, 84.0), (24.0, -84.0)] {
            placeAsset("park_bench", x: Float(x), z: Float(z), height: 1.1)
            placeAsset("trash_bin", x: Float(x + 3), z: Float(z), height: 0.9)
        }
    }

    private func placeCharacter() { setCharacterWalking(false) }

    private func setCharacterWalking(_ walking: Bool) {
        let wantsRun = walking && sprinting
        let changed = characterWalking != walking || characterRunning != wantsRun
        characterWalking = walking
        characterRunning = wantsRun
        if characterNode != nil && !changed { return }
        if let characterNode {
            applyCharacterAnimation(walking: walking, running: wantsRun, to: characterNode)
            return
        }
        guard !characterLoadPending else { return }

        characterLoadPending = true
        let request = UUID()
        characterLoadRequest = request
        let assetName = "casual_walker"

        DispatchQueue.global(qos: .userInitiated).async {
            let model = WorldAssetLoader.load(assetName)
            if let model { WorldAssetLoader.fit(model, height: 1.8) }

            DispatchQueue.main.async {
                guard self.characterLoadRequest == request else { return }
                self.characterLoadPending = false
                guard let model else {
                    self.characterReady = false
                    self.characterLoadError = "The player character could not be imported."
                    NSLog("[MaanWorld] Player character asset %@ failed to load; see GLTF import diagnostics.", assetName)
                    return
                }

                // Keep one imported rig alive. Switching between idle and walk
                // only changes its animation players; it never reloads/removes
                // the mesh while the player is moving.
                let facing = SCNNode()
                facing.eulerAngles.y = .pi
                facing.addChildNode(model)
                self.characterNode = facing
                self.player.addChildNode(facing)
                self.applyCharacterAnimation(walking: self.characterWalking, running: self.characterRunning, to: facing)
                facing.isHidden = self.firstPerson
                self.characterReady = true
                self.characterLoadError = nil
                NSLog("[MaanWorld] Player character %@ attached once and ready.", assetName)
            }
        }
    }

    private func applyCharacterAnimation(walking: Bool, running: Bool = false, to root: SCNNode) {
        var nodes = [root]
        root.enumerateChildNodes { node, _ in nodes.append(node) }
        var selectedAny = false
        for node in nodes {
            let keys = node.animationKeys
            guard !keys.isEmpty else { continue }
            let preferred = keys.first { key in
                let value = key.lowercased()
                if !walking { return value.contains("idle") }
                if running { return value.contains("run") }
                return value.contains("walk")
            } ?? (walking ? keys.first(where: { $0.lowercased().contains(running ? "walk" : "run") }) : nil)
            // Do not play an arbitrary clip (e.g. a run or jump) as idle.
            guard let selected = preferred else { continue }
            for key in keys {
                guard let player = node.animationPlayer(forKey: key) else { continue }
                if key == selected {
                    player.animation.blendInDuration = 0.18
                    player.animation.repeatCount = .infinity
                    player.animation.isRemovedOnCompletion = false
                    player.play()
                    selectedAny = true
                } else {
                    player.stop(withBlendOutDuration: 0.18)
                }
            }
        }
        if !selectedAny {
            NSLog("[MaanWorld] Character has no discoverable %@ animation clip.", walking ? (running ? "run/walk" : "walk/run") : "idle")
        }
    }

    func retryCharacterLoad() {
        characterLoadRequest = UUID()
        characterNode?.removeFromParentNode()
        characterNode = nil
        characterReady = false
        characterLoadError = nil
        characterLoadPending = false
        setCharacterWalking(false)
    }

    private func placeAsset(_ name: String, x: Float, z: Float, height: Float, rotation: Float = 0) {
        placeAsset(name, parent: scene.rootNode, height: height) { node in
            node.position = SCNVector3(x, self.groundHeight(x: x, z: z), z)
            node.eulerAngles.y = rotation
        }
    }

    private func placeAsset(_ name: String, parent: SCNNode, height: Float, configure: ((SCNNode) -> Void)? = nil) {
        WorldAssetLoader.loadAsync(name, fitToHeight: height) { model in
            guard let model else { return }
            // Keep the fitted mesh offset separate from world placement.
            let placement = SCNNode()
            placement.addChildNode(model)
            configure?(placement)
            parent.addChildNode(placement)
        }
    }

    private var surfaceMaterials: [String: SCNMaterial] = [:]
    private var surfaceImages: [String: UIImage] = [:]

    private func addTexturedSurface(_ name: String, width: CGFloat, depth: CGFloat, y: Float, repeats: CGFloat, x: Float = 0, z: Float = 0) {
        let plane = SCNPlane(width: width, height: depth)
        let key = "\(name):\(width):\(depth)"
        if let cached = surfaceMaterials[key] {
            plane.firstMaterial = cached
        } else {
            let material = pbrMaterial(name, width: width, depth: depth)
            surfaceMaterials[key] = material
            plane.firstMaterial = material
        }
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi / 2
        node.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(node)
    }

    private func pbrMaterial(_ name: String, width: CGFloat, depth: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.9
        let suffixes: [String: SCNMaterialProperty] = [
            "diff": material.diffuse, "nor_gl": material.normal, "rough": material.roughness
        ]
        for (suffix, property) in suffixes {
            let imageURL = ["2k", "1k"].compactMap { resolution in
                AssetDownload.file("Textures/\(name)_\(suffix)_\(resolution).jpg")
            }.first
            if let url = imageURL {
                let image = surfaceImages[url.path] ?? UIImage(contentsOfFile: url.path)
                guard let image else { continue }
                surfaceImages[url.path] = image
                property.contents = image
                property.wrapS = .repeat
                property.wrapT = .repeat
                property.contentsTransform = SCNMatrix4MakeScale(Float(width / 8), Float(depth / 8), 1)
            }
        }
        return material
    }

    private func addFacade(x: Float, z: Float, height: Float) {
        let glass = UIColor(red: 0.17, green: 0.29, blue: 0.36, alpha: 1)
        let trim = UIColor(white: 0.72, alpha: 1)
        // Continuous glazing bands keep the city readable without thousands of windows.
        var y: Float = 2.8
        while y < height - 1 {
            box(15, 1.15, 0.08, glass, x, y, z-9.05, scene.rootNode)
            box(15, 1.15, 0.08, glass, x, y, z+9.05, scene.rootNode)
            box(0.08, 1.15, 15, glass, x-9.05, y, z, scene.rootNode)
            box(0.08, 1.15, 15, glass, x+9.05, y, z, scene.rootNode)
            y += 3
        }
        box(18.4, 0.35, 18.4, trim, x, height+0.12, z, scene.rootNode)
    }
    private func addVehicleDetails() {
        let tire = UIColor(white: 0.08, alpha: 1)
        for x: Float in [-0.92, 0.92] {
            for z: Float in [-1.2, 1.2] {
                let wheel = SCNNode(geometry: SCNCylinder(radius: 0.34, height: 0.22))
                wheel.geometry?.firstMaterial?.diffuse.contents = tire
                wheel.position = SCNVector3(x, 0.36, z)
                wheel.eulerAngles.z = .pi / 2
                car.addChildNode(wheel)
            }
        }
        for x: Float in [-0.58, 0.58] {
            box(0.42, 0.18, 0.08, .white, x, 0.75, -1.92, car)
            box(0.4, 0.15, 0.08, .systemRed, x, 0.75, 1.92, car)
        }
    }
    // Select a conservative tier using actual GPU capability and available memory.
    // Thermal and power constraints override the hardware tier.
    func recommendedGraphicsPreset() -> String {
        let process = ProcessInfo.processInfo
        if process.isLowPowerModeEnabled || process.thermalState == .critical || process.thermalState == .serious {
            return "Low"
        }
        guard let gpu = MTLCreateSystemDefaultDevice() else { return "Low" }
        let memory = process.physicalMemory
        if gpu.supportsFamily(.apple9) && memory >= 6_000_000_000 && process.thermalState == .nominal {
            return "Ultra"
        }
        if gpu.supportsFamily(.apple7) && memory >= 4_000_000_000 {
            return "High"
        }
        return "Low"
    }

    func refreshAutomaticGraphics() {
        if graphicsPreset == "Auto" { setGraphicsPreset("Auto") }
    }

    func setGraphicsPreset(_ preset: String) {
        let validPreset = ["Auto", "Low", "High", "Ultra"].contains(preset) ? preset : "Auto"
        graphicsPreset = validPreset
        UserDefaults.standard.set(validPreset, forKey: "maanworld.graphicsPreset")
        let resolved = validPreset == "Auto" ? recommendedGraphicsPreset() : validPreset
        let high = resolved == "High"
        let ultra = resolved == "Ultra"
        sunNode?.light?.castsShadow = high || ultra
        sunNode?.light?.shadowMapSize = CGSize(width: ultra ? 2048 : 1024, height: ultra ? 2048 : 1024)
        sunNode?.light?.shadowSampleCount = ultra ? 16 : 8
        sunNode?.light?.shadowRadius = ultra ? 5 : 3
        scene.fogEndDistance = resolved == "Low" ? 220 : (ultra ? 600 : 420)
        scene.lightingEnvironment.intensity = resolved == "Low" ? 0.18 : (ultra ? 0.55 : 0.35)
    }
    func setTimeOfDay(_ mode: String) {
        automaticEnvironment = false
        applyTimeOfDay(mode)
    }

    private func applyTimeOfDay(_ mode: String) {
        let validMode = ["Day", "Sunset", "Night"].contains(mode) ? mode : "Day"
        timeOfDay = validMode
        UserDefaults.standard.set(validMode, forKey: "maanworld.timeOfDay")
        let sky = makeSkyTexture(validMode)
        scene.background.contents = sky
        if let hdriURL = AssetDownload.file("Textures/urban_street_02_1k.hdr") {
            scene.lightingEnvironment.contents = hdriURL
        } else {
            scene.lightingEnvironment.contents = sky
            NSLog("[MaanWorld] CC0 urban HDRI missing; using procedural sky fallback.")
        }
        switch validMode {
        case "Sunset":
            sunNode?.light?.intensity = 680
            sunNode?.light?.color = UIColor(red: 1, green: 0.55, blue: 0.34, alpha: 1)
            sunNode?.eulerAngles = SCNVector3(-0.24, -0.5, 0)
            ambientNode?.light?.intensity = 300
            scene.fogColor = UIColor(red: 0.34, green: 0.29, blue: 0.34, alpha: 1)
        case "Night":
            sunNode?.light?.intensity = 90
            sunNode?.light?.color = UIColor(red: 0.40, green: 0.52, blue: 0.82, alpha: 1)
            sunNode?.eulerAngles = SCNVector3(0.18, -0.5, 0)
            ambientNode?.light?.intensity = 150
            scene.fogColor = UIColor(red: 0.035, green: 0.055, blue: 0.10, alpha: 1)
        default:
            sunNode?.light?.intensity = 1200
            sunNode?.light?.color = UIColor(red: 1, green: 0.91, blue: 0.78, alpha: 1)
            sunNode?.eulerAngles = SCNVector3(-0.9, -0.5, 0)
            ambientNode?.light?.intensity = 250
            scene.fogColor = UIColor(red: 0.66, green: 0.73, blue: 0.78, alpha: 1)
        }
    }

    /// Install only after the caller has verified a signed manifest and supplied
    /// authored chunk placements. Bundled scenery remains available offline.
    @MainActor
    func configureStreaming(streamer: WorldStreamer, placements: [MWChunkID: [MWStreamPlacement]], chunkSize: Double = 256) {
        streamedScene?.stop()
        lastStreamingChunk = nil
        lastStreamingUpdate = 0
        streamedScene = MWStreamedScene(root: scene.rootNode, streamer: streamer,
                                        placements: placements, chunkSize: chunkSize)
        let p = (inCar ? car : player).position
        streamedScene?.update(position: MWWorldCoordinate(x: Double(p.x), z: Double(p.z)),
                              velocity: MWWorldCoordinate(x: 0, z: 0))
    }

    @MainActor
    func bootstrapStreaming(
        manifestURL: URL,
        publicKeyBase64: String,
        descriptors: [MWWorldChunkDescriptor],
        placements: [MWChunkID: [MWStreamPlacement]],
        chunkSize: Double = 256
    ) async throws {
        let streamer = try await MWStreamingBootstrap.makeStreamer(
            manifestURL: manifestURL,
            publicKeyBase64: publicKeyBase64,
            descriptors: descriptors
        )
        configureStreaming(streamer: streamer, placements: placements, chunkSize: chunkSize)
    }

    @MainActor
    func disableStreaming() {
        streamedScene?.stop()
        streamedScene = nil
        lastStreamingChunk = nil
        lastStreamingUpdate = 0
    }

    func setAutomaticEnvironment(_ enabled: Bool) {
        automaticEnvironment = enabled
        environmentUpdate = 0
        if !enabled { setTimeOfDay(timeOfDay) }
    }

    private func updateWorldEvents(delta: Double, position: SCNVector3) {
        eventTime += delta * 86_400 / worldClock.realSecondsPerWorldDay
        eventCheck += delta
        guard eventCheck >= 2, !eventRequestPending else { return }
        eventCheck = 0
        eventRequestPending = true
        let now = eventTime
        let hour = worldClock.hour
        let nearPlaza = hypot(position.x, position.z) < 75
        let active = activeEvent
        let ended = active != nil && now >= eventEnds
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.eventRequestPending = false }
            if ended, let active {
                await self.eventDirector.markFinished(active, at: now)
                self.activeEvent = nil
                self.worldEventMessage = nil
                return
            }
            guard active == nil, nearPlaza else { return }
            let context = MWWorldEventContext(biome: .urbanCore, worldHour: hour,
                factionReputation: [:], activeChunkID: MWChunkID(x: 0, z: 0))
            if let event = await self.eventDirector.eligibleEvents(context: context, worldTime: now).first {
                await self.eventDirector.markStarted(event.id)
                self.activeEvent = event.id
                self.eventEnds = now + 900
                self.worldEventMessage = "Central Plaza: market gathering"
            }
        }
    }

    private func updateEnvironment(delta: Double) {
        guard automaticEnvironment else { return }
        worldClock.advance(realDelta: delta)
        worldElapsed += delta * 86_400 / worldClock.realSecondsPerWorldDay
        environmentUpdate += delta
        guard environmentUpdate >= 1 else { return }
        environmentUpdate = 0
        let hour = worldClock.hour
        let mode = (hour < 6 || hour >= 20) ? "Night" : ((hour < 8 || hour >= 18) ? "Sunset" : "Day")
        if mode != timeOfDay { applyTimeOfDay(mode) }
        let biome: MWBiome
        switch currentLocation {
        case "Harbourfront", "Coastal Resort": biome = .coast
        case "Lakeside Park", "West Parklands": biome = .parkland
        case "Industrial Quarter": biome = .industrial
        case "Old Town": biome = .oldTown
        case "Southwest Outskirts": biome = .desert
        case "North Heights": biome = .highland
        default: biome = .urbanCore
        }
        let weather = weatherDirector.update(worldTime: worldElapsed, biome: biome)
        updateWeatherEffects(weather)
        let label = String(format: "%02d:%02d", hour, worldClock.minute) + " • " + weather.kind.rawValue.capitalized
        if environmentLabel != label { environmentLabel = label }
        let base: Double = graphicsPreset == "Low" ? 220 : (graphicsPreset == "Ultra" ? 600 : 420)
        scene.fogEndDistance = CGFloat(min(base, weather.visibilityMeters))
        scene.fogStartDistance = scene.fogEndDistance * 0.3
    }

    private func updateWeatherEffects(_ weather: MWWeatherState) {
        let wet = weather.kind == .rain || weather.kind == .storm
        if !wet {
            weatherParticles?.removeFromParentNode()
            weatherParticles = nil
            return
        }
        if weatherParticles == nil {
            let particles = SCNParticleSystem()
            particles.birthRate = 550
            particles.particleLifeSpan = 1.2
            particles.particleLifeSpanVariation = 0.2
            particles.particleSize = 0.018
            particles.particleSizeVariation = 0.008
            particles.particleColor = UIColor(white: 0.78, alpha: 0.65)
            particles.emitterShape = SCNBox(width: 24, height: 1, length: 24, chamferRadius: 0)
            particles.particleVelocity = 13
            particles.particleVelocityVariation = 2
            particles.spreadingAngle = 4
            particles.acceleration = SCNVector3(0, -9, 0)
            particles.birthLocation = .surface
            particles.isAffectedByGravity = true
            let node = SCNNode()
            node.addParticleSystem(particles)
            scene.rootNode.addChildNode(node)
            weatherParticles = node
        }
        weatherParticles?.particleSystems?.first?.birthRate = CGFloat(250 + weather.intensity * 650)
    }

    private func restoreAndInitializeProgress() async {
        if let saveRepository {
            do {
                if let saved = try await saveRepository.loadLatest() {
                    let restoredInventory = try await inventory.restore(saved.inventory)
                    inventoryItems = restoredInventory.quantities
                    playerHealth = min(100, max(0, saved.player.health))
                    experience = max(0, saved.player.experience)
                    yaw = Float(saved.player.yaw)
                    if saved.player.position.count == 3 {
                        let position = SCNVector3(
                            Float(saved.player.position[0]),
                            max(0.015, Float(saved.player.position[1])),
                            Float(saved.player.position[2])
                        )
                        if inCar {
                            car.position = position
                        } else {
                            player.position = position
                            car.position = SCNVector3(position.x + 3, 0.015, position.z - 3)
                        }
                    }
                    if let location = saved.questFlags["currentLocation"],
                       worldLocations.contains(where: { $0.name == location }) {
                        currentLocation = location
                    }
                    if let visited = saved.questFlags["visitedLocations"] {
                        visitedLocations = Set(visited.split(separator: "|").map(String.init))
                    }
                    explorationStops = saved.discoveredPOIIDs
                    worldClock = MWWorldClock(secondsSinceMidnight: saved.worldTimeSeconds)
                    for key in ["raiderDefeated", "cityScoutXPGranted", "industrialQuestXPGranted",
                                "cityScoutReward", "explorationReward"] {
                        UserDefaults.standard.set(saved.questFlags[key] == "true", forKey: "maanworld.\(key)")
                    }
                    UserDefaults.standard.set(playerHealth, forKey: "maanworld.playerHealth")
                    UserDefaults.standard.set(experience, forKey: "maanworld.experience")
                    UserDefaults.standard.set(Array(explorationStops), forKey: "maanworld.explorationStops")
                    updateCamera()
                }
            } catch {
                NSLog("[MaanWorld] Save restore rejected; continuing with local defaults: %@", error.localizedDescription)
            }
        }

        var snapshot = await inventory.snapshot()
        inventoryItems = snapshot.quantities
        do {
            questProgress = try await questManager.begin("city_scout")
            for _ in explorationStops.intersection(explorationTargets) {
                questProgress = try await questManager.advance(
                    questID: "city_scout", objectiveID: "visit_district"
                )
            }
            if questProgress?.status == .completed {
                combatQuestProgress = try await questManager.begin("industrial_patrol")
                if UserDefaults.standard.bool(forKey: "maanworld.raiderDefeated") {
                    combatQuestProgress = try await questManager.advance(
                        questID: "industrial_patrol", objectiveID: "defeat_raider"
                    )
                    grantIndustrialQuestExperienceIfNeeded()
                }
                if snapshot.quantities["city_token", default: 0] == 0 {
                    snapshot = try await inventory.add(itemID: "city_token")
                    inventoryItems = snapshot.quantities
                    UserDefaults.standard.set(true, forKey: "maanworld.cityScoutReward")
                }
                if !UserDefaults.standard.bool(forKey: "maanworld.cityScoutXPGranted") {
                    experience += 150
                    UserDefaults.standard.set(experience, forKey: "maanworld.experience")
                    UserDefaults.standard.set(true, forKey: "maanworld.cityScoutXPGranted")
                }
            }
        } catch {
            NSLog("[MaanWorld] Quest restore failed: %@", error.localizedDescription)
        }
    }

    private func persistGame() {
        guard let saveRepository else { return }
        let position = (inCar ? car : player).position
        let playerSave = MWPlayerSave(
            position: [Double(position.x), Double(position.y), Double(position.z)],
            yaw: Double(yaw),
            health: playerHealth,
            stamina: 100,
            level: playerLevel,
            experience: experience
        )
        let current = currentLocation
        let visited = visitedLocations.sorted().joined(separator: "|")
        let discoveries = explorationStops
        let flags = [
            "currentLocation": current,
            "visitedLocations": visited,
            "raiderDefeated": String(UserDefaults.standard.bool(forKey: "maanworld.raiderDefeated")),
            "cityScoutXPGranted": String(UserDefaults.standard.bool(forKey: "maanworld.cityScoutXPGranted")),
            "industrialQuestXPGranted": String(UserDefaults.standard.bool(forKey: "maanworld.industrialQuestXPGranted")),
            "cityScoutReward": String(UserDefaults.standard.bool(forKey: "maanworld.cityScoutReward")),
            "explorationReward": String(UserDefaults.standard.bool(forKey: "maanworld.explorationReward"))
        ]
        let worldTime = worldClock.secondsSinceMidnight
        Task {
            let snapshot = await inventory.snapshot()
            let save = SaveGame(
                player: playerSave,
                inventory: MWInventorySave(itemCounts: snapshot.quantities, equippedItemIDs: snapshot.equipped),
                questFlags: flags,
                discoveredPOIIDs: discoveries,
                worldTimeSeconds: worldTime
            )
            do {
                try await saveRepository.save(save)
            } catch {
                NSLog("[MaanWorld] Autosave failed: %@", error.localizedDescription)
            }
        }
    }

    func start() { running = true; last = 0 }
    func stopInput() { input = SCNVector3Zero }
    func stop() {
        input = SCNVector3Zero
        planarVelocity = SCNVector3Zero
        running = false
        setCharacterWalking(false)
        persistGame()
    }
    func turn(_ amount: Float) { yaw -= amount }
    func jump() { if jumpHeight == 0 && jumpSpeed == 0 && !inCar { jumpSpeed = 5 } }
    func interact() {
        if inCar {
            let exitX = car.position.x + 2.5
            player.position = SCNVector3(exitX, groundHeight(x: exitX, z: car.position.z), car.position.z)
            planarVelocity = SCNVector3Zero
            jumpHeight = 0
            jumpSpeed = 0
            inCar = false
            player.isHidden = false
            updateCamera()
        } else if hypot(player.position.x-car.position.x, player.position.z-car.position.z) < 5 {
            planarVelocity = SCNVector3Zero
            jumpHeight = 0
            jumpSpeed = 0
            inCar = true
            player.isHidden = true
            updateCamera()
        } else if let nearby = pedestrians.nearestWalker(to: player.position, within: 4.5) {
            npcSpeaker = nearby.name
            npcDialogue = "The streets are busy today. Keep exploring—there is always something happening around the city."
        }
    }

    func dismissNPCDialogue() {
        npcSpeaker = nil
        npcDialogue = nil
    }

    /// Melee combat against the authored hostile character in the industrial yard.
    /// Damage is range-checked and rate-limited; a defeat grants XP and salvage.
    func attack() {
        guard !inCar, let target = hostileNode, hostileHealth > 0 else { return }
        let now = CACurrentMediaTime()
        guard now - playerAttackCooldown >= 0.65 else { return }
        let distance = hypot(target.position.x - player.position.x, target.position.z - player.position.z)
        guard distance <= 3.0 else {
            combatMessage = "Move closer to the hostile before attacking."
            return
        }
        playerAttackCooldown = now
        playAttackAnimation()
        hostileHealth = max(0, hostileHealth - 35)
        if hostileHealth == 0 {
            target.isHidden = true
            experience += 50
            UserDefaults.standard.set(experience, forKey: "maanworld.experience")
            combatMessage = "Hostile defeated • +50 XP • Salvage recovered"
            UserDefaults.standard.set(true, forKey: "maanworld.raiderDefeated")
            Task { [weak self] in await self?.progressCombatQuest() }
            let generation = hostileRespawnGeneration + 1
            hostileRespawnGeneration = generation
            Task { [weak self] in
                guard let self else { return }
                do {
                    let snapshot = try await self.inventory.add(itemID: "salvage")
                    self.inventoryItems = snapshot.quantities
                    UserDefaults.standard.set(snapshot.quantities["salvage", default: 0], forKey: "maanworld.salvage")
                } catch {
                    NSLog("[MaanWorld] Combat reward failed: %@", error.localizedDescription)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
                guard let self, self.hostileRespawnGeneration == generation else { return }
                self.hostileHealth = 100
                self.hostileNearby = false
                self.hostileAttackCooldown = 0
                self.hostileWalking = false
                target.position = SCNVector3(360, 0.015, 352)
                target.isHidden = false
                self.combatMessage = nil
            }
        } else {
            combatMessage = "Hit confirmed • Hostile health \(Int(hostileHealth))%"
        }
    }

    private func grantIndustrialQuestExperienceIfNeeded() {
        guard combatQuestProgress?.status == .completed,
              !UserDefaults.standard.bool(forKey: "maanworld.industrialQuestXPGranted") else { return }
        experience += 250
        UserDefaults.standard.set(experience, forKey: "maanworld.experience")
        UserDefaults.standard.set(true, forKey: "maanworld.industrialQuestXPGranted")
    }

    private func progressCombatQuest() async {
        do {
            if combatQuestProgress == nil {
                // QuestManager validates the prerequisite against the completed
                // exploration mission and activates the dependent quest atomically.
                combatQuestProgress = try await questManager.begin("industrial_patrol")
            }
            guard combatQuestProgress?.status == .active else { return }
            combatQuestProgress = try await questManager.advance(
                questID: "industrial_patrol", objectiveID: "defeat_raider"
            )
            grantIndustrialQuestExperienceIfNeeded()
        } catch {
            NSLog("[MaanWorld] Combat quest progression failed: %@", error.localizedDescription)
        }
    }

    private func loadHostileEncounter() {
        WorldAssetLoader.loadAsync("casual_walker", fitToHeight: 1.8) { [weak self] model in
            guard let self, let model else {
                NSLog("[MaanWorld] Hostile encounter unavailable: licensed character asset failed to load.")
                return
            }
            let actor = SCNNode()
            actor.position = SCNVector3(360, 0.015, 352)
            actor.eulerAngles.y = .pi
            actor.addChildNode(model)
            self.scene.rootNode.addChildNode(actor)
            self.hostileNode = actor
            self.applyCharacterAnimation(walking: false, to: actor)
        }
    }

    private func playAttackAnimation() {
        guard let characterNode else { return }
        var nodes = [characterNode]
        characterNode.enumerateChildNodes { child, _ in nodes.append(child) }
        var played = false
        for node in nodes {
            guard let key = node.animationKeys.first(where: {
                let value = $0.lowercased()
                return value.contains("attack") || value.contains("punch") || value.contains("kick")
            }), let animation = node.animationPlayer(forKey: key) else { continue }
            animation.animation.repeatCount = 1
            animation.animation.isRemovedOnCompletion = false
            animation.animation.blendInDuration = 0.08
            animation.animation.blendOutDuration = 0.16
            animation.play()
            played = true
        }
        if !played {
            NSLog("[MaanWorld] Character rig has no attack clip; combat damage remains enabled.")
        }
    }

    private func updateHostileAI(delta: Float, playerPosition: SCNVector3) {
        guard let hostileNode, hostileHealth > 0, !hostileNode.isHidden else { return }
        let dx = playerPosition.x - hostileNode.position.x
        let dz = playerPosition.z - hostileNode.position.z
        let distance = hypot(dx, dz)
        hostileNearby = distance < 28
        guard distance < 28 else {
            if hostileWalking {
                hostileWalking = false
                applyCharacterAnimation(walking: false, to: hostileNode)
            }
            return
        }
        if distance > 1.9 {
            let step = min(1.7 * delta, distance - 1.9)
            hostileNode.position.x += dx / max(distance, 0.001) * step
            hostileNode.position.z += dz / max(distance, 0.001) * step
            hostileNode.eulerAngles.y = atan2(-dx, -dz)
            if !hostileWalking {
                hostileWalking = true
                applyCharacterAnimation(walking: true, to: hostileNode)
            }
            hostileAttackCooldown = 0
        } else {
            if hostileWalking {
                hostileWalking = false
                applyCharacterAnimation(walking: false, to: hostileNode)
            }
            hostileAttackCooldown += Double(delta)
            if hostileAttackCooldown >= 1.35 {
                hostileAttackCooldown = 0
                receiveDamage(8)
                combatMessage = "You were hit • Use a field medkit to recover."
            }
        }
    }

    /// Consumes a real inventory item and persists both the remaining stack
    /// and the resulting player health. No item is consumed at full health.
    func useMedkit() {
        guard playerHealth < 100, inventoryItems["field_medkit", default: 0] > 0 else { return }
        Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await self.inventory.remove(itemID: "field_medkit")
                self.inventoryItems = snapshot.quantities
                UserDefaults.standard.set(snapshot.quantities["field_medkit", default: 0], forKey: "maanworld.fieldMedkits")
                self.playerHealth = min(100, self.playerHealth + 35)
                UserDefaults.standard.set(self.playerHealth, forKey: "maanworld.playerHealth")
            } catch {
                NSLog("[MaanWorld] Medkit use failed: %@", error.localizedDescription)
            }
        }
    }

    /// Damage entry point for hostile encounter logic; clamps health and
    /// persists it immediately so a relaunch cannot restore a free heal.
    func receiveDamage(_ amount: Double) {
        guard amount.isFinite, amount > 0 else { return }
        playerHealth = max(0, playerHealth - amount)
        UserDefaults.standard.set(playerHealth, forKey: "maanworld.playerHealth")
    }
    private func tick(_ time: TimeInterval) {
        guard running else { last = 0; return }
        let dt = Float(last == 0 ? 0 : max(0, min(0.05, time - last))); last = time
        updateEnvironment(delta: Double(dt))
        saveAccumulator += Double(dt)
        if saveAccumulator >= 20 {
            saveAccumulator = 0
            persistGame()
        }
        let node = inCar ? car : player
        let speed: Float = inCar ? 14 : (sprinting ? 8.5 : 5)
        let magnitude = max(1, hypot(input.x, input.z))
        let targetX = (input.x*cos(yaw) + input.z*sin(yaw)) * speed / magnitude
        let targetZ = (-input.x*sin(yaw) + input.z*cos(yaw)) * speed / magnitude
        // Frame-rate-independent response: heavier vehicles accelerate more slowly.
        let accelerating = hypot(targetX, targetZ) > hypot(planarVelocity.x, planarVelocity.z)
        let response: Float = inCar ? (accelerating ? 2.8 : 4.5) : (accelerating ? 9 : 12)
        let blend = 1 - exp(-response * dt)
        planarVelocity.x += (targetX - planarVelocity.x) * blend
        planarVelocity.z += (targetZ - planarVelocity.z) * blend
        if hypot(planarVelocity.x, planarVelocity.z) < 0.025 { planarVelocity = SCNVector3Zero }
        let dx = planarVelocity.x * dt
        let dz = planarVelocity.z * dt
        var p = node.position
        let oldPosition = p
        let nx = p.x+dx, nz = p.z+dz
        func blocked(_ x: Float, _ z: Float) -> Bool {
            obstacles.contains { $0.insetBy(dx: -0.7, dy: -0.7).contains(CGPoint(x: CGFloat(x), y: CGFloat(z))) }
        }
        let candidateX = max(-485, min(485, nx))
        let candidateZ = max(-485, min(485, nz))
        // Sub-step movement to prevent high-speed frames tunnelling through
        // narrow collision volumes. Resolve axes separately to preserve sliding.
        let travelDistance = hypot(candidateX - p.x, candidateZ - p.z)
        let substeps = max(1, Int(ceil(travelDistance / 0.3)))
        let stepX = (candidateX - p.x) / Float(substeps)
        let stepZ = (candidateZ - p.z) / Float(substeps)
        var collidedX = false
        var collidedZ = false
        for _ in 0..<substeps {
            let nextX = p.x + stepX
            if !blocked(nextX, p.z) { p.x = nextX } else { collidedX = true }
            let nextZ = p.z + stepZ
            if !blocked(p.x, nextZ) { p.z = nextZ } else { collidedZ = true }
        }
        if collidedX { planarVelocity.x = 0 }
        if collidedZ { planarVelocity.z = 0 }
        if !inCar {
            if jumpSpeed != 0 || jumpHeight > 0 {
                jumpSpeed -= 15 * dt
                jumpHeight = max(0, jumpHeight + jumpSpeed * dt)
                if jumpHeight == 0 { jumpSpeed = 0 }
            }
            // The city road surface is authored at +1.5 cm; keep the player's
            // fitted foot pivot on that surface instead of at world zero.
            p.y = groundHeight(x: p.x, z: p.z) + jumpHeight
        } else {
            p.y = groundHeight(x: p.x, z: p.z)
        }
        node.position = p
        weatherParticles?.position = SCNVector3(p.x, 12, p.z)
        pedestrians.update(player: p, delta: dt)
        updateHostileAI(delta: dt, playerPosition: p)
        updateWorldEvents(delta: Double(dt), position: p)
        let streamPosition = MWWorldCoordinate(x: Double(p.x), z: Double(p.z))
        let streamVelocity = MWWorldCoordinate(x: Double(planarVelocity.x), z: Double(planarVelocity.z))
        let streamChunk = MWChunkID(x: Int(floor(streamPosition.x / 256)), z: Int(floor(streamPosition.z / 256)))
        // The renderer ticks at 30 Hz. Only ask the streamer to refresh twice
        // per second, or immediately on a chunk boundary, instead of creating
        // dozens of redundant main-actor tasks every second.
        if streamChunk != lastStreamingChunk || time - lastStreamingUpdate >= 0.5 {
            lastStreamingChunk = streamChunk
            lastStreamingUpdate = time
            Task { @MainActor [weak self] in
                self?.streamedScene?.update(position: streamPosition, velocity: streamVelocity)
            }
        }
        if let nearestDistrict = worldLocations.min(by: {
            hypot($0.x - p.x, $0.z - p.z) < hypot($1.x - p.x, $1.z - p.z)
        }), hypot(nearestDistrict.x - p.x, nearestDistrict.z - p.z) < 82 {
            currentLocation = nearestDistrict.name
            visitedLocations.insert(nearestDistrict.name)
            recordExploration(nearestDistrict.name)
        }
        if trafficEnabled {
            for vehicle in trafficVehicles {
                var trafficPosition = vehicle.node.position
                trafficPosition.z += vehicle.speed * dt
                if trafficPosition.z > 485 { trafficPosition.z = -485 }
                if trafficPosition.z < -485 { trafficPosition.z = 485 }
                vehicle.node.position = trafficPosition
            }
        }
        let moving = hypot(p.x - oldPosition.x, p.z - oldPosition.z) > 0.0001
        if moving {
            // SceneKit's conventional forward axis is -Z; face the world-space travel vector.
            let desiredFacing = atan2(-(p.x - oldPosition.x), -(p.z - oldPosition.z))
            let angularError = atan2(sin(desiredFacing - node.eulerAngles.y), cos(desiredFacing - node.eulerAngles.y))
            let turnResponse: Float = inCar ? 4.5 : 12
            node.eulerAngles.y += angularError * (1 - exp(-turnResponse * dt))
        }
        if !inCar { setCharacterWalking(moving) }
        updateCamera()
    }
    private func updateCamera() {
        let p = (inCar ? car : player).position
        let distance: Float = firstPerson ? 0 : (inCar ? 8 : 6)
        camera.position = SCNVector3(p.x+sin(yaw)*distance,p.y+(firstPerson ? 1.7 : 3.5),p.z+cos(yaw)*distance)
        camera.eulerAngles = SCNVector3(firstPerson ? 0 : -0.25,yaw,0)
    }
}
