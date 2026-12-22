import Foundation
import CoreGraphics
import Observation

/// Resultado de um pedido para lançar a língua.
enum TongueOutcome: Equatable {
    /// A língua saiu (host ou treino).
    case launched
    /// Cliente: pedido enviado ao host.
    case requested
    /// A língua anterior ainda não voltou.
    case busy
    case notPlaying
}

/// Regras da Pesca de Libélulas.
///
/// Libélulas atravessam a lagoa voando. Todos jogam ao mesmo tempo: cada sapo
/// mira e lança a língua. Pegar vale pontos, a dourada vale mais, e pegas
/// seguidas sem errar somam bônus. Quando o tempo acaba, ganha quem tem mais pontos.
///
/// Como o `GameEngine`, roda em modo autoridade (host ou treino) ou espelho
/// (cliente: mostra a foto do host e pede para lançar a língua).
@MainActor
@Observable
final class DragonflyEngine: Identifiable {
    /// Passo máximo da simulação, para a língua não atravessar uma libélula.
    static let maxStep: TimeInterval = 1.0 / 60.0
    /// Cliente: tempo máximo esperando o host responder a um pedido.
    static let requestTimeout: TimeInterval = 0.6

    let id = UUID()
    let isMirror: Bool

    /// Cliente: pede ao host para lançar a língua até este ponto.
    @ObservationIgnored var onTongueRequest: ((CGPoint) -> Void)?
    /// Host: chamado a cada quadro (hora de decidir se manda uma foto).
    @ObservationIgnored var onTick: ((TimeInterval) -> Void)?
    /// Cresce a cada acontecimento (o relógio andar não conta).
    @ObservationIgnored private(set) var revision = 0

    private(set) var phase: GamePhase = .lobby
    private(set) var isPaused = false
    private(set) var clock: TimeInterval = 0
    private(set) var duration: TimeInterval
    private(set) var players: [PlayerState]
    private(set) var dragonflies: [Dragonfly] = []
    /// Línguas no ar, no máximo uma por sapo.
    private(set) var tongues: [FrogTongue] = []
    private(set) var stats: [String: DragonflyStats] = [:]

    @ObservationIgnored private var rules: DragonflyRules
    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var nextSpawnAt: TimeInterval = 0
    @ObservationIgnored private var nextDragonflyId = 0
    @ObservationIgnored private var nextSerial = 0
    @ObservationIgnored private var mirroredMatchId: Int?
    /// Cliente: segundos desde o último pedido sem resposta.
    @ObservationIgnored private var requestAge: TimeInterval?

    init(
        players: [PlayerState],
        settings: MatchSettings = MatchSettings(),
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.duration = TimeInterval(settings.duration)
        self.rules = DragonflyRules(difficulty: settings.difficulty)
        self.rng = SeededGenerator(seed: seed)
        self.isMirror = isMirror
    }

    // MARK: Estado derivado

    /// Segundos inteiros para o cronômetro.
    var secondsRemaining: Int { Int(max(0, duration - clock).rounded(.up)) }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    func tongue(of playerId: String) -> FrogTongue? { tongues.first { $0.playerId == playerId } }

    /// Para quem joga com VoiceOver: onde vai estar, quando a língua chegar, a
    /// libélula mais próxima deste sapo.
    func easiestTarget(for playerId: String) -> CGPoint? {
        guard let player = player(playerId) else { return nil }
        let mouth = DragonflyField.mouth(of: player.position)
        let arrival = clock + FrogTongue.outDuration
        return dragonflies
            .map { $0.position(at: arrival) }
            .filter { (0...1).contains($0.x) }
            .min { PondGeometry.distance($0, mouth) < PondGeometry.distance($1, mouth) }
    }

    // MARK: Rodada

    func setUp(players newPlayers: [PlayerState], settings: MatchSettings) {
        guard !isMirror else { return }
        players = newPlayers
        duration = TimeInterval(settings.duration)
        rules = DragonflyRules(difficulty: settings.difficulty)
    }

    /// Senta os sapos, zera o placar e solta as libélulas.
    func start() {
        guard !isMirror else { return }
        players = players.enumerated().map { index, player in
            PlayerState(
                id: player.id, name: player.name, colorHex: player.colorHex,
                position: DragonflyField.seat(index, of: players.count)
            )
        }
        stats = Dictionary(uniqueKeysWithValues: players.map { ($0.id, DragonflyStats()) })
        dragonflies = []
        tongues = []
        clock = 0
        nextSpawnAt = 0
        isPaused = false
        phase = .playing
        revision += 1
    }

