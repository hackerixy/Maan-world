import Foundation
import SwiftUI

// Assets are packaged by CI. The game never downloads resources at launch.
enum AssetDownload {
    static func file(_ path: String) -> URL? {
        let url = Bundle.main.resourceURL!.appendingPathComponent("BundledAssets").appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
