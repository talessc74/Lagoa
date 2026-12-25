import Foundation
import Observation

/// Resultado de um toque numa folha.
enum HideSeekTapOutcome: Equatable {
    /// O vaga-lume se escondeu.
    case hidden
    /// O sapo saiu pulando.
    case hopping
    /// Cliente: pedido enviado ao host.
    case requested
    /// Longe demais: só dá para pular nas folhas vizinhas.
    case tooFar
    /// Ainda no ar, ou esperando o host.
    case busy
    /// Agora não é hora de este jogador tocar.
    case notNow
}

/// Regras do Esconde-esconde de Vaga-lume.
///
/// Um jogador é o vaga-lume e escolhe uma folha. Os sapos pulam ao mesmo tempo,
/// de folha em folha, e cada um vê um brilho mais forte quanto mais perto está.
/// Quem pousar primeiro na folha certa ganha a rodada, com mais pontos quanto menos
/// saltos deu; se o tempo acabar, quem pontua é o vaga-lume. Depois, a vez de se esconder passa para o próximo.
/// Com um jogador só, quem esconde é o computador.
///
/// Roda em modo autoridade (host ou treino) ou espelho (cliente). O espelho de
/// quem procura nunca recebe o esconderijo, só o próprio brilho.
@MainActor
@Observable
final class HideSeekEngine: Identifiable {
    static let hopDuration: TimeInterval = MemoryEngine.hopDuration
    /// Tempo para o vaga-lume escolher; depois disso, o jogo escolhe por ele.
    static let hideTime: TimeInterval = 20
    /// O computador se esconde depressa.
    static let computerHideTime: TimeInterval = 1.5
    static let seekTime: TimeInterval = 45
    static let revealTime: TimeInterval = 3.5
    /// Rodadas do treino.
    static let practiceRounds = 5
    /// Cliente: tempo máximo esperando o host responder.
    static let requestTimeout: TimeInterval = 1.0

    let id = UUID()
    let isMirror: Bool
    private(set) var difficulty: Difficulty

    /// Cliente: pede ao host esta jogada.
    @ObservationIgnored var onMove: ((HideSeekMove) -> Void)?
    /// Host: algo mudou (hora de mandar as fotos).
    @ObservationIgnored var onChange: (() -> Void)?

    private(set) var phase: GamePhase = .lobby
    private(set) var stage: HideSeekStage = .hiding
    private(set) var players: [PlayerState]
    /// `nil`: quem esconde é o computador.
    private(set) var hiderId: String?
    private(set) var round = 0
    private(set) var roundCount = 0
    private(set) var timeLeft: TimeInterval = 0
    private(set) var frogs: [String: HideSeekFrog] = [:]
    /// Folhas onde alguém já procurou nesta rodada.
    private(set) var searched: Set<Int> = []
    private(set) var lastResult: HideSeekResult?
    /// Quantas vezes cada um achou o vaga-lume.
    private(set) var finds: [String: Int] = [:]

    /// O segredo. Fora do motor, só sai por `hiddenLeaf(for:)`.
    private var secretLeaf: Int?
    /// Cliente: o brilho que o host calculou para este aparelho.
    private var hostGlow: HideSeekGlow?

    /// Quem se esconde em cada rodada (`nil` = computador).
    @ObservationIgnored private var turns: [String?] = []
    /// Quem começa se escondendo (gira a cada "Jogar de novo").
    @ObservationIgnored private var firstHider = 0
    @ObservationIgnored private var hopEnds: [String: TimeInterval] = [:]
    @ObservationIgnored private var nextSerial = 0
    @ObservationIgnored private var previousLeaf: Int?
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var clock: TimeInterval = 0
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var pendingRequestAt: TimeInterval?

    init(
        players: [PlayerState],
        difficulty: Difficulty = .breeze,
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.difficulty = difficulty
        self.isMirror = isMirror
        self.rng = SeededGenerator(seed: seed)
    }

    // MARK: Estado derivado

    var board: HideSeekBoard { HideSeekBoard(difficulty: difficulty) }
    var secondsLeft: Int { Int(timeLeft.rounded(.up)) }
    var hider: PlayerState? { hiderId.flatMap(player) }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    /// Onde o vaga-lume está, só para quem pode saber.
    func hiddenLeaf(for playerId: String) -> Int? {
        stage == .reveal || playerId == hiderId ? secretLeaf : nil
    }

    /// Dica de quente e frio na folha onde este sapo está.
    func glow(for playerId: String) -> HideSeekGlow? {
        if isMirror { return hostGlow }
        guard stage == .seeking, let secretLeaf, let leaf = frogs[playerId]?.leaf else { return nil }
        return HideSeekGlow(distance: board.distance(from: leaf, to: secretLeaf))
    }

