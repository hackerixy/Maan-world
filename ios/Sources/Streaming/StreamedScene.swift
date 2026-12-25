import Foundation
import SceneKit

/// A placement is authored separately from the signed asset manifest.
/// Coordinates are relative to the chunk origin, in metres.
struct MWStreamPlacement: Sendable {
    let assetID: String
    let modelName: String
    let x: Float
    let z: Float
    let height: Float
    let yaw: Float
}

/// Owns only streamed scene nodes; bundled scenery and the player are untouched.
@MainActor
final class MWStreamedScene {
    private let streamer: WorldStreamer
    private weak var root: SCNNode?
    private let placements: [MWChunkID: [MWStreamPlacement]]
    private var nodes: [MWChunkID: SCNNode] = [:]
    private var request: Task<Void, Never>?
    private var lastCenter: MWChunkID?
    private var generation = 0
    private var retryAfter: TimeInterval = 0
    private let chunkSize: Double

    init(root: SCNNode, streamer: WorldStreamer,
         placements: [MWChunkID: [MWStreamPlacement]], chunkSize: Double = 256) {
        self.root = root
        self.streamer = streamer
        self.placements = placements
        self.chunkSize = max(1, chunkSize)
    }

    func update(position: MWWorldCoordinate, velocity: MWWorldCoordinate) {
        let center = MWChunkID(x: Int(floor(position.x / chunkSize)),
                               z: Int(floor(position.z / chunkSize)))
        guard center != lastCenter, ProcessInfo.processInfo.systemUptime >= retryAfter else { return }
        lastCenter = center
        generation += 1
        let current = generation
        request?.cancel()
        request = Task { [weak self] in
            guard let self else { return }
            do {
                let activations = try await streamer.loadNeighborhood(around: position, velocity: velocity)
                guard !Task.isCancelled, current == generation else { return }
                let wanted = Set(activations.map { $0.descriptor.id })
                for id in Array(nodes.keys) where !wanted.contains(id) {
                    nodes.removeValue(forKey: id)?.removeFromParentNode()
                }
                for activation in activations where nodes[activation.descriptor.id] == nil {
                    let descriptor = activation.descriptor
                    let group = SCNNode()
                    group.position = SCNVector3(Float(descriptor.origin.x), 0, Float(descriptor.origin.z))
                    var complete = true
                    for placement in placements[descriptor.id] ?? [] {
                        guard let url = activation.assetURLs[placement.assetID],
                              let model = WorldAssetLoader.loadVerifiedFile(url, named: placement.modelName) else {
                            complete = false
                            break
                        }
                        WorldAssetLoader.fit(model, height: placement.height)
                        let node = SCNNode()
                        node.position = SCNVector3(placement.x, 0, placement.z)
                        node.eulerAngles.y = placement.yaw
                        node.addChildNode(model)
                        group.addChildNode(node)
                    }
                    if complete {
                        root?.addChildNode(group)
                        nodes[descriptor.id] = group
                    } else {
                        NSLog("[MWStreaming] Chunk %@ import failed", descriptor.id.description)
                    }
                }
                // Retry failed imports on the next update instead of permanently
                // marking the neighborhood as loaded.
                if nodes.keys.contains(where: { !wanted.contains($0) }) ||
                    activations.contains(where: { nodes[$0.descriptor.id] == nil }) {
                    lastCenter = nil
                    retryAfter = ProcessInfo.processInfo.systemUptime + 5
                }
                _ = await streamer.chunksToEvict(keeping: wanted)
            } catch {
                guard !Task.isCancelled, current == generation else { return }
                lastCenter = nil
                retryAfter = ProcessInfo.processInfo.systemUptime + 5
                NSLog("[MWStreaming] Neighborhood unavailable: %@", error.localizedDescription)
            }
        }
    }

    func stop() {
        generation += 1
        request?.cancel()
        request = nil
        lastCenter = nil
        for node in nodes.values { node.removeFromParentNode() }
        nodes.removeAll()
    }
}
