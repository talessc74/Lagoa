import Foundation
import CoreGraphics
import Observation

// MARK: - Geometria da lagoa

/// A lagoa tem proporção fixa para que iPad e iPhone vejam a mesma distância
/// entre as folhas. `x` vai de 0 a 1 na largura e `y` de 0 a 1 na altura;
/// raios e distâncias são medidos em "alturas da lagoa".
enum PondGeometry {
    /// Largura / altura da lagoa.
    static let aspect: CGFloat = 4.0 / 3.0

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot((a.x - b.x) * aspect, a.y - b.y)
    }

    /// Ponto a uma distância (em alturas) e ângulo a partir de `origin`.
    static func point(from origin: CGPoint, distance: CGFloat, angle: CGFloat) -> CGPoint {
        CGPoint(x: origin.x + cos(angle) * distance / aspect, y: origin.y + sin(angle) * distance)
    }
}

// MARK: - Configuração e regras

struct GameConfig: Equatable {
    var duration: TimeInterval = 120
    /// Alcance do pulo, de centro a centro, em alturas da lagoa.
    var jumpReach: CGFloat = 0.30
    /// Alcance saindo de uma flor-de-lótus (folha elástica).
    var elasticReach: CGFloat = 0.42
    var jumpDuration: TimeInterval = 0.35
    /// Um pouso até este tempo depois do anterior sobe o combo (som e destaque, sem pontos).
    var comboWindow: TimeInterval = 3.5
    var maxCombo = 10
    var unstableSinkDelay: TimeInterval = 1.2
    var finalStretchSinkDelay: TimeInterval = 0.9
    var splashDuration: TimeInterval = 1.0
    /// Intervalo entre folhas novas surgindo.
    var spawnInterval: TimeInterval = 2.0
    var initialPadCount = 11
    var maxPadCount = 16
    /// Vaga-lumes (+100). Ajuste aqui: quando o primeiro chega, de quanto em
    /// quanto tempo vem outro em cada fase, quantos ao mesmo tempo, a velocidade
    /// do voo (alturas da lagoa por segundo), quanto tempo fica pousado e
    /// quantos pousos faz antes de ir embora.
    var fireflyFirstAt: TimeInterval = 5
    var fireflyIntervalCalm: TimeInterval = 15
    var fireflyIntervalCurrent: TimeInterval = 11
    var fireflyIntervalFinal: TimeInterval = 7
    var fireflyMaxCalm = 1
    var fireflyMaxCurrent = 1
    var fireflyMaxFinal = 2
    var fireflySpeed: CGFloat = 0.32
    var fireflyPerch: TimeInterval = 3.5
    var fireflyHops = 3
    /// Só para folhas que já começam com vaga-lume (montagens de teste).
    var fireflyLifetime: TimeInterval = 8
    /// Deslocamento lateral máximo da correnteza (fração da largura).
    var driftAmplitude: CGFloat = 0.025
    var effectLifetime: TimeInterval = 1.2
    /// Disputa (cada um por si) ou Equipe (placar somado e flor gigante).
    var mode: GameMode = .versus
    /// Multiplica a chance de surgir folha instável.
    var unstableRate: Double = 1.0
    /// Tamanho da flor gigante do modo Equipe.
    var giantRadius: CGFloat = 0.1
    /// Chance de uma folha nova ser a flor gigante (quando não há nenhuma).
    var giantChance: Double = 0.3
}

extension GameConfig {
    /// Duas folhas a mais por sapo além de quatro.
    func initialPadCount(extraFrogs: Int) -> Int { initialPadCount + 2 * extraFrogs }
    func maxPadCount(extraFrogs: Int) -> Int { maxPadCount + 2 * extraFrogs }

    /// Com mais de quatro sapos, os vaga-lumes vêm mais perto um do outro: a
    /// quantidade por sapo continua a mesma.
    func fireflyInterval(in stage: MatchStage, extraFrogs: Int = 0) -> TimeInterval {
        let base: TimeInterval
        switch stage {
        case .calm: base = fireflyIntervalCalm
        case .current: base = fireflyIntervalCurrent
        case .finalStretch: base = fireflyIntervalFinal
        }
        return base * 4 / Double(4 + extraFrogs)
    }

    func maxFireflies(in stage: MatchStage, extraFrogs: Int = 0) -> Int {
        switch stage {
        case .calm: return fireflyMaxCalm + extraFrogs
        case .current: return fireflyMaxCurrent + extraFrogs
        case .finalStretch: return fireflyMaxFinal + extraFrogs
        }
    }

    /// O que o anfitrião escolheu no lobby vira regra do motor.
    init(settings: MatchSettings) {
        self.init()
        duration = TimeInterval(settings.duration)
        mode = settings.mode
        switch settings.difficulty {
        case .calm:
            fireflySpeed = 0.25
            fireflyPerch = 4.5
            unstableRate = 0.6
            unstableSinkDelay = 1.5
            finalStretchSinkDelay = 1.2
            spawnInterval = 1.8
            driftAmplitude = 0.018
        case .breeze:
            break
        case .current:
            fireflySpeed = 0.45
            fireflyPerch = 2.2
            fireflyHops = 4
            unstableRate = 1.5
            unstableSinkDelay = 1.0
            finalStretchSinkDelay = 0.75
            spawnInterval = 2.2
            driftAmplitude = 0.032
        }
    }
}

