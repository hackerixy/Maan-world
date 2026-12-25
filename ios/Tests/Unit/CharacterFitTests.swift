import XCTest
import SceneKit
@testable import MaanWorld

final class CharacterFitTests: XCTestCase {
    func testFitNormalizesMeshToRequestedHeight() {
        let geometry = SCNBox(width: 1.0, height: 2.0, length: 1.0, chamferRadius: 0)
        let root = SCNNode(geometry: geometry)

        WorldAssetLoader.fit(root, height: 1.8)

        XCTAssertEqual(root.scale.y, 0.9, accuracy: 0.001)
        XCTAssertTrue(root.position.y.isFinite)
    }

    func testFitDoesNotProduceNonFiniteTransformForNestedMeshes() {
        let root = SCNNode()
        let mesh = SCNNode(geometry: SCNBox(width: 0.8, height: 1.6, length: 0.6, chamferRadius: 0))
        mesh.position = SCNVector3(0.2, 0.4, -0.1)
        root.addChildNode(mesh)

        WorldAssetLoader.fit(root, height: 1.8)

        XCTAssertTrue(root.scale.x.isFinite)
        XCTAssertTrue(root.scale.y.isFinite)
        XCTAssertTrue(root.scale.z.isFinite)
        XCTAssertTrue(root.position.x.isFinite)
        XCTAssertTrue(root.position.y.isFinite)
        XCTAssertTrue(root.position.z.isFinite)
    }
}
