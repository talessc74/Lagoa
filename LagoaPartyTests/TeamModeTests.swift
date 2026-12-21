import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

/// Ajustes da partida e modo Equipe (flor gigante e placar somado).
@MainActor
struct TeamModeTests {

    nonisolated private static let quietTeam: GameConfig = {
        var config = GameConfig(settings: MatchSettings(mode: .team, duration: 120, difficulty: .breeze))
        config.spawnInterval = 10_000
        return config
    }()

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id, colorHex: "#2EAD5B")
    }

    /// Folha comum, flor gigante no meio, folha comum (0,2 de altura entre elas).
    private func giantEngine(players: [String] = ["a", "b"], startPadIds: [Int] = [0, 2], config: GameConfig = TeamModeTests.quietTeam) -> GameEngine {
        let engine = GameEngine(players: players.map(frog), config: config, seed: 1)
        let step = 0.2 / PondGeometry.aspect
        let pads = [
            LilyPad(id: 0, position: CGPoint(x: 0.3, y: 0.5), radius: 0.06, type: .normal),
            LilyPad(id: 1, position: CGPoint(x: 0.3 + step, y: 0.5), radius: 0.1, type: .giant),
            LilyPad(id: 2, position: CGPoint(x: 0.3 + 2 * step, y: 0.5), radius: 0.06, type: .normal),
            LilyPad(id: 3, position: CGPoint(x: 0.3 + step, y: 0.75), radius: 0.06, type: .normal),
        ]
        engine.start(pads: pads, startPadIds: startPadIds)
        return engine
    }

    private func land(_ engine: GameEngine) {
        engine.advance(by: engine.config.jumpDuration + 0.05)
    }

    // MARK: Ajustes

    @Test func ajustesViramRegrasDoMotor() {
        let calm = GameConfig(settings: MatchSettings(mode: .versus, duration: 60, difficulty: .calm))
        let breeze = GameConfig(settings: MatchSettings(mode: .team, duration: 120, difficulty: .breeze))
        let current = GameConfig(settings: MatchSettings(mode: .versus, duration: 180, difficulty: .current))
        #expect(calm.duration == 60)
        #expect(current.duration == 180)
        #expect(breeze.mode == .team)
        #expect(calm.mode == .versus)
        // Brisa é o jogo de sempre.
        var plain = GameConfig()
        plain.mode = .team
        #expect(breeze == plain)
        #expect(calm.unstableRate < breeze.unstableRate && breeze.unstableRate < current.unstableRate)
        #expect(calm.unstableSinkDelay > breeze.unstableSinkDelay && breeze.unstableSinkDelay > current.unstableSinkDelay)
        #expect(calm.driftAmplitude < current.driftAmplitude)
    }

    @Test func equipeComDoisSaposComecaComUmaFlorGigante() {
        let team = GameEngine(players: ["a", "b"].map(frog), config: GameConfig(settings: MatchSettings(mode: .team)), seed: 5)
        team.start()
        #expect(team.pads.filter { $0.type == .giant }.count == 1)
        #expect(team.players.allSatisfy { team.pad($0.currentPadId)?.type == .normal })

        let versus = GameEngine(players: ["a", "b"].map(frog), config: GameConfig(settings: MatchSettings(mode: .versus)), seed: 5)
        versus.start()
        #expect(versus.pads.allSatisfy { $0.type != .giant })

        let alone = GameEngine(players: ["a"].map(frog), config: GameConfig(settings: MatchSettings(mode: .team)), seed: 5)
        alone.start()
        #expect(alone.pads.allSatisfy { $0.type != .giant })
    }

    @Test func disputaContinuaIgualComAMesmaSemente() {
        let before = GameEngine(players: ["a", "b"].map(frog), seed: 21)
        let after = GameEngine(players: ["a", "b"].map(frog), config: GameConfig(settings: MatchSettings()), seed: 21)
        before.start()
        after.start()
        #expect(before.pads == after.pads)
    }

    // MARK: Flor gigante

    @Test func doisJuntosNaFlorGiganteGanhamCinquentaCada() {
        let engine = giantEngine()
        #expect(engine.jump(playerId: "a", to: 1, tapPoint: .zero) == .jumped)
        land(engine)
        #expect(engine.player("a")?.score == Scoring.landing)
        #expect(engine.pad(1)?.type == .giant)

        // Cabem dois: o segundo pode pular.
        #expect(engine.jump(playerId: "b", to: 1, tapPoint: .zero) == .jumped)
        land(engine)
        #expect(engine.player("a")?.score == Scoring.landing + Scoring.assist)
        #expect(engine.player("b")?.score == Scoring.landing + Scoring.assist)
        #expect(engine.stats["a"]?.assists == 1)
        #expect(engine.stats["b"]?.assists == 1)
        #expect(engine.teamScore == 2 * (Scoring.landing + Scoring.assist))
        // A flor já foi usada e vira folha comum.
        #expect(engine.pad(1)?.type == .normal)
        // Um ao lado do outro, não empilhados.
        let a = engine.player("a")!.position
        let b = engine.player("b")!.position
        #expect(abs(a.x - b.x) > 0.02)
        #expect(engine.effects.contains { $0.kind == .score("+50 juntos!", big: true) })
    }

    @Test func terceiroSapoNaoCabeNaFlorGigante() {
        let engine = giantEngine(players: ["a", "b", "c"], startPadIds: [0, 2, 3])
        engine.jump(playerId: "a", to: 1, tapPoint: .zero)
        engine.jump(playerId: "b", to: 1, tapPoint: .zero)
        #expect(engine.jump(playerId: "c", to: 1, tapPoint: .zero) == .occupied)
    }

    @Test func folhaComumContinuaParaUmSoSapo() {
        let engine = giantEngine()
        #expect(engine.capacity(of: 0) == 1)
        #expect(engine.capacity(of: 1) == 2)
        #expect(engine.jump(playerId: "b", to: 0) == .occupied)
    }

    @Test func naDisputaAFlorGiganteNaoDaAssistencia() {
        var config = Self.quietTeam
        config.mode = .versus
        let engine = giantEngine(config: config)
        engine.jump(playerId: "a", to: 1, tapPoint: .zero)
        land(engine)
        engine.jump(playerId: "b", to: 1, tapPoint: .zero)
        land(engine)
        #expect(engine.player("a")?.score == Scoring.landing)
        #expect(engine.player("b")?.score == Scoring.landing)
        #expect(engine.stats["a"]?.assists == 0)
    }

    // MARK: Rede

    @Test func clienteSabeQueEModoEquipe() throws {
        let host = giantEngine()
        let snapshot = host.snapshot(matchId: 1, sequence: 1)
        #expect(snapshot.mode == .team)
        let decoded = try JSONDecoder().decode(MatchSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
        let client = GameEngine(players: [], isMirror: true)
        client.apply(decoded)
        #expect(client.config.mode == .team)
        #expect(client.pad(1)?.type == .giant)
    }

    // MARK: Som, vibração e pódio

    @Test func assistenciaTocaUmSomSo() {
        func frogState(score: Int, assists: Int, jumping: Bool = false) -> FeedbackFrame.Frog {
            FeedbackFrame.Frog(score: score, combo: 1, isJumping: jumping, isInWater: false, padId: 1,
                               centerLandings: 0, fireflies: 0, jumpFromElastic: false, assists: assists)
        }
        let before = FeedbackFrame(phase: .playing, secondsRemaining: 90, frogs: [
            "a": frogState(score: 10, assists: 0), "b": frogState(score: 0, assists: 0, jumping: true),
        ], mode: .team)
        let after = FeedbackFrame(phase: .playing, secondsRemaining: 90, frogs: [
            "a": frogState(score: 60, assists: 1), "b": frogState(score: 60, assists: 1),
        ], mode: .team)
        let events = after.events(since: before, localPlayerId: "a")
        #expect(events == [.assist(local: true)])
    }

    @Test func fimDaEquipeEVitoriaDeTodos() {
        func frogState(_ score: Int) -> FeedbackFrame.Frog {
            FeedbackFrame.Frog(score: score, combo: 0, isJumping: false, isInWater: false, padId: 1,
                               centerLandings: 0, fireflies: 0, jumpFromElastic: false)
        }
        let playing = FeedbackFrame(phase: .playing, secondsRemaining: 1, frogs: ["a": frogState(10), "b": frogState(90)], mode: .team)
        let finished = FeedbackFrame(phase: .finished, secondsRemaining: 0, frogs: ["a": frogState(10), "b": frogState(90)], mode: .team)
        #expect(finished.events(since: playing, localPlayerId: "a") == [.finished(localWon: true)])
    }

    @Test func podioDaEquipeSomaEDestacaADupla() {
        let players = [
            PlayerState(id: "a", name: "Bia", colorHex: "#3FA34D", score: 120),
            PlayerState(id: "b", name: "Téo", colorHex: "#2BA6C4", score: 80),
        ]
        var stats: [String: PlayerStats] = ["a": PlayerStats(), "b": PlayerStats()]
        stats["a"]?.assists = 2
        stats["b"]?.assists = 2
        let summary = RoundSummary(players: players, stats: stats, mode: .team)
        #expect(summary.teamScore == 200)
        #expect(summary.mode == .team)
        let teamwork = summary.highlights.first { $0.kind == .teamwork }
        #expect(teamwork?.names == "Bia e Téo")
        #expect(teamwork?.detail == "Bia e Téo · pousos juntos")
        #expect(teamwork?.title == "Dupla dinâmica")
    }
}
