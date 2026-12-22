import SceneKit
import Combine
import UIKit
import GLTFSceneKit

final class GameEngine: NSObject, ObservableObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let camera = SCNNode()
    let player = SCNNode()
    let car = SCNNode()
    @Published var inCar = false
    @Published var firstPerson = false
    var input = SCNVector3Zero
    private var yaw: Float = 0
    private var last: TimeInterval = 0
    private var running = false
    @Published var graphicsPreset = UserDefaults.standard.string(forKey: "maanworld.graphicsPreset") ?? "High"
    private var sunNode: SCNNode?
    private var jumpHeight: Float = 0
    private var jumpSpeed: Float = 0
    private let renderer = SCNRenderer(device: nil, options: nil)
    private var timer: AnyCancellable?
    private var obstacles: [CGRect] = []
    private var characterNode: SCNNode?
    private var characterWalking = false
    private var characterLoadPending = false
    override init() {
        super.init()
        let sky = makeSkyTexture()
        scene.background.contents = sky
        scene.lightingEnvironment.contents = sky
        scene.lightingEnvironment.intensity = 0.35
        scene.fogStartDistance = 125; scene.fogEndDistance = 420
        scene.fogDensityExponent = 1.4
        scene.fogColor = UIColor(red: 0.66, green: 0.73, blue: 0.78, alpha: 1)
        camera.camera = SCNCamera()
        camera.camera?.zFar = 500
        camera.camera?.fieldOfView = 65
        scene.rootNode.addChildNode(camera)
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional
        sun.light?.intensity = 1200; sun.light?.castsShadow = true
        sun.light?.shadowRadius = 3; sun.light?.shadowSampleCount = 8
        sun.light?.shadowMapSize = CGSize(width: 1024, height: 1024)
        sun.light?.color = UIColor(red: 1, green: 0.91, blue: 0.78, alpha: 1); sun.eulerAngles = SCNVector3(-0.9, -0.5, 0)
        scene.rootNode.addChildNode(sun)
        sunNode = sun
        let ambient = SCNNode(); ambient.light = SCNLight(); ambient.light?.type = .ambient
        ambient.light?.intensity = 450; scene.rootNode.addChildNode(ambient)
        addTexturedSurface("grass_ground", width: 400, depth: 400, y: -0.08, repeats: 36)
        addTexturedSurface("asphalt_02", width: 18, depth: 400, y: 0.015, repeats: 24)
        addTexturedSurface("asphalt_02", width: 400, depth: 18, y: 0.015, repeats: 24)
        addTexturedSurface("concrete_pavement_02", width: 2.4, depth: 400, y: 0.035, repeats: 22, x: -10.4)
        addTexturedSurface("concrete_pavement_02", width: 2.4, depth: 400, y: 0.035, repeats: 22, x: 10.4)
        addTexturedSurface("concrete_pavement_02", width: 400, depth: 2.4, y: 0.035, repeats: 22, z: -10.4)
        addTexturedSurface("concrete_pavement_02", width: 400, depth: 2.4, y: 0.035, repeats: 22, z: 10.4)
        box(0.28, 0.025, 400, UIColor(white: 0.82, alpha: 1), 0, 0.055, 0, scene.rootNode)
        box(400, 0.025, 0.28, UIColor(white: 0.82, alpha: 1), 0, 0.055, 0, scene.rootNode)
        for side: Float in [-1, 1] {
            box(2.4, 0.16, 400, UIColor(white: 0.59, alpha: 1), side*10.4, 0.03, 0, scene.rootNode)
            box(400, 0.16, 2.4, UIColor(white: 0.59, alpha: 1), 0, 0.03, side*10.4, scene.rootNode)
        }
        for i in -18...18 where i % 2 == 0 {
            box(0.16, 0.025, 3.4, .systemYellow, 0, 0.06, Float(i)*10, scene.rootNode)
            box(3.4, 0.025, 0.16, .systemYellow, Float(i)*10, 0.06, 0, scene.rootNode)
        }
        for i in -18...18 {
            box(0.15, 0.02, 3, .white, 0, 0.03, Float(i)*10, scene.rootNode)
            box(3, 0.02, 0.15, .white, Float(i)*10, 0.03, 0, scene.rootNode)
        }
        let buildingModels = ["city_building", "modern_apartment", "apartment_tower", "commercial_building", "glass_office"]
        var buildingIndex = 0
        for x in [-100, -65, -32, 32, 65, 100] {
            for z in [-100, -65, -32, 32, 65, 100] {
                let h = Float(18 + abs(x+z)%22)
                placeAsset(buildingModels[buildingIndex % buildingModels.count], x: Float(x), z: Float(z), height: h)
                buildingIndex += 1
                obstacles.append(CGRect(x: x-9, y: z-9, width: 18, height: 18))
            }
        }
        placeAsset("airport_terminal", x: 0, z: -165, height: 24)
        placeAsset("hospital", x: -150, z: 15, height: 22)
        placeAsset("police_station", x: 150, z: 45, height: 22)
        placeAsset("gas_station", x: 145, z: -150, height: 15)
        scene.rootNode.addChildNode(player); player.position = SCNVector3(0, 0, 20)
        placeCharacter()
        scene.rootNode.addChildNode(car); car.position = SCNVector3(3, 0, 17)
        placeAsset("modern_sedan", parent: car, height: 1.65)
        addStreetFurniture()
        updateCamera()
        setGraphicsPreset(graphicsPreset)
        timer = Timer.publish(every: 1/30, on: .main, in: .common).autoconnect().sink { [weak self] date in self?.tick(date.timeIntervalSinceReferenceDate) }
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
    private func makeSkyTexture() -> UIImage {
        let size = CGSize(width: 1024, height: 512)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors = [
                UIColor(red: 0.12, green: 0.29, blue: 0.48, alpha: 1).cgColor,
                UIColor(red: 0.43, green: 0.65, blue: 0.78, alpha: 1).cgColor,
                UIColor(red: 0.91, green: 0.69, blue: 0.48, alpha: 1).cgColor
            ] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.58, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            context.cgContext.setBlendMode(.screen)
            context.cgContext.setFillColor(UIColor(red: 1, green: 0.78, blue: 0.48, alpha: 0.55).cgColor)
            context.cgContext.fillEllipse(in: CGRect(x: 760, y: 100, width: 90, height: 90))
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
        guard characterWalking != walking || (characterNode == nil && !characterLoadPending) else { return }
        characterWalking = walking
        characterLoadPending = true
        let assetName = walking ? "sam_walk" : "sam_idle"
        DispatchQueue.global(qos: .userInitiated).async {
            let model = WorldAssetLoader.load(assetName)
            if let model {
                WorldAssetLoader.fit(model, height: 1.8)
                model.enumerateChildNodes { node, _ in
                    for key in node.animationKeys {
                        node.animationPlayer(forKey: key)?.play()
                    }
                }
            }
            DispatchQueue.main.async {
                guard self.characterWalking == walking else { return }
                self.characterLoadPending = false
                guard let model else { return }
                self.characterNode?.removeFromParentNode()
                self.characterNode = model
                self.player.addChildNode(model)
            }
        }
    }

    private func placeAsset(_ name: String, x: Float, z: Float, height: Float, rotation: Float = 0) {
        placeAsset(name, parent: scene.rootNode, height: height) { node in
            node.position.x = x
            node.position.z = z
            node.eulerAngles.y = rotation
        }
    }

    private func placeAsset(_ name: String, parent: SCNNode, height: Float, configure: ((SCNNode) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let model = WorldAssetLoader.load(name) else { return }
            WorldAssetLoader.fit(model, height: height)
            DispatchQueue.main.async {
                configure?(model)
                parent.addChildNode(model)
            }
        }
    }

    private func addTexturedSurface(_ name: String, width: CGFloat, depth: CGFloat, y: Float, repeats: CGFloat, x: Float = 0, z: Float = 0) {
        let plane = SCNPlane(width: width, height: depth)
        plane.firstMaterial = pbrMaterial(name, repeats: repeats)
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi / 2
        node.position = SCNVector3(x, y, z)
        scene.rootNode.addChildNode(node)
    }

    private func pbrMaterial(_ name: String, repeats: CGFloat) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.9
        let suffixes: [String: SCNMaterialProperty] = [
            "diff": material.diffuse, "nor_gl": material.normal, "rough": material.roughness
        ]
        for (suffix, property) in suffixes {
            let filename = "\(name)_\(suffix)_1k"
            if let url = Bundle.main.url(forResource: filename, withExtension: "jpg", subdirectory: "Textures"),
               let image = UIImage(contentsOfFile: url.path) {
                property.contents = image
                property.wrapS = .repeat
                property.wrapT = .repeat
                property.contentsTransform = SCNMatrix4MakeScale(Float(repeats), Float(repeats), 1)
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
    func setGraphicsPreset(_ preset: String) {
        let validPreset = ["Low", "High", "Ultra"].contains(preset) ? preset : "High"
        graphicsPreset = validPreset
        UserDefaults.standard.set(validPreset, forKey: "maanworld.graphicsPreset")
        let high = validPreset == "High"
        let ultra = validPreset == "Ultra"
        sunNode?.light?.castsShadow = high || ultra
        sunNode?.light?.shadowMapSize = CGSize(width: ultra ? 2048 : 1024, height: ultra ? 2048 : 1024)
        sunNode?.light?.shadowSampleCount = ultra ? 16 : 8
        sunNode?.light?.shadowRadius = ultra ? 5 : 3
        scene.fogEndDistance = validPreset == "Low" ? 220 : (ultra ? 600 : 420)
        scene.lightingEnvironment.intensity = validPreset == "Low" ? 0.18 : (ultra ? 0.55 : 0.35)
    }
    func start() { running = true; last = 0 }
    func stopInput() { input = SCNVector3Zero }
    func stop() { input = SCNVector3Zero; running = false }
    func turn(_ amount: Float) { yaw -= amount }
    func jump() { if jumpHeight == 0 && !inCar { jumpSpeed = 5 } }
    func interact() {
        if inCar { player.position = SCNVector3(car.position.x+2.5,0,car.position.z); inCar = false; player.isHidden = false }
        else if hypot(player.position.x-car.position.x, player.position.z-car.position.z) < 5 { inCar = true; player.isHidden = true }
    }
    private func tick(_ time: TimeInterval) {
        guard running else { last = 0; return }
        let dt = Float(last == 0 ? 0 : min(0.05,time-last)); last = time
        let node = inCar ? car : player
        let speed: Float = inCar ? 14 : 5
        let dx = (input.x*cos(yaw) + input.z*sin(yaw))*speed*dt
        let dz = (-input.x*sin(yaw) + input.z*cos(yaw))*speed*dt
        var p = node.position
        let nx = p.x+dx, nz = p.z+dz
        if !obstacles.contains(where: { $0.insetBy(dx: -0.7, dy: -0.7).contains(CGPoint(x: CGFloat(nx), y: CGFloat(nz))) }) {
            p.x = max(-185,min(185,nx)); p.z = max(-185,min(185,nz))
        }
        if !inCar {
            if jumpSpeed != 0 || jumpHeight > 0 { jumpSpeed -= 15*dt; jumpHeight = max(0,jumpHeight+jumpSpeed*dt); if jumpHeight == 0 { jumpSpeed = 0 } }
            p.y = jumpHeight
        }
        node.position = p
        let moving = abs(dx)+abs(dz)>0.0001
        if moving {
            // SceneKit's conventional forward axis is -Z; face the world-space travel vector.
            node.eulerAngles.y = atan2(-dx, -dz)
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
