import SwiftUI
import SceneKit

struct MWRootView: View {
    @State private var isPlaying = false
    @State private var bootComplete = false

    var body: some View {
        ZStack {
            if isPlaying {
                GameScreen(onExitToMenu: { withAnimation(.easeInOut(duration: 0.35)) { isPlaying = false } })
                    .transition(.opacity)
            } else {
                MainMenuView(onPlay: {
                    withAnimation(.easeInOut(duration: 0.4)) { isPlaying = true }
                })
                .transition(.opacity)
            }

            if !bootComplete {
                MWLogoSplash()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_650_000_000)
            withAnimation(.easeInOut(duration: 0.8)) { bootComplete = true }
        }
        .preferredColorScheme(.dark)
    }
}

private struct MWLogoSplash: View {
    @State private var glow = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.015, green: 0.025, blue: 0.045), Color(red: 0.035, green: 0.075, blue: 0.11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.cyan.opacity(glow ? 0.18 : 0.04))
                .frame(width: 320, height: 320)
                .blur(radius: 85)
            VStack(spacing: 10) {
                Text("MW")
                    .font(.system(size: 82, weight: .black, design: .rounded))
                    .tracking(8)
                    .foregroundStyle(.white)
                    .shadow(color: .cyan.opacity(glow ? 0.75 : 0.2), radius: glow ? 32 : 8)
                Text("MAANWORLD")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .tracking(7)
                    .foregroundStyle(.white.opacity(0.62))
            }
            .scaleEffect(glow ? 1 : 0.92)
            .opacity(glow ? 1 : 0.72)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { glow = true }
        }
    }
}

private struct MainMenuView: View {
    let onPlay: () -> Void
    @StateObject private var preview = CharacterPreviewScene()
    @State private var showSettings = false
    @State private var showCharacters = false
    @State private var showCredits = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                SceneView(
                    scene: preview.scene,
                    pointOfView: preview.camera,
                    options: [.rendersContinuously, .temporalAntialiasingEnabled]
                )
                .ignoresSafeArea()

                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.72), location: 0),
                        .init(color: .black.opacity(0.22), location: 0.45),
                        .init(color: .black.opacity(0.68), location: 1)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .ignoresSafeArea()

                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("MW")
                                .font(.system(size: 56, weight: .black, design: .rounded))
                                .tracking(5)
                            Text("MAANWORLD")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .tracking(5)
                                .foregroundStyle(.cyan.opacity(0.9))
                        }
                        .padding(.bottom, 8)

                        menuButton("PLAY / CONTINUE", symbol: "play.fill", prominent: true, action: onPlay)
                        menuButton("NEW GAME", symbol: "plus.circle", action: onPlay)
                        menuButton("CHARACTERS / LOADOUT", symbol: "person.crop.square", action: { showCharacters = true })
                        menuButton("SETTINGS", symbol: "slider.horizontal.3", action: { showSettings = true })
                        menuButton("CREDITS", symbol: "text.alignleft", action: { showCredits = true })

                        Spacer(minLength: 8)
                        HStack(spacing: 8) {
                            Circle().fill(preview.isReady ? .green : .orange).frame(width: 7, height: 7)
                            Text(preview.status)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.72))
                                .lineLimit(2)
                        }
                        if !preview.isReady {
                            Button("RETRY CHARACTER IMPORT") { preview.retry() }
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(.cyan)
                        }
                    }
                    .frame(width: min(geometry.size.width * 0.44, 360), alignment: .leading)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, max(28, geometry.size.width * 0.07))
                .padding(.vertical, 34)
            }
            .foregroundStyle(.white)
        }
        .sheet(isPresented: $showSettings) { MWSettingsView() }
        .sheet(isPresented: $showCharacters) {
            VStack(spacing: 14) {
                Text("CHARACTER / LOADOUT").font(.headline)
                Text("The same verified player rig is used in this preview and the open world.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                SceneView(scene: preview.scene, pointOfView: preview.camera, options: [.rendersContinuously])
                    .frame(minHeight: 260)
                Text(preview.status).font(.caption2).foregroundStyle(.secondary)
                Button("Done") { showCharacters = false }.buttonStyle(.borderedProminent)
            }
            .padding(22)
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showCredits) {
            VStack(spacing: 12) {
                Text("MW").font(.system(size: 40, weight: .black))
                Text("MAANWORLD").font(.caption.monospaced()).tracking(4)
                Text("A native iOS open-world project.")
                    .foregroundStyle(.secondary)
                Text("Third-party asset creators and licenses are listed in the repository asset register.")
                    .font(.caption).multilineTextAlignment(.center)
                Button("Close") { showCredits = false }.buttonStyle(.borderedProminent)
            }
            .padding(28)
            .presentationDetents([.medium])
        }
    }

    private func menuButton(
        _ title: String,
        symbol: String,
        prominent: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 18)
                Text(title).tracking(1.2)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).opacity(0.6)
            }
            .font(.system(size: 12, weight: .bold, design: .rounded))
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(prominent ? Color.cyan.opacity(0.22) : Color.white.opacity(0.075))
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(prominent ? Color.cyan.opacity(0.7) : Color.white.opacity(0.13), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}