    /// Só quem manda na partida pausa (host ou treino).
    func setPaused(_ paused: Bool) {
        guard !isMirror, phase == .playing, paused != isPaused else { return }
        isPaused = paused
        revision += 1
    }

    /// Jogador saiu da sala. Os outros continuam nos seus lugares.
    func removePlayer(_ playerId: String) {
        guard !isMirror, players.contains(where: { $0.id == playerId }) else { return }
        players.removeAll { $0.id == playerId }
        tongues.removeAll { $0.playerId == playerId }
        revision += 1
    }

    // MARK: Língua

    func canLaunch(_ playerId: String) -> TongueOutcome? {
        guard phase == .playing, !isPaused, player(playerId) != nil else { return .notPlaying }
        guard requestAge == nil, tongue(of: playerId) == nil else { return .busy }
        return nil
    }

    /// Lança a língua do sapo até `target` (ou até onde ela alcança).
    @discardableResult
    func launch(_ playerId: String, at target: CGPoint) -> TongueOutcome {
        if let refusal = canLaunch(playerId) { return refusal }
        guard target.x.isFinite, target.y.isFinite, let player = player(playerId) else { return .notPlaying }
        if isMirror {
            requestAge = 0
            onTongueRequest?(target)
            return .requested
        }
        let mouth = DragonflyField.mouth(of: player.position)
        nextSerial += 1
        tongues.append(FrogTongue(
            serial: nextSerial, playerId: playerId, origin: mouth,
            target: FrogTongue.clampedTarget(target, from: mouth), launchedAt: clock
        ))
        revision += 1
        return .launched
    }

    /// Host: pedido vindo de um cliente.
    func remoteLaunch(_ playerId: String, at target: CGPoint) {
        guard !isMirror else { return }
        launch(playerId, at: target)
    }

    // MARK: Tempo

    func tick(now: TimeInterval) {
        if let lastNow { advance(by: min(max(0, now - lastNow), 0.25)) }
        lastNow = now
        onTick?(now)
    }

    func advance(by delta: TimeInterval) {
        if let age = requestAge { requestAge = age + delta > Self.requestTimeout ? nil : age + delta }
        var left = delta
        while left > 1e-9, phase == .playing, !isPaused {
            let dt = min(left, Self.maxStep)
            left -= dt
            if isMirror {
                clock = min(clock + dt, duration)
                dropFinished()
            } else {
                step(by: dt)
            }
        }
    }

    private func step(by dt: TimeInterval) {
        let before = clock
        clock = min(clock + dt, duration)
        for index in tongues.indices where tongues[index].caught == nil {
            resolve(index, since: before)
        }
        dropFinished()
        spawnIfNeeded()
        if clock >= duration { finish() }
    }

    /// A ponta da língua andou: encostou em alguma libélula? Chegou ao fim sem nada?
    private func resolve(_ index: Int, since before: TimeInterval) {
        let tongue = tongues[index]
        guard before < tongue.turnsAt else { return }
        let start = tongue.tip(at: before)
        let end = tongue.tip(at: min(clock, tongue.turnsAt - 1e-6))
        let nearest = dragonflies
            .map { (dragonfly: $0, distance: Self.distance(from: $0.position(at: clock), toSegment: start, end)) }
            .min { $0.distance < $1.distance }
        if let nearest, nearest.distance <= FrogTongue.stickiness {
            score(nearest.dragonfly, tongueIndex: index)
        } else if clock >= tongue.turnsAt {
            stats[tongue.playerId, default: DragonflyStats()].misses += 1
            if let player = players.firstIndex(where: { $0.id == tongue.playerId }) { players[player].combo = 0 }
            revision += 1
        }
    }

