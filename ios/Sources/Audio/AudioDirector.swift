import AVFoundation
import Combine
import Foundation

enum MWAudioBus: Hashable {
    case music
    case effects
    case voice
    case ambience
    case interface
}

/// One mixer per category keeps settings independent and lets streamed audio
/// attach to the correct bus without changing the renderer or gameplay code.
@MainActor
final class AudioDirector: NSObject, ObservableObject {
    static let shared = AudioDirector()

    private let engine = AVAudioEngine()
    private let mixers: [MWAudioBus: AVAudioMixerNode]
    private var activePlayers: [UUID: AVAudioPlayerNode] = [:]
    @Published private(set) var isRunning = false

    private override init() {
        let buses: [MWAudioBus: AVAudioMixerNode] = [
            .music: AVAudioMixerNode(),
            .effects: AVAudioMixerNode(),
            .voice: AVAudioMixerNode(),
            .ambience: AVAudioMixerNode(),
            .interface: AVAudioMixerNode()
        ]
        mixers = buses
        super.init()
        for mixer in buses.values {
            engine.attach(mixer)
            engine.connect(mixer, to: engine.mainMixerNode, format: nil)
        }
        configureAudioSession()
        startIfNeeded()
    }

    func applyVolumes(master: Double, music: Double, effects: Double, voice: Double, ambience: Double) {
        engine.mainMixerNode.outputVolume = Float(Self.clamp(master))
        mixers[.music]?.outputVolume = Float(Self.clamp(music))
        mixers[.effects]?.outputVolume = Float(Self.clamp(effects))
        mixers[.voice]?.outputVolume = Float(Self.clamp(voice))
        mixers[.ambience]?.outputVolume = Float(Self.clamp(ambience))
    }

    @discardableResult
    func play(_ fileURL: URL, on bus: MWAudioBus, loops: Bool = false) throws -> UUID {
        let file = try AVAudioFile(forReading: fileURL)
        let player = AVAudioPlayerNode()
        let id = UUID()
        engine.attach(player)
        guard let mixer = mixers[bus] else {
            engine.detach(player)
            throw AudioDirectorError.missingBus
        }
        engine.connect(player, to: mixer, format: file.processingFormat)
        activePlayers[id] = player
        schedule(file: file, player: player, id: id, loops: loops)
        startIfNeeded()
        player.play()
        return id
    }

    func stop(_ id: UUID) {
        guard let player = activePlayers.removeValue(forKey: id) else { return }
        player.stop()
        engine.detach(player)
    }

    func stopAll() {
        let players = activePlayers
        activePlayers.removeAll()
        for player in players.values {
            player.stop()
            engine.detach(player)
        }
    }

    private func schedule(file: AVAudioFile, player: AVAudioPlayerNode, id: UUID, loops: Bool) {
        player.scheduleFile(file, at: nil) { [weak self, weak player] in
            guard let self, let player else { return }
            Task { @MainActor in
                guard self.activePlayers[id] != nil else { return }
                if loops {
                    self.schedule(file: file, player: player, id: id, loops: true)
                } else {
                    self.activePlayers[id] = nil
                    self.engine.detach(player)
                }
            }
        }
    }

    func handleInterruptionEnded() {
        startIfNeeded()
    }

    private func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            NSLog("[MWAudio] Audio session configuration failed: %@", error.localizedDescription)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(audioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance()
        )
    }

    @objc private func audioInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .ended { handleInterruptionEnded() }
        else { engine.pause(); isRunning = false }
    }

    private func startIfNeeded() {
        guard !engine.isRunning else { isRunning = true; return }
        do {
            try engine.start()
            isRunning = true
        } catch {
            isRunning = false
            NSLog("[MWAudio] AVAudioEngine start failed: %@", error.localizedDescription)
        }
    }

    private static func clamp(_ value: Double) -> Double {
        min(1, max(0, value))
    }
}

enum AudioDirectorError: Error {
    case missingBus
}
