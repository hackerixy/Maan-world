import Combine
import SceneKit
import UIKit

@MainActor
final class CharacterPreviewScene: ObservableObject {
    let scene = SCNScene()
    let camera = SCNNode()
    @Published private(set) var status = "Preparing character preview…"
    @Published private(set) var isReady = false

    private var loadRequest = UUID()
    private var character: SCNNode?

    init() {
        scene.background.contents = UIColor(red: 0.025, green: 0.04, blue: 0.07, alpha: 1)
        scene.fogStartDistance = 35
        scene.fogEndDistance = 90
        scene.fogColor = UIColor(red: 0.025, green: 0.04, blue: 0.07, alpha: 1)

        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 36
        camera.camera?.zNear = 0.05
        camera.camera?.zFar = 150
        camera.position = SCNVector3(0, 1.12, 5.4)
        camera.look(at: SCNVector3(0, 0.92, 0))
        scene.rootNode.addChildNode(camera)

        let key = makeLight(type: .omni, intensity: 1050, color: UIColor(red: 1, green: 0.83, blue: 0.68, alpha: 1))
        key.position = SCNVector3(-3, 5, 4)
        scene.rootNode.addChildNode(key)

        let fill = makeLight(type: .omni, intensity: 700, color: UIColor(red: 0.38, green: 0.65, blue: 1, alpha: 1))
        fill.position = SCNVector3(4, 2.5, -2)
        scene.rootNode.addChildNode(fill)

        let rim = makeLight(type: .directional, intensity: 900, color: UIColor(red: 0.55, green: 0.76, blue: 1, alpha: 1))
        rim.eulerAngles = SCNVector3(-0.35, .pi, 0)
        scene.rootNode.addChildNode(rim)

        let floor = SCNNode(geometry: SCNPlane(width: 100, height: 100))
        floor.eulerAngles.x = -.pi / 2
        floor.position.y = -0.015
        let floorMaterial = SCNMaterial()
        floorMaterial.lightingModel = .physicallyBased
        floorMaterial.diffuse.contents = UIColor(red: 0.045, green: 0.065, blue: 0.085, alpha: 1)
        floorMaterial.roughness.contents = 0.78
        floor.geometry?.materials = [floorMaterial]
        scene.rootNode.addChildNode(floor)

        addRealAssetBackdrop()
        loadCharacter()
    }

    func retry() {
        character?.removeFromParentNode()
        character = nil
        isReady = false
        status = "Retrying character import…"
        loadCharacter()
    }

    private func loadCharacter() {
        let request = UUID()
        loadRequest = request
        status = "Loading verified player model…"

        DispatchQueue.global(qos: .userInitiated).async {
            guard let model = WorldAssetLoader.load("casual_walker") else {
                DispatchQueue.main.async {
                    guard self.loadRequest == request else { return }
                    self.status = "Character model could not be imported. Check the asset package and retry."
                }
                return
            }

            WorldAssetLoader.fit(model, height: 1.788)

            DispatchQueue.main.async {
                guard self.loadRequest == request else { return }
                Self.playAnimation(named: "idle", on: model)
                self.character?.removeFromParentNode()
                self.character = model
                model.position.y = 0
                // Casual Walker's published glTF forward axis is +Z; the preview camera is placed on +Z.
                self.scene.rootNode.addChildNode(model)
                model.runAction(.repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 32)))
                self.isReady = true
                self.status = "Player character ready"
            }
        }
    }

    private func addRealAssetBackdrop() {
        let placements: [(String, Float, Float, Float, Float)] = [
            ("glass_office", -18, -18, 28, 0),
            ("city_building", 18, -24, 22, 0.2),
            ("palm_tree", -8, -13, 7, 0),
            ("eucalyptus_tree", 10, -15, 8, 0.3)
        ]
        for (asset, x, z, height, rotation) in placements {
            DispatchQueue.global(qos: .utility).async {
                guard let node = WorldAssetLoader.load(asset) else { return }
                WorldAssetLoader.fit(node, height: height)
                DispatchQueue.main.async {
                    node.position = SCNVector3(x, 0, z)
                    node.eulerAngles.y = rotation
                    self.scene.rootNode.addChildNode(node)
                }
            }
        }
    }

    private func makeLight(type: SCNLight.LightType, intensity: CGFloat, color: UIColor) -> SCNNode {
        let node = SCNNode()
        let light = SCNLight()
        light.type = type
        light.intensity = intensity
        light.color = color
        light.attenuationStartDistance = 8
        light.attenuationEndDistance = 55
        node.light = light
        return node
    }

    private static func playAnimation(named requested: String, on root: SCNNode) {
        func apply(to node: SCNNode) {
            let keys = node.animationKeys
            guard !keys.isEmpty else { return }
            let selected = keys.first { $0.localizedCaseInsensitiveContains(requested) } ?? keys.first
            for key in keys {
                guard let player = node.animationPlayer(forKey: key) else { continue }
                player.stop()
                if key == selected {
                    player.animation.repeatCount = .infinity
                    player.animation.isRemovedOnCompletion = false
                    player.play()
                }
            }
        }
        apply(to: root)
        root.enumerateChildNodes { node, _ in apply(to: node) }
    }
}
