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
            case memoryStreak
            case quizStreak
            case quizFirst
            case tagCatches
            case tagCoins
            case goldenDragonfly
            case letterHunter
            case wordFinder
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
            case .memoryStreak: return "Pares seguidos"
            case .quizStreak: return "Acertos seguidos"
            case .quizFirst: return "Sapinho mais rápido"
            case .tagCatches: return "Jacaré mais rápido"
            case .tagCoins: return "Caça-moedas"
            case .goldenDragonfly: return "Libélulas douradas"
            case .letterHunter: return "Caçador de letras"
            case .wordFinder: return "Detetive de palavras"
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
            case .memoryStreak: return "\(names) · numa vez só"
            case .quizStreak: return "\(names) · sem errar"
            case .quizFirst: return "\(names) · acertou primeiro"
            case .tagCatches: return "\(names) · sapos pegos"
            case .tagCoins: return "\(names) · moedas"
            case .letterHunter: return "\(names) · letras certas"
            case .wordFinder: return "\(names) · palavras descobertas"
            case .bestCombo, .fireflyHunter, .goldenDragonfly: return names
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
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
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

    /// Jogo da Memória: `score` é o número de pares. Destaque: mais pares seguidos (2 ou mais).
    init(memoryPlayers players: [PlayerState], stats: [String: MemoryStats]) {
        mode = .memory
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0
        let streaks = ordered.map { ($0, stats[$0.id]?.bestStreak ?? 0) }
        if let best = streaks.map(\.1).max(), best >= 2 {
            highlights = [Highlight(kind: .memoryStreak, players: streaks.filter { $0.1 == best }.map(\.0), value: best)]
        } else {
            highlights = []
        }
    }

    /// Quiz do Brejo. Destaques: mais acertos seguidos (2 ou mais) e quem mais
    /// acertou primeiro (só com mais de um sapinho).
    init(quizPlayers players: [PlayerState], stats: [String: QuizStats]) {
        mode = .quiz
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0

        func highlight(_ kind: Highlight.Kind, minimum: Int, value: (QuizStats) -> Int) -> Highlight? {
            let values = ordered.map { ($0, value(stats[$0.id] ?? QuizStats())) }
            guard let best = values.map(\.1).max(), best >= minimum else { return nil }
            return Highlight(kind: kind, players: values.filter { $0.1 == best }.map(\.0), value: best)
        }
        highlights = [
            highlight(.quizStreak, minimum: 2) { $0.bestStreak },
            players.count > 1 ? highlight(.quizFirst, minimum: 1) { $0.firsts } : nil,
        ].compactMap { $0 }
    }

    /// Pega-pega do Jacaré: quem mais pegou sapos e quem mais juntou moedas.
    init(tagPlayers players: [PlayerState], stats: [String: TagStats]) {
        mode = .tag
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0
        func highlight(_ kind: Highlight.Kind, value: (TagStats) -> Int) -> Highlight? {
            let values = ordered.map { ($0, value(stats[$0.id] ?? TagStats())) }
            guard let best = values.map(\.1).max(), best >= 1 else { return nil }
            return Highlight(kind: kind, players: values.filter { $0.1 == best }.map(\.0), value: best)
        }
        highlights = [highlight(.tagCatches) { $0.catches }, highlight(.tagCoins) { $0.coins }].compactMap { $0 }
    }

    /// Pesca de Libélulas. Destaques: mais pegas seguidas (2 ou mais) e mais douradas.
    init(dragonflyPlayers players: [PlayerState], stats: [String: DragonflyStats]) {
        mode = .dragonfly
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0
        func highlight(_ kind: Highlight.Kind, minimum: Int, value: (DragonflyStats) -> Int) -> Highlight? {
            let values = ordered.map { ($0, value(stats[$0.id] ?? DragonflyStats())) }
            guard let best = values.map(\.1).max(), best >= minimum else { return nil }
            return Highlight(kind: kind, players: values.filter { $0.1 == best }.map(\.0), value: best)
        }
        highlights = [
            highlight(.bestCombo, minimum: 2) { $0.bestCombo },
            highlight(.goldenDragonfly, minimum: 1) { $0.golden },
        ].compactMap { $0 }
    }

    /// Palavra do Sapo. Destaque: quem descobriu mais palavras na partida.
    init(frogWordPlayers players: [PlayerState], found: [String: Int]) {
        mode = .frogWord
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0
        let values = ordered.map { ($0, found[$0.id] ?? 0) }
        if let best = values.map(\.1).max(), best >= 1 {
            highlights = [Highlight(kind: .wordFinder, players: values.filter { $0.1 == best }.map(\.0), value: best)]
        } else {
            highlights = []
        }
    }

    /// Forca da Lagoa. Destaque: quem achou mais letras certas na partida.
    init(hangmanPlayers players: [PlayerState], hits: [String: Int]) {
        mode = .hangman
        let ordered = Self.ordered(players)
        placements = Self.placements(ordered)
        teamScore = 0
        let values = ordered.map { ($0, hits[$0.id] ?? 0) }
        if let best = values.map(\.1).max(), best >= 1 {
            highlights = [Highlight(kind: .letterHunter, players: values.filter { $0.1 == best }.map(\.0), value: best)]
        } else {
            highlights = []
        }
    }

    /// Frase do painel quando ninguém levou destaque.
    var noHighlightText: String {
        switch mode {
        case .memory: return "Nenhum destaque desta vez. Na próxima, tente achar dois pares seguidos!"
        case .quiz: return "Nenhum destaque desta vez. Na próxima, tente acertar duas perguntas seguidas!"
        case .tag: return "Nenhum destaque desta vez. Na próxima, junte moedas e pegue os sapos!"
        case .hideSeek: return "Ninguém achou o vaga-lume desta vez. Siga o brilho mais forte!"
        case .dragonfly: return "Nenhum destaque desta vez. Na próxima, tente pegar duas libélulas seguidas!"
        case .frogWord: return "Ninguém descobriu desta vez. Comece com palavras cheias de vogais!"
        case .hangman: return "Ninguém achou letra desta vez. Comece pelas vogais: A, E, O!"
        default: return "Nenhum destaque desta vez. Na próxima, tente combos, vaga-lumes e pousos no centro!"
        }
    }

    private static func ordered(_ players: [PlayerState]) -> [PlayerState] {
        players.sorted {
            $0.score != $1.score ? $0.score > $1.score : $0.name.localizedCompare($1.name) == .orderedAscending
        }
    }

    /// Empate divide a colocação (1, 1, 3).
    private static func placements(_ ordered: [PlayerState]) -> [Placement] {
        var placements: [Placement] = []
        for (index, player) in ordered.enumerated() {
            let rank = index > 0 && ordered[index - 1].score == player.score ? placements[index - 1].rank : index + 1
            placements.append(Placement(rank: rank, player: player))
        }
        return placements
    }

    /// Unidade do placar: pontos na lagoa, pares na memória.
    var scoreUnit: String { mode == .memory ? "pares" : "pts" }
    var scoreUnitSpoken: String { mode == .memory ? "pares" : "pontos" }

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
