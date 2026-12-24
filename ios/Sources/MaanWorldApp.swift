import SwiftUI

@main
struct MaanWorldApp: App {
    @StateObject private var assets = AssetDownload()
    var body: some Scene {
        WindowGroup {
            Group {
                if assets.ready {
                    GameScreen().ignoresSafeArea()
                } else {
                    VStack(spacing: 18) {
                        Text("MaanWorld").font(.largeTitle.bold())
                        Text("World assets").font(.headline)
                        ProgressView(value: assets.progress)
                            .frame(maxWidth: 360)
                        Text(assets.status).font(.caption)
                        if let error = assets.error {
                            Text(error).font(.caption).foregroundStyle(.red)
                            Button("Retry download") { Task { await assets.start() } }
                        }
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                    .foregroundStyle(.white)
                    .task { await assets.start() }
                }
            }
        }
    }
}
