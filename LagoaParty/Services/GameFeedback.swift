import Foundation

/// O que mudou na lagoa entre dois quadros e merece som ou vibração.
enum FeedbackEvent: Equatable {
    case started
    case jump(local: Bool, elastic: Bool)
    case land(local: Bool, combo: Int, center: Bool, firefly: Bool)
    /// Modo Equipe: dois sapos juntos na flor gigante.
    case assist(local: Bool)
    /// Pousou numa folha sem pontuar (voltou para a folha de onde veio).
    case softLand(local: Bool)
    case fall(local: Bool)
    case padSank
    case sinking(underLocal: Bool)
    case fireflyAppeared
    case stage(MatchStage)
    case countdown(Int)
    case finished(localWon: Bool)
}

/// Foto mínima do motor para comparar quadros. Funciona igual no host e no
/// cliente (que só recebe as fotos do host), porque olha só o estado.
struct FeedbackFrame: Equatable {
    struct Frog: Equatable {
        var score: Int
        var combo: Int
        var isJumping: Bool
        var isInWater: Bool
        var padId: Int
        var centerLandings: Int
        var fireflies: Int
        var jumpFromElastic: Bool
        var assists: Int = 0
    }

    var phase: GamePhase
    var isPaused: Bool
    var secondsRemaining: Int
    var stage: MatchStage
    var frogs: [String: Frog]
    var padIds: Set<Int>
    var sinkingPads: Set<Int>
    var fireflyPads: Set<Int>
    var mode: GameMode = .versus

    /// Contagem regressiva com som nos últimos segundos.
    static let countdownFrom = 5

    @MainActor
    init(engine: GameEngine) {
        phase = engine.phase
        isPaused = engine.isPaused
        secondsRemaining = engine.secondsRemaining
        stage = engine.stage
        var frogs: [String: Frog] = [:]
        for player in engine.players {
            let stats = engine.stats[player.id] ?? PlayerStats()
            let fromPad = engine.jumps[player.id].flatMap { engine.pad($0.fromPadId) }
            frogs[player.id] = Frog(
                score: player.score,
                combo: player.combo,
                isJumping: player.isJumping,
                isInWater: player.isInWater,
                padId: player.currentPadId,
                centerLandings: stats.centerLandings,
                fireflies: stats.fireflies,
                jumpFromElastic: fromPad?.type == .elastic,
                assists: stats.assists
            )
        }
        self.frogs = frogs
        padIds = Set(engine.pads.map(\.id))
        sinkingPads = Set(engine.sinkDeadlines.keys)
        fireflyPads = Set(engine.pads.filter(\.hasFirefly).map(\.id))
        mode = engine.config.mode
    }

    init(
        phase: GamePhase, isPaused: Bool = false, secondsRemaining: Int, stage: MatchStage = .calm,
        frogs: [String: Frog], padIds: Set<Int> = [], sinkingPads: Set<Int> = [], fireflyPads: Set<Int> = [],
        mode: GameMode = .versus
    ) {
        self.mode = mode
        self.phase = phase
        self.isPaused = isPaused
        self.secondsRemaining = secondsRemaining
        self.stage = stage
        self.frogs = frogs
        self.padIds = padIds
        self.sinkingPads = sinkingPads
        self.fireflyPads = fireflyPads
    }

