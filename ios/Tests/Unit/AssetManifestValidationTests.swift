import XCTest
@testable import MaanWorld

final class AssetManifestValidationTests: XCTestCase {
    private func record(
        id: String,
        url: URL = URL(string: "https://cdn.example.invalid/content.glb")!,
        dependencies: [String] = []
    ) -> RemoteAssetRecord {
        let license = AssetLicenseMetadata(
            kind: .cc0_1_0,
            creator: "Test creator",
            licenseURL: URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")!
        )
        return RemoteAssetRecord(
            id: id,
            version: 1,
            url: url,
            byteCount: 128,
            sha256: String(repeating: "a", count: 64),
            contentType: "model/gltf-binary",
            license: license,
            dependencies: dependencies,
            priority: .playerCharacter
        )
    }

    func testManifestAcceptsCompleteHTTPSAssetMetadata() throws {
        let manifest = RemoteAssetManifest(
            schemaVersion: 1,
            contentVersion: 4,
            generatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            assets: [record(id: "player-rig")]
        )
        XCTAssertNoThrow(try manifest.validate())
    }

    func testManifestRejectsInsecureAssetURL() {
        let manifest = RemoteAssetManifest(
            schemaVersion: 1,
            contentVersion: 4,
            generatedAt: Date(),
            assets: [record(id: "player-rig", url: URL(string: "http://cdn.example.invalid/player.glb")!)]
        )
        XCTAssertThrowsError(try manifest.validate())
    }

    func testManifestRejectsMissingDependency() {
        let manifest = RemoteAssetManifest(
            schemaVersion: 1,
            contentVersion: 4,
            generatedAt: Date(),
            assets: [record(id: "player-rig", dependencies: ["missing-skeleton"])]
        )
        XCTAssertThrowsError(try manifest.validate())
    }

    func testManifestRejectsDependencyCycle() {
        let manifest = RemoteAssetManifest(
            schemaVersion: 1,
            contentVersion: 4,
            generatedAt: Date(),
            assets: [
                record(id: "rig", dependencies: ["animations"]),
                record(id: "animations", dependencies: ["rig"])
            ]
        )
        XCTAssertThrowsError(try manifest.validate())
    }
}
