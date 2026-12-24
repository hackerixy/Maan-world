import Foundation
import CryptoKit
import SwiftUI

@MainActor final class AssetDownload: ObservableObject {
    @Published var progress: Double = 0
    @Published var status = "Preparing assets"
    @Published var ready = false
    @Published var error: String?
    private var running = false
    nonisolated static let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("MaanWorldAssets", isDirectory: true)
    nonisolated static func file(_ path: String) -> URL? {
        let url = root.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    private let models: [(String,String)] = [
        ("WorldAssets/city_building.glb", "https://cdn.mint.gg/owned-artifacts/45dece1a5ddba598c2d931ff6c5715c9efe5457bd4642381aed5af4e02e15aed"),
        ("WorldAssets/modern_apartment.glb", "https://cdn.mint.gg/owned-artifacts/6023ae2d514a445951aad8bdb6e796e9c606302a8f38ab305e0a274d6867666a"),
        ("WorldAssets/apartment_tower.glb", "https://cdn.mint.gg/owned-artifacts/7fb990653cda8d88b941cb30e03141b28e8fd1c90cceb10ab01399bfac90972a"),
        ("WorldAssets/commercial_building.glb", "https://cdn.mint.gg/owned-artifacts/3094f93bea5b77c8ff2e29b1de8067310a795b3e6d4f00b5cfbdd3475c5809e5"),
        ("WorldAssets/glass_office.glb", "https://cdn.mint.gg/owned-artifacts/b294bbcdb08936495831532c20e5e8ac2c2df669aba54d8dca862fe9159e0090"),
        ("WorldAssets/city_hall.glb", "https://cdn.mint.gg/owned-artifacts/ea181258a875e15d06a0f78d634c76ad1a37a23938096c94fa1a76762c7a7dee"),
        ("WorldAssets/brick_apartment.glb", "https://cdn.mint.gg/owned-artifacts/35536cb38fec89f572411ad234812675a5af7ce3b8b6b0b5d7a3993dc7bb48bd"),
        ("WorldAssets/airport_terminal.glb", "https://cdn.mint.gg/owned-artifacts/3ff748b22f7e8c63afecdd97421bcf81c8d9490cd3100fcbd8b06037a730db85"),
        ("WorldAssets/hospital.glb", "https://cdn.mint.gg/owned-artifacts/7145cfefcea5448e0b982084d66776ac8f4704b14d091b013fff5e789a679ba0"),
        ("WorldAssets/police_station.glb", "https://cdn.mint.gg/owned-artifacts/3735a255e18f9a2669aca3b3db7bb6106250d1cbd14f56e8cbba2e0f1312b41f"),
        ("WorldAssets/gas_station.glb", "https://cdn.mint.gg/owned-artifacts/b038f6909c7d0a9c761937167ff3cd48758f686fc6b5ae8f3b20be8856f6ca85"),
        ("WorldAssets/palm_tree.glb", "https://cdn.mint.gg/owned-artifacts/0a2d550bda23727dbfe230ea8859ae7fe8587d850e653f1fe4bcbc9f9b60f25f"),
        ("WorldAssets/eucalyptus_tree.glb", "https://cdn.mint.gg/owned-artifacts/0c9c1675458a26903928c8f747cae7e6d2fad0590261fd522e08ad9da140c621"),
        ("WorldAssets/modern_sedan.glb", "https://cdn.mint.gg/owned-artifacts/a60a5a2cef62fb81063937cdadca51d8dce06bd6f2336c466f22bbfd9282a922"),
        ("WorldAssets/street_light.glb", "https://cdn.mint.gg/owned-artifacts/703e16a74558afc89526d022c382d0874b5f8f32187a87169b01bb7d7943376d"),
        ("WorldAssets/park_bench.glb", "https://cdn.mint.gg/owned-artifacts/db6cd3212320e0353314eba727b5c4790ab1c3d92e00ccc735545bc4fb08f068"),
        ("WorldAssets/trash_bin.glb", "https://cdn.mint.gg/owned-artifacts/58b6c3b4ff924d9a81b4281f121d35411f8fa67ef6aac4f4d21b07f13bdaa461"),
        ("WorldAssets/sam_idle.glb", "https://www.innerscene.com/api/library/idle-standing-sam-3d-person-animated-1f9f1217/download"),
        ("WorldAssets/sam_walk.glb", "https://www.innerscene.com/api/library/relaxed-walk-sam-3d-person-animated-732f1206/download"),
    ]
    private let props = ["Barrel_01","Barrel_02","wooden_crate_01","wooden_crate_02","modular_chainlink_fence","plastic_crate_01","plastic_crate_02"]
    private func download(_ address: String, to path: String, expectedMD5: String? = nil) async throws {
        if Self.file(path) != nil { return }
        guard let url = URL(string: address), url.scheme == "https" else { throw URLError(.badURL) }
        var lastError: Error = URLError(.unknown)
        for attempt in 0..<4 {
            do {
                let (temp, response) = try await URLSession.shared.download(from: url)
                defer { try? FileManager.default.removeItem(at: temp) }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
                let size = try FileManager.default.attributesOfItem(atPath: temp.path)[.size] as? NSNumber
                guard (size?.intValue ?? 0) > 0 else { throw URLError(.zeroByteResource) }
                // Verify Poly Haven's published checksum before caching downloaded files.
                if let expectedMD5 {
                    let bytes = try Data(contentsOf: temp, options: [.mappedIfSafe])
                    let actualMD5 = Insecure.MD5.hash(data: bytes)
                        .map { String(format: "%02x", $0) }.joined()
                    guard actualMD5.caseInsensitiveCompare(expectedMD5) == .orderedSame else {
                        throw URLError(.cannotDecodeContentData)
                    }
                }
                if path.hasSuffix(".glb") {
                    let handle = try FileHandle(forReadingFrom: temp)
                    let magic = try handle.read(upToCount: 4)
                    try handle.close()
                    guard magic == Data([0x67, 0x6c, 0x54, 0x46]) else { throw URLError(.cannotDecodeContentData) }
                }
                let dest = Self.root.appendingPathComponent(path)
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: temp, to: dest)
                return
            } catch {
                lastError = error
                if attempt < 3 {
                    status = "Retrying " + (path as NSString).lastPathComponent
                    try await Task.sleep(nanoseconds: UInt64(attempt + 1) * 2_000_000_000)
                }
            }
        }
        throw lastError
    }
    func start() async {
        guard !running && !ready else { return }
        running = true; error = nil
        defer { running = false }
        do {
            var jobs = models
            for name in ["grass_ground","asphalt_02","concrete_pavement_02"] {
                for map in ["diff","nor_gl","rough"] {
                    let file = "\(name)_\(map)_1k.jpg"
                    jobs.append(("Textures/"+file,"https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/\(name)/\(file)"))
                }
            }
            let total = jobs.count + props.count + 1
            var done = 0
            for (path,url) in jobs {
                status = "Downloading " + (path as NSString).lastPathComponent
                try await download(url, to: path)
                done += 1; progress = Double(done)/Double(total)
            }
            for slug in props {
                status = "Preparing " + slug
                let base = "WorldAssets/PolyHaven/" + slug + "/"
                if Self.file(base + slug + ".gltf") == nil {
                    let (data, response) = try await URLSession.shared.data(from: URL(string:"https://api.polyhaven.com/files/" + slug)!)
                    guard (response as? HTTPURLResponse)?.statusCode == 200,
                          let json = try JSONSerialization.jsonObject(with: data) as? [String:Any],
                          let gltf = json["gltf"] as? [String:Any], let k = gltf["1k"] as? [String:Any],
                          let model = k["gltf"] as? [String:Any], let url = model["url"] as? String else { throw URLError(.cannotParseResponse) }
                    if let deps = model["include"] as? [String:[String:Any]] {
                        for (relative, dep) in deps {
                            guard !relative.hasPrefix("/"), !relative.split(separator:"/").contains(".."), let address = dep["url"] as? String else { throw URLError(.badURL) }
                            try await download(address, to: base + relative, expectedMD5: dep["md5"] as? String)
                        }
                    }
                    try await download(url, to: base + slug + ".gltf", expectedMD5: model["md5"] as? String)
                }
                done += 1; progress = Double(done)/Double(total)
            }
            status = "Preparing lighting"
            let (data, response) = try await URLSession.shared.data(from: URL(string:"https://api.polyhaven.com/files/urban_street_02")!)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String:Any],
                  let hdri = json["hdri"] as? [String:Any], let k = hdri["1k"] as? [String:Any],
                  let hdr = k["hdr"] as? [String:Any], let url = hdr["url"] as? String else { throw URLError(.cannotParseResponse) }
            try await download(url, to: "Textures/urban_street_02_1k.hdr")
            progress = 1; ready = true
        } catch { self.error = error.localizedDescription + " — " + status }
    }
}
