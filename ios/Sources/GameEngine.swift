import SceneKit
import Combine
import UIKit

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
        box(400, 0.1, 400, UIColor(red: 0.35, green: 0.39, blue: 0.31, alpha: 1), 0, -0.07, 0, scene.rootNode)
        box(18, 0.08, 400, UIColor(white: 0.16, alpha: 1), 0, 0, 0, scene.rootNode)
        box(400, 0.08, 18, UIColor(white: 0.16, alpha: 1), 0, 0, 0, scene.rootNode)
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
        for x in [-100, -65, -32, 32, 65, 100] {
            for z in [-100, -65, -32, 32, 65, 100] {
                let h = Float(9 + abs(x+z)%19)
                box(18, h, 18, UIColor(white: CGFloat(0.5 + Double(abs(x*z)%20)/100), alpha: 1), Float(x), h/2, Float(z), scene.rootNode)
                obstacles.append(CGRect(x: x-9, y: z-9, width: 18, height: 18))
                // Repeated facade details are shared by geometry to limit draw overhead.
                addFacade(x: Float(x), z: Float(z), height: h)
            }
        }
        scene.rootNode.addChildNode(player); player.position = SCNVector3(0, 0, 20)
        box(0.55, 0.8, 0.3, .systemBlue, 0, 1.1, 0, player)
        box(0.32, 0.65, 0.25, .darkGray, -0.16, 0.38, 0, player)
        box(0.32, 0.65, 0.25, .darkGray, 0.16, 0.38, 0, player)
        let head = SCNNode(geometry: SCNSphere(radius: 0.24)); head.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.76, green: 0.55, blue: 0.39, alpha: 1)
        head.position.y = 1.7; player.addChildNode(head)
        scene.rootNode.addChildNode(car); car.position = SCNVector3(3, 0, 17)
        box(1.8, 0.7, 3.8, .systemRed, 0, 0.65, 0, car)
        box(1.5, 0.65, 1.8, .darkGray, 0, 1.25, 0, car)
        addVehicleDetails()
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
        let trunk = UIColor(red: 0.25, green: 0.17, blue: 0.11, alpha: 1)
        let leaves = UIColor(red: 0.12, green: 0.28, blue: 0.17, alpha: 1)
        for i in -16...16 {
            let offset = Float(i) * 11
            for side: Float in [-1, 1] {
                let tree = SCNNode()
                let stem = SCNCylinder(radius: 0.22, height: 2.4)
                stem.firstMaterial?.diffuse.contents = trunk
                let stemNode = SCNNode(geometry: stem); stemNode.position.y = 1.2; tree.addChildNode(stemNode)
                let crown = SCNSphere(radius: 1.45)
                crown.segmentCount = 10
                crown.firstMaterial?.diffuse.contents = leaves
                let crownNode = SCNNode(geometry: crown); crownNode.position.y = 3; tree.addChildNode(crownNode)
                tree.position = SCNVector3(side * 15, 0, offset)
                scene.rootNode.addChildNode(tree)
            }
        }
        for i in stride(from: -180, through: 180, by: 30) {
            let pole = SCNNode(geometry: SCNCylinder(radius: 0.09, height: 5.5))
            pole.geometry?.firstMaterial?.diffuse.contents = UIColor(white: 0.22, alpha: 1)
            pole.position = SCNVector3(12, 2.75, Float(i)); scene.rootNode.addChildNode(pole)
            let lamp = SCNNode(geometry: SCNSphere(radius: 0.22))
            lamp.geometry?.firstMaterial?.emission.contents = UIColor(red: 1, green: 0.82, blue: 0.56, alpha: 1)
            lamp.position = SCNVector3(12, 5.55, Float(i)); scene.rootNode.addChildNode(lamp)
        }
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
    func stopInput() { input = SCNVector3Zero; running = false }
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
        if abs(dx)+abs(dz)>0.0001 { node.eulerAngles.y = atan2(dx,dz) }
        updateCamera()
    }
    private func updateCamera() {
        let p = (inCar ? car : player).position
        let distance: Float = firstPerson ? 0 : (inCar ? 8 : 6)
        camera.position = SCNVector3(p.x+sin(yaw)*distance,p.y+(firstPerson ? 1.7 : 3.5),p.z+cos(yaw)*distance)
        camera.eulerAngles = SCNVector3(firstPerson ? 0 : -0.25,yaw,0)
    }
}
