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
    @State private var showMissions = false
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
                    Text("Districts discovered: \(game.visitedLocations.count)/\(game.worldLocations.count)")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.top, 12)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("City explorer").font(.headline)
                        Text("Visit Central Plaza, Medical Quarter and Civic Centre.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ProgressView(value: Double(game.explorationCount), total: 3)
                        Text(game.explorationReward ? "Completed • Explorer badge earned" : "\(game.explorationCount)/3 districts")
                            .font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
                    if game.inventoryItems["explorer_badge", default: 0] > 0 {
                        Label("Inventory: Explorer badge × 1", systemImage: "medal.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                            .padding(.horizontal)
                    }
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
                    .sheet(isPresented: $showMissions) {
                        NavigationStack {
                            List {
                                Section("Active mission") {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text("Know Your City").font(.headline)
                                        Text("Explore Central Plaza, Medical Quarter and Civic Centre.")
                                            .font(.subheadline).foregroundStyle(.secondary)
                                        let count = min(3, game.questProgress?.objectiveCounts["visit_district"] ?? game.explorationCount)
                                        ProgressView(value: Double(count), total: 3)
                                        HStack {
                                            Text("\(count) / 3 districts discovered")
                                            Spacer()
                                            Text(game.questProgress?.status == .completed ? "Completed" : "In progress")
                                                .fontWeight(.semibold)
                                        }.font(.caption)
                                        Text("Reward: City token • 150 XP")
                                            .font(.caption).foregroundStyle(.secondary)
                                        HStack {
                                            Label("Level \(game.playerLevel)", systemImage: "star.fill")
                                            Spacer()
                                            Text("\(game.experience) XP").monospacedDigit()
                                        }.font(.caption.weight(.semibold))
                                    }.padding(.vertical, 4)
                                }
                                if let mission = game.combatQuestProgress {
                                    Section("Industrial Security") {
                                        let defeated = min(1, mission.objectiveCounts["defeat_raider"] ?? 0)
                                        ProgressView(value: Double(defeated), total: 1)
                                        Text(defeated == 1 ? "Industrial raider defeated" : "Defeat the hostile in the Industrial Quarter")
                                            .font(.subheadline)
                                        Text("Reward: 250 XP + salvage")
                                            .font(.caption).foregroundStyle(.secondary)
                                        Text(mission.status == .completed ? "Completed" : "Unlocked")
                                            .font(.caption.weight(.semibold))
                                    }
                                }
                                Section("Rewards & inventory") {
                                    if game.inventoryItems.isEmpty {
                                        Text("No items yet. Explore districts to earn rewards.")
                                            .foregroundStyle(.secondary)
                                    } else {
                                        ForEach(game.inventoryItems.keys.sorted(), id: \.self) { itemID in
                                            HStack {
                                                Text(itemID == "city_token" ? "City token" : (itemID == "field_medkit" ? "Field medkit" : (itemID == "salvage" ? "Salvage" : "Explorer badge")))
                                                Spacer()
                                                Text("×\(game.inventoryItems[itemID, default: 0])")
                                                    .monospacedDigit().foregroundStyle(.secondary)
                                                if itemID == "field_medkit" && game.playerHealth < 100 {
                                                    Button("Use") { game.useMedkit() }
                                                        .buttonStyle(.bordered)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            .navigationTitle("Missions")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .topBarTrailing) {
                                    Button("Done") { showMissions = false }
                                }
                            }
                        }
                        .presentationDetents([.medium, .large])
                    }
                if started, let dialogue = game.npcDialogue, let speaker = game.npcSpeaker {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(speaker.uppercased())
                            .font(.caption.weight(.bold)).foregroundStyle(.cyan)
                        Text(dialogue).font(.body)
                        HStack {
                            Spacer()
                            Button("Continue") { game.dismissNPCDialogue() }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: 340, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.18)))
                    .zIndex(20)
                }
                if started && !paused {
                    VStack(spacing: 0) {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("MAANWORLD").font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.cyan)
                                Text(game.currentLocation).font(.system(size: 16, weight: .semibold))
                                Text(game.environmentLabel + (game.inCar ? " • DRIVING" : "")).font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                            .padding(12)
                            .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 16))
                            Button { showLocations = true } label: { Image(systemName: "map") }
                                .accessibilityLabel("World map")
                            Button { showMissions = true } label: { Image(systemName: "scroll") }
                                .accessibilityLabel("Missions and inventory")
                            VStack(alignment: .trailing, spacing: 4) {
                                Text("HP \(Int(game.playerHealth))").font(.system(size: 10, weight: .bold, design: .monospaced))
                                ProgressView(value: game.playerHealth, total: 100).tint(.green).frame(width: 76)
                                if game.hostileNearby {
                                    Text("HOSTILE \(Int(game.hostileHealth))%")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    ProgressView(value: game.hostileHealth, total: 100).tint(.red).frame(width: 76)
                                }
                            }
                            Spacer()
                            Button { showGraphics = true } label: { Image(systemName: "slider.horizontal.3") }
                                .accessibilityLabel("Graphics")
                            Button { paused = true; game.stopInput() } label: { Image(systemName: "pause.fill") }
                                .accessibilityLabel("Pause")
                        }
                        Spacer()
                        if let combat = game.combatMessage {
                            Text(combat).font(.caption.weight(.semibold))
                                .padding(8).background(.black.opacity(0.72), in: Capsule())
                        }
                        if let event = game.worldEventMessage {
                            Text(event).font(.caption.weight(.semibold))
                                .padding(8).background(.black.opacity(0.7), in: Capsule())
                        }
                        Spacer()
                        HStack(alignment: .bottom) {
                            ZStack {
                                Circle().fill(.black.opacity(0.34))
                                Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1)
                                Circle().fill(.white.opacity(0.75)).frame(width: 44, height: 44)
                                    .offset(stick)
                            }
                            .frame(width: 124, height: 124)
                            .contentShape(Circle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                                let d = hypot(v.translation.width, v.translation.height)
                                let k = min(1, 42 / max(1, d))
                                stick = CGSize(width: v.translation.width*k, height: v.translation.height*k)
                                game.input = SCNVector3(Float(stick.width/42), 0, Float(stick.height/42))
                            }.onEnded { _ in stick = .zero; game.stopInput() })
                            Spacer()
                            VStack(alignment: .trailing, spacing: 10) {
                                if game.playerHealth < 100 && game.inventoryItems["field_medkit", default: 0] > 0 {
                                    Button { game.useMedkit() } label: {
                                        Image(systemName: "cross.case.fill")
                                    }
                                    .accessibilityLabel("Use field medkit")
                                }
                                Button { game.firstPerson.toggle() } label: { Image(systemName: "camera") }
                                    .accessibilityLabel("Change camera")
                                if !game.inCar {
                                    Button { game.attack() } label: {
                                        Image(systemName: "hand.raised.fingers.spread")
                                    }.accessibilityLabel("Melee attack")
                                    Button { game.sprinting.toggle() } label: {
                                        Image(systemName: game.sprinting ? "figure.run.circle.fill" : "figure.run")
                                    }.accessibilityLabel("Sprint")
                                    Button { game.jump() } label: { Image(systemName: "arrow.up") }
                                        .accessibilityLabel("Jump")
                                }
                                Button { game.interact() } label: {
                                    Image(systemName: game.inCar ? "door.left.hand.open" : "car.side")
                                }.accessibilityLabel(game.inCar ? "Exit vehicle" : "Interact with vehicle or nearby person")
                            }
                        }
                    }
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .buttonStyle(MWHUDButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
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

private struct MWHUDButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 48, height: 48)
            .background(.black.opacity(configuration.isPressed ? 0.85 : 0.55), in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.3), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
