import Foundation
import Observation

/// Resultado de um toque na lagoa do adversário.
enum BattleTapOutcome: Equatable {
    case shot(ShotResult)
    /// Cliente: pedido enviado ao host.
    case requested
    case refused(BattleShotRefusal)
}

/// Batalha dos Sapos (regras em `Design/BatalhaDosSapos.md`).
///
/// Três jeitos de rodar:
/// - **host**: guarda a partida inteira (`BattleGame`), aplica os pedidos dos
///   clientes e avisa (`onChange`) para o MatchController mandar a cada
///   aparelho só a parte que ele pode ver;
/// - **treino**: igual ao host, mas o adversário é o computador (`BattleBot`);
/// - **espelho** (cliente): só mostra a foto que o host mandou e pede jogadas.
@MainActor
@Observable
final class BattleEngine: Identifiable {
    enum Mode: Equatable {
        case host
        case practice
        case mirror
    }

    static let botPlayerId = "computador"
    /// O computador "pensa" um pouco antes de pular, para dar tempo de ver.
    static let botDelay: Duration = .milliseconds(1100)
    /// Cliente: tempo esperando o host responder a um pulo antes de liberar de novo.
    static let requestTimeout: TimeInterval = 1.5

    let id = UUID()
    let mode: Mode
    let localPlayerId: String

    /// O que a tela mostra (no host e no treino, calculado para o jogador local).
    private(set) var snapshot: BattleSnapshot
    /// Esconderijo sendo montado antes de tocar em Pronto.
    private(set) var draft: Set<GridPoint> = []
    /// Cliente: esperando o host responder a um pulo ou ao Pronto.
    private(set) var isWaitingHost = false

    /// Host: algo mudou (hora de mandar as fotos).
    @ObservationIgnored var onChange: (() -> Void)?
    /// Cliente: mandar esta jogada para o host.
    @ObservationIgnored var onMove: ((BattleMove) -> Void)?

    @ObservationIgnored private(set) var game: BattleGame?
    @ObservationIgnored private var players: [PlayerState]
    @ObservationIgnored private var difficulty: Difficulty
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var botTask: Task<Void, Never>?
    @ObservationIgnored private var requestedAt: Date?

    /// Host ou treino. Jogam os dois primeiros da lista; os outros assistem.
    init(
        players: [PlayerState],
        localPlayerId: String,
        difficulty: Difficulty,
        mode: Mode,
        seed: UInt64 = .random(in: 0...UInt64.max)
    ) {
        precondition(mode != .mirror)
        var roster = players
        if mode == .practice {
            roster = Array(players.prefix(1)) + [Self.botPlayer(avoiding: players.first?.colorHex)]
        }
        self.mode = mode
        self.localPlayerId = localPlayerId
        self.players = roster
        self.difficulty = difficulty
        self.rng = SeededGenerator(seed: seed)
        let rules = BattleRules(difficulty: difficulty)
        let game = BattleGame(rules: rules, playerIds: Array(roster.prefix(2).map(\.id)))
        self.game = game
        self.snapshot = game.view(for: localPlayerId, players: roster, matchId: 0, sequence: 0)
        afterChange()
    }

    /// Cliente: começa com a primeira foto do host.
    init(mirroring snapshot: BattleSnapshot, localPlayerId: String) {
        self.mode = .mirror
        self.localPlayerId = localPlayerId
        self.snapshot = snapshot
        self.players = snapshot.players
        self.difficulty = .breeze
        self.rng = SeededGenerator(seed: 1)
    }

    /// Há dois jogadores na sala para jogar?
    static func canStart(playerCount: Int) -> Bool { playerCount >= 2 }

    var rules: BattleRules { snapshot.rules }

    // MARK: Esconder os sapinhos

    var canEditDraft: Bool {
        snapshot.phase == .placing && !snapshot.meReady && !snapshot.isSpectator && !isWaitingHost
    }

    func toggleDraft(_ point: GridPoint) {
        guard canEditDraft else { return }
        if draft.contains(point) {
            draft.remove(point)
        } else if rules.canPlace(point, among: draft) {
            draft.insert(point)
        }
    }

    func shuffleDraft() {
        guard canEditDraft else { return }
        draft = rules.completedLayout(using: &rng)
    }

    func clearDraft() {
        guard canEditDraft else { return }
        draft = []
    }

    /// Toca em Pronto: os sapinhos ficam escondidos e não mudam mais.
    func confirmDraft() {
        guard canEditDraft, rules.isValidLayout(draft) else { return }
        switch mode {
        case .mirror:
            isWaitingHost = true
            requestedAt = Date()
            onMove?(.place(Array(draft).sorted()))
        case .host, .practice:
            guard game?.place(draft, for: localPlayerId) == true else { return }
            afterChange()
        }
    }

    // MARK: Pular

    func canShoot(_ point: GridPoint) -> BattleShotRefusal? {
        guard snapshot.phase == .playing else { return .notPlaying }
        guard snapshot.isMyTurn, !isWaitingHost else { return .notYourTurn }
        guard rules.contains(point) else { return .outside }
        if snapshot.shots(by: snapshot.meId).contains(where: { $0.at == point }) { return .alreadyTried }
        return nil
    }

