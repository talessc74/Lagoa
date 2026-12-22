import Foundation

/// Resposta a uma jogada no Pega-pega.
enum TagTapOutcome: Equatable {
    case hopping
    /// Toque no meio do pulo: fica guardado para o pouso.
    case queued
    case swimming
    /// Cliente: pedido enviado ao host.
    case requested
    case tooFar
    case taken
    /// Fora da perseguição, sapo pego, ou quem só assiste.
    case notNow
}

extension TagState {
    /// Por que este sapo não pode pular nesta folha (`nil`: pode). O cliente
    /// usa para avisar na hora; quem decide continua sendo o host.
    func hopRefusal(_ playerId: String, to padId: Int) -> TagTapOutcome? {
        guard isChasing, let frog = frog(playerId), !frog.isCaught, padId != frog.padId,
              let target = pad(padId), let origin = pad(frog.padId) else { return .notNow }
        guard TagRules.distance(origin.center, target.center) <= TagRules.hopReach else { return .tooFar }
        return isTaken(padId, except: playerId) ? .taken : nil
    }
}

/// Regras do Pega-pega do Jacaré, sem tela e sem rede (ver `Design/PegaPegaDoJacare.md`).
/// Roda no host e no treino; o cliente só vê o `state`.
struct TagGame {
    private(set) var state: TagState
    private var rng: SeededGenerator
    private var nextCoinAt: TimeInterval = 0
    private var nextId = 0

    /// Passo máximo da simulação: o jacaré nunca atravessa um sapo sem encostar.
    private static let maxStep: TimeInterval = 1.0 / 30.0

    init(players: [PlayerState], difficulty: Difficulty, duration: Int, firstCroc: Int = 0, seed: UInt64) {
        precondition(players.count >= 2, "O Pega-pega precisa de um jacaré e um sapo")
        let clean = players.map { PlayerState(id: $0.id, name: $0.name, colorHex: $0.colorHex) }
        let rules = TagRules(difficulty: difficulty, duration: duration, playerCount: clean.count)
        let circle = clean.indices.map { clean[($0 + firstCroc) % clean.count].id }
        let order = (0..<rules.turnsPerPlayer).flatMap { _ in circle }
        rng = SeededGenerator(seed: seed)
        state = TagState(rules: rules, players: clean, crocOrder: order, croc: TagCroc(playerId: order[0], position: .zero))
        for player in clean { state.stats[player.id] = TagStats() }
        startTurn()
    }

    // MARK: Rodadas

    private mutating func startTurn() {
        state.stage = .ready
        state.stageEndsAt = state.clock + TagRules.readyDuration
        state.pads = Self.makePads(using: &rng)
        state.coins = []
        state.events = []
        let crocId = state.crocOrder[state.turnIndex]
        // O jacaré sai do canto de baixo; os sapos, das folhas mais longe dele.
        let start = TagRules.clamped(CGPoint(x: 0.08, y: 0.92))
        state.croc = TagCroc(playerId: crocId, position: start, heading: -.pi / 4)
        let far = state.pads.sorted { TagRules.distance($0.center, start) > TagRules.distance($1.center, start) }
        let frogIds = state.players.map(\.id).filter { $0 != crocId }
        state.frogs = zip(frogIds, far).map { TagFrog(playerId: $0, padId: $1.id) }
    }

    private mutating func endChase() {
        state.stage = .recap
        state.stageEndsAt = state.clock + TagRules.recapDuration
        state.croc.target = nil
        for frog in state.frogs where frog.timesCaught == 0 {
            state.stats[frog.playerId, default: TagStats()].escapes += 1
            score(TagRules.escapePoints, for: frog.playerId)
            record(.escaped, by: frog.playerId, at: state.position(of: frog))
        }
    }

    private mutating func advanceTurn() {
        state.turnIndex += 1
        startTurnOrFinish()
    }

    private mutating func startTurnOrFinish() {
        if state.players.count >= 2, state.crocOrder.indices.contains(state.turnIndex) {
            startTurn()
        } else {
            state.phase = .finished
        }
    }

