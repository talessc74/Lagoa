import Foundation
import Testing
@testable import LagoaParty

/// Pesca de Libélulas: voo, língua, pontos, fim de rodada e rede.
@MainActor
struct DragonflyGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    private func engine(_ players: [String] = ["a"], duration: Int = 60, difficulty: Difficulty = .breeze, seed: UInt64 = 7) -> DragonflyEngine {
        let engine = DragonflyEngine(
            players: players.map(frog),
            settings: MatchSettings(mode: .dragonfly, duration: duration, difficulty: difficulty),
            seed: seed
        )
        engine.start()
        return engine
    }

    /// Espera uma libélula bem dentro da lagoa e lança a língua onde ela vai estar.
    @discardableResult
    private func catchOne(_ game: DragonflyEngine, by player: String) -> FrogTongue.Catch? {
        for _ in 0..<600 {
            let arrival = game.clock + FrogTongue.outDuration
            let seat = game.player(player)?.position ?? .zero
            let reachable = game.dragonflies.first {
                let spot = $0.position(at: arrival)
                return PondGeometry.distance(spot, DragonflyField.mouth(of: seat)) < FrogTongue.reach && (0.1...0.9).contains(spot.x)
            }
            if let reachable {
                #expect(game.launch(player, at: reachable.position(at: arrival)) == .launched)
                game.advance(by: FrogTongue.outDuration + 0.02)
                let caught = game.tongue(of: player)?.caught
                game.advance(by: FrogTongue.backDuration + 0.05)
                return caught
            }
            game.advance(by: 0.05)
        }
        return nil
    }

    /// Lança para o canto de baixo, onde nenhuma libélula voa.
    private func miss(_ game: DragonflyEngine, by player: String) {
        #expect(game.launch(player, at: CGPoint(x: 0, y: 1)) == .launched)
        game.advance(by: FrogTongue.outDuration + FrogTongue.backDuration + 0.05)
    }

    // MARK: Pontos

    @Test func douradaValeMaisEComboSomaCinco() {
        #expect(DragonflyScoring.points(for: .common, combo: 1) == 10)
        #expect(DragonflyScoring.points(for: .common, combo: 3) == 20)
        #expect(DragonflyScoring.points(for: .golden, combo: 1) == 30)
        // O bônus para de crescer no sexto acerto.
        #expect(DragonflyScoring.points(for: .common, combo: 6) == 35)
        #expect(DragonflyScoring.points(for: .common, combo: 40) == 35)
    }

    @Test func pegarSeguidoSobeOComboEErrarZera() throws {
        let game = engine()
        let first = try #require(catchOne(game, by: "a"))
        let second = try #require(catchOne(game, by: "a"))
        #expect(first.combo == 1 && second.combo == 2)
        #expect(game.player("a")?.score == first.points + second.points)
        #expect(game.player("a")?.combo == 2)

        let score = game.player("a")?.score
        miss(game, by: "a")
        #expect(game.player("a")?.combo == 0)
        #expect(game.player("a")?.score == score)
        #expect(game.stats["a"]?.misses == 1)
        #expect(game.stats["a"]?.bestCombo == 2)
        #expect(catchOne(game, by: "a")?.combo == 1)
    }

    // MARK: Libélulas

    @Test(arguments: Difficulty.allCases)
    func libelulasVoamDentroDoCeuEDouradasAparecem(difficulty: Difficulty) {
        let game = engine(duration: 60, difficulty: difficulty)
        let rules = DragonflyRules(difficulty: difficulty)
        var seen: [Int: DragonflyKind] = [:]
        while game.phase == .playing {
            game.advance(by: 0.1)
            #expect(game.dragonflies.count <= rules.maxFlying(players: 1))
            for dragonfly in game.dragonflies {
                seen[dragonfly.id] = dragonfly.kind
                #expect(DragonflyField.sky.contains(dragonfly.position(at: game.clock).y))
            }
        }
        #expect(seen.values.filter { $0 == .golden }.count >= 3)
        #expect(seen.values.filter { $0 == .common }.count > seen.values.filter { $0 == .golden }.count)
    }

    @Test func maisSaposMaisLibelulas() {
        let rules = DragonflyRules(difficulty: .breeze)
        #expect(rules.maxFlying(players: 4) == rules.maxFlying(players: 1) + 3)
    }

    @Test func todoSaposSentamEmLugaresDiferentes() {
        let game = engine(["a", "b", "c", "d"])
        #expect(Set(game.players.map(\.position.x)).count == 4)
        #expect(game.players.allSatisfy { (0.1...0.9).contains($0.position.x) && $0.position.y == DragonflyField.frogY })
    }

    // MARK: Língua

    @Test func linguaVaiVoltaESoDepoisLancaOutra() {
        let game = engine()
        #expect(game.launch("a", at: CGPoint(x: 0, y: 1)) == .launched)
        #expect(game.launch("a", at: CGPoint(x: 1, y: 1)) == .busy)
        game.advance(by: FrogTongue.outDuration + FrogTongue.backDuration + 0.05)
        #expect(game.tongues.isEmpty)
        #expect(game.launch("a", at: CGPoint(x: 1, y: 1)) == .launched)
    }

    @Test func linguaTemAlcance() {
        let mouth = CGPoint(x: 0.2, y: 0.85)
        let near = CGPoint(x: 0.3, y: 0.5)
        #expect(FrogTongue.clampedTarget(near, from: mouth) == near)
        let far = FrogTongue.clampedTarget(CGPoint(x: 3, y: -2), from: mouth)
        #expect(abs(PondGeometry.distance(mouth, far) - FrogTongue.reach) < 0.0001)
    }

    @Test func pontoQuebradoNaoLanca() {
        let game = engine()
        #expect(game.launch("a", at: CGPoint(x: CGFloat.nan, y: 0)) == .notPlaying)
        #expect(game.launch("ninguem", at: .zero) == .notPlaying)
        #expect(game.tongues.isEmpty)
    }

    /// Uma libélula só pode ir para um sapo, mesmo com as duas línguas nela.
    @Test func mesmaLibelulaSoUmPega() throws {
        let game = engine(["a", "b"])
        game.advance(by: 2)
        let arrival = game.clock + FrogTongue.outDuration
        let target = try #require(game.easiestTarget(for: "a"))
        game.launch("a", at: target)
        game.launch("b", at: target)
        game.advance(by: arrival - game.clock + 0.02)
        let caught = game.tongues.compactMap { $0.caught?.dragonflyId }
        #expect(!caught.isEmpty)
        #expect(Set(caught).count == caught.count)
        #expect(game.dragonflies.allSatisfy { !caught.contains($0.id) })
    }

    // MARK: Rodada

    @Test func acabaNoTempoEOPodioMostraOsDestaques() {
        let game = engine(["a", "b"])
        var golden = 0
        while game.phase == .playing, golden == 0 || (game.stats["a"]?.bestCombo ?? 0) < 2 {
            if catchOne(game, by: "a")?.kind == .golden { golden += 1 }
        }
        while game.phase == .playing { game.advance(by: 0.5) }
        #expect(game.phase == .finished)
        #expect(game.secondsRemaining == 0)
        #expect(game.launch("a", at: .zero) == .notPlaying)

        let summary = RoundSummary(dragonflyPlayers: game.players, stats: game.stats)
        #expect(summary.mode == .dragonfly)
        #expect(summary.scoreUnit == "pts")
        #expect(summary.placements.first?.player.id == "a")
        #expect(summary.highlights.map(\.kind) == [.bestCombo, .goldenDragonfly])
    }

    @Test func pausaParaTudo() {
        let game = engine()
        game.advance(by: 1)
        game.setPaused(true)
        let clock = game.clock
        game.advance(by: 5)
        #expect(game.clock == clock)
        #expect(game.launch("a", at: .zero) == .notPlaying)
        game.setPaused(false)
        game.advance(by: 1)
        #expect(game.clock > clock)
    }

    @Test func jogarDeNovoZeraTudo() {
        let game = engine()
        catchOne(game, by: "a")
        while game.phase == .playing { game.advance(by: 0.5) }
        game.start()
        #expect(game.phase == .playing && game.clock == 0)
        #expect(game.player("a")?.score == 0 && game.player("a")?.combo == 0)
        #expect(game.stats["a"] == DragonflyStats())
    }

    @Test func quemSaiLevaALinguaEOsOutrosFicamNoLugar() {
        let game = engine(["a", "b", "c"])
        let seat = game.player("c")?.position
        game.launch("a", at: CGPoint(x: 0, y: 1))
        game.removePlayer("a")
        #expect(game.players.map(\.id) == ["b", "c"])
        #expect(game.tongues.isEmpty)
        #expect(game.player("c")?.position == seat)
    }

    // MARK: Rede

    @Test func espelhoVeOMesmoVooEPedeAoHost() throws {
        let host = engine(["a", "b"])
        let mirror = DragonflyEngine(players: [], isMirror: true)
        var requested: [CGPoint] = []
        mirror.onTongueRequest = { requested.append($0) }
        host.advance(by: 2)
        mirror.apply(host.snapshot(matchId: 1, sequence: 1), localPlayerId: "b")

        // Sem foto nova, o cliente continua o voo sozinho e no mesmo lugar.
        host.advance(by: 0.3)
        mirror.advance(by: 0.3)
        let dragonfly = try #require(host.dragonflies.first)
        let same = try #require(mirror.dragonflies.first { $0.id == dragonfly.id })
        #expect(PondGeometry.distance(dragonfly.position(at: host.clock), same.position(at: mirror.clock)) < 0.001)

        let target = CGPoint(x: 0, y: 1)
        #expect(mirror.launch("b", at: target) == .requested)
        #expect(mirror.launch("b", at: target) == .busy)
        #expect(requested == [target])
        #expect(mirror.tongues.isEmpty)
        host.remoteLaunch("b", at: target)
        mirror.apply(host.snapshot(matchId: 1, sequence: 2), localPlayerId: "b")
        #expect(mirror.tongue(of: "b") == host.tongue(of: "b"))
        // O cliente não decide pontos nem solta libélulas.
        mirror.advance(by: 20)
        #expect(mirror.players.allSatisfy { $0.score == 0 })
        #expect(mirror.dragonflies.isEmpty)
        mirror.setPaused(true)
        #expect(!mirror.isPaused)
    }

    @Test func pedidoSemRespostaLiberaDepoisDeUmTempo() {
        let host = engine(["a", "b"])
        let mirror = DragonflyEngine(players: [], isMirror: true)
        mirror.apply(host.snapshot(matchId: 1, sequence: 1), localPlayerId: "b")
        #expect(mirror.launch("b", at: .zero) == .requested)
        mirror.advance(by: DragonflyEngine.requestTimeout + 0.1)
        #expect(mirror.launch("b", at: .zero) == .requested)
    }

    @Test func relogioDoClienteAcertaSemTranco() {
        let host = engine()
        let mirror = DragonflyEngine(players: [], isMirror: true)
        host.advance(by: 5)
        mirror.apply(host.snapshot(matchId: 1, sequence: 1), localPlayerId: "b")
        #expect(mirror.clock == host.clock)
        // Atraso pequeno: chega perto aos poucos. Grande: acerta de uma vez.
        host.advance(by: 0.1)
        let before = mirror.clock
        mirror.apply(host.snapshot(matchId: 1, sequence: 2), localPlayerId: "b")
        #expect(mirror.clock > before && mirror.clock < host.clock)
        host.advance(by: 3)
        mirror.apply(host.snapshot(matchId: 1, sequence: 3), localPlayerId: "b")
        #expect(mirror.clock == host.clock)
        // Rodada nova volta para o começo.
        host.start()
        mirror.apply(host.snapshot(matchId: 2, sequence: 4), localPlayerId: "b")
        #expect(mirror.clock == 0)
    }

    @Test func pacotesDaPescaRespeitamOHost() throws {
        let tongue = NetworkPacket.dragonflyTongue(playerId: "p", target: CGPoint(x: 0.3, y: 0.4))
        #expect(tongue.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!tongue.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(try NetworkPacket.decode(tongue.encoded()) == tongue)

        let game = engine(["a", "b", "c", "d"], difficulty: .current)
        game.advance(by: 6)
        for id in ["a", "b", "c", "d"] { game.launch(id, at: CGPoint(x: 0.5, y: 0.3)) }
        let state = NetworkPacket.dragonflyState(game.snapshot(matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        let data = try state.encoded()
        #expect(data.count < 8 * 1024)
        #expect(try NetworkPacket.decode(data) == state)
    }
}

/// A simulação da tela de escolha não pode ensinar regra errada.
struct DragonflyPreviewTests {
    @Test func simulacaoPegaTodasSeguidasETerminaNaDourada() {
        let shots = DragonflyPreview.shots
        #expect(shots.last?.dragonfly.kind == .golden)
        #expect(shots.dropLast().allSatisfy { $0.dragonfly.kind == .common })
        #expect(shots.indices.map(DragonflyPreview.points) == [10, 15, 20, 45])
        #expect(DragonflyPreview.score(at: 0) == 0)
        #expect(DragonflyPreview.score(at: DragonflyPreview.duration) == 90)
    }

    @Test func cadaPegaAconteceNoPassoCertoEDentroDoAlcance() {
        let mouth = CGPoint(x: 0.5, y: 0.82)
        let steps = DragonflyPreview.shots.map { DragonflyPreview.stepIndex(at: $0.catchTime) }
        #expect(steps == [0, 1, 1, 2])
        for shot in DragonflyPreview.shots {
            #expect((0.1...0.9).contains(shot.target.x))
            #expect(PondGeometry.distance(shot.target, mouth) < FrogTongue.reach)
        }
    }
}