    @discardableResult
    func shoot(_ point: GridPoint) -> BattleTapOutcome {
        releaseStaleRequest()
        if let refusal = canShoot(point) { return .refused(refusal) }
        switch mode {
        case .mirror:
            isWaitingHost = true
            requestedAt = Date()
            onMove?(.shoot(point))
            return .requested
        case .host, .practice:
            guard var game else { return .refused(.notPlaying) }
            let result = game.shoot(by: localPlayerId, at: point)
            self.game = game
            afterChange()
            switch result {
            case .success(let shot): return .shot(shot.result)
            case .failure(let refusal): return .refused(refusal)
            }
        }
    }

    // MARK: Host

    /// Jogada que chegou de um cliente. O MatchController já conferiu que o
    /// pedido veio do aparelho deste jogador.
    func remote(_ move: BattleMove, from playerId: String) {
        guard mode == .host, var game, playerId != localPlayerId else { return }
        switch move {
        case .place(let points):
            // Mesmo recusado, manda a foto de volta para o cliente destravar.
            _ = game.place(Set(points), for: playerId)
        case .shoot(let point):
            _ = game.shoot(by: playerId, at: point)
        }
        self.game = game
        afterChange(force: true)
    }

    /// Foto para um aparelho (host).
    func snapshot(for viewerId: String, matchId: Int, sequence: Int) -> BattleSnapshot? {
        game?.view(for: viewerId, players: players, matchId: matchId, sequence: sequence)
    }

    /// Quem está na sala (o host chama quando alguém entra ou sai).
    /// Um dos dois jogadores saiu: o outro ganha.
    func rosterChanged(_ roster: [PlayerState]) {
        guard mode == .host, var game else { return }
        let present = Set(roster.map(\.id))
        for id in game.playerIds where !present.contains(id) {
            game.forfeit(id)
        }
        // Quem joga continua na lista mesmo se saiu (para o nome aparecer no fim).
        let keep = players.filter { game.playerIds.contains($0.id) }
        players = keep + roster.filter { !game.playerIds.contains($0.id) }
        self.game = game
        afterChange(force: true)
    }

    /// Revanche com os mesmos dois (ou os dois primeiros da sala). Quem perdeu começa.
    func rematch(players newPlayers: [PlayerState]? = nil, difficulty newDifficulty: Difficulty? = nil) {
        guard mode != .mirror, let old = game else { return }
        if let newDifficulty { difficulty = newDifficulty }
        if let newPlayers, mode == .host { players = newPlayers }
        var order = Array(players.prefix(2).map(\.id))
        if let winner = old.winner, order.count == 2, Set(order) == Set(old.playerIds) {
            order = [old.opponent(of: winner) ?? order[0], winner]
        }
        guard order.count == 2 else { return }
        botTask?.cancel()
        draft = []
        game = BattleGame(rules: BattleRules(difficulty: difficulty), playerIds: order)
        afterChange(force: true)
    }

    // MARK: Cliente

    func apply(_ newSnapshot: BattleSnapshot) {
        guard mode == .mirror else { return }
        let newRound = newSnapshot.matchId != snapshot.matchId
        guard newRound || newSnapshot.sequence > snapshot.sequence else { return }
        if newRound || newSnapshot.phase != .placing { draft = [] }
        // O host respondeu: liberou a vez, aceitou o Pronto ou recusou.
        isWaitingHost = false
        requestedAt = nil
        snapshot = newSnapshot
        players = newSnapshot.players
        if newSnapshot.meReady, newSnapshot.phase == .placing {
            draft = Set(newSnapshot.myFrogs)
        }
    }

    /// O host não respondeu a tempo: deixa tentar de novo.
    private func releaseStaleRequest() {
        guard let requestedAt, Date().timeIntervalSince(requestedAt) > Self.requestTimeout else { return }
        isWaitingHost = false
        self.requestedAt = nil
    }

    func stop() {
        botTask?.cancel()
        botTask = nil
    }

    // MARK: Internos

    private func afterChange(force: Bool = false) {
        guard let game else { return }
        let next = game.view(for: localPlayerId, players: players, matchId: snapshot.matchId, sequence: snapshot.sequence + 1)
        if force || next != snapshot { snapshot = next }
        if mode == .host { onChange?() }
        if mode == .practice { botActIfNeeded() }
    }

    private func botActIfNeeded() {
        guard mode == .practice, var game else { return }
        let bot = Self.botPlayerId
        if game.phase == .placing, !game.isReady(bot) {
            game.place(game.rules.completedLayout(using: &rng), for: bot)
            self.game = game
            afterChange()
            return
        }
        guard game.phase == .playing, game.turn == bot, botTask == nil else { return }
        botTask = Task { [weak self] in
            try? await Task.sleep(for: Self.botDelay)
            guard let self, !Task.isCancelled else { return }
            self.botTask = nil
            self.botShoot()
        }
    }

    private func botShoot() {
        guard var game, game.phase == .playing, game.turn == Self.botPlayerId else { return }
        let brain = BattleBot(rules: game.rules, difficulty: difficulty)
        guard let target = brain.nextShot(after: game.shots(by: Self.botPlayerId), using: &rng) else { return }
        _ = game.shoot(by: Self.botPlayerId, at: target)
        self.game = game
        afterChange()
    }

    private static func botPlayer(avoiding hex: String?) -> PlayerState {
        let color = FrogColor.allCases.first { $0.hex != hex && $0 != .esmeralda } ?? .ciano
        return PlayerState(id: botPlayerId, name: "Computador", colorHex: color.hex)
    }
}
