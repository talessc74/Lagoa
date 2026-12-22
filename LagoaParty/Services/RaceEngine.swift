import Foundation
import Observation

enum RaceTapOutcome: Equatable {
    case hopping
    /// Tocou durante o pulo: vale assim que pousar.
    case queued
    /// Cliente: pedido enviado ao host.
    case requested
    case refused(RaceRefusal)
}

/// Corrida da Lagoa (regras em `Design/CorridaDaLagoa.md`).
///
/// Três jeitos de rodar, como na Batalha dos Sapos:
/// - **host**: decide a corrida e avisa (`onChange`) quando é hora de mandar a foto;
/// - **treino**: igual ao host, contra três sapos do computador;
/// - **espelho** (cliente): desenha a última foto do host e pede pulos.
@MainActor
@Observable
final class RaceEngine: Identifiable {
    enum Mode: Equatable {
        case host
        case practice
        case mirror
    }

    /// Mesmo sem novidade, o host manda uma foto neste intervalo para acertar os relógios.
    static let syncInterval: TimeInterval = 0.5
    /// Um toque adiantado (no meio do pulo) vale por este tempo.
    static let queueLifetime: TimeInterval = 0.7
    /// Cliente: espera a resposta do host antes de deixar pedir de novo.
    static let requestTimeout: TimeInterval = 0.6
    /// Folga no alcance para pedidos que vieram pela rede.
    static let remoteTolerance = 0.12
    /// Diferença de relógio que o espelho corrige aos poucos, sem tranco.
    static let maxClockSlew: TimeInterval = 0.15

    static let botNames = ["Pipoca", "Bolota", "Pingo"]

    let id = UUID()
    let mode: Mode
    let localPlayerId: String

    /// Só muda quando acontece alguma coisa; o relógio fica à parte.
    private(set) var game: RaceGame
    private(set) var players: [PlayerState]
    /// Negativo durante a contagem "3, 2, 1".
    @ObservationIgnored private(set) var clock: TimeInterval = -RaceRules.countdown

    /// Host: mandar a foto para todos.
    @ObservationIgnored var onChange: (() -> Void)?
    /// Cliente: pedir este pulo ao host.
    @ObservationIgnored var onJumpRequest: ((RaceSpot) -> Void)?

    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var bot: RaceBot
    @ObservationIgnored private var botActsAt: [String: TimeInterval] = [:]
    @ObservationIgnored private var queued: (target: RaceSpot, expires: TimeInterval)?
    @ObservationIgnored private var requestExpires: TimeInterval?
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var lastSentAt: TimeInterval?
    @ObservationIgnored private var matchId = 0
    @ObservationIgnored private var sequence = -1

    /// Host ou treino.
    init(
        players: [PlayerState], localPlayerId: String, difficulty: Difficulty, mode: Mode,
        seed: UInt64 = .random(in: 0...UInt64.max)
    ) {
        precondition(mode != .mirror)
        self.mode = mode
        self.localPlayerId = localPlayerId
        self.players = players
        self.bot = RaceBot(difficulty: difficulty)
        self.rng = SeededGenerator(seed: seed)
        self.game = RaceGame(course: RaceCourse(rules: RaceRules(difficulty: difficulty), columns: []), racers: [])
        start(players: players, difficulty: difficulty)
    }

    /// Cliente: começa com a primeira foto do host.
    init(mirroring snapshot: RaceSnapshot, localPlayerId: String) {
        self.mode = .mirror
        self.localPlayerId = localPlayerId
        self.players = snapshot.players
        self.game = snapshot.game
        self.bot = RaceBot(difficulty: .breeze)
        self.rng = SeededGenerator(seed: 1)
        clock = snapshot.clock
        matchId = snapshot.matchId
        sequence = snapshot.sequence
    }

    static func canStart(playerCount: Int) -> Bool { playerCount >= 2 }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    /// Quem a câmera segue: o jogador deste aparelho ou, para quem assiste, o líder.
    var followedId: String? {
        game.racer(localPlayerId)?.id ?? game.placements.first?.id
    }

    var isSpectator: Bool { game.racer(localPlayerId) == nil }

    // MARK: Rodada

    /// Pista nova e contagem do começo.
    func start(players newPlayers: [PlayerState], difficulty: Difficulty) {
        guard mode != .mirror else { return }
        let people = newPlayers.map { PlayerState(id: $0.id, name: $0.name, colorHex: $0.colorHex) }
        let bots = mode == .practice ? Self.botPlayers(avoiding: people.map(\.colorHex)) : []
        players = people + bots
        bot = RaceBot(difficulty: difficulty)
        let course = RaceCourse(rules: RaceRules(difficulty: difficulty), using: &rng)
        game = RaceGame(course: course, racers: people.map { Racer(id: $0.id) } + bots.map { Racer(id: $0.id, isBot: true) })
        clock = -RaceRules.countdown
        botActsAt = [:]
        queued = nil
        lastSentAt = nil
    }

    /// Treino: corre de novo contra os mesmos sapos.
    func restartPractice(difficulty: Difficulty) {
        guard mode == .practice else { return }
        start(players: players.filter { $0.id == localPlayerId }, difficulty: difficulty)
    }

