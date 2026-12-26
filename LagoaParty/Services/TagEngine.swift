import Foundation
import Observation

/// Pega-pega do Jacaré neste aparelho.
///
/// - **host**: roda o `TagGame`, aplica os pedidos dos clientes e avisa a cada
///   quadro (`onTick`) para o MatchController transmitir;
/// - **treino**: igual, com sapos do computador (`TagBot`) completando a lagoa;
/// - **espelho** (cliente): mostra a foto do host e só pede jogadas.
@MainActor
@Observable
final class TagEngine: Identifiable {
    enum Mode: Equatable {
        case host
        case practice
        case mirror
    }

    static let botIds = ["computador-1", "computador-2"]
    private static let botNames = ["Pingo", "Juca"]
    /// Arrastar o dedo manda no máximo um pedido de nado por este intervalo.
    static let swimInterval: TimeInterval = 0.1

    let id = UUID()
    let mode: Mode
    let localPlayerId: String
    private(set) var state: TagState
    private(set) var isPaused = false

    /// Host: passou um quadro.
    @ObservationIgnored var onTick: ((TimeInterval) -> Void)?
    /// Cliente: mandar esta jogada para o host.
    @ObservationIgnored var onMove: ((TagMove) -> Void)?

    @ObservationIgnored private var game: TagGame?
    @ObservationIgnored private var bots: [TagBot] = []
    @ObservationIgnored private var rng: SeededGenerator
    /// Quem começa de jacaré gira a cada partida.
    @ObservationIgnored private var nextFirstCroc = 0
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var lastSwimAt: TimeInterval?

    /// Há jacaré e sapo na sala?
    static func canStart(playerCount: Int) -> Bool { playerCount >= 2 }

    /// Host ou treino. No treino, o computador começa de jacaré.
    init(
        players: [PlayerState], localPlayerId: String, difficulty: Difficulty, duration: Int, mode: Mode,
        seed: UInt64 = .random(in: 0...UInt64.max)
    ) {
        precondition(mode != .mirror)
        self.mode = mode
        self.localPlayerId = localPlayerId
        rng = SeededGenerator(seed: seed)
        if mode == .practice { nextFirstCroc = 1 }
        let game = Self.makeGame(players: players, difficulty: difficulty, duration: duration, mode: mode, firstCroc: nextFirstCroc, seed: rng.next())
        self.game = game
        state = game.state
        nextFirstCroc += 1
        bots = Self.makeBots(mode: mode, difficulty: difficulty)
    }

    /// Cliente: começa com a primeira foto do host.
    init(mirroring snapshot: TagSnapshot, localPlayerId: String) {
        mode = .mirror
        self.localPlayerId = localPlayerId
        rng = SeededGenerator(seed: 1)
        state = snapshot.state
    }

    /// Outra partida, com placar zerado.
    func restart(players: [PlayerState], difficulty: Difficulty, duration: Int) {
        guard mode != .mirror else { return }
        let game = Self.makeGame(players: players, difficulty: difficulty, duration: duration, mode: mode, firstCroc: nextFirstCroc, seed: rng.next())
        nextFirstCroc += 1
        self.game = game
        bots = Self.makeBots(mode: mode, difficulty: difficulty)
        isPaused = false
        state = game.state
    }

    private static func makeGame(
        players: [PlayerState], difficulty: Difficulty, duration: Int, mode: Mode, firstCroc: Int, seed: UInt64
    ) -> TagGame {
        let roster = mode == .practice ? withBots(players) : players
        return TagGame(players: roster, difficulty: difficulty, duration: duration, firstCroc: firstCroc, seed: seed)
    }

    private static func makeBots(mode: Mode, difficulty: Difficulty) -> [TagBot] {
        mode == .practice ? botIds.map { TagBot(playerId: $0, difficulty: difficulty) } : []
    }

