import Foundation

/// Escala pentatônica maior (dó, ré, mi, sol, lá). Qualquer combinação de
/// notas soa bem junta, então vários sapos pulando ao mesmo tempo nunca
/// viram barulho.
enum Pentatonic {
    static let semitones = [0, 2, 4, 7, 9]
    /// Dó central.
    static let root = 261.63

    /// Frequência do grau `step` da escala (5 graus por oitava; negativo desce).
    static func frequency(step: Int, root: Double = root) -> Double {
        let octave = Int((Double(step) / 5).rounded(.down))
        let degree = ((step % 5) + 5) % 5
        return root * pow(2, Double(octave * 12 + semitones[degree]) / 12)
    }

    /// Nota do pouso: sobe um grau a cada nível de combo (x1 … x10).
    static func landingStep(combo: Int) -> Int {
        5 + min(max(combo, 1), 10) - 1
    }
}

/// Todos os sons do jogo, sintetizados na hora. Nenhum arquivo de áudio.
enum SoundEffect: Hashable {
    case jump
    /// Pulo saindo da flor-de-lótus (folha elástica).
    case boing
    case land(combo: Int)
    case centerLand(combo: Int)
    case firefly
    case splash
    /// Pulo recusado (longe demais ou folha ocupada).
    case blocked
    /// Toque na água.
    case drip
    /// Folha instável começou a afundar.
    case wobble
    case tick(final: Bool)
    case stageChime
    case fanfare
    case twinkle
    case start
}

/// Síntese simples em PCM mono (Float, -1…1): senoides com parciais,
/// envelopes exponenciais e ruído filtrado. Tudo determinístico.
enum SoundSynth {
    static let sampleRate = 44_100.0

    struct Partial {
        let ratio: Double
        let amplitude: Double
    }

    static let pure = [Partial(ratio: 1, amplitude: 1)]
    /// Madeira/marimba: parciais 1, 4 e 10 morrendo rápido.
    static let marimba = [Partial(ratio: 1, amplitude: 1), Partial(ratio: 4, amplitude: 0.25), Partial(ratio: 10, amplitude: 0.05)]
    /// Sininho: parciais inarmônicos.
    static let bell = [Partial(ratio: 1, amplitude: 1), Partial(ratio: 2.76, amplitude: 0.3), Partial(ratio: 5.4, amplitude: 0.1)]
    static let wood = [Partial(ratio: 1, amplitude: 1), Partial(ratio: 2.7, amplitude: 0.4)]

    static func samples(for effect: SoundEffect) -> [Float] {
        let f = Pentatonic.frequency
        switch effect {
        case .jump:
            return normalized(tone(f(7, Pentatonic.root), to: f(10, Pentatonic.root), duration: 0.14, decay: 16, partials: [Partial(ratio: 1, amplitude: 1), Partial(ratio: 2, amplitude: 0.2)]), peak: 0.5)
        case .boing:
            return normalized(tone(f(5, Pentatonic.root), to: f(9, Pentatonic.root), duration: 0.4, decay: 6, partials: pure, vibrato: (rate: 14, depth: 0.08)), peak: 0.55)
        case .land(let combo):
            return normalized(tone(f(Pentatonic.landingStep(combo: combo), Pentatonic.root), duration: 0.45, decay: 9, partials: marimba), peak: 0.6)
        case .centerLand(let combo):
            let step = Pentatonic.landingStep(combo: combo)
            var out = tone(f(step, Pentatonic.root), duration: 0.45, decay: 9, partials: marimba)
            mix(tone(f(step + 2, Pentatonic.root), duration: 0.5, decay: 8, partials: bell), into: &out, at: 0.07, gain: 0.8)
            return normalized(out, peak: 0.7)
        case .firefly:
            return normalized(arpeggio([10, 12, 14, 15, 17], spacing: 0.06, duration: 0.45, decay: 8, partials: bell), peak: 0.65)
        case .splash:
            var out = noise(duration: 0.5, cutoff: 1_800, decay: 9, seed: 7)
            mix(tone(420, to: 160, duration: 0.2, decay: 14, partials: pure), into: &out, at: 0, gain: 0.6)
            return normalized(out, peak: 0.6)
        case .blocked:
            var out = tone(f(0, Pentatonic.root), duration: 0.12, decay: 30, partials: wood)
            mix(tone(f(-2, Pentatonic.root), duration: 0.14, decay: 28, partials: wood), into: &out, at: 0.09, gain: 1)
            return normalized(out, peak: 0.4)
        case .drip:
            return normalized(tone(900, to: 1_800, duration: 0.08, decay: 40, partials: pure), peak: 0.3)
        case .wobble:
            return normalized(tone(f(2, Pentatonic.root), duration: 0.4, decay: 5, partials: [Partial(ratio: 1, amplitude: 1), Partial(ratio: 2, amplitude: 0.3)], vibrato: (rate: 9, depth: 0.035)), peak: 0.4)
        case .tick(let final):
            return normalized(tone(f(final ? 12 : 9, Pentatonic.root), duration: 0.1, decay: 45, partials: wood), peak: final ? 0.55 : 0.4)
        case .stageChime:
            return normalized(arpeggio([7, 9], spacing: 0.12, duration: 0.6, decay: 6, partials: bell), peak: 0.45)
        case .fanfare:
            var out = arpeggio([5, 7, 9, 10, 12], spacing: 0.11, duration: 0.35, decay: 8, partials: marimba)
            mix(tone(f(15, Pentatonic.root), duration: 1.2, decay: 3, partials: bell), into: &out, at: 0.55, gain: 1)
            mix(tone(f(10, Pentatonic.root), duration: 1.2, decay: 3, partials: bell), into: &out, at: 0.55, gain: 0.6)
            return normalized(out, peak: 0.7)
        case .twinkle:
            return normalized(arpeggio([15, 17], spacing: 0.08, duration: 0.35, decay: 10, partials: bell), peak: 0.3)
        case .start:
            return normalized(arpeggio([5, 10], spacing: 0.1, duration: 0.4, decay: 8, partials: marimba), peak: 0.5)
        }
    }