    /// Saltos que este sapo já deu na rodada, contando o que está no ar.
    func hops(of playerId: String) -> Int { frogs[playerId]?.hopSerial ?? 0 }

    /// Pontos se este sapo achar o vaga-lume no salto que está no ar ou no próximo.
    func prize(for playerId: String) -> Int {
        let isHopping = frogs[playerId]?.hopTo != nil
        return HideSeekScoring.find(hops: hops(of: playerId) + (isHopping ? 0 : 1))
    }

    /// Por que este jogador não pode tocar nesta folha agora (`nil`: pode).
    func refusal(_ leaf: Int, by playerId: String) -> HideSeekTapOutcome? {
        guard phase == .playing, board.contains(leaf) else { return .notNow }
        if pendingRequestAt != nil { return .busy }
        switch stage {
        case .hiding:
            return playerId == hiderId ? nil : .notNow
        case .seeking:
            guard let frog = frogs[playerId] else { return .notNow }
            if frog.hopTo != nil { return .busy }
            return board.canHop(from: frog.leaf, to: leaf) ? nil : .tooFar
        case .reveal:
            return .notNow
        }
    }

    // MARK: Partida

    func setPlayers(_ newPlayers: [PlayerState]) {
        players = newPlayers.map { PlayerState(id: $0.id, name: $0.name, colorHex: $0.colorHex) }
    }

    func setDifficulty(_ newDifficulty: Difficulty) {
        difficulty = newDifficulty
    }

    func start() {
        guard !isMirror, !players.isEmpty else { return }
        for index in players.indices { players[index].score = 0 }
        finds = [:]
        lastResult = nil
        previousLeaf = nil
        turns = makeTurns()
        roundCount = turns.count
        round = 0
        phase = .playing
        beginNextRound()
    }

    /// Todos se escondem o mesmo número de vezes. Em dupla, duas vezes cada.
    private func makeTurns() -> [String?] {
        guard players.count > 1 else { return Array(repeating: nil, count: Self.practiceRounds) }
        let first = firstHider % players.count
        firstHider += 1
        let order = Array(players[first...]) + Array(players[..<first])
        let lap: [String?] = order.map { $0.id }
        return players.count == 2 ? lap + lap : lap
    }

    private func beginNextRound() {
        hopEnds = [:]
        frogs = [:]
        searched = []
        secretLeaf = nil
        guard round < turns.count else {
            phase = .finished
            hiderId = nil
            timeLeft = 0
            changed()
            return
        }
        hiderId = turns[round]
        round += 1
        for player in players where player.id != hiderId { frogs[player.id] = HideSeekFrog() }
        stage = .hiding
        timeLeft = hiderId == nil ? Self.computerHideTime : Self.hideTime
        changed()
    }

    private func hide(in leaf: Int) {
        secretLeaf = leaf
        stage = .seeking
        timeLeft = Self.seekTime
        changed()
    }

    /// Esconderijo sorteado: longe da margem e diferente do anterior.
    private func randomLeaf() -> Int {
        let options = (0..<board.leafCount).filter { board.column(of: $0) > 0 && $0 != previousLeaf }
        return options.randomElement(using: &rng) ?? board.leafCount - 1
    }

    private func endRound(finderId: String?) {
        guard let secretLeaf else { return }
        nextSerial += 1
        let result = HideSeekResult(
            serial: nextSerial, hiderId: hiderId, finderId: finderId, leaf: secretLeaf,
            hops: finderId.map(hops)
        )
        if let winner = finderId ?? hiderId, let index = players.firstIndex(where: { $0.id == winner }) {
            players[index].score += result.points
        }
        if let finderId { finds[finderId, default: 0] += 1 }
        lastResult = result
        previousLeaf = secretLeaf
        hopEnds = [:]
        for id in frogs.keys { frogs[id]?.hopTo = nil }
        stage = .reveal
        timeLeft = Self.revealTime
        changed()
    }

    /// Jogador saiu da sala. Se era o vaga-lume, a rodada é pulada, sem ponto.
    func removePlayer(_ playerId: String) {
        guard !isMirror, let index = players.firstIndex(where: { $0.id == playerId }) else { return }
        players.remove(at: index)
        frogs[playerId] = nil
        hopEnds[playerId] = nil
        guard phase == .playing else {
            changed()
            return
        }
        let wasHider = hiderId == playerId
        turns = Array(turns.prefix(round)) + Array(turns.dropFirst(round)).filter { $0 != playerId }
        if players.count < 2, turns.contains(where: { $0 != nil }) {
            // Sobrou um só: não dá mais para brincar de esconder.
            turns = Array(turns.prefix(round))
            beginNextRound()
        } else if wasHider, stage != .reveal {
            // A rodada pulada não conta.
            turns.remove(at: round - 1)
            round -= 1
            roundCount = turns.count
            beginNextRound()
        } else {
            roundCount = turns.count
            changed()
        }
    }