/// O vaga-lume é o objetivo: um só vale mais que dezenas de pulos. O pouso dá
/// pontinhos que servem para desempatar, e o combo não multiplica nada, para
/// que pular sem mirar não ganhe de quem vai atrás do vaga-lume.
enum Scoring {
    static let landing = 1
    static let centerBonus = 1
    static let firefly = 100
    /// Modo Equipe: dois sapos juntos na flor gigante, para cada um.
    static let assist = 50
    /// Um toque dentro desta fração do raio conta como "no centro".
    static let centerFraction: CGFloat = 0.45
}

/// As três fases da partida, por fração do tempo.
enum MatchStage: Int, Equatable {
    case calm = 1        // 0% a 33%: folhas paradas, poucas instáveis
    case current = 2     // 33% a 66%: correnteza leve
    case finalStretch = 3 // 66% a 100%: instáveis afundam mais rápido, 2 vaga-lumes

    var title: String {
        switch self {
        case .calm: return "Fase 1 · Calmaria"
        case .current: return "Fase 2 · Correnteza"
        case .finalStretch: return "Fase 3 · Reta final"
        }
    }

    static func at(elapsed: TimeInterval, duration: TimeInterval) -> MatchStage {
        guard duration > 0 else { return .calm }
        let fraction = elapsed / duration
        if fraction < 1.0 / 3.0 { return .calm }
        if fraction < 2.0 / 3.0 { return .current }
        return .finalStretch
    }
}

enum TapOutcome: Equatable {
    case jumped
    case tooFar
    case occupied
    case samePad
    case water
    case busy
    case notPlaying
    /// Cliente: o pedido de pulo foi para o host, que decide.
    case requested
}

/// Efeitos visuais de curta duração que a lagoa desenha.
struct PondEffect: Identifiable, Equatable, Codable {
    enum Kind: Equatable, Codable {
        case ripple
        case splash
        case score(String, big: Bool)
        case shake(playerId: String)
    }

    let id: Int
    let kind: Kind
    let position: CGPoint
    let start: TimeInterval
}

struct PlayerStats: Equatable, Codable {
    var jumps = 0
    var bestCombo = 0
    var centerLandings = 0
    var fireflies = 0
    /// Modo Equipe: vezes em que pousou junto com outro sapo na flor gigante.
    var assists = 0
}

/// Pulo em andamento.
struct Jump: Equatable, Codable {
    let fromPadId: Int
    let toPadId: Int
    let origin: CGPoint
    let start: TimeInterval
    let aimedAtCenter: Bool
}

// MARK: - Motor

/// Motor da partida: relógio, pulos, folhas, pontos e combos.
/// O tempo é um relógio próprio do jogo (`clock`), que só anda com `tick`
/// e para quando a partida está pausada.
///
/// Dois modos:
/// - **autoridade** (treino e host): simula tudo e decide pontos e tempo;
/// - **espelho** (cliente): não simula nada. Aplica as fotos do host com
///   `apply(_:)`, só anda o relógio entre uma foto e outra para o arco do pulo
///   ficar suave, e manda os pedidos de pulo por `onJumpRequest`.
@MainActor
@Observable
final class GameEngine: Identifiable {
    let id = UUID()
    private(set) var config: GameConfig
    let isMirror: Bool

    /// Espelho: pedido de pulo para o host (folha, toque relativo ao centro dela).
    @ObservationIgnored var onJumpRequest: ((Int, CGPoint) -> Void)?
    /// Chamado ao fim de cada `tick`, com o horário do quadro (o host transmite aqui).
    @ObservationIgnored var onTick: ((TimeInterval) -> Void)?
    /// Sobe a cada acontecimento visível (pulo, pouso, efeito, pausa, fim).
    /// O host usa para transmitir na hora em vez de esperar o próximo envio.
    @ObservationIgnored private(set) var revision = 0

    private(set) var phase: GamePhase = .lobby
    private(set) var isPaused = false
    private(set) var clock: TimeInterval = 0
    private(set) var players: [PlayerState]
    private(set) var pads: [LilyPad] = []
    private(set) var jumps: [String: Jump] = [:]
    private(set) var effects: [PondEffect] = []
    private(set) var stats: [String: PlayerStats] = [:]
    /// Vaga-lumes voando ou pousados.
    private(set) var fireflies: [Firefly] = []
    /// Quando cada folha surgiu (para a animação de nascer).
    private(set) var padBirth: [Int: TimeInterval] = [:]
    /// Quando cada folha instável vai afundar.
    private(set) var sinkDeadlines: [Int: TimeInterval] = [:]

    @ObservationIgnored private var rng: SeededGenerator
    @ObservationIgnored private var lastNow: TimeInterval?
    @ObservationIgnored private var padAnchors: [Int: CGPoint] = [:]
    @ObservationIgnored private var fireflyDeadlines: [Int: TimeInterval] = [:]
    @ObservationIgnored private var lastLanding: [String: TimeInterval] = [:]
    @ObservationIgnored private var cameFrom: [String: Int] = [:]
    @ObservationIgnored private var splashUntil: [String: TimeInterval] = [:]
    @ObservationIgnored private var nextPadId = 0
    @ObservationIgnored private var nextEffectId = 0
    @ObservationIgnored private var nextSpawnAt: TimeInterval = 0
    @ObservationIgnored private var nextFireflyAt: TimeInterval = 0
    @ObservationIgnored private var nextFireflyId = 0
    @ObservationIgnored private var currentStartedAt: TimeInterval?
    /// Balanço das folhas nesta partida. Com mais de quatro sapos elas balançam menos:
    /// assim ficam mais perto uma da outra sem se encostar, e cabem mais na mesma lagoa.
    /// Fica fixo até o fim, mesmo se alguém sair.
    @ObservationIgnored private var driftAmplitude: CGFloat = 0
    /// Espelho: efeitos criados aqui (toque na água, tremida) têm id negativo
    /// para não colidir com os do host.
    @ObservationIgnored private var nextLocalEffectId = -1
    /// Espelho: quando o último pedido de pulo saiu, para não repetir enquanto
    /// a resposta do host não chega.
    @ObservationIgnored private var pendingJump: (playerId: String, sentAt: TimeInterval)?