    /// Acontecimentos entre `old` e `self`. Sem quadro anterior não há nada a tocar.
    func events(since old: FeedbackFrame?, localPlayerId: String) -> [FeedbackEvent] {
        guard let old else { return [] }
        if phase == .playing, old.phase != .playing || secondsRemaining > old.secondsRemaining + 1 {
            return [.started]
        }
        if phase == .finished, old.phase == .playing {
            if mode == .team {
                // Na Equipe a vitória é de todo mundo junto.
                let total = frogs.values.reduce(0) { $0 + $1.score }
                return [.finished(localWon: total > 0)]
            }
            let best = frogs.values.map(\.score).max() ?? 0
            let mine = frogs[localPlayerId]?.score ?? -1
            return [.finished(localWon: best > 0 && mine == best)]
        }
        guard phase == .playing, old.phase == .playing else { return [] }

        var events: [FeedbackEvent] = []
        // Assistência: os dois ganham pontos ao mesmo tempo; um som só.
        let assisted = Set(frogs.filter { id, frog in frog.assists > (old.frogs[id]?.assists ?? frog.assists) }.map(\.key))
        for (id, frog) in frogs.sorted(by: { $0.key < $1.key }) {
            guard let before = old.frogs[id] else { continue }
            let local = id == localPlayerId
            if frog.isJumping, !before.isJumping {
                events.append(.jump(local: local, elastic: frog.jumpFromElastic))
            }
            if frog.isInWater, !before.isInWater {
                events.append(.fall(local: local))
            } else if assisted.contains(id) {
                continue
            } else if frog.score > before.score {
                events.append(.land(
                    local: local,
                    combo: frog.combo,
                    center: frog.centerLandings > before.centerLandings,
                    firefly: frog.fireflies > before.fireflies
                ))
            } else if before.isJumping, !frog.isJumping, !frog.isInWater {
                events.append(.softLand(local: local))
            }
        }

        if !assisted.isEmpty {
            events.append(.assist(local: assisted.contains(localPlayerId)))
        }

        let sank = old.sinkingPads.subtracting(sinkingPads).subtracting(padIds)
        // Quando um sapo cai junto com a folha, um splash só.
        if !sank.isEmpty, !events.contains(where: { if case .fall = $0 { return true } else { return false } }) {
            events.append(.padSank)
        }
        let newSinking = sinkingPads.subtracting(old.sinkingPads)
        if !newSinking.isEmpty {
            let underLocal = frogs[localPlayerId].map { newSinking.contains($0.padId) } ?? false
            events.append(.sinking(underLocal: underLocal))
        }
        if !fireflyPads.subtracting(old.fireflyPads).isEmpty {
            events.append(.fireflyAppeared)
        }
        if stage.rawValue > old.stage.rawValue {
            events.append(.stage(stage))
        }
        if !isPaused, secondsRemaining < old.secondsRemaining, (1...Self.countdownFrom).contains(secondsRemaining) {
            events.append(.countdown(secondsRemaining))
        }
        return events
    }
}

/// Liga os acontecimentos da lagoa aos sons e à vibração. Um por arena aberta.
/// Os sons são da lagoa inteira (dá para ouvir os irmãos pulando); a vibração
/// é só para o que acontece com o seu sapo.
@MainActor
final class GameFeedback {
    private let localPlayerId: String
    private var last: FeedbackFrame?

    init(localPlayerId: String) {
        self.localPlayerId = localPlayerId
    }

    /// Chamar depois de cada quadro (ou foto do host).
    func update(with engine: GameEngine) {
        let frame = FeedbackFrame(engine: engine)
        guard frame != last else { return }
        let events = frame.events(since: last, localPlayerId: localPlayerId)
        last = frame
        events.forEach(perform)
        SoundManager.shared.setAmbient(frame.phase == .playing && !frame.isPaused)
    }

    /// Resposta imediata ao toque do próprio jogador.
    func tapped(_ outcome: TapOutcome) {
        switch outcome {
        case .water:
            SoundManager.shared.play(.drip)
        case .tooFar, .occupied:
            SoundManager.shared.play(.blocked)
            Haptics.play(.blocked)
        case .jumped, .samePad, .busy, .notPlaying, .requested:
            break
        }
    }

    func stop() {
        SoundManager.shared.setAmbient(false)
    }

    private func perform(_ event: FeedbackEvent) {
        let sound = SoundManager.shared
        switch event {
        case .started:
            sound.play(.start)
            Haptics.prepare()
        case .jump(let local, let elastic):
            sound.play(elastic ? .boing : .jump)
            if local { Haptics.play(.hop) }
        case .land(let local, let combo, let center, let firefly):
            if firefly {
                sound.play(.firefly)
            } else {
                sound.play(center ? .centerLand(combo: combo) : .land(combo: combo))
            }
            if local { Haptics.play(center || firefly ? .perfect : .land(combo: combo)) }
        case .assist(let local):
            sound.play(.firefly)
            if local { Haptics.play(.perfect) }
        case .softLand(let local):
            sound.play(.land(combo: 1))
            if local { Haptics.play(.land(combo: 0)) }
        case .fall(let local):
            sound.play(.splash)
            if local { Haptics.play(.splash) }
        case .padSank:
            sound.play(.splash)
        case .sinking(let underLocal):
            sound.play(.wobble)
            if underLocal { Haptics.play(.warning) }
        case .fireflyAppeared:
            sound.play(.twinkle)
        case .stage:
            sound.play(.stageChime)
        case .countdown(let seconds):
            sound.play(.tick(final: seconds <= 3))
            if seconds <= 3 { Haptics.play(.countdown) }
        case .finished(let localWon):
            sound.setAmbient(false)
            sound.play(.fanfare)
            Haptics.play(localWon ? .win : .finish)
        }
    }
}
