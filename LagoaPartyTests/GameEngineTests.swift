import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

@MainActor
struct GameEngineTests {

    // MARK: Montagem

    /// Sem folhas novas surgindo, para controlar a lagoa no teste.
    nonisolated private static let quiet: GameConfig = {
        var config = GameConfig()
        config.spawnInterval = 10_000
        return config
    }()

    private func pad(_ id: Int, _ x: CGFloat, _ y: CGFloat, _ type: PadType = .normal, firefly: Bool = false) -> LilyPad {
        LilyPad(id: id, position: CGPoint(x: x, y: y), radius: 0.06, type: type, hasFirefly: firefly)
    }

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id, colorHex: "#2EAD5B")
    }

    /// Três folhas em linha, a 0,2 de altura uma da outra (dentro do alcance de 0,30).
    private func lineEngine(
        types: [PadType] = [.normal, .normal, .normal],
        players: [String] = ["a"],
        startPadIds: [Int] = [0],
        config: GameConfig = GameEngineTests.quiet
    ) -> GameEngine {
        let engine = GameEngine(players: players.map(frog), config: config, seed: 1)
        let step = 0.2 / PondGeometry.aspect
        let pads = types.enumerated().map { index, type in pad(index, 0.3 + CGFloat(index) * step, 0.5, type) }
        engine.start(pads: pads, startPadIds: startPadIds)
        return engine
    }

    private func land(_ engine: GameEngine) {
        engine.advance(by: engine.config.jumpDuration + 0.05)
    }

    // MARK: Pulos

    @Test func jumpInsideReachLandsAndScores() {
        let engine = lineEngine()
        #expect(engine.jump(playerId: "a", to: 1, tapPoint: CGPoint(x: 0.9, y: 0.9)) == .jumped)
        #expect(engine.player("a")?.isJumping == true)
        land(engine)
        let player = engine.player("a")
        #expect(player?.isJumping == false)
        #expect(player?.currentPadId == 1)
        #expect(player?.score == Scoring.landing)
        #expect(player?.combo == 1)
    }

    @Test func tapOnCenterAddsBonus() {
        let engine = lineEngine()
        let target = engine.pad(1)!.position
        #expect(engine.handleTap(playerId: "a", at: target) == .jumped)
        land(engine)
        #expect(engine.player("a")?.score == Scoring.landing + Scoring.centerBonus)
        #expect(engine.stats["a"]?.centerLandings == 1)
    }

    @Test func padOutOfReachIsRejectedWithoutSpendingTheJump() {
        let engine = lineEngine()
        #expect(engine.jump(playerId: "a", to: 2) == .tooFar)
        #expect(engine.player("a")?.isJumping == false)
        #expect(engine.player("a")?.currentPadId == 0)
        #expect(engine.effects.contains { $0.kind == .shake(playerId: "a") })
    }

    @Test func tapOnWaterMakesRippleOnly() {
        let engine = lineEngine()
        #expect(engine.handleTap(playerId: "a", at: CGPoint(x: 0.5, y: 0.9)) == .water)
        #expect(engine.effects.last?.kind == .ripple)
        #expect(engine.player("a")?.currentPadId == 0)
    }

    @Test func cannotJumpWhileInTheAir() {
        let engine = lineEngine()
        engine.jump(playerId: "a", to: 1)
        #expect(engine.jump(playerId: "a", to: 0) == .busy)
    }

    // MARK: Folha ocupada

    @Test func occupiedPadBlocksOtherFrogs() {
        let engine = lineEngine(players: ["a", "b"], startPadIds: [0, 1])
        #expect(engine.jump(playerId: "a", to: 1) == .occupied)
        #expect(engine.player("a")?.currentPadId == 0)
    }

    @Test func padIsReservedFromTheStartOfTheJump() {
        // a em 0, b em 2: os dois querem a folha 1, do meio.
        let engine = lineEngine(players: ["a", "b"], startPadIds: [0, 2])
        #expect(engine.jump(playerId: "a", to: 1) == .jumped)
        #expect(engine.jump(playerId: "b", to: 1) == .occupied)
    }

    @Test func padIsFreedWhenTheFrogLeaves() {
        let engine = lineEngine(players: ["a", "b"], startPadIds: [1, 2])
        #expect(engine.jump(playerId: "a", to: 0) == .jumped)
        #expect(engine.jump(playerId: "b", to: 1) == .jumped)
    }

    // MARK: Pontos e combos

    @Test func quickJumpsRaiseTheComboAndMultiplyPoints() {
        let engine = lineEngine(types: [.normal, .normal, .normal, .normal])
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)   // x1: 10
        engine.jump(playerId: "a", to: 2, tapPoint: .zero); land(engine)   // x2: 20
        engine.jump(playerId: "a", to: 3, tapPoint: .zero); land(engine)   // x3: 30
        #expect(engine.player("a")?.combo == 3)
        #expect(engine.player("a")?.score == 60)
        #expect(engine.stats["a"]?.bestCombo == 3)
    }

    @Test func comboExpiresAfterTheWindow() {
        let engine = lineEngine()
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        engine.advance(by: engine.config.comboWindow + 0.1)
        #expect(engine.player("a")?.combo == 0)
        engine.jump(playerId: "a", to: 2, tapPoint: .zero); land(engine)
        #expect(engine.player("a")?.combo == 1)
        #expect(engine.player("a")?.score == 20)
    }

    @Test func comboStopsAtTheMaximum() {
        var config = Self.quiet
        config.maxCombo = 2
        let engine = lineEngine(types: [.normal, .normal, .normal, .normal], config: config)
        for target in 1...3 {
            engine.jump(playerId: "a", to: target, tapPoint: .zero)
            land(engine)
        }
        #expect(engine.player("a")?.combo == 2)
    }

    @Test func jumpingBackToThePreviousPadScoresNothing() {
        let engine = lineEngine()
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        engine.jump(playerId: "a", to: 0, tapPoint: .zero); land(engine)
        #expect(engine.player("a")?.score == Scoring.landing)
    }

    @Test func fireflyIsWorthExtraAndDisappears() {
        let engine = GameEngine(players: [frog("a")], config: Self.quiet, seed: 1)
        engine.start(pads: [pad(0, 0.3, 0.5), pad(1, 0.4, 0.5, .golden, firefly: true)], startPadIds: [0])
        engine.jump(playerId: "a", to: 1, tapPoint: .zero)
        land(engine)
        #expect(engine.player("a")?.score == Scoring.landing + Scoring.firefly)
        #expect(engine.pad(1)?.hasFirefly == false)
        #expect(engine.stats["a"]?.fireflies == 1)
    }

    @Test func fireflyFliesInAndPerchesOnAFreePad() {
        let engine = lineEngine()
        engine.advance(by: engine.config.fireflyFirstAt - 0.1)
        #expect(engine.fireflies.isEmpty)
        engine.advance(by: 0.2)
        #expect(engine.fireflies.count == 1)
        let firefly = engine.fireflies[0]
        // Entra voando pela borda: ainda não vale ponto.
        #expect(!firefly.isPerched)
        #expect(engine.pads.allSatisfy { !$0.hasFirefly })
        #expect(firefly.targetPadId != engine.player("a")?.currentPadId)

        engine.advance(by: firefly.flightDuration + 0.05)
        let perched = engine.fireflies[0]
        #expect(perched.isPerched)
        #expect(engine.pad(perched.targetPadId!)?.hasFirefly == true)
        #expect(engine.pad(perched.targetPadId!)?.type == .golden)
        #expect(engine.position(of: perched) == engine.pad(perched.targetPadId!)?.position)
    }

    @Test func fireflyTakesOffAfterPerchingAndTheLeafGoesBackToNormal() {
        var config = Self.quiet
        config.fireflyHops = 1
        let engine = lineEngine(config: config)
        engine.advance(by: config.fireflyFirstAt + 0.05)
        engine.advance(by: engine.fireflies[0].flightDuration + 0.05)
        let padId = engine.fireflies[0].targetPadId!
        engine.advance(by: config.fireflyPerch + 0.05)
        #expect(engine.pad(padId)?.hasFirefly == false)
        #expect(engine.pad(padId)?.type == .normal)
        // Último pouso: vai embora da lagoa.
        #expect(engine.fireflies.first?.targetPadId == nil)
        engine.advance(by: engine.fireflies[0].flightDuration + 0.05)
        #expect(engine.fireflies.isEmpty)
    }

    @Test func catchingAPerchedFireflyScoresAndRemovesIt() {
        let engine = lineEngine()
        engine.advance(by: engine.config.fireflyFirstAt + 0.05)
        engine.advance(by: engine.fireflies[0].flightDuration + 0.05)
        let padId = engine.fireflies[0].targetPadId!
        // O sapo está na folha 0; as folhas 1 e 2 estão a 0,2 e 0,4 (alcance 0,3).
        if padId == 2 { engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine) }
        let before = engine.player("a")!.score
        #expect(engine.jump(playerId: "a", to: padId, tapPoint: .zero) == .jumped)
        land(engine)
        #expect(engine.player("a")!.score - before >= Scoring.firefly)
        #expect(engine.fireflies.isEmpty)
        #expect(engine.stats["a"]?.fireflies == 1)
    }

    @Test func clientSeesTheFireflyFlight() throws {
        let host = lineEngine()
        host.advance(by: host.config.fireflyFirstAt + 0.05)
        let client = GameEngine(players: [], isMirror: true)
        let snapshot = try JSONDecoder().decode(MatchSnapshot.self, from: JSONEncoder().encode(host.snapshot(matchId: 1, sequence: 1)))
        client.apply(snapshot)
        #expect(client.fireflies == host.fireflies)
        #expect(client.position(of: client.fireflies[0]) == host.position(of: host.fireflies[0]))
    }

    @Test func fireflyRhythmSpeedsUpByStage() {
        let config = GameConfig()
        #expect(config.fireflyInterval(in: .calm) > config.fireflyInterval(in: .current))
        #expect(config.fireflyInterval(in: .current) > config.fireflyInterval(in: .finalStretch))
        #expect(config.maxFireflies(in: .finalStretch) == 2)
        #expect(config.maxFireflies(in: .calm) == 1)
    }

    @Test func fireflyFliesAwayAfterItsLifetime() {
        let engine = GameEngine(players: [frog("a")], config: Self.quiet, seed: 1)
        engine.start(pads: [pad(0, 0.3, 0.5), pad(1, 0.4, 0.5, .golden, firefly: true)], startPadIds: [0])
        engine.advance(by: engine.config.fireflyLifetime + 0.1)
        #expect(engine.pad(1)?.hasFirefly == false)
    }

    @Test func elasticPadReachesFarther() {
        let engine = GameEngine(players: [frog("a")], config: Self.quiet, seed: 1)
        let far = 0.38 / PondGeometry.aspect
        engine.start(pads: [pad(0, 0.2, 0.5, .elastic), pad(1, 0.2 + far, 0.5)], startPadIds: [0])
        #expect(engine.jump(playerId: "a", to: 1) == .jumped)
    }

    // MARK: Folhas instáveis

    @Test func unstablePadSinksAndFrogFallsInTheWater() {
        let engine = lineEngine(types: [.normal, .unstable, .normal])
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        #expect(engine.pad(1)?.isSinking == true)
        engine.advance(by: engine.config.unstableSinkDelay + 0.05)
        #expect(engine.pad(1) == nil)
        let player = engine.player("a")
        #expect(player?.isInWater == true)
        #expect(player?.combo == 0)
        // Depois do mergulho, volta numa folha livre.
        engine.advance(by: engine.config.splashDuration + 0.05)
        #expect(engine.player("a")?.isInWater == false)
        #expect(engine.pad(engine.player("a")!.currentPadId) != nil)
    }

    @Test func leavingAnUnstablePadInTimeIsSafe() {
        let engine = lineEngine(types: [.normal, .unstable, .normal])
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        engine.jump(playerId: "a", to: 2, tapPoint: .zero); land(engine)
        engine.advance(by: engine.config.unstableSinkDelay + 0.05)
        #expect(engine.pad(1) == nil)
        #expect(engine.player("a")?.isInWater == false)
        #expect(engine.player("a")?.combo == 2)
    }

    @Test func unstablePadsSinkFasterInTheFinalStretch() {
        var config = Self.quiet
        config.duration = 30
        let engine = lineEngine(types: [.normal, .unstable], config: config)
        engine.advance(by: 21) // 70% do tempo
        #expect(engine.stage == .finalStretch)
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        engine.advance(by: config.finalStretchSinkDelay + 0.05)
        #expect(engine.pad(1) == nil)
    }

    // MARK: Folhas novas

    @Test func newPadsAppearDuringTheMatchWithoutOverlapping() {
        var config = GameConfig()
        config.spawnInterval = 1
        config.duration = 600
        let engine = GameEngine(players: [frog("a")], config: config, seed: 42)
        engine.start()
        let initial = engine.pads.count
        #expect(initial > 3)
        engine.advance(by: 20) // ainda na calmaria, sem correnteza
        #expect(engine.pads.count > initial)
        #expect(engine.pads.count <= config.maxPadCount + 2)
        for (i, a) in engine.pads.enumerated() {
            for b in engine.pads.dropFirst(i + 1) {
                #expect(PondGeometry.distance(a.position, b.position) >= a.radius + b.radius)
            }
        }
    }

    @Test func strandedFrogGetsAPadWithinReach() {
        var config = GameConfig()
        config.spawnInterval = 0.5
        let engine = GameEngine(players: [frog("a")], config: config, seed: 7)
        engine.start(pads: [pad(0, 0.5, 0.6)], startPadIds: [0])
        engine.advance(by: 0.6)
        let me = engine.player("a")!
        #expect(engine.pads.contains {
            $0.id != me.currentPadId && PondGeometry.distance($0.position, me.position) <= engine.reach(for: "a")
        })
    }

    @Test func sameSeedBuildsTheSamePond() {
        let first = GameEngine(players: [frog("a")], seed: 99)
        let second = GameEngine(players: [frog("a")], seed: 99)
        first.start()
        second.start()
        #expect(first.pads == second.pads)
    }

    @Test func playersStartOnDifferentPads() {
        let engine = GameEngine(players: ["a", "b", "c"].map(frog), seed: 3)
        engine.start()
        let padIds = Set(engine.players.map(\.currentPadId))
        #expect(padIds.count == 3)
    }

    // MARK: Cronômetro, fases e pausa

    @Test func timerCountsDownAndEndsTheMatch() {
        var config = Self.quiet
        config.duration = 5
        let engine = lineEngine(config: config)
        #expect(engine.secondsRemaining == 5)
        engine.advance(by: 1.5)
        #expect(engine.secondsRemaining == 4)
        engine.advance(by: 4)
        #expect(engine.phase == .finished)
        #expect(engine.secondsRemaining == 0)
        #expect(engine.jump(playerId: "a", to: 1) == .notPlaying)
    }

    @Test func tickUsesWallClockButCapsLongFrames() {
        let engine = lineEngine()
        engine.tick(now: 100)
        engine.tick(now: 100.05)
        #expect(abs(engine.clock - 0.05) < 0.0001)
        engine.tick(now: 160) // app voltou do segundo plano
        #expect(engine.clock < 0.2)
    }

    @Test func pauseFreezesTheClockAndTaps() {
        let engine = lineEngine()
        engine.togglePause()
        engine.advance(by: 3)
        #expect(engine.clock == 0)
        #expect(engine.jump(playerId: "a", to: 1) == .notPlaying)
        engine.togglePause()
        engine.advance(by: 1)
        #expect(engine.clock > 0.99)
    }

    @Test func stagesFollowTheThirdsOfTheMatch() {
        #expect(MatchStage.at(elapsed: 10, duration: 120) == .calm)
        #expect(MatchStage.at(elapsed: 50, duration: 120) == .current)
        #expect(MatchStage.at(elapsed: 100, duration: 120) == .finalStretch)
    }

    @Test func restartResetsScores() {
        let engine = lineEngine()
        engine.jump(playerId: "a", to: 1, tapPoint: .zero); land(engine)
        engine.start()
        #expect(engine.player("a")?.score == 0)
        #expect(engine.clock == 0)
        #expect(engine.phase == .playing)
    }
}
