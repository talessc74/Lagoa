import Foundation

/// Relógio do cliente entre uma foto do host e outra. As fotos não chegam em
/// intervalos iguais; copiar o relógio de cada uma faria o movimento ir e voltar.
enum MirrorClock {
    /// Diferença que é corrigida aos poucos, sem tranco. Acima disso, vale o do host.
    static let maxSlew: TimeInterval = 0.15

    static func follow(host: TimeInterval, from local: TimeInterval) -> TimeInterval {
        let gap = host - local
        return abs(gap) > maxSlew ? host : local + gap * 0.2
    }
}