    private func score(_ dragonfly: Dragonfly, tongueIndex: Int) {
        let playerId = tongues[tongueIndex].playerId
        guard let index = players.firstIndex(where: { $0.id == playerId }) else { return }
        let combo = players[index].combo + 1
        let points = DragonflyScoring.points(for: dragonfly.kind, combo: combo)
        players[index].combo = combo
        players[index].score += points
        var mine = stats[playerId] ?? DragonflyStats()
        mine.caught += 1
        if dragonfly.kind == .golden { mine.golden += 1 }
        mine.bestCombo = max(mine.bestCombo, combo)
        stats[playerId] = mine
        tongues[tongueIndex].caught = FrogTongue.Catch(
            dragonflyId: dragonfly.id, kind: dragonfly.kind,
            at: dragonfly.position(at: clock), time: clock, points: points, combo: combo
        )
        dragonflies.removeAll { $0.id == dragonfly.id }
        revision += 1
    }

    /// Libélula que atravessou vai embora; língua que voltou some.
    private func dropFinished() {
        if dragonflies.contains(where: { $0.hasLeft(at: clock) }) { dragonflies.removeAll { $0.hasLeft(at: clock) } }
        if tongues.contains(where: { clock >= $0.endsAt }) { tongues.removeAll { clock >= $0.endsAt } }
    }

    private func spawnIfNeeded() {
        guard clock >= nextSpawnAt, dragonflies.count < rules.maxFlying(players: players.count) else { return }
        nextSpawnAt = clock + DragonflyRules.spawnInterval
        nextDragonflyId += 1
        let golden = nextDragonflyId.isMultiple(of: rules.goldenEvery)
        let sky = DragonflyField.sky
        let sway = CGFloat.random(in: 0.03...0.08, using: &rng)
        // A onda também precisa caber no céu.
        let heights = (sky.lowerBound + sway)...(sky.upperBound - sway)
        let edges = [-DragonflyField.margin, 1 + DragonflyField.margin]
        let fromLeft = Bool.random(using: &rng)
        let crossing = TimeInterval.random(in: rules.crossing, using: &rng)
        dragonflies.append(Dragonfly(
            id: nextDragonflyId,
            kind: golden ? .golden : .common,
            from: CGPoint(x: edges[fromLeft ? 0 : 1], y: .random(in: heights, using: &rng)),
            to: CGPoint(x: edges[fromLeft ? 1 : 0], y: .random(in: heights, using: &rng)),
            departedAt: clock,
            crossing: golden ? crossing * DragonflyRules.goldenHurry : crossing,
            sway: sway,
            waves: .random(in: 1...2.5, using: &rng)
        ))
        revision += 1
    }

    private func finish() {
        phase = .finished
        tongues = []
        revision += 1
    }

    /// Distância de um ponto a um trecho reto, em alturas da lagoa.
    static func distance(from point: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = (b.x - a.x) * PondGeometry.aspect
        let dy = b.y - a.y
        let length = dx * dx + dy * dy
        guard length > 0 else { return PondGeometry.distance(point, a) }
        let along = ((point.x - a.x) * PondGeometry.aspect * dx + (point.y - a.y) * dy) / length
        let t = min(1, max(0, along))
        return PondGeometry.distance(point, CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t))
    }

    // MARK: Rede

    func snapshot(matchId: Int, sequence: Int) -> DragonflySnapshot {
        DragonflySnapshot(
            matchId: matchId, sequence: sequence, phase: phase, isPaused: isPaused, clock: clock,
            duration: duration, players: players, dragonflies: dragonflies, tongues: tongues, stats: stats
        )
    }

    /// Cliente: troca o estado pela foto do host.
    func apply(_ snapshot: DragonflySnapshot, localPlayerId: String) {
        guard isMirror else { return }
        let newRound = snapshot.matchId != mirroredMatchId
        mirroredMatchId = snapshot.matchId
        // O host já lançou a língua pedida.
        if newRound || snapshot.tongues.contains(where: { $0.playerId == localPlayerId }) { requestAge = nil }
        // Diferença pequena de relógio é acertada aos poucos, para o voo não dar trancos.
        let drift = snapshot.clock - clock
        let smooth = !newRound && phase == .playing && snapshot.phase == .playing && !snapshot.isPaused && abs(drift) < 0.25
        clock = smooth ? clock + drift * 0.2 : snapshot.clock
        phase = snapshot.phase
        isPaused = snapshot.isPaused
        duration = snapshot.duration
        players = snapshot.players
        dragonflies = snapshot.dragonflies
        tongues = snapshot.tongues
        stats = snapshot.stats
        revision += 1
    }
}