    /// Alguém saiu da sala. Se era o jacaré, começa a rodada seguinte.
    mutating func removePlayer(_ playerId: String) {
        guard state.phase == .playing, state.player(playerId) != nil else { return }
        let wasCroc = state.isCroc(playerId)
        let turnsBefore = state.crocOrder.prefix(state.turnIndex).filter { $0 != playerId }.count
        state.players.removeAll { $0.id == playerId }
        state.frogs.removeAll { $0.playerId == playerId }
        state.crocOrder.removeAll { $0 == playerId }
        state.turnIndex = turnsBefore
        if state.players.count < 2 {
            state.phase = .finished
        } else if wasCroc {
            startTurnOrFinish()
        }
    }

    // MARK: Jogadas

    @discardableResult
    mutating func apply(_ move: TagMove, by playerId: String) -> TagTapOutcome {
        switch move {
        case .hop(let padId): return hop(playerId, to: padId)
        case .swim(let point): return swim(playerId, to: point)
        }
    }

    private mutating func swim(_ playerId: String, to point: CGPoint) -> TagTapOutcome {
        guard state.isChasing, state.isCroc(playerId) else { return .notNow }
        state.croc.target = TagRules.clamped(point)
        return .swimming
    }

    private mutating func hop(_ playerId: String, to padId: Int) -> TagTapOutcome {
        if let refusal = state.hopRefusal(playerId, to: padId) { return refusal }
        guard let index = state.frogs.firstIndex(where: { $0.playerId == playerId }) else { return .notNow }
        let frog = state.frogs[index]
        if frog.hop != nil || state.clock < frog.restUntil {
            state.frogs[index].queuedPadId = padId
            return .queued
        }
        state.frogs[index].hop = TagHop(fromPadId: frog.padId, startedAt: state.clock)
        state.frogs[index].padId = padId
        state.frogs[index].queuedPadId = nil
        record(.hop, by: playerId, at: state.pad(frog.padId)?.center ?? .zero)
        return .hopping
    }

    // MARK: Tempo

    mutating func advance(by delta: TimeInterval) {
        var left = max(0, delta)
        while left > 0, state.phase == .playing {
            let step = min(left, Self.maxStep)
            left -= step
            tick(step)
        }
    }

    private mutating func tick(_ delta: TimeInterval) {
        state.glide(by: delta)
        let clock = state.clock
        state.events.removeAll { clock - $0.at > TagEvent.lifetime }
        switch state.stage {
        case .ready:
            if clock >= state.stageEndsAt {
                state.stage = .chase
                state.stageEndsAt = clock + state.rules.turnDuration
                nextCoinAt = clock
            }
        case .chase:
            moveFrogs()
            catchFrogs()
            dropCoin()
            if clock >= state.stageEndsAt { endChase() }
        case .recap:
            finishHops()
            if clock >= state.stageEndsAt { advanceTurn() }
        }
    }

    private mutating func finishHops() {
        for index in state.frogs.indices {
            guard let hop = state.frogs[index].hop, state.clock - hop.startedAt >= TagRules.hopDuration else { continue }
            state.frogs[index].hop = nil
            state.frogs[index].restUntil = state.clock + TagRules.hopRest
        }
    }

    private mutating func moveFrogs() {
        finishHops()
        for index in state.frogs.indices {
            let frog = state.frogs[index]
            if let returnsAt = frog.returnsAt {
                if state.clock >= returnsAt { bringBack(index) }
                continue
            }
            guard frog.hop == nil else { continue }
            if let coin = state.coins.first(where: { $0.padId == frog.padId }) { collect(coin, by: frog) }
            if let next = frog.queuedPadId, state.clock >= frog.restUntil {
                state.frogs[index].queuedPadId = nil
                _ = hop(frog.playerId, to: next)
            }
        }
    }

