import Foundation
import SwiftUI

// All runtime assets are packaged inside the app. No launch-time downloads.
enum AssetDownload {
    static func file(_ path: String) -> URL? {
        guard let resources = Bundle.main.resourceURL else {
            NSLog("[MaanWorld] App bundle has no resource directory.")
            return nil
        }
        let url = resources.appendingPathComponent("BundledAssets", isDirectory: true)
            .appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            NSLog("[MaanWorld] Missing bundled asset: %@", path)
            return nil
        }
        return url
    }
}
