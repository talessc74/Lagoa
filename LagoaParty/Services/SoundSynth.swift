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
    /// Chat: mensagem que eu mandei.
    case messageSent
    /// Chat: mensagem que chegou de outro irmão.
    case messageReceived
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
        case .messageSent:
            // "Fiu" subindo: a mensagem saiu.
            return normalized(tone(f(9, Pentatonic.root), to: f(12, Pentatonic.root), duration: 0.12, decay: 20, partials: pure), peak: 0.3)
        case .messageReceived:
            // Bolhinha dupla descendo: chegou mensagem.
            return normalized(arpeggio([14, 12], spacing: 0.08, duration: 0.25, decay: 14, partials: bell), peak: 0.35)
        }
    }

    /// Fundo da lagoa: água bem suave (grave, quase sem chiado), sapinhos
    /// coaxando de vez em quando e grilos ao longe. Fecha em loop sem emenda
    /// (o fim se mistura com o começo).
    static func ambientPond(duration: Double = 16) -> [Float] {
        let tail = 0.5
        let total = duration + tail
        // Dois filtros seguidos deixam só o "marulho" grave.
        var water = noise(duration: total, cutoff: 260, decay: 0, seed: 11)
        water = lowpass(water, cutoff: 320)
        for index in water.indices {
            let t = Double(index) / sampleRate
            // Ciclos inteiros dentro do loop, para não ter salto na emenda.
            let swell = 0.6 + 0.25 * sin(2 * .pi * 2 * t / duration) + 0.15 * sin(2 * .pi * 5 * t / duration + 1.3)
            water[index] *= Float(swell)
        }
        var out = normalized(water, peak: 0.25)

        var rng = SeededGenerator(seed: 23)
        // Gotinhas.
        for _ in 0..<5 {
            let at = Double.random(in: 0.2...(duration - 1), using: &rng)
            let step = Int.random(in: 15...19, using: &rng)
            mix(tone(Pentatonic.frequency(step: step), duration: 0.3, decay: 18, partials: bell), into: &out, at: at, gain: 0.06)
        }
        // Sapinhos: alguns "croc" e "cro-croc" em alturas diferentes.
        var at = 0.8
        while at < duration - 1 {
            let pitch = Double.random(in: 150...260, using: &rng)
            let double = Bool.random(using: &rng)
            mix(croak(pitch: pitch, pulses: Int.random(in: 3...5, using: &rng)), into: &out, at: at, gain: 0.45)
            if double {
                mix(croak(pitch: pitch * 1.12, pulses: 3), into: &out, at: at + 0.32, gain: 0.35)
            }
            at += Double.random(in: 1.6...3.4, using: &rng)
        }
        // Grilos ao longe: trinados curtos e agudos, bem baixinhos.
        var chirpAt = 0.3
        while chirpAt < duration - 0.5 {
            mix(chirp(frequency: 4_200 + Double.random(in: -150...150, using: &rng)), into: &out, at: chirpAt, gain: 0.05)
            chirpAt += Double.random(in: 0.55...1.1, using: &rng)
        }

        let loopLength = Int(duration * sampleRate)
        if out.count < loopLength + Int(tail * sampleRate) {
            out.append(contentsOf: [Float](repeating: 0, count: loopLength + Int(tail * sampleRate) - out.count))
        }
        let fade = Int(tail * sampleRate)
        for index in 0..<fade {
            let w = Float(index) / Float(fade)
            out[index] = out[index] * w + out[loopLength + index] * (1 - w)
        }
        return Array(out[0..<loopLength])
    }

    /// Coaxar: tom grave e "rouco" (vários harmônicos) que pulsa rápido.
    static func croak(pitch: Double, pulses: Int) -> [Float] {
        let pulseRate = 28.0
        let duration = Double(pulses) / pulseRate + 0.03
        let partials = (1...6).map { Partial(ratio: Double($0), amplitude: 1 / Double($0)) }
        var out = tone(pitch, to: pitch * 0.92, duration: duration, attack: 0.01, decay: 2, partials: partials)
        for index in out.indices {
            let t = Double(index) / sampleRate
            let pulse = max(0, sin(.pi * pulseRate * t))
            out[index] *= Float(pulse * pulse)
        }
        return normalized(out, peak: 1)
    }

    /// Grilo: 3 pulsos agudos bem curtinhos.
    static func chirp(frequency: Double) -> [Float] {
        var out: [Float] = []
        for index in 0..<3 {
            mix(tone(frequency, duration: 0.018, attack: 0.002, decay: 60, partials: pure), into: &out, at: Double(index) * 0.032, gain: 1)
        }
        return out
    }

    /// Passa-baixa de um polo (deixa o som mais abafado).
    static func lowpass(_ samples: [Float], cutoff: Double) -> [Float] {
        let a = Float(1 - exp(-2 * .pi * cutoff / sampleRate))
        var y: Float = 0
        return samples.map { x in
            y += a * (x - y)
            return y
        }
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