    private mutating func collect(_ coin: TagCoin, by frog: TagFrog) {
        state.coins.removeAll { $0.id == coin.id }
        state.stats[frog.playerId, default: TagStats()].coins += 1
        score(TagRules.coinPoints, for: frog.playerId)
        record(.coin, by: frog.playerId, at: state.position(of: frog))
    }

    /// Volta na folha livre mais longe do jacaré.
    private mutating func bringBack(_ index: Int) {
        let playerId = state.frogs[index].playerId
        let croc = state.croc.position
        let free = state.pads.filter { !state.isTaken($0.id, except: playerId) }
        guard let pad = free.max(by: { TagRules.distance($0.center, croc) < TagRules.distance($1.center, croc) }) else { return }
        state.frogs[index].padId = pad.id
        state.frogs[index].returnsAt = nil
        state.frogs[index].bubbleUntil = state.clock + TagRules.bubbleDuration
    }

    /// No ar ou com bolha, o sapo está a salvo. Um sapo por vez.
    private mutating func catchFrogs() {
        guard !state.crocIsGiggling else { return }
        let croc = state.croc
        guard let index = state.frogs.firstIndex(where: { frog in
            !frog.isCaught && frog.hop == nil && !state.hasBubble(frog)
                && TagRules.distance(state.position(of: frog), croc.position) <= TagRules.catchDistance
        }) else { return }
        let frog = state.frogs[index]
        state.frogs[index].returnsAt = state.clock + TagRules.returnDelay
        state.frogs[index].queuedPadId = nil
        state.frogs[index].timesCaught += 1
        state.croc.gigglesUntil = state.clock + TagRules.giggleDuration
        state.croc.target = nil
        state.stats[croc.playerId, default: TagStats()].catches += 1
        score(TagRules.catchPoints, for: croc.playerId)
        record(.caught, by: croc.playerId, frog: frog.playerId, at: state.position(of: frog))
    }

    private mutating func dropCoin() {
        guard state.clock >= nextCoinAt else { return }
        nextCoinAt = state.clock + TagRules.coinInterval
        guard state.coins.count < TagRules.maxCoins else { return }
        let free = state.pads.filter { pad in
            !state.isTaken(pad.id, except: "") && !state.coins.contains { $0.padId == pad.id }
        }
        guard let pad = free.randomElement(using: &rng) else { return }
        state.coins.append(TagCoin(id: newId(), padId: pad.id, bornAt: state.clock))
    }

    // MARK: Apoio

    private mutating func newId() -> Int {
        nextId += 1
        return nextId
    }

    private mutating func score(_ points: Int, for playerId: String) {
        guard let index = state.players.firstIndex(where: { $0.id == playerId }) else { return }
        state.players[index].score += points
    }

    private mutating func record(_ kind: TagEvent.Kind, by playerId: String, frog: String? = nil, at position: CGPoint) {
        state.events.append(TagEvent(id: newId(), kind: kind, playerId: playerId, frogId: frog, position: position, at: state.clock))
    }

    /// 12 folhas em 4 × 3, um pouco fora do lugar. A folga garante que toda
    /// folha alcança as vizinhas de lado, de cima e de baixo.
    static func makePads<G: RandomNumberGenerator>(using rng: inout G) -> [TagPad] {
        let columns = 4
        let rows = 3
        let cell = CGSize(width: TagRules.pondSize.width / CGFloat(columns), height: TagRules.pondSize.height / CGFloat(rows))
        let jitter: CGFloat = 0.04
        return (0..<columns * rows).map { id in
            TagPad(id: id, center: CGPoint(
                x: (CGFloat(id % columns) + 0.5) * cell.width + CGFloat.random(in: -jitter...jitter, using: &rng),
                y: (CGFloat(id / columns) + 0.5) * cell.height + CGFloat.random(in: -jitter...jitter, using: &rng)
            ))
        }
    }
}

#if DEBUG
extension TagGame {
    /// Testes: monta uma situação exata.
    mutating func arrange(_ change: (inout TagState) -> Void) { change(&state) }
}
#endif
