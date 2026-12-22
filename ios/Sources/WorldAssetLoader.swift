import Foundation
import SceneKit
import GLTFSceneKit

enum WorldAssetLoader {
    private static let lock = NSLock()
    private static var templates: [String: SCNNode] = [:]

    static func load(_ filename: String) -> SCNNode? {
        lock.lock()
        defer { lock.unlock() }
        if let cached = templates[filename] { return cached.clone() }
        guard let url = Bundle.main.url(forResource: filename, withExtension: "glb", subdirectory: "WorldAssets") else {
            NSLog("[MaanWorld] Missing bundled world asset: %@. No placeholder will be substituted.", filename)
            return nil
        }
        do {
            let source = GLTFSceneSource(url: url, options: nil)
            let imported = try source.scene()
            let root = SCNNode()
            imported.rootNode.childNodes.forEach { root.addChildNode($0.clone()) }
            templates[filename] = root
            return root.clone()
        } catch {
            NSLog("[MaanWorld] Failed to import %@: %@", filename, error.localizedDescription)
            return nil
        }
    }

    static func fit(_ node: SCNNode, height: Float) {
        var minimum = SCNVector3Zero
        var maximum = SCNVector3Zero
        guard node.getBoundingBoxMin(&minimum, max: &maximum) else { return }
        let sourceHeight = max(maximum.y - minimum.y, 0.001)
        let factor = height / sourceHeight
        node.scale = SCNVector3(factor, factor, factor)
        node.position.y -= minimum.y * factor
    }
}
