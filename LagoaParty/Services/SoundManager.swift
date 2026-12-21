import AVFoundation
import os
import UIKit

/// Preferências de som e vibração (guardadas no aparelho).
enum AppSettings {
    static let soundKey = "soundOn"
    static let hapticsKey = "hapticsOn"

    static var soundOn: Bool { UserDefaults.standard.object(forKey: soundKey) as? Bool ?? true }
    static var hapticsOn: Bool { UserDefaults.standard.object(forKey: hapticsKey) as? Bool ?? true }
}

/// Toca os efeitos (escala pentatônica) e o som ambiente de água com
/// AVAudioEngine. Os sons são sintetizados por `SoundSynth` na primeira vez
/// que são pedidos e ficam guardados.
///
/// A sessão de áudio é `.playback` com mistura: toca mesmo com o aparelho no
/// modo silencioso (o jogo tem o próprio botão de som) e deixa a música de
/// outro app continuar tocando por baixo.
@MainActor
final class SoundManager {
    static let shared = SoundManager()

    static let effectsVolume: Float = 0.9
    static let ambientVolume: Float = 0.16

    private let engine = AVAudioEngine()
    private let ambientPlayer = AVAudioPlayerNode()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var cache: [SoundEffect: AVAudioPCMBuffer] = [:]
    private var ambientBuffer: AVAudioPCMBuffer?
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundSynth.sampleRate, channels: 1)!
    private var isSetUp = false
    private var wantsAmbient = false
    private var isMakingAmbient = false
    private var observers: [NSObjectProtocol] = []
    private let log = Logger(subsystem: "com.lagoaparty.LagoaParty", category: "som")

    private init() {}

    func play(_ effect: SoundEffect) {
        guard AppSettings.soundOn, startIfNeeded(), !players.isEmpty else { return }
        guard let buffer = buffer(for: effect) else { return }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    /// Liga ou desliga a água de fundo (só toca com o som ligado).
    func setAmbient(_ on: Bool) {
        wantsAmbient = on
        guard on, AppSettings.soundOn else {
            ambientPlayer.stop()
            return
        }
        guard startIfNeeded(), !ambientPlayer.isPlaying else { return }
        guard let ambientBuffer else {
            // 16 s de lagoa demoram um pouco para sintetizar: fora da tela principal.
            guard !isMakingAmbient else { return }
            isMakingAmbient = true
            Task.detached(priority: .utility) {
                let samples = SoundSynth.ambientPond()
                await MainActor.run {
                    self.ambientBuffer = self.makeBuffer(samples)
                    self.isMakingAmbient = false
                    self.setAmbient(self.wantsAmbient)
                }
            }
            return
        }
        ambientPlayer.scheduleBuffer(ambientBuffer, at: nil, options: .loops)
        ambientPlayer.play()
    }

    /// O jogador ligou ou desligou o som nas opções.
    func soundSettingChanged() {
        if AppSettings.soundOn {
            setAmbient(wantsAmbient)
            // Um sininho para confirmar que o som voltou.
            play(.start)
        } else {
            ambientPlayer.stop()
            players.forEach { $0.stop() }
        }
    }

    // MARK: Motor de áudio

    private func startIfNeeded() -> Bool {
        if !isSetUp { setUp() }
        if engine.isRunning { return true }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            log.error("Sessão de áudio não ativou: \(error.localizedDescription, privacy: .public)")
        }
        do {
            try engine.start()
            return true
        } catch {
            log.error("Motor de áudio não ligou: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func setUp() {
        isSetUp = true
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        } catch {
            log.error("Categoria de áudio recusada: \(error.localizedDescription, privacy: .public)")
        }
        engine.attach(ambientPlayer)
        engine.connect(ambientPlayer, to: engine.mainMixerNode, format: format)
        ambientPlayer.volume = Self.ambientVolume
        for _ in 0..<8 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            player.volume = Self.effectsVolume
            players.append(player)
        }
        engine.prepare()

        let center = NotificationCenter.default
        // Fone conectado/desconectado, rota mudou: o motor para sozinho e precisa religar.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init)
            guard type == .ended else { return }
            MainActor.assumeIsolated { self?.restart() }
        })
        observers.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.restart() }
        })
    }

    private func restart() {
        ambientPlayer.stop()
        guard startIfNeeded() else { return }
        if wantsAmbient { setAmbient(true) }
    }

    private func buffer(for effect: SoundEffect) -> AVAudioPCMBuffer? {
        if let cached = cache[effect] { return cached }
        let buffer = makeBuffer(SoundSynth.samples(for: effect))
        cache[effect] = buffer
        return buffer
    }

    private func makeBuffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            channel.update(from: source.baseAddress!, count: samples.count)
        }
        return buffer
    }
}

/// Vibração tátil. No iPad (sem motor de vibração) não faz nada.
@MainActor
enum Haptics {
    enum Kind {
        /// Saiu do chão.
        case hop
        /// Pousou; mais forte com combo alto.
        case land(combo: Int)
        /// Pousou no centro ou pegou vaga-lume.
        case perfect
        case splash
        case blocked
        /// A folha embaixo do seu sapo vai afundar.
        case warning
        case countdown
        case win
        case finish
    }

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let notification = UINotificationFeedbackGenerator()

    /// Deixa o motor de vibração pronto (chamar quando a arena abre).
    static func prepare() {
        guard AppSettings.hapticsOn else { return }
        light.prepare()
        medium.prepare()
        notification.prepare()
    }

    static func play(_ kind: Kind) {
        guard AppSettings.hapticsOn else { return }
        switch kind {
        case .hop:
            light.impactOccurred(intensity: 0.6)
        case .land(let combo):
            medium.impactOccurred(intensity: min(1, 0.55 + CGFloat(combo) * 0.05))
        case .perfect:
            rigid.impactOccurred(intensity: 1)
        case .splash:
            heavy.impactOccurred(intensity: 0.9)
        case .blocked:
            soft.impactOccurred(intensity: 0.7)
        case .warning:
            notification.notificationOccurred(.warning)
        case .countdown:
            soft.impactOccurred(intensity: 0.5)
        case .win:
            notification.notificationOccurred(.success)
        case .finish:
            medium.impactOccurred(intensity: 0.8)
        }
    }
}
