import SceneKit

/// Lightweight local pedestrian routes. Models are the same licensed rig used
/// by the player; no substitute geometry is generated when import fails.
final class MWAmbientPedestrians {
    private struct Walker {
        let node: SCNNode
        let name: String
        let start: Float
        let end: Float
        let x: Float
        var z: Float
        var direction: Float
    }
    private var walkers: [Walker] = []
    private var root: SCNNode?
    private var loading = false
    private var active = false

    func update(player: SCNVector3, delta: Float) {
        let nearby = hypot(player.x, player.z) < 130
        if !nearby {
            if active { root?.isHidden = true; active = false }
            return
        }
        if root == nil { return }
        root?.isHidden = false
        active = true
        for i in walkers.indices {
            var w = walkers[i]
            w.z += w.direction * 1.25 * delta
            if w.z >= w.end { w.z = w.end; w.direction = -1 }
            if w.z <= w.start { w.z = w.start; w.direction = 1 }
            w.node.position = SCNVector3(w.x, 0.04, w.z)
            w.node.eulerAngles.y = w.direction > 0 ? 0 : .pi
            walkers[i] = w
        }
    }

    func nearestWalker(to position: SCNVector3, within radius: Float) -> (name: String, position: SCNVector3)? {
        guard let nearest = walkers.min(by: {
            hypot($0.node.position.x - position.x, $0.node.position.z - position.z) <
                hypot($1.node.position.x - position.x, $1.node.position.z - position.z)
        }) else { return nil }
        let distance = hypot(nearest.node.position.x - position.x, nearest.node.position.z - position.z)
        guard distance <= radius else { return nil }
        return (nearest.name, nearest.node.position)
    }

    func install(in sceneRoot: SCNNode) {
        guard root == nil, !loading else { return }
        loading = true
        DispatchQueue.global(qos: .utility).async {
            let template = WorldAssetLoader.load("casual_walker")
            if let template { WorldAssetLoader.fit(template, height: 1.75) }
            DispatchQueue.main.async {
                self.loading = false
                guard let template else { return }
                let group = SCNNode()
                for (name, x, start, end, initial) in [("Maya", Float(8.2), Float(20), Float(48), Float(24)),
                                                       ("Omar", Float(-8.2), Float(-48), Float(-20), Float(-32)),
                                                       ("Rafi", Float(8.2), Float(-48), Float(-20), Float(-40))] {
                    let node = SCNNode()
                    let model = template.clone()
                    var nodes = [model]
                    model.enumerateChildNodes { child, _ in nodes.append(child) }
                    for part in nodes {
                        let keys = part.animationKeys
                        guard let key = keys.first(where: { $0.lowercased().contains("walk") }) else { continue }
                        for other in keys where other != key { part.animationPlayer(forKey: other)?.stop() }
                        if let animation = part.animationPlayer(forKey: key) {
                            animation.animation.repeatCount = .infinity
                            animation.animation.isRemovedOnCompletion = false
                            animation.play()
                        }
                    }
                    node.addChildNode(model)
                    node.position = SCNVector3(x, 0.04, initial)
                    node.eulerAngles.y = .pi
                    group.addChildNode(node)
                    self.walkers.append(Walker(node: node, name: name, start: start, end: end, x: x, z: initial, direction: 1))
                }
                group.isHidden = true
                sceneRoot.addChildNode(group)
                self.root = group
            }
        }
    }
}