    // MARK: Toques

    /// Toque do jogador numa folha: esconde o vaga-lume ou pula, conforme a hora.
    @discardableResult
    func tap(_ leaf: Int, by playerId: String) -> HideSeekTapOutcome {
        if let refusal = refusal(leaf, by: playerId) { return refusal }
        let isHiding = stage == .hiding
        if isMirror {
            pendingRequestAt = clock
            onMove?(isHiding ? .hide(leaf: leaf) : .hop(leaf: leaf))
            return .requested
        }
        if isHiding {
            hide(in: leaf)
            return .hidden
        }
        frogs[playerId]?.hopTo = leaf
        frogs[playerId]?.hopSerial += 1
        hopEnds[playerId] = clock + Self.hopDuration
        changed()
        return .hopping
    }

    /// Host: jogada vinda de um cliente. Um pedido atrasado (de outra hora do
    /// jogo) não vira outra coisa: esconder só vale escondendo, pular só procurando.
    @discardableResult
    func remote(_ move: HideSeekMove, from playerId: String) -> HideSeekTapOutcome {
        guard !isMirror else { return .notNow }
        switch move {
        case .hide(let leaf):
            return stage == .hiding ? tap(leaf, by: playerId) : .notNow
        case .hop(let leaf):
            return stage == .seeking ? tap(leaf, by: playerId) : .notNow
        }
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        clock += delta
        guard phase == .playing else { return }
        timeLeft = max(0, timeLeft - delta)
        if isMirror {
            // O espelho só acompanha o relógio; quem decide é o host.
            if let sent = pendingRequestAt, clock - sent > Self.requestTimeout { pendingRequestAt = nil }
            return
        }
        if stage == .seeking { landFrogs() }
        guard timeLeft <= 0 else { return }
        switch stage {
        case .hiding: hide(in: randomLeaf())
        case .seeking: endRound(finderId: nil)
        case .reveal: beginNextRound()
        }
    }

    /// Pousa quem já chegou, na ordem de chegada: o primeiro na folha certa ganha.
    private func landFrogs() {
        let order = players.map(\.id)
        let due = hopEnds.filter { $0.value <= clock }.sorted { a, b in
            a.value != b.value
                ? a.value < b.value
                : (order.firstIndex(of: a.key) ?? 0) < (order.firstIndex(of: b.key) ?? 0)
        }
        guard !due.isEmpty else { return }
        for (playerId, _) in due {
            hopEnds[playerId] = nil
            guard let leaf = frogs[playerId]?.hopTo else { continue }
            frogs[playerId]?.leaf = leaf
            frogs[playerId]?.hopTo = nil
            if leaf == secretLeaf {
                endRound(finderId: playerId)
                return
            }
            searched.insert(leaf)
        }
        changed()
    }

    private func changed() {
        onChange?()
    }

    // MARK: Rede

    /// Foto para este jogador: o esconderijo só vai se ele puder saber.
    func snapshot(for playerId: String, matchId: Int, sequence: Int) -> HideSeekSnapshot {
        HideSeekSnapshot(
            matchId: matchId, sequence: sequence, phase: phase, stage: stage, players: players,
            hiderId: hiderId, round: round, roundCount: roundCount, timeLeft: timeLeft, frogs: frogs,
            searched: searched.sorted(), glow: glow(for: playerId), hiddenLeaf: hiddenLeaf(for: playerId),
            lastResult: lastResult, finds: finds, difficulty: difficulty
        )
    }

    /// Cliente: troca o estado pela foto do host. `playerId` é o deste aparelho.
    func apply(_ snapshot: HideSeekSnapshot, for playerId: String) {
        guard isMirror else { return }
        if snapshot.stage != stage || snapshot.round != round || snapshot.frogs[playerId] != frogs[playerId] {
            pendingRequestAt = nil
        }
        phase = snapshot.phase
        stage = snapshot.stage
        players = snapshot.players
        hiderId = snapshot.hiderId
        round = snapshot.round
        roundCount = snapshot.roundCount
        timeLeft = snapshot.timeLeft
        frogs = snapshot.frogs
        searched = Set(snapshot.searched)
        hostGlow = snapshot.glow
        secretLeaf = snapshot.hiddenLeaf
        lastResult = snapshot.lastResult
        finds = snapshot.finds
        difficulty = snapshot.difficulty
    }
}