private struct MWSettingsView: View {
    @AppStorage("mw.settings.graphics") private var graphics = "Auto"
    @AppStorage("mw.settings.masterVolume") private var masterVolume = 1.0
    @AppStorage("mw.settings.musicVolume") private var musicVolume = 0.8
    @AppStorage("mw.settings.sfxVolume") private var sfxVolume = 1.0
    @AppStorage("mw.settings.voiceVolume") private var voiceVolume = 1.0
    @AppStorage("mw.settings.language") private var language = "en"
    @AppStorage("mw.settings.downloadQuality") private var downloadQuality = "Balanced"
    @AppStorage("mw.settings.cloudSaves") private var cloudSaves = false
    @AppStorage("mw.settings.captions") private var captions = true
    @StateObject private var audio = AudioDirector.shared

    var body: some View {
        NavigationStack {
            Form {
                Section("Graphics") {
                    Picker("Quality", selection: $graphics) {
                        Text("Automatic").tag("Auto")
                        Text("Low").tag("Low")
                        Text("High").tag("High")
                        Text("Ultra").tag("Ultra")
                    }
                }
                Section("Audio") {
                    volumeRow("Master", value: $masterVolume)
                    volumeRow("Music", value: $musicVolume)
                    volumeRow("SFX", value: $sfxVolume)
                    volumeRow("Voice", value: $voiceVolume)
                }
                Section("Downloads") {
                    Picker("Asset quality", selection: $downloadQuality) {
                        Text("Data Saver").tag("Data Saver")
                        Text("Balanced").tag("Balanced")
                        Text("High Quality").tag("High Quality")
                    }
                }
                Section("Accessibility") {
                    Toggle("Subtitles / captions", isOn: $captions)
                }
                Section("Account") {
                    Picker("Language", selection: $language) {
                        Text("English").tag("en")
                        Text("Arabic").tag("ar")
                    }
                    Toggle("Cloud saves", isOn: $cloudSaves)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { applyAudioVolumes() }
        .onChange(of: masterVolume) { _ in applyAudioVolumes() }
        .onChange(of: musicVolume) { _ in applyAudioVolumes() }
        .onChange(of: sfxVolume) { _ in applyAudioVolumes() }
        .onChange(of: voiceVolume) { _ in applyAudioVolumes() }
        .preferredColorScheme(.dark)
    }

    private func applyAudioVolumes() {
        audio.applyVolumes(
            master: masterVolume,
            music: musicVolume,
            effects: sfxVolume,
            voice: voiceVolume,
            ambience: 0.8
        )
    }

    private func volumeRow(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                Spacer()
                Text("\(Int(value.wrappedValue * 100))%").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: value, in: 0...1)
        }
    }
}