    static let jumpRequestTimeout: TimeInterval = 0.5

    init(
        players: [PlayerState],
        config: GameConfig = GameConfig(),
        seed: UInt64 = .random(in: 0...UInt64.max),
        isMirror: Bool = false
    ) {
        self.players = players
        self.config = config
        self.isMirror = isMirror
        self.rng = SeededGenerator(seed: seed)
    }

    // MARK: Estado derivado

    var timeRemaining: TimeInterval { max(0, config.duration - clock) }

    /// Segundos inteiros para o cronômetro (arredonda para cima: 0,2s mostra 1).
    var secondsRemaining: Int { Int(timeRemaining.rounded(.up)) }

    var stage: MatchStage { MatchStage.at(elapsed: clock, duration: config.duration) }

    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }

    func pad(_ id: Int) -> LilyPad? { pads.first { $0.id == id } }

    /// Onde o vaga-lume está agora (segue a folha de destino se ela balança).
    func position(of firefly: Firefly) -> CGPoint {
        firefly.position(at: clock, padPosition: firefly.targetPadId.flatMap { self.pad($0)?.position })
    }

    /// Alcance do jogador agora (maior quando ele está numa flor-de-lótus).
    func reach(for playerId: String) -> CGFloat {
        guard let player = self.player(playerId), let pad = self.pad(player.currentPadId) else { return config.jumpReach }
        return pad.type == .elastic ? config.elasticReach : config.jumpReach
    }

    /// Progresso do pulo de 0 a 1, ou `nil` se o sapo não está no ar.
    func jumpProgress(for playerId: String) -> Double? {
        guard let jump = jumps[playerId] else { return nil }
        return min(1, max(0, (clock - jump.start) / config.jumpDuration))
    }

    /// Placar somado do modo Equipe.
    var teamScore: Int { players.reduce(0) { $0 + $1.score } }

    /// Sapos além de quatro: cada um traz mais folhas e mais vaga-lumes, para a
    /// lagoa cheia não virar espera.
    private var extraFrogs: Int { max(0, players.count - 4) }

    /// Quantos sapos cabem na folha: a flor gigante leva dois.
    func capacity(of padId: Int) -> Int {
        self.pad(padId)?.type == .giant ? 2 : 1
    }

    /// Uma folha está ocupada se já tem tantos sapos quanto cabem nela
    /// (contando quem está a caminho dela).
    func isOccupied(_ padId: Int, excluding playerId: String? = nil) -> Bool {
        let count = players.filter { $0.id != playerId && !$0.isInWater && $0.currentPadId == padId }.count
        return count >= capacity(of: padId)
    }

    /// Onde o sapo fica em cima da folha: no meio, ou lado a lado quando
    /// dois dividem a flor gigante.
    func standPoint(for playerId: String, on pad: LilyPad) -> CGPoint {
        let standing = players.filter { !$0.isInWater && !$0.isJumping && $0.currentPadId == pad.id }
        guard standing.count > 1, let slot = standing.firstIndex(where: { $0.id == playerId }) else { return pad.position }
        let offset = pad.radius * 0.45 / PondGeometry.aspect
        return CGPoint(x: pad.position.x + (slot == 0 ? -offset : offset), y: pad.position.y)
    }

    /// Só fora de uma partida em andamento (o anfitrião mudou os ajustes).
    func setConfig(_ newConfig: GameConfig) {
        guard !isMirror, phase != .playing else { return }
        config = newConfig
    }

    // MARK: Ciclo da partida

    /// Começa (ou recomeça) a partida com uma lagoa nova.
    func start() {
        guard !isMirror else { return }
        resetMatch()
        // As primeiras folhas são comuns: uma para cada sapo começar.
        let plainPads = max(3, players.count)
        var placed = 0
        while placed < config.initialPadCount(extraFrogs: extraFrogs) {
            if spawnPad(allowSpecial: placed >= plainPads) == nil { break }
            placed += 1
        }
        if config.mode == .team, players.count >= 2 {
            spawnPad(allowSpecial: true, forceGiant: true)
        }
        let startPads = pads.filter { $0.type == .normal }.map(\.id)
        placePlayers(on: startPads.isEmpty ? pads.map(\.id) : startPads)
        phase = .playing
    }

    /// Começa com uma lagoa montada à mão (usado nos testes).
    func start(pads layout: [LilyPad], startPadIds: [Int]) {
        guard !isMirror else { return }
        resetMatch()
        for pad in layout { insert(pad) }
        nextPadId = (layout.map(\.id).max() ?? -1) + 1
        placePlayers(on: startPadIds)
        phase = .playing
    }

    func togglePause() {
        guard !isMirror, phase == .playing else { return }
        isPaused.toggle()
        revision += 1
    }

    /// Troca quem joga a próxima rodada (sala mudou). Só fora de uma partida em andamento.
    func setPlayers(_ newPlayers: [PlayerState]) {
        guard !isMirror, phase != .playing else { return }
        players = newPlayers
    }

    /// Alguém saiu da sala no meio da partida: o sapo some e libera a folha.
    func removePlayer(_ playerId: String) {
        guard !isMirror else { return }
        players.removeAll { $0.id == playerId }
        jumps[playerId] = nil
        splashUntil[playerId] = nil
        lastLanding[playerId] = nil
        cameFrom[playerId] = nil
        revision += 1
    }

    /// Chamado a cada quadro com o horário atual; avança o relógio do jogo.
    func tick(now: TimeInterval) {
        defer {
            lastNow = now
            onTick?(now)
        }
        guard let last = lastNow else { return }
        // Um quadro muito longo (app em segundo plano) não pode pular a partida inteira.
        advance(by: min(max(0, now - last), 0.1))
    }

    /// Avança o relógio do jogo em passos curtos, para que pousos e
    /// afundamentos aconteçam na ordem certa.
    func advance(by delta: TimeInterval) {
        if isMirror {
            advanceMirror(by: delta)
            return
        }
        var remaining = delta
        while remaining > 0, phase == .playing, !isPaused {
            let slice = min(remaining, 1.0 / 60.0)
            remaining -= slice
            step(by: slice)
        }
    }

    // MARK: Toques e pulos

    /// O jogador tocou num ponto da lagoa (coordenadas normalizadas).
    @discardableResult
    func handleTap(playerId: String, at point: CGPoint) -> TapOutcome {
        guard phase == .playing, !isPaused else { return .notPlaying }
        guard let target = padUnder(point) else {
            addEffect(.ripple, at: point)
            return .water
        }
        return jump(playerId: playerId, to: target.id, tapPoint: point)
    }

    @discardableResult
    func jump(playerId: String, to padId: Int, tapPoint: CGPoint? = nil) -> TapOutcome {
        guard phase == .playing, !isPaused else { return .notPlaying }
        guard let index = players.firstIndex(where: { $0.id == playerId }),
              let target = self.pad(padId) else { return .busy }
        let player = players[index]
        guard !player.isJumping, !player.isInWater else { return .busy }
        guard padId != player.currentPadId else { return .samePad }

        if isOccupied(padId, excluding: playerId) {
            addEffect(.shake(playerId: playerId), at: player.position)
            return .occupied
        }
        guard PondGeometry.distance(player.position, target.position) <= reach(for: playerId) else {
            addEffect(.shake(playerId: playerId), at: player.position)
            return .tooFar
        }

        let aim = tapPoint ?? target.position
        if isMirror {
            // Quem decide é o host; aqui só não repete o pedido enquanto ele não responde.
            if let pending = pendingJump, pending.playerId == playerId,
               clock - pending.sentAt >= 0, clock - pending.sentAt < Self.jumpRequestTimeout {
                return .busy
            }
            pendingJump = (playerId, clock)
            onJumpRequest?(padId, CGPoint(x: aim.x - target.position.x, y: aim.y - target.position.y))
            return .requested
        }
        let aimedAtCenter = PondGeometry.distance(aim, target.position) <= target.radius * Scoring.centerFraction
        jumps[playerId] = Jump(
            fromPadId: player.currentPadId,
            toPadId: padId,
            origin: player.position,
            start: clock,
            aimedAtCenter: aimedAtCenter
        )
        // A folha de destino fica reservada desde o início do pulo.
        players[index].currentPadId = padId
        players[index].isJumping = true
        stats[playerId, default: PlayerStats()].jumps += 1
        revision += 1
        return .jumped
    }

    /// Host: pedido de pulo vindo de um cliente. `aimOffset` é o toque em relação
    /// ao centro da folha; fica limitado ao tamanho da folha.
    @discardableResult
    func remoteJump(playerId: String, to padId: Int, aimOffset: CGPoint) -> TapOutcome {
        guard !isMirror, let target = self.pad(padId) else { return .busy }
        let limit = target.radius * 1.15
        let dx = aimOffset.x.isFinite ? aimOffset.x : 0
        let dy = aimOffset.y.isFinite ? aimOffset.y : 0
        var aim = CGPoint(x: target.position.x + dx, y: target.position.y + dy)
        let distance = PondGeometry.distance(aim, target.position)
        if distance > limit {
            let scale = limit / distance
            aim = CGPoint(x: target.position.x + dx * scale, y: target.position.y + dy * scale)
        }
        return jump(playerId: playerId, to: padId, tapPoint: aim)
    }

    // MARK: - Rede

    /// Host: foto do estado para transmitir.
    func snapshot(matchId: Int, sequence: Int) -> MatchSnapshot {
        MatchSnapshot(
            matchId: matchId,
            sequence: sequence,
            phase: phase,
            isPaused: isPaused,
            clock: clock,
            duration: config.duration,
            players: players,
            pads: pads,
            jumps: jumps,
            padBirth: padBirth,
            sinkDeadlines: sinkDeadlines,
            effects: effects,
            stats: stats,
            mode: config.mode,
            fireflies: fireflies
        )
    }

    /// Espelho: passa a mostrar exatamente o estado do host.
    func apply(_ snapshot: MatchSnapshot) {
        guard isMirror else { return }
        if snapshot.clock < clock - 1 {
            // Rodada nova: o relógio voltou para o começo.
            pendingJump = nil
            effects.removeAll()
        }
        if snapshot.duration.isFinite, snapshot.duration > 0 { config.duration = snapshot.duration }
        config.mode = snapshot.mode
        let isSmooth = phase == .playing && snapshot.phase == .playing && !isPaused && !snapshot.isPaused
        phase = snapshot.phase
        isPaused = snapshot.isPaused
        clock = isSmooth ? MirrorClock.follow(host: snapshot.clock, from: clock) : snapshot.clock
        players = snapshot.players
        pads = snapshot.pads
        jumps = snapshot.jumps
        padBirth = snapshot.padBirth
        sinkDeadlines = snapshot.sinkDeadlines
        stats = snapshot.stats
        fireflies = snapshot.fireflies
        effects = snapshot.effects + effects.filter { $0.id < 0 }
        // A posição que veio é a do relógio do host; a do arco segue o relógio daqui.
        if isSmooth { moveJumpingFrogs() }
        // O host aceitou (o pulo apareceu) ou demorou demais: libera novo pedido.
        if let pending = pendingJump,
           jumps[pending.playerId] != nil || clock - pending.sentAt >= Self.jumpRequestTimeout || clock < pending.sentAt {
            pendingJump = nil
        }
    }

    /// Espelho: entre duas fotos, só o relógio anda e os sapos no ar seguem o arco.
    private func advanceMirror(by delta: TimeInterval) {
        guard phase == .playing, !isPaused else { return }
        clock = min(clock + delta, config.duration)
        moveJumpingFrogs()
        effects.removeAll { clock - $0.start > config.effectLifetime || $0.start > clock + 1 }
    }

    private func moveJumpingFrogs() {
        for (playerId, jump) in jumps {
            guard let index = players.firstIndex(where: { $0.id == playerId }) else { continue }
            let progress = min(1, max(0, (clock - jump.start) / config.jumpDuration))
            let destination = self.pad(jump.toPadId)?.position ?? players[index].position
            players[index].position = interpolate(jump.origin, destination, CGFloat(progress))
        }
    }

    // MARK: - Passo da simulação

    private func step(by dt: TimeInterval) {
        clock += dt
        applyCurrent()
        landFinishedJumps()
        settleFrogs()
        sinkPads()
        expireFireflies()
        recoverFromSplash()
        expireCombos()
        spawnIfDue()
        releaseFireflyIfDue()
        moveFireflies()
        effects.removeAll { clock - $0.start > config.effectLifetime }
        if clock >= config.duration { finish() }
    }

    private func finish() {
        clock = config.duration
        jumps.removeAll()
        for index in players.indices { players[index].isJumping = false }
        phase = .finished
        revision += 1
    }

    /// Na fase 2 em diante a correnteza balança as folhas de lado, e os sapos vão junto.
    private func applyCurrent() {
        guard stage != .calm else { return }
        let startedAt = currentStartedAt ?? clock
        currentStartedAt = startedAt
        let ramp = CGFloat(min(1, (clock - startedAt) / 2))
        for index in pads.indices {
            let pad = pads[index]
            guard let anchor = padAnchors[pad.id] else { continue }
            let wave = sin(CGFloat(clock) * 0.6 + CGFloat(pad.id) * 1.7)
            pads[index].position.x = anchor.x + driftAmplitude * wave * ramp
        }
    }

    /// Quem está parado acompanha a folha (correnteza) e o lugar dela.
    private func settleFrogs() {
        for index in players.indices where !players[index].isJumping && !players[index].isInWater {
            if let pad = self.pad(players[index].currentPadId) {
                players[index].position = standPoint(for: players[index].id, on: pad)
            }
        }
    }

    private func landFinishedJumps() {
        for (playerId, jump) in jumps {
            guard let index = players.firstIndex(where: { $0.id == playerId }) else {
                jumps[playerId] = nil
                continue
            }
            let progress = min(1, (clock - jump.start) / config.jumpDuration)
            guard progress >= 1 else {
                let destination = self.pad(jump.toPadId)?.position ?? players[index].position
                players[index].position = interpolate(jump.origin, destination, CGFloat(progress))
                continue
            }
            jumps[playerId] = nil
            land(playerAt: index, jump: jump)
        }
    }

    private func land(playerAt index: Int, jump: Jump) {
        let playerId = players[index].id
        players[index].isJumping = false
        guard let padIndex = pads.firstIndex(where: { $0.id == jump.toPadId }) else {
            // A folha afundou enquanto o sapo estava no ar.
            fallInWater(playerAt: index)
            return
        }
        let pad = pads[padIndex]
        players[index].position = standPoint(for: playerId, on: pad)
        addEffect(.ripple, at: pad.position)

        // Modo Equipe: chegou na flor gigante onde outro sapo já espera.
        if pad.type == .giant, config.mode == .team,
           let partner = players.indices.first(where: {
               $0 != index && !players[$0].isInWater && !players[$0].isJumping && players[$0].currentPadId == pad.id
           }) {
            players[index].score += Scoring.assist
            players[partner].score += Scoring.assist
            stats[playerId, default: PlayerStats()].assists += 1
            stats[players[partner].id, default: PlayerStats()].assists += 1
            pads[padIndex].type = .normal
            addEffect(.score("+\(Scoring.assist) juntos!", big: true), at: pad.position)
        }

        let repeated = cameFrom[playerId] == pad.id
        cameFrom[playerId] = jump.fromPadId

        if repeated {
            addEffect(.score("Folha repetida", big: false), at: pad.position)
        } else {
            let inWindow = lastLanding[playerId].map { clock - $0 <= config.comboWindow } ?? false
            let combo = inWindow ? min(players[index].combo + 1, config.maxCombo) : 1
            players[index].combo = combo
            lastLanding[playerId] = clock

            var points = Scoring.landing + (jump.aimedAtCenter ? Scoring.centerBonus : 0)
            var label = "+\(points)"
            if jump.aimedAtCenter {
                label += " centro!"
                stats[playerId, default: PlayerStats()].centerLandings += 1
            }
            if pad.hasFirefly {
                points += Scoring.firefly
                label = "+\(points) vaga-lume!"
                pads[padIndex].hasFirefly = false
                pads[padIndex].type = .normal
                fireflyDeadlines[pad.id] = nil
                // Pegou: esse vaga-lume acabou.
                fireflies.removeAll { $0.targetPadId == pad.id && $0.isPerched }
                stats[playerId, default: PlayerStats()].fireflies += 1
            }
            players[index].score += points
            stats[playerId, default: PlayerStats()].bestCombo = max(stats[playerId]?.bestCombo ?? 0, combo)
            addEffect(.score(label, big: jump.aimedAtCenter || pad.hasFirefly), at: pad.position)
        }

        if pad.type == .unstable, sinkDeadlines[pad.id] == nil {
            let delay = stage == .finalStretch ? config.finalStretchSinkDelay : config.unstableSinkDelay
            sinkDeadlines[pad.id] = clock + delay
            pads[padIndex].isSinking = true
        }
    }

    private func sinkPads() {
        let sunk = sinkDeadlines.filter { $0.value <= clock }.map(\.key)
        for padId in sunk {
            guard let pad = self.pad(padId) else { sinkDeadlines[padId] = nil; continue }
            removePad(padId)
            addEffect(.splash, at: pad.position)
            for index in players.indices
            where players[index].currentPadId == padId && !players[index].isJumping && !players[index].isInWater {
                fallInWater(playerAt: index)
            }
        }
    }

    private func fallInWater(playerAt index: Int) {
        let playerId = players[index].id
        jumps[playerId] = nil
        players[index].isJumping = false
        players[index].isInWater = true
        players[index].combo = 0
        players[index].currentPadId = -1
        lastLanding[playerId] = nil
        cameFrom[playerId] = nil
        splashUntil[playerId] = clock + config.splashDuration
        addEffect(.splash, at: players[index].position)
    }

    /// Depois do mergulho, o sapo sobe na folha livre mais perto.
    private func recoverFromSplash() {
        for (playerId, until) in splashUntil where until <= clock {
            guard let index = players.firstIndex(where: { $0.id == playerId }) else {
                splashUntil[playerId] = nil
                continue
            }
            let here = players[index].position
            let free = pads.filter { !isOccupied($0.id) && sinkDeadlines[$0.id] == nil }
            let nearest = free.min { PondGeometry.distance($0.position, here) < PondGeometry.distance($1.position, here) }
            guard let pad = nearest ?? spawnPad(near: here, allowSpecial: false) else { continue }
            splashUntil[playerId] = nil
            players[index].isInWater = false
            players[index].currentPadId = pad.id
            players[index].position = pad.position
            addEffect(.ripple, at: pad.position)
        }
    }

    private func expireCombos() {
        for index in players.indices where players[index].combo > 0 && !players[index].isJumping {
            if let last = lastLanding[players[index].id], clock - last > config.comboWindow {
                players[index].combo = 0
                revision += 1
            }
        }
    }

    private func expireFireflies() {
        for (padId, deadline) in fireflyDeadlines where deadline <= clock {
            fireflyDeadlines[padId] = nil
            if let index = pads.firstIndex(where: { $0.id == padId }) {
                pads[index].hasFirefly = false
                pads[index].type = .normal
            }
        }
    }

    // MARK: Folhas novas

    private func spawnIfDue() {
        guard clock >= nextSpawnAt else { return }
        nextSpawnAt = clock + config.spawnInterval

        // Primeiro, socorre quem ficou sem nenhuma folha livre ao alcance.
        for player in players where !player.isInWater && !player.isJumping {
            if !hasReachableFreePad(player), pads.count < config.maxPadCount(extraFrogs: extraFrogs) + 2 {
                spawnPad(near: player.position, maxDistance: reach(for: player.id) * 0.9, allowSpecial: false)
                return
            }
        }
        guard pads.count < config.maxPadCount(extraFrogs: extraFrogs) else { return }
        spawnPad(allowSpecial: true)
    }

    private func hasReachableFreePad(_ player: PlayerState) -> Bool {
        let reach = reach(for: player.id)
        return pads.contains {
            $0.id != player.currentPadId && !isOccupied($0.id, excluding: player.id)
                && PondGeometry.distance($0.position, player.position) <= reach
        }
    }

    /// Cria uma folha num lugar livre, perto de outra folha para a lagoa
    /// continuar conectada. Devolve `nil` se não achar espaço.
    @discardableResult
    private func spawnPad(
        near origin: CGPoint? = nil,
        maxDistance: CGFloat? = nil,
        allowSpecial: Bool,
        forceGiant: Bool = false
    ) -> LilyPad? {
        let giant = forceGiant || (allowSpecial && wantsGiant())
        let radius = giant ? config.giantRadius : CGFloat.random(in: 0.055...0.07, using: &rng)
        let maxDistance = maxDistance ?? config.jumpReach * 0.9
        for attempt in 0..<40 {
            let candidate: CGPoint
            let anchor = origin ?? pads.randomElement(using: &rng)?.position
            if let anchor, attempt < 30 {
                let distance = CGFloat.random(in: (radius * 2 + 0.03)...max(radius * 2 + 0.04, maxDistance), using: &rng)
                let angle = CGFloat.random(in: 0..<(2 * .pi), using: &rng)
                candidate = PondGeometry.point(from: anchor, distance: distance, angle: angle)
            } else {
                candidate = CGPoint(x: CGFloat.random(in: 0...1, using: &rng), y: CGFloat.random(in: 0...1, using: &rng))
            }
            guard fits(candidate, radius: radius) else { continue }
            let pad = LilyPad(id: nextPadId, position: candidate, radius: radius, type: giant ? .giant : .normal)
            nextPadId += 1
            insert(allowSpecial && !giant ? decorate(pad) : pad)
            addEffect(.ripple, at: candidate)
            return self.pad(pad.id)
        }
        return nil
    }

    /// Modo Equipe com dois ou mais sapos: às vezes a folha nova é a flor gigante
    /// (uma por vez). Na Disputa não sorteia nada, para a lagoa ser a mesma de sempre.
    private func wantsGiant() -> Bool {
        guard config.mode == .team, players.count >= 2, !pads.contains(where: { $0.type == .giant }) else { return false }
        return Double.random(in: 0..<1, using: &rng) < config.giantChance
    }

    /// Um vaga-lume novo entra voando pela borda, num ritmo que acelera a cada fase.
    /// Não depende de folha nova nascer (a lagoa cheia não fica sem vaga-lume).
    private func releaseFireflyIfDue() {
        guard clock >= nextFireflyAt, fireflies.count < config.maxFireflies(in: stage, extraFrogs: extraFrogs) else { return }
        let side: CGFloat = Bool.random(using: &rng) ? -0.05 : 1.05
        let entry = CGPoint(x: side, y: CGFloat.random(in: 0.3...0.9, using: &rng))
        guard let target = fireflyTarget(from: entry, avoiding: nil) else { return }
        let firefly = Firefly(
            id: nextFireflyId, from: entry, to: target.position, departedAt: clock,
            flightDuration: flightTime(from: entry, to: target.position),
            targetPadId: target.id, perchedUntil: nil, hopsLeft: config.fireflyHops
        )
        nextFireflyId += 1
        fireflies.append(firefly)
        nextFireflyAt = clock + config.fireflyInterval(in: stage, extraFrogs: extraFrogs)
        revision += 1
    }

    /// Voo, pouso, decolagem e ida embora de cada vaga-lume.
    private func moveFireflies() {
        for index in fireflies.indices.reversed() {
            let firefly = fireflies[index]
            if let until = firefly.perchedUntil {
                if until <= clock || firefly.targetPadId.flatMap({ self.pad($0) }) == nil {
                    takeOff(index)
                }
                continue
            }
            guard firefly.hasArrived(at: clock) else { continue }
            guard let padId = firefly.targetPadId else {
                // Saiu da lagoa.
                fireflies.remove(at: index)
                revision += 1
                continue
            }
            let here = position(of: firefly)
            if let padIndex = pads.firstIndex(where: { $0.id == padId }), canPerch(on: pads[padIndex], excluding: firefly.id) {
                pads[padIndex].type = .golden
                pads[padIndex].hasFirefly = true
                fireflies[index].to = pads[padIndex].position
                fireflies[index].perchedUntil = clock + config.fireflyPerch
                addEffect(.ripple, at: pads[padIndex].position)
            } else {
                // A folha afundou ou alguém chegou antes: procura outra.
                fly(index, from: here, avoiding: padId)
            }
        }
    }

    /// Fim do pouso: a folha volta a ser comum e o vaga-lume segue viagem.
    private func takeOff(_ index: Int) {
        let firefly = fireflies[index]
        let here = position(of: firefly)
        if let padId = firefly.targetPadId, let padIndex = pads.firstIndex(where: { $0.id == padId }) {
            pads[padIndex].hasFirefly = false
            pads[padIndex].type = .normal
        }
        fireflies[index].perchedUntil = nil
        fireflies[index].hopsLeft -= 1
        if fireflies[index].hopsLeft > 0 {
            fly(index, from: here, avoiding: firefly.targetPadId)
        } else {
            leave(index, from: here)
        }
        revision += 1
    }

    private func fly(_ index: Int, from here: CGPoint, avoiding padId: Int?) {
        guard let target = fireflyTarget(from: here, avoiding: padId) else {
            leave(index, from: here)
            return
        }
        fireflies[index].from = here
        fireflies[index].to = target.position
        fireflies[index].departedAt = clock
        fireflies[index].flightDuration = flightTime(from: here, to: target.position)
        fireflies[index].targetPadId = target.id
        fireflies[index].perchedUntil = nil
    }

    private func leave(_ index: Int, from here: CGPoint) {
        let exit = CGPoint(x: here.x < 0.5 ? -0.08 : 1.08, y: max(0.1, here.y - 0.2))
        fireflies[index].from = here
        fireflies[index].to = exit
        fireflies[index].departedAt = clock
        fireflies[index].flightDuration = flightTime(from: here, to: exit)
        fireflies[index].targetPadId = nil
        fireflies[index].perchedUntil = nil
    }

    private func flightTime(from a: CGPoint, to b: CGPoint) -> TimeInterval {
        max(0.6, TimeInterval(PondGeometry.distance(a, b) / max(config.fireflySpeed, 0.05)))
    }

    /// Folha comum, firme, sem sapo nela nem a caminho dela, e sem outro vaga-lume.
    private func canPerch(on pad: LilyPad, excluding fireflyId: Int?) -> Bool {
        pad.type == .normal && !pad.hasFirefly && sinkDeadlines[pad.id] == nil
            && !players.contains { !$0.isInWater && $0.currentPadId == pad.id }
            && !fireflies.contains { $0.id != fireflyId && $0.targetPadId == pad.id }
    }

    /// Sorteia o próximo pouso, de preferência longe de onde ele está (para dar corrida).
    private func fireflyTarget(from here: CGPoint, avoiding padId: Int?) -> LilyPad? {
        let options = pads.filter { $0.id != padId && canPerch(on: $0, excluding: nil) }
        let far = options.filter { PondGeometry.distance($0.position, here) >= 0.25 }
        return (far.isEmpty ? options : far).randomElement(using: &rng)
    }

    private func decorate(_ pad: LilyPad) -> LilyPad {
        var pad = pad
        let unstableChance = (stage == .calm ? 0.12 : 0.25) * config.unstableRate
        let typeRoll = Double.random(in: 0..<1, using: &rng)
        if typeRoll < unstableChance {
            pad.type = .unstable
        } else if typeRoll < unstableChance + 0.10 {
            pad.type = .elastic
        }
        return pad
    }

    /// Dentro da lagoa (fora da faixa do placar) e sem encostar em outra folha,
    /// contando com o balanço da correnteza.
    private func fits(_ point: CGPoint, radius: CGFloat) -> Bool {
        let marginX = radius / PondGeometry.aspect + driftAmplitude + 0.02
        guard point.x >= marginX, point.x <= 1 - marginX,
              point.y >= 0.17 + radius, point.y <= 0.97 - radius else { return false }
        let gap = 0.03 + driftAmplitude * 2 * PondGeometry.aspect
        return pads.allSatisfy { other in
            let anchor = padAnchors[other.id] ?? other.position
            return PondGeometry.distance(anchor, point) >= other.radius + radius + gap
        }
    }

    // MARK: Utilitários

    private func resetMatch() {
        driftAmplitude = config.driftAmplitude / (1 + 0.6 * CGFloat(extraFrogs))
        clock = 0
        isPaused = false
        pads = []
        jumps = [:]
        effects = []
        padBirth = [:]
        sinkDeadlines = [:]
        padAnchors = [:]
        fireflyDeadlines = [:]
        lastLanding = [:]
        cameFrom = [:]
        splashUntil = [:]
        nextPadId = 0
        nextSpawnAt = config.spawnInterval
        nextFireflyAt = config.fireflyFirstAt
        fireflies = []
        nextFireflyId = 0
        currentStartedAt = nil
        lastNow = nil
        revision += 1
        stats = Dictionary(uniqueKeysWithValues: players.map { ($0.id, PlayerStats()) })
        for index in players.indices {
            players[index].score = 0
            players[index].combo = 0
            players[index].isJumping = false
            players[index].isInWater = false
        }
    }

    private func placePlayers(on padIds: [Int]) {
        for index in players.indices {
            let padId = padIds.isEmpty ? -1 : padIds[index % padIds.count]
            players[index].currentPadId = padId
            players[index].position = self.pad(padId)?.position ?? CGPoint(x: 0.5, y: 0.5)
        }
        settleFrogs()
    }

    private func insert(_ pad: LilyPad) {
        pads.append(pad)
        padAnchors[pad.id] = pad.position
        padBirth[pad.id] = clock
        if pad.hasFirefly { fireflyDeadlines[pad.id] = clock + config.fireflyLifetime }
    }

    private func removePad(_ padId: Int) {
        pads.removeAll { $0.id == padId }
        padAnchors[padId] = nil
        padBirth[padId] = nil
        sinkDeadlines[padId] = nil
        fireflyDeadlines[padId] = nil
    }

    /// A folha sob o toque, com uma folga para dedos.
    private func padUnder(_ point: CGPoint) -> LilyPad? {
        pads
            .filter { PondGeometry.distance($0.position, point) <= $0.radius * 1.15 }
            .min { PondGeometry.distance($0.position, point) < PondGeometry.distance($1.position, point) }
    }

    private func addEffect(_ kind: PondEffect.Kind, at position: CGPoint) {
        if isMirror {
            effects.append(PondEffect(id: nextLocalEffectId, kind: kind, position: position, start: clock))
            nextLocalEffectId -= 1
            return
        }
        effects.append(PondEffect(id: nextEffectId, kind: kind, position: position, start: clock))
        nextEffectId += 1
        revision += 1
    }

    private func interpolate(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
}

// MARK: - Aleatoriedade com semente

/// SplitMix64: mesma semente, mesma lagoa. Deixa os testes determinísticos
/// e, na Etapa 3, permite que o host gere a lagoa de forma reproduzível.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