    private static func withBots(_ players: [PlayerState]) -> [PlayerState] {
        let local = Array(players.prefix(1))
        let colors = FrogColor.allCases.map(\.hex).filter { $0 != local.first?.colorHex }
        return local + botIds.indices.map { PlayerState(id: botIds[$0], name: botNames[$0], colorHex: colors[$0]) }
    }

    // MARK: Estado para a tela

    var isLocalCroc: Bool { state.isCroc(localPlayerId) }
    var isWatching: Bool { state.player(localPlayerId) == nil }

    // MARK: Jogadas deste aparelho

    /// Sapo: toque numa folha. Toque na água não faz nada.
    @discardableResult
    func tap(at point: CGPoint) -> TagTapOutcome {
        guard !isPaused, !isLocalCroc, let pad = state.pad(near: point) else { return .notNow }
        return perform(.hop(padId: pad.id))
    }

    /// Jacaré: nada até o dedo. `ended` = levantou o dedo (este sempre vai).
    @discardableResult
    func steer(to point: CGPoint, ended: Bool) -> TagTapOutcome {
        guard !isPaused, isLocalCroc, state.isChasing else { return .notNow }
        if mode == .mirror {
            let target = TagRules.clamped(point)
            if !ended, let last = lastSwimAt, (0..<Self.swimInterval).contains(state.clock - last) { return .swimming }
            lastSwimAt = state.clock
            // Já começa a nadar aqui; a próxima foto do host corrige.
            state.croc.target = target
        }
        return perform(.swim(to: point))
    }

    private func perform(_ move: TagMove) -> TagTapOutcome {
        if mode == .mirror {
            if case .hop(let padId) = move, let refusal = state.hopRefusal(localPlayerId, to: padId) { return refusal }
            onMove?(move)
            return .requested
        }
        guard var game else { return .notNow }
        let outcome = game.apply(move, by: localPlayerId)
        self.game = game
        state = game.state
        return outcome
    }

    /// Só o treino pausa: na sala, os outros continuam jogando.
    func setPaused(_ paused: Bool) {
        isPaused = paused && mode == .practice
    }

    // MARK: Host

    /// Jogada de um cliente. O MatchController já conferiu de quem ela é.
    func remote(_ move: TagMove, from playerId: String) {
        guard mode == .host, playerId != localPlayerId else { return }
        game?.apply(move, by: playerId)
    }

    /// Quem saiu some da lagoa. Quem chegou entra na próxima partida.
    func rosterChanged(_ roster: [PlayerState]) {
        guard mode == .host, var game else { return }
        let present = Set(roster.map(\.id))
        for player in game.state.players where !present.contains(player.id) {
            game.removePlayer(player.id)
        }
        self.game = game
        state = game.state
    }

    // MARK: Cliente

    func apply(_ snapshot: TagSnapshot) {
        guard mode == .mirror else { return }
        var next = snapshot.state
        if state.phase == .playing, next.phase == .playing, next.stage == state.stage, next.turnIndex == state.turnIndex {
            let ahead = MirrorClock.follow(host: next.clock, from: state.clock) - next.clock
            if ahead > 0 {
                // O jacaré também nada este pedacinho, para não dar um passo atrás.
                next.glide(by: min(ahead, max(0, next.stageEndsAt - next.clock)))
            } else {
                next.clock += ahead
            }
        }
        state = next
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow, !isPaused else { return }
        advance(by: min(max(0, now - last), 0.25))
        onTick?(now)
    }

    func advance(by delta: TimeInterval) {
        guard state.phase == .playing else { return }
        guard var game else {
            // Cliente: não passa do fim da etapa; quem vira a página é o host.
            state.glide(by: min(delta, max(0, state.stageEndsAt - state.clock)))
            return
        }
        for index in bots.indices {
            if let move = bots[index].move(in: game.state, using: &rng) {
                game.apply(move, by: bots[index].playerId)
            }
        }
        game.advance(by: delta)
        self.game = game
        state = game.state
    }
}
