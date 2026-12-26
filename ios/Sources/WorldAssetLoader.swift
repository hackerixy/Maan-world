import Foundation
import SceneKit
import GLTFSceneKit

enum WorldAssetLoader {
    private static let lock = NSRecursiveLock()
    private static let assetQueue = DispatchQueue(label: "maanworld.world-asset-import", qos: .userInitiated)
    private static var templates: [String: SCNNode] = [:]

    static func loadAsync(
        _ filename: String,
        fitToHeight height: Float? = nil,
        completion: @escaping (SCNNode?) -> Void
    ) {
        assetQueue.async {
            let model = load(filename)
            if let model, let height { fit(model, height: height) }
            DispatchQueue.main.async { completion(model) }
        }
    }

    static func load(_ filename: String) -> SCNNode? {
        lock.lock()
        defer { lock.unlock() }

        let bundledGLB = AssetDownload.file("WorldAssets/\(filename).glb")
        let polyHavenID = filename.hasPrefix("polyhaven_") ? String(filename.dropFirst("polyhaven_".count)) : nil
        let bundledGLTF = polyHavenID.flatMap { id in
            AssetDownload.file("WorldAssets/PolyHaven/\(id)/\(id).gltf")
        }
        guard let url = bundledGLB ?? bundledGLTF else {
            NSLog("[MaanWorld] Missing bundled world asset: %@. No substitute will be used.", filename)
            return nil
        }

        return loadVerifiedFile(url, named: filename)
    }

    /// Import a URL supplied by the verified streaming pipeline. Cache identity
    /// includes the file URL so a new content version cannot reuse an old mesh.
    static func loadVerifiedFile(_ url: URL, named filename: String) -> SCNNode? {
        lock.lock()
        defer { lock.unlock() }
        let cacheKey = url.absoluteString
        if let cached = templates[cacheKey] { return cached.clone() }
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let imported: SCNScene
            if filename == "casual_walker" || url.pathExtension == "asset" {
                // The character package uses EXT_meshopt_compression and KHR_texture_basisu.
                // GLTFSceneKit 0.4 does not advertise either extension; GLTFKit2 decodes
                // meshopt streams before converting the glTF scene into SceneKit nodes.
                var importError: NSError?
                guard let scene = MWLoadGLTFScene(url, &importError) else {
                    NSLog("[MaanWorld] GLTFKit2 failed to import asset: %@",
                          importError?.localizedDescription ?? "unknown importer error")
                    return nil
                }
                imported = scene
            } else {
                let source = GLTFSceneSource(url: url, options: nil)
                imported = try source.scene()
            }
            let root = SCNNode()
            for child in imported.rootNode.childNodes {
                root.addChildNode(child.clone())
            }
            let meshCount = countMeshes(root)
            guard meshCount > 0 else {
                NSLog("[MaanWorld] Rejected %@: imported scene contains no renderable meshes.", filename)
                return nil
            }
            templates[cacheKey] = root
            NSLog("[MaanWorld] Imported %@: %d renderable meshes.", filename, meshCount)
            return root.clone()
        } catch {
            NSLog("[MaanWorld] Failed to import %@: %@", filename, error.localizedDescription)
            return nil
        }
    }

    private static func countMeshes(_ root: SCNNode) -> Int {
        var count = 0
        root.enumerateChildNodes { node, _ in
            if node.geometry != nil { count += 1 }
        }
        if root.geometry != nil { count += 1 }
        return count
    }

    static func preload(_ filenames: [String], completion: ((Int, Int) -> Void)? = nil) {
        assetQueue.async {
            var loaded = 0
            for filename in filenames {
                if load(filename) != nil { loaded += 1 }
            }
            DispatchQueue.main.async { completion?(loaded, filenames.count) }
        }
    }

    // GLTF files commonly put all geometry on nested mesh nodes while the scene
    // root itself has an empty bounding box. Measure every mesh in root space so
    // characters and props are scaled from their actual geometry, not a zero box.
    static func fit(_ node: SCNNode, height: Float) {
        var minimum = SCNVector3(Float.greatestFiniteMagnitude,
                                 Float.greatestFiniteMagnitude,
                                 Float.greatestFiniteMagnitude)
        var maximum = SCNVector3(-Float.greatestFiniteMagnitude,
                                 -Float.greatestFiniteMagnitude,
                                 -Float.greatestFiniteMagnitude)
        var foundGeometry = false

        func include(_ meshNode: SCNNode) {
            guard let geometry = meshNode.geometry else { return }
            let bounds = geometry.boundingBox
            let lo = bounds.min
            let hi = bounds.max
            for x in [lo.x, hi.x] {
                for y in [lo.y, hi.y] {
                    for z in [lo.z, hi.z] {
                        let point = meshNode.convertPosition(SCNVector3(x, y, z), to: node)
                        minimum.x = min(minimum.x, point.x)
                        minimum.y = min(minimum.y, point.y)
                        minimum.z = min(minimum.z, point.z)
                        maximum.x = max(maximum.x, point.x)
                        maximum.y = max(maximum.y, point.y)
                        maximum.z = max(maximum.z, point.z)
                    }
                }
            }
            foundGeometry = true
        }

        if node.geometry != nil { include(node) }
        node.enumerateChildNodes { child, _ in include(child) }

        guard foundGeometry else {
            NSLog("[MaanWorld] Cannot fit node: no mesh geometry.")
            return
        }
        let sourceHeight = maximum.y - minimum.y
        guard sourceHeight.isFinite, sourceHeight > 0.001 else {
            NSLog("[MaanWorld] Cannot fit node: invalid mesh bounds (height %.5f).", sourceHeight)
            return
        }

        let factor = height / sourceHeight
        node.scale = SCNVector3(factor, factor, factor)
        node.position = SCNVector3(
            -((minimum.x + maximum.x) * 0.5) * factor,
            -minimum.y * factor,
            -((minimum.z + maximum.z) * 0.5) * factor
        )
        NSLog("[MaanWorld] Fitted model to %.2fm (source %.3fm, %d meshes).",
              height, sourceHeight, countMeshes(node))
    }
}
