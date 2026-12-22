import AVFoundation
import os

/// Musiquinha da Dança das Folhas, composta e sintetizada no próprio app.
/// Escala pentatônica, 8 compassos, e o fim emenda no começo.
enum LeafDanceTune {
    static let beatsPerMinute = 132.0
    static let beats = 32
    static var beat: Double { 60 / beatsPerMinute }
    static var duration: Double { Double(beats) * beat }

    /// Melodia: em que batida entra e o grau da escala.
    static let melody: [(beat: Double, step: Int)] = [
        (0, 5), (0.5, 7), (1, 8), (2, 7), (2.5, 8), (3, 10),
        (4, 9), (4.5, 8), (5, 7), (6, 5), (7, 7),
        (8, 5), (8.5, 7), (9, 8), (10, 10), (10.5, 9), (11, 8),
        (12, 7), (12.5, 8), (13, 7), (14, 5),
        (16, 10), (16.5, 10), (17, 12), (18, 10), (18.5, 9), (19, 8),
        (20, 9), (20.5, 9), (21, 10), (22, 8), (23, 7),
        (24, 5), (24.5, 7), (25, 8), (26, 9), (26.5, 8), (27, 7),
        (28, 8), (28.5, 7), (29, 6), (30, 5), (31, 5),
    ]
    /// Baixo: uma nota a cada duas batidas.
    static let bass = [0, 2, 0, 3, 0, 3, 2, 0, 0, 2, 3, 2, 0, 3, 2, 0]

    static func samples() -> [Float] {
        var out = [Float](repeating: 0, count: Int(duration * SoundSynth.sampleRate))
        for note in melody {
            add(SoundSynth.tone(Pentatonic.frequency(step: note.step), duration: 0.42, decay: 8, partials: SoundSynth.marimba),
                to: &out, atBeat: note.beat, gain: 0.6)
        }
        for (index, step) in bass.enumerated() {
            add(SoundSynth.tone(Pentatonic.frequency(step: step - 5), duration: 0.5, decay: 5, partials: SoundSynth.wood),
                to: &out, atBeat: Double(index * 2), gain: 0.5)
        }
        // Chocalho no contratempo, para dar vontade de pular.
        let shaker = SoundSynth.noise(duration: 0.07, cutoff: 7_000, decay: 45, seed: 5)
        for index in 0..<beats { add(shaker, to: &out, atBeat: Double(index) + 0.5, gain: 0.14) }
        return SoundSynth.normalized(out, peak: 0.55)
    }

    /// Soma um som; o que passar do fim continua no começo (loop sem emenda).
    private static func add(_ sound: [Float], to out: inout [Float], atBeat beat: Double, gain: Float) {
        let offset = Int(beat * Self.beat * SoundSynth.sampleRate)
        for (index, sample) in sound.enumerated() { out[(offset + index) % out.count] += sample * gain }
    }

    /// Arquivo WAV (PCM 16 bits, mono) na memória, para o `AVAudioPlayer` repetir.
    static func wav(_ samples: [Float], sampleRate: Int = Int(SoundSynth.sampleRate)) -> Data {
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount))
        for sample in samples { append(Int16(max(-1, min(1, sample)) * 32_767)) }
        return data
    }
}

/// Liga e corta a música da dança. O corte é seco: o silêncio é o sinal do jogo.
@MainActor
final class LeafDanceMusic {
    static let volume: Float = 0.6

    private var player: AVAudioPlayer?
    private var isLoading = false
    private var isWanted = false
    private let log = Logger(subsystem: "com.lagoaparty.LagoaParty", category: "musica")

    /// Sintetiza a música fora da tela principal (chamar quando a arena abre).
    func prepare() {
        guard player == nil, !isLoading else { return }
        isLoading = true
        Task.detached(priority: .userInitiated) {
            let data = LeafDanceTune.wav(LeafDanceTune.samples())
            await MainActor.run { self.load(data) }
        }
    }

    func setPlaying(_ on: Bool) {
        isWanted = on
        guard let player else { return }
        if on, AppSettings.soundOn {
            guard !player.isPlaying else { return }
            player.currentTime = 0
            player.play()
        } else {
            player.stop()
        }
    }

    /// O jogador ligou ou desligou o som nas opções.
    func soundSettingChanged() { setPlaying(isWanted) }

    private func load(_ data: Data) {
        isLoading = false
        do {
            let player = try AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            player.volume = Self.volume
            player.prepareToPlay()
            self.player = player
            setPlaying(isWanted)
        } catch {
            log.error("Música não carregou: \(error.localizedDescription, privacy: .public)")
        }
    }
}
