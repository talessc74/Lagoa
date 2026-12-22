import Foundation

/// O computador do treino: faz o jacaré ou os sapos, com as mesmas jogadas de
/// uma pessoa. O ritmo diz com que frequência ele pensa e o quanto se distrai.
struct TagBot {
    let playerId: String
    let difficulty: Difficulty
    private var nextThoughtAt: TimeInterval = 0

    init(playerId: String, difficulty: Difficulty) {
        self.playerId = playerId
        self.difficulty = difficulty
    }

    /// Próxima jogada, se já for hora de pensar de novo.
    mutating func move<G: RandomNumberGenerator>(in state: TagState, using rng: inout G) -> TagMove? {
        guard state.isChasing else {
            // Rodada nova: ninguém sai correndo no primeiro instante.
            nextThoughtAt = 0
            return nil
        }
        guard state.clock >= nextThoughtAt else { return nil }
        let isCroc = state.isCroc(playerId)
        let pause = isCroc ? crocPause : frogPause
        nextThoughtAt = state.clock + pause * Double.random(in: 0.7...1.3, using: &rng)
        return isCroc ? swim(in: state, using: &rng) : hop(in: state, using: &rng)
    }

    // MARK: Jacaré

    private var crocPause: TimeInterval {
        switch difficulty {
        case .calm: return 1.4
        case .breeze: return 0.8
        case .current: return 0.4
        }
    }

    /// Chance de o jacaré se distrair e nadar para um lugar qualquer.
    private var daydreamChance: Double {
        switch difficulty {
        case .calm: return 0.35
        case .breeze: return 0.15
        case .current: return 0
        }
    }

    private func swim<G: RandomNumberGenerator>(in state: TagState, using rng: inout G) -> TagMove? {
        guard !state.crocIsGiggling else { return nil }
        let spots = state.frogs
            .filter { !$0.isCaught && !state.hasBubble($0) }
            .compactMap { state.pad($0.padId)?.center }
        let nearest = spots.min {
            TagRules.distance($0, state.croc.position) < TagRules.distance($1, state.croc.position)
        }
        if let nearest, Double.random(in: 0..<1, using: &rng) >= daydreamChance { return .swim(to: nearest) }
        return .swim(to: CGPoint(
            x: CGFloat.random(in: 0.1...(TagRules.pondSize.width - 0.1), using: &rng),
            y: CGFloat.random(in: 0.1...0.9, using: &rng)
        ))
    }

    // MARK: Sapo

    private var frogPause: TimeInterval {
        switch difficulty {
        case .calm: return 1.3
        case .breeze: return 0.9
        case .current: return 0.6
        }
    }

    static let dangerDistance: CGFloat = 0.4

    private func hop<G: RandomNumberGenerator>(in state: TagState, using rng: inout G) -> TagMove? {
        guard let frog = state.frog(playerId), !frog.isCaught, let here = state.pad(frog.padId) else { return nil }
        let croc = state.croc.position
        func fromCroc(_ pad: TagPad) -> CGFloat { TagRules.distance(pad.center, croc) }
        let options = state.reachablePads(for: frog)

        if !state.hasBubble(frog), fromCroc(here) < Self.dangerDistance {
            // Foge para a folha mais longe, se for melhor do que ficar.
            guard let best = options.max(by: { fromCroc($0) < fromCroc($1) }), fromCroc(best) > fromCroc(here) else { return nil }
            return .hop(padId: best.id)
        }
        let safe = options.filter { fromCroc($0) >= Self.dangerDistance }
        let coinPads = state.coins.compactMap { state.pad($0.padId) }
        if let pad = safe.first(where: { option in coinPads.contains { $0.id == option.id } }) {
            return .hop(padId: pad.id)
        }
        // Nenhuma moeda ao alcance: às vezes chega mais perto de uma.
        guard Double.random(in: 0..<1, using: &rng) < 0.6 else { return nil }
        func toCoin(_ pad: TagPad) -> CGFloat {
            coinPads.map { TagRules.distance($0.center, pad.center) }.min() ?? .infinity
        }
        guard let best = safe.min(by: { toCoin($0) < toCoin($1) }), toCoin(best) < toCoin(here) else { return nil }
        return .hop(padId: best.id)
    }
}