    /// Host: alguém saiu. Quem chegou agora entra na próxima corrida.
    func rosterChanged(_ roster: [PlayerState]) {
        guard mode == .host else { return }
        let present = Set(roster.map(\.id))
        for racer in game.racers where !present.contains(racer.id) { game.remove(racer.id) }
        // Quem está na sala sem correr assiste e aparece na lista.
        let known = Set(players.map(\.id))
        players = players.filter { present.contains($0.id) } + roster.filter { !known.contains($0.id) }
        send()
    }

    // MARK: Pulos

    @discardableResult
    func tap(_ target: RaceSpot) -> RaceTapOutcome {
        let outcome = attempt(target)
        guard outcome == .refused(.busy), clock >= 0, game.racer(localPlayerId)?.jump != nil || requestExpires != nil else {
            return outcome
        }
        queued = (target, clock + Self.queueLifetime)
        return .queued
    }

    private func attempt(_ target: RaceSpot) -> RaceTapOutcome {
        if mode == .mirror {
            guard requestExpires == nil else { return .refused(.busy) }
            // Mesma regra do host, numa cópia: só pede o que tem chance de valer.
            var copy = game
            if case .failure(let refusal) = copy.jump(localPlayerId, to: target, at: clock) { return .refused(refusal) }
            requestExpires = clock + Self.requestTimeout
            onJumpRequest?(target)
            return .requested
        }
        var next = game
        switch next.jump(localPlayerId, to: target, at: clock) {
        case .failure(let refusal):
            return .refused(refusal)
        case .success:
            game = next
            send()
            return .hopping
        }
    }

    /// Host: pedido vindo de um cliente. O MatchController já conferiu quem pediu.
    func remoteJump(_ target: RaceSpot, by playerId: String) {
        guard mode == .host, playerId != localPlayerId else { return }
        _ = game.jump(playerId, to: target, at: clock, tolerance: Self.remoteTolerance)
        // Mesmo recusado, responde: o cliente destrava com a foto.
        send()
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        defer { lastNow = now }
        guard let last = lastNow else { return }
        advance(by: min(max(0, now - last), 0.25))
    }

    func advance(by delta: TimeInterval) {
        guard !game.isFinished else { return }
        clock += delta
        if mode == .mirror {
            if let expires = requestExpires, clock > expires { requestExpires = nil }
        } else {
            var next = game
            next.advance(to: clock)
            moveBots(in: &next)
            let changed = next != game
            if changed { game = next }
            if changed || clock - (lastSentAt ?? -.infinity) >= Self.syncInterval { send() }
        }
        playQueued()
    }

    private func playQueued() {
        guard let queued else { return }
        guard clock <= queued.expires else {
            self.queued = nil
            return
        }
        switch attempt(queued.target) {
        case .refused: break // ainda no ar, ou a folha está longe: tenta até vencer
        case .hopping, .requested, .queued: self.queued = nil
        }
    }

    private func moveBots(in game: inout RaceGame) {
        guard clock >= 0, !game.isFinished else { return }
        for racer in game.racers where racer.isBot && racer.isIdle {
            guard let actsAt = botActsAt[racer.id] else {
                botActsAt[racer.id] = clock + bot.pause(using: &rng)
                continue
            }
            guard clock >= actsAt else { continue }
            let targets = game.targets(for: racer.id, at: clock)
            guard let target = bot.choose(from: targets, on: game.course, using: &rng) else { continue }
            _ = game.jump(racer.id, to: target, at: clock)
            // A próxima pausa conta a partir do pouso.
            botActsAt[racer.id] = nil
        }
    }

    // MARK: Rede

    private func send() {
        guard mode == .host else { return }
        lastSentAt = clock
        onChange?()
    }

    func snapshot(matchId: Int, sequence: Int) -> RaceSnapshot {
        RaceSnapshot(matchId: matchId, sequence: sequence, clock: clock, players: players, game: game)
    }

    /// Cliente: troca o estado pela foto do host.
    func apply(_ snapshot: RaceSnapshot) {
        guard mode == .mirror else { return }
        let newRound = snapshot.matchId != matchId
        guard newRound || snapshot.sequence > sequence else { return }
        matchId = snapshot.matchId
        sequence = snapshot.sequence
        let gap = snapshot.clock - clock
        clock = newRound || abs(gap) > Self.maxClockSlew ? snapshot.clock : clock + gap * 0.2
        if newRound { queued = nil }
        // Só destrava com novidade: a foto periódica pode ter saído antes do pedido chegar.
        if newRound || snapshot.game != game {
            requestExpires = nil
            game = snapshot.game
        }
        if players != snapshot.players { players = snapshot.players }
    }

    private static func botPlayers(avoiding taken: [String]) -> [PlayerState] {
        let free = FrogColor.allCases.filter { !taken.contains($0.hex) }
        return zip(botNames, free).map { PlayerState(id: "computador-\($0)", name: $0, colorHex: $1.hex) }
    }
}
