import SwiftUI
import SceneKit

struct GameScreen: View {
    var onExitToMenu: (() -> Void)? = nil
    @StateObject private var game = GameEngine()
    @State private var stick = CGSize.zero
    @State private var look = CGSize.zero
    @State private var started = false
    @State private var paused = false
    @State private var showGraphics = false
    @State private var showLocations = false
    var body: some View {
        GeometryReader { geo in
            ZStack {
                SceneView(scene: game.scene, pointOfView: game.camera,
                          options: [.rendersContinuously, .temporalAntialiasingEnabled])
                    .ignoresSafeArea()
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard started && !paused else { return }
                            game.turn(Float(v.translation.width - look.width) * 0.005)
                            look = v.translation
                        }.onEnded { _ in look = .zero })
                    .sheet(isPresented: $showLocations) {
            NavigationStack {
                ScrollView {
                    Text("Districts discovered: \\(game.visitedLocations.count)/\\(game.worldLocations.count)")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.top, 12)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(game.worldLocations.indices, id: \.self) { index in
                            let location = game.worldLocations[index]
                            Button {
                                game.travel(to: location.name)
                                showLocations = false
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(location.name).font(.headline)
                                    Text(game.visitedLocations.contains(location.name) ? "Visited" : "Explore this district").font(.caption).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
                                .padding(12)
                                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }.padding()
                }
                .navigationTitle("Explore MaanWorld")
                .safeAreaInset(edge: .bottom) { Text("Powered by Poly Haven • CC0 3D assets").font(.caption2).foregroundStyle(.secondary).padding(.bottom, 8) }
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { showLocations = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
                if started && !paused {
                    VStack {
                        HStack {
                            Text(game.inCar ? "DRIVING" : "ON FOOT")
                            Button(game.currentLocation) { showLocations = true }
                            Spacer()
                            Button("Graphics") { showGraphics = true }
                            Button("Pause") { paused = true; game.stopInput() }
                        }
                        if let event = game.worldEventMessage {
                            Text(event).font(.caption.weight(.semibold))
                                .padding(8).background(.black.opacity(0.65), in: Capsule())
                        }
                        Spacer()
                        HStack(alignment: .bottom) {
                            ZStack {
                                Circle().fill(.black.opacity(0.25)).frame(width: 116, height: 116)
                                Circle().fill(.white.opacity(0.65)).frame(width: 48, height: 48)
                                    .offset(stick)
                            }
                            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                let d = hypot(v.translation.width, v.translation.height)
                                let k = min(1, 40 / max(1, d))
                                stick = CGSize(width: v.translation.width*k, height: v.translation.height*k)
                                game.input = SCNVector3(Float(stick.width/40), 0, Float(stick.height/40))
                            }.onEnded { _ in stick = .zero; game.stopInput() })
                            Spacer()
                            VStack {
                                Button(game.inCar ? "Exit" : "Enter") { game.interact() }
                                Button("Camera") { game.firstPerson.toggle() }
                                if !game.inCar {
                                    Button(game.sprinting ? "Run: ON" : "Sprint") { game.sprinting.toggle() }
                                    Button("Jump") { game.jump() }
                                }
                            }
                        }
                    }.padding(24).foregroundColor(.white)
                } else {
                    VStack(spacing: 20) {
                        Text("MaanWorld").font(.largeTitle.bold())
                        Button(started ? "Resume" : (game.characterReady ? "Play" : "Loading character…")) {
                            started = true
                            paused = false
                            game.start()
                        }
                        .disabled(!game.characterReady)
                        if let error = game.characterLoadError {
                            Text(error).font(.caption).foregroundStyle(.red)
                            Button("Retry character") { game.retryCharacterLoad() }
                        } else if !game.characterReady {
                            ProgressView("Preparing player model…")
                        }
                        if started { Button("Main menu") { started = false; paused = false; game.stop(); onExitToMenu?() } }
                    }.padding(36).background(.black.opacity(0.75)).foregroundColor(.white).cornerRadius(20)
                }
            }.buttonStyle(.borderedProminent)
        }.background(Color.black).statusBarHidden(true)

        .onReceive(NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)) { _ in game.refreshAutomaticGraphics() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in game.refreshAutomaticGraphics() }
        .sheet(isPresented: $showGraphics) {
            VStack(spacing: 22) {
                Text("Graphics").font(.title.bold())
                Text("Auto selects quality using GPU, memory, temperature and power mode.")
                    .foregroundStyle(.secondary)
                Picker("Quality", selection: $game.graphicsPreset) {
                    Text("Auto").tag("Auto")
                    Text("Low").tag("Low")
                    Text("High").tag("High")
                    Text("Ultra").tag("Ultra")
                }.pickerStyle(.segmented)
                if game.graphicsPreset == "Auto" {
                    Text("Recommended: \(game.recommendedGraphicsPreset())")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Text("Dynamic shadows")
                    Spacer()
                    Text((game.graphicsPreset == "Auto" ? game.recommendedGraphicsPreset() : game.graphicsPreset) == "Low" ? "Off" : "On")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Lighting / atmosphere")
                    Spacer()
                    Text((game.graphicsPreset == "Auto" ? game.recommendedGraphicsPreset() : game.graphicsPreset) == "Ultra" ? "Maximum" : ((game.graphicsPreset == "Auto" ? game.recommendedGraphicsPreset() : game.graphicsPreset) == "High" ? "Enhanced" : "Reduced"))
                        .foregroundStyle(.secondary)
                }
                Picker("Time of day", selection: $game.timeOfDay) {
                    Text("Day").tag("Day")
                    Text("Sunset").tag("Sunset")
                    Text("Night").tag("Night")
                }.pickerStyle(.segmented).onChange(of: game.timeOfDay) { value in game.setTimeOfDay(value) }
                Toggle("Live city traffic", isOn: $game.trafficEnabled)
                Button("Apply") { game.setGraphicsPreset(game.graphicsPreset); showGraphics = false }
                    .buttonStyle(.borderedProminent)
            }.padding(28).presentationDetents([.medium, .large])
        }
    }
}
