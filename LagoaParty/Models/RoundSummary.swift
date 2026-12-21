import Foundation

/// Resultado de uma rodada para o pódio: colocação e destaques.
struct RoundSummary: Equatable {
    struct Placement: Equatable, Identifiable {
        /// 1, 2, 3… Empate em pontos divide a colocação (1, 1, 3).
        let rank: Int
        let player: PlayerState
        var id: String { player.id }
    }

    struct Highlight: Equatable, Identifiable {
        enum Kind: String, Equatable {
            case bestCombo
            case fireflyHunter
            case precision
            case teamwork
        }

        let kind: Kind
        /// Quem levou (mais de um em caso de empate).
        let players: [PlayerState]
        let value: Int
        var id: Kind { kind }

        var title: String {
            switch kind {
            case .bestCombo: return "Maior combo"
            case .fireflyHunter: return "Caçador de vaga-lumes"
            case .precision: return "Rei da precisão"
            case .teamwork: return "Dupla dinâmica"
            }
        }

        var valueText: String { kind == .bestCombo ? "x\(value)" : "\(value)" }

        var names: String {
            let names = players.map(\.name)
            guard names.count > 1 else { return names.first ?? "" }
            return names.dropLast().joined(separator: ", ") + " e " + names[names.count - 1]
        }

        var detail: String {
            switch kind {
            case .precision: return "\(names) · pulos no centro"
            case .teamwork: return "\(names) · pousos juntos"
            case .bestCombo, .fireflyHunter: return names
            }
        }
    }

    let placements: [Placement]
    let highlights: [Highlight]
    /// Modo Equipe: o placar de todos somado.
    let teamScore: Int
    let mode: GameMode

    init(players: [PlayerState], stats: [String: PlayerStats], mode: GameMode = .versus) {
        self.mode = mode
        let ordered = players.sorted {
            $0.score != $1.score ? $0.score > $1.score : $0.name.localizedCompare($1.name) == .orderedAscending
        }
        var placements: [Placement] = []
        for (index, player) in ordered.enumerated() {
            let rank = index > 0 && ordered[index - 1].score == player.score ? placements[index - 1].rank : index + 1
            placements.append(Placement(rank: rank, player: player))
        }
        self.placements = placements
        teamScore = players.reduce(0) { $0 + $1.score }

        func highlight(_ kind: Highlight.Kind, minimum: Int, value: (PlayerStats) -> Int) -> Highlight? {
            let values = ordered.map { ($0, value(stats[$0.id] ?? PlayerStats())) }
            guard let best = values.map(\.1).max(), best >= minimum else { return nil }
            return Highlight(kind: kind, players: values.filter { $0.1 == best }.map(\.0), value: best)
        }
        highlights = [
            highlight(.bestCombo, minimum: 2) { $0.bestCombo },
            highlight(.fireflyHunter, minimum: 1) { $0.fireflies },
            highlight(.precision, minimum: 1) { $0.centerLandings },
            highlight(.teamwork, minimum: 1) { $0.assists },
        ].compactMap { $0 }
    }

    /// Os três primeiros, na ordem do pódio (2º, 1º, 3º) para desenhar.
    var podium: [Placement] {
        let top = Array(placements.prefix(3))
        switch top.count {
        case 3: return [top[1], top[0], top[2]]
        case 2: return [top[1], top[0]]
        default: return top
        }
    }

    /// Do 4º em diante, numa linha embaixo do pódio.
    var others: [Placement] { Array(placements.dropFirst(3)) }
}
