import Foundation

/// O computador do treino da Batalha dos Sapos.
///
/// Usa as mesmas pistas que uma pessoa usa:
/// - respingo: nenhuma folha encostada tem sapinho;
/// - sapo achado: as folhas encostadas também estão livres (sapinhos não se encostam);
/// - folha balançando sem sapo achado por perto: tem sapinho numa das encostadas.
///
/// A dificuldade diz com que frequência ele usa as pistas em vez de chutar.
struct BattleBot {
    let rules: BattleRules
    let difficulty: Difficulty

    /// Chance de pensar antes de pular (o resto é chute entre as folhas não tentadas).
    var thinkChance: Double {
        switch difficulty {
        case .calm: return 0.45
        case .breeze: return 0.8
        case .current: return 1
        }
    }

    /// Próxima folha para pular, dadas as tentativas que ele já fez.
    func nextShot<G: RandomNumberGenerator>(after myShots: [BattleShot], using rng: inout G) -> GridPoint? {
        let tried = Set(myShots.map(\.at))
        let untried = rules.allPoints.filter { !tried.contains($0) }
        guard !untried.isEmpty else { return nil }
        if Double.random(in: 0..<1, using: &rng) >= thinkChance {
            return untried.randomElement(using: &rng)
        }
        let scores = Self.scores(rules: rules, shots: myShots)
        guard let best = scores.values.max(), !scores.isEmpty else {
            return untried.randomElement(using: &rng)
        }
        let top = scores.filter { $0.value == best }.map(\.key).sorted()
        return top.randomElement(using: &rng)
    }

    /// Nota de cada folha ainda possível: quanto maior, mais chance de ter sapinho.
    /// Folhas que as pistas descartam ficam de fora.
    static func scores(rules: BattleRules, shots: [BattleShot]) -> [GridPoint: Double] {
        let tried = Set(shots.map(\.at))
        let found = Set(shots.filter { $0.result == .frog }.map(\.at))
        var ruledOut = tried
        for shot in shots where shot.result != .ripple {
            ruledOut.formUnion(rules.neighbors(of: shot.at))
        }
        let candidates = rules.allPoints.filter { !ruledOut.contains($0) }
        var scores = Dictionary(uniqueKeysWithValues: candidates.map { ($0, 1.0) })

        for shot in shots where shot.result == .ripple {
            let neighbors = rules.neighbors(of: shot.at)
            // Um sapinho já achado ao lado explica a folha balançando.
            guard !neighbors.contains(where: found.contains) else { continue }
            let open = neighbors.filter { scores[$0] != nil }
            guard !open.isEmpty else { continue }
            // Poucas folhas possíveis em volta: pista forte.
            let weight = 12.0 / Double(open.count)
            for point in open { scores[point, default: 0] += weight }
        }
        return scores
    }
}