    /// Som ambiente de água: ruído grave que "respira" devagar e algumas gotas.
    /// Fecha em loop sem emenda (o fim se mistura com o começo).
    static func ambientWater(duration: Double = 8) -> [Float] {
        let tail = 0.5
        var out = noise(duration: duration + tail, cutoff: 450, decay: 0, seed: 11)
        let count = out.count
        for index in 0..<count {
            let t = Double(index) / sampleRate
            // Ciclos inteiros dentro do loop, para não ter salto na emenda.
            let swell = 0.65 + 0.2 * sin(2 * .pi * t / duration) + 0.15 * sin(2 * .pi * 3 * t / duration + 1.3)
            out[index] *= Float(swell)
        }
        out = normalized(out, peak: 0.5)
        var rng = SeededGenerator(seed: 23)
        for _ in 0..<6 {
            let at = Double.random(in: 0.2...(duration - 1), using: &rng)
            let step = Int.random(in: 15...19, using: &rng)
            mix(tone(Pentatonic.frequency(step: step), duration: 0.3, decay: 18, partials: bell), into: &out, at: at, gain: 0.12)
        }
        let loopLength = Int(duration * sampleRate)
        let fade = count - loopLength
        for index in 0..<fade {
            let w = Float(index) / Float(fade)
            out[index] = out[index] * w + out[loopLength + index] * (1 - w)
        }
        return Array(out[0..<loopLength])
    }

    // MARK: Peças

    /// Uma nota com ataque curto e queda exponencial. `to` faz a nota deslizar.
    static func tone(
        _ frequency: Double,
        to endFrequency: Double? = nil,
        duration: Double,
        attack: Double = 0.004,
        decay: Double,
        partials: [Partial],
        vibrato: (rate: Double, depth: Double)? = nil
    ) -> [Float] {
        let count = Int(duration * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var phases = [Double](repeating: 0, count: partials.count)
        let end = endFrequency ?? frequency
        for index in 0..<count {
            let t = Double(index) / sampleRate
            let progress = t / duration
            var freq = frequency * pow(end / frequency, progress)
            if let vibrato {
                freq *= 1 + vibrato.depth * (1 - progress) * sin(2 * .pi * vibrato.rate * t)
            }
            var value = 0.0
            for (p, partial) in partials.enumerated() {
                phases[p] += 2 * .pi * freq * partial.ratio / sampleRate
                // Parciais agudos morrem mais rápido.
                value += partial.amplitude * sin(phases[p]) * exp(-t * decay * (partial.ratio > 1 ? 1.6 : 1))
            }
            out[index] = Float(value * envelope(t: t, duration: duration, attack: attack, decay: 0))
        }
        return out
    }

    /// Ruído branco passado num filtro passa-baixa simples.
    static func noise(duration: Double, cutoff: Double, decay: Double, seed: UInt64) -> [Float] {
        let count = Int(duration * sampleRate)
        var out = [Float](repeating: 0, count: count)
        var rng = SeededGenerator(seed: seed)
        let a = 1 - exp(-2 * .pi * cutoff / sampleRate)
        var y = 0.0
        for index in 0..<count {
            let x = Double.random(in: -1...1, using: &rng)
            y += a * (x - y)
            let t = Double(index) / sampleRate
            out[index] = Float(y * envelope(t: t, duration: duration, attack: 0.005, decay: decay))
        }
        return out
    }

    static func arpeggio(_ steps: [Int], spacing: Double, duration: Double, decay: Double, partials: [Partial]) -> [Float] {
        var out: [Float] = []
        for (index, step) in steps.enumerated() {
            mix(tone(Pentatonic.frequency(step: step), duration: duration, decay: decay, partials: partials),
                into: &out, at: Double(index) * spacing, gain: 1)
        }
        return out
    }

    /// Soma `sound` em `buffer` a partir de `at` segundos (aumenta o buffer se preciso).
    static func mix(_ sound: [Float], into buffer: inout [Float], at: Double, gain: Float) {
        let offset = Int(at * sampleRate)
        if buffer.count < offset + sound.count {
            buffer.append(contentsOf: [Float](repeating: 0, count: offset + sound.count - buffer.count))
        }
        for (index, sample) in sound.enumerated() {
            buffer[offset + index] += sample * gain
        }
    }

    static func normalized(_ samples: [Float], peak: Float) -> [Float] {
        let current = samples.map(abs).max() ?? 0
        guard current > 0 else { return samples }
        let scale = peak / current
        return samples.map { $0 * scale }
    }

    /// Ataque linear, queda exponencial e 6 ms de saída suave (sem estalo no fim).
    private static func envelope(t: Double, duration: Double, attack: Double, decay: Double) -> Double {
        let rise = t < attack ? t / attack : 1
        let fall = decay > 0 ? exp(-max(0, t - attack) * decay) : 1
        let release = min(1, max(0, (duration - t) / 0.006))
        return rise * fall * release
    }
}
