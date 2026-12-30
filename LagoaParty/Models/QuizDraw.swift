import Foundation

// MARK: - Sorteio das perguntas do Quiz do Brejo

/// Perguntas que já apareceram neste aparelho, da mais antiga para a mais recente.
/// Fica guardado: trocar de jogo, sair da sala ou fechar o app não zera a memória.
@MainActor
final class QuizHistory {
    static let onDevice = QuizHistory(defaults: .standard)
    static let key = "quiz.perguntasVistas"
    /// Folga sobre o banco inteiro mais as continhas.
    static let limit = 4000

    private let defaults: UserDefaults?
    private(set) var seen: [String]

    /// Sem `defaults`, a memória dura só enquanto o objeto existir.
    init(defaults: UserDefaults? = nil) {
        self.defaults = defaults
        seen = defaults?.stringArray(forKey: Self.key) ?? []
    }

    func record(_ text: String) {
        seen.removeAll { $0 == text }
        seen.append(text)
        seen.removeFirst(max(0, seen.count - Self.limit))
        defaults?.set(seen, forKey: Self.key)
    }

    /// Sorteia `count` perguntas diferentes. Primeiro as que nunca saíram aqui nem estão
    /// em `seenByGuests`; depois, as novas só para este aparelho; depois, a metade vista
    /// há mais tempo, embaralhada para a sequência não se repetir; as vistas há pouco só
    /// entram se faltar pergunta.
    func draw(
        _ count: Int, from pool: [QuizQuestion], seenByGuests: Set<UInt32> = [], using rng: inout SeededGenerator
    ) -> [QuizQuestion] {
        let age = Dictionary(uniqueKeysWithValues: seen.enumerated().map { ($1, $0) })
        let unseen = pool.filter { age[$0.text] == nil }.shuffled(using: &rng)
        let fresh = unseen.filter { !seenByGuests.contains(Self.code($0.text)) }
            + unseen.filter { seenByGuests.contains(Self.code($0.text)) }
        let known = pool.filter { age[$0.text] != nil }.sorted { age[$0.text, default: 0] < age[$1.text, default: 0] }
        let recentCount = min(known.count, pool.count / 2)
        let old = known.dropLast(recentCount).shuffled(using: &rng)
        return Array((fresh + old + known.suffix(recentCount)).prefix(count))
    }

    // MARK: Na sala

    /// Número curto de uma pergunta (FNV-1a), igual em todos os aparelhos.
    static func code(_ text: String) -> UInt32 {
        text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 }
    }

    /// O que este aparelho já viu, em 4 bytes por pergunta, para mandar ao host.
    var digest: Data {
        Data(seen.flatMap { text in
            let code = Self.code(text)
            return [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> UInt32($0)) }
        })
    }

    /// `nil` se veio estragado ou grande demais.
    static func codes(from digest: Data) -> Set<UInt32>? {
        guard digest.count % 4 == 0, digest.count <= limit * 4 else { return nil }
        let bytes = [UInt8](digest)
        return Set(stride(from: 0, to: bytes.count, by: 4).map { start in
            bytes[start..<start + 4].reduce(0) { $0 << 8 | UInt32($1) }
        })
    }
}

/// Continhas montadas pelo jogo, em vez de escritas no banco: são tantas que não
/// dá para decorar a resposta sem fazer a conta.
enum QuizSums {
    /// Uma em cada quatro perguntas da partida.
    static func count(in questionCount: Int) -> Int { questionCount / 4 }

    static func all(for level: Difficulty) -> [QuizQuestion] {
        switch level {
        case .calm:
            return sums(level, "+", 1...5, 1...5, upTo: 7) + sums(level, "-", 2...6, 1...5)
        case .breeze:
            return sums(level, "+", 2...9, 2...9) + sums(level, "-", 6...15, 2...9)
        case .current:
            return sums(level, "+", 11...25, 6...9) + sums(level, "-", 21...35, 6...9) + sums(level, "×", 2...9, 2...9)
        }
    }

    /// Todas as contas de um sinal com resultado de 1 até `top`.
    private static func sums(
        _ level: Difficulty, _ sign: String, _ firsts: ClosedRange<Int>, _ seconds: ClosedRange<Int>, upTo top: Int = .max
    ) -> [QuizQuestion] {
        firsts.flatMap { first in
            seconds.compactMap { second in
                let result = switch sign {
                case "+": first + second
                case "-": first - second
                default: first * second
                }
                guard (1...top).contains(result) else { return nil }
                // Erros de quem quase acertou: por pouco ou, na tabuada, uma vez a mais ou a menos.
                let slips = sign == "×" ? [1, 2, first, second] : [1, 2, 3]
                let wrong = Set(slips.flatMap { [result - $0, result + $0] }).filter { $0 > 0 }.sorted()
                return QuizQuestion(
                    level: level, topic: .contas, text: "Quanto é \(first) \(sign) \(second)?",
                    correct: "\(result)", wrong: wrong.map(String.init)
                )
            }
        }
    }
}
