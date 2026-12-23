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
        let bundledGLB = Bundle.main.url(forResource: filename, withExtension: "glb", subdirectory: "WorldAssets")
        let polyHavenID = filename.hasPrefix("polyhaven_") ? String(filename.dropFirst("polyhaven_".count)) : nil
        let bundledGLTF = polyHavenID.flatMap { id in
            Bundle.main.url(forResource: id, withExtension: "gltf", subdirectory: "WorldAssets/PolyHaven/" + id)
        }
        guard let url = bundledGLB ?? bundledGLTF else {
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

    static func preload(_ filenames: [String], completion: ((Int, Int) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            var loaded = 0
            for filename in filenames {
                if load(filename) != nil { loaded += 1 }
            }
            DispatchQueue.main.async { completion?(loaded, filenames.count) }
        }
    }

    static func fit(_ node: SCNNode, height: Float) {
        let bounds = node.boundingBox
        let sourceHeight = max(bounds.max.y - bounds.min.y, 0.001)
        let factor = height / sourceHeight
        node.scale = SCNVector3(factor, factor, factor)
        node.position.y -= bounds.min.y * factor
    }
}
