import Foundation
import Testing
@testable import LagoaParty

/// Regras que todo jogo precisa cumprir para aparecer na tela de escolha.
/// Valem sozinhas para jogos novos, porque percorrem `GameMode.allCases`.
@MainActor
struct GameCatalogTests {
    @Test(arguments: GameMode.allCases)
    func todoJogoTemTextosCurtos(game: GameMode) {
        let info = game.info
        #expect(!info.title.isEmpty && info.title.count <= 20)
        #expect(!info.tagline.isEmpty && info.tagline.count <= 40)
        #expect((1...4).contains(info.players.lowerBound) && info.players.upperBound <= MultipeerManager.maxPlayers)
        for step in info.scene.steps {
            #expect(!step.caption.isEmpty && step.caption.count <= 38, "\(step.caption)")
        }
    }

    @Test(arguments: GameMode.allCases)
    func todaSimulacaoEhCurtaECabeNosPassos(game: GameMode) {
        let scene = game.info.scene
        #expect((2...4).contains(scene.steps.count))
        #expect((6...14).contains(scene.duration))
        for step in scene.steps {
            #expect(step.duration >= 2, "Tempo para ler: \(step.caption)")
            #expect((0..<step.duration).contains(step.still))
        }
    }

    @Test(arguments: GameMode.allCases)
    func todoJogoExplicaComoJogar(game: GameMode) {
        let rules = game.info.rules
        #expect((3...8).contains(rules.count))
        #expect(Set(rules.map(\.title)).count == rules.count)
        for rule in rules {
            #expect(!rule.title.isEmpty && rule.title.count <= 20, "\(rule.title)")
            #expect(!rule.detail.isEmpty && rule.detail.count <= 90, "\(rule.detail)")
        }
    }

    /// A Batalha e a Memória não têm folha rachada, vaga-lume nem combo.
    @Test func regrasDasFolhasSoNosJogosDaLagoa() {
        let withCombo = GameMode.allCases.filter { $0.info.rules.contains { $0.title == "Combo" } }
        #expect(withCombo == [.versus, .team])
    }

    @Test func titulosNaoSeRepetem() {
        #expect(Set(GameMode.allCases.map(\.info.title)).count == GameMode.allCases.count)
    }
}

struct GamePreviewTimelineTests {
    @Test func roteiroRepeteDoComeco() {
        let total = VersusPreview.duration
        #expect(VersusPreview.looped(0) == 0)
        #expect(abs(VersusPreview.looped(total + 1) - 1) < 0.001)
        #expect(VersusPreview.looped(-3) == 0)
    }

    @Test func passoAcompanhaORelogio() {
        #expect(VersusPreview.stepIndex(at: 0) == 0)
        #expect(VersusPreview.stepIndex(at: VersusPreview.start(of: 1)) == 1)
        #expect(VersusPreview.stepIndex(at: VersusPreview.duration + 5) == VersusPreview.steps.count - 1)
    }

    @Test(arguments: GameMode.allCases)
    func quadroParadoFicaNoMesmoPasso(game: GameMode) {
        let scene = game.info.scene
        for index in scene.steps.indices {
            let still = scene.stillTime(at: scene.start(of: index) + 0.1)
            #expect(scene.stepIndex(at: still) == index)
        }
    }

    @Test func puloSaiSobeEPousa() {
        let target = CGPoint(x: 50, y: 20)
        let track = HopTrack(start: .zero, hops: [HopTrack.Hop(at: 1, to: target)])
        #expect(track.pose(at: 0.9) == HopTrack.Pose(point: .zero, lift: 0))
        let middle = track.pose(at: 1 + HopTrack.hopDuration / 2)
        #expect(abs(middle.point.x - 25) < 0.01 && middle.lift > 0.99)
        #expect(track.pose(at: 2) == HopTrack.Pose(point: target, lift: 0))
    }
}

/// A simulação não pode ensinar regra errada.
struct GamePreviewRulesTests {
    @Test func disputaTerminaComMaisPontosParaQuemGanhaACoroa() {
        let end = VersusPreview.start(of: 2)
        let green = VersusPreview.score(VersusPreview.greenHops, at: end)
        let blue = VersusPreview.score(VersusPreview.blueHops, at: end)
        #expect(green == 120)
        #expect(blue == 20)
    }

    @Test func equipePousaJuntaESomaNoMesmoPlacar() {
        #expect(TeamPreview.greenHops.last?.at == TeamPreview.yellowHops.last?.at)
        #expect(TeamPreview.score(at: 0) == 0)
        #expect(TeamPreview.score(at: TeamPreview.start(of: 2)) == 140)
    }

    @Test func batalhaSegueAsRegrasDoJogo() {
        let rules = BattlePreview.rules
        #expect(rules.isValidLayout(Set(BattlePreview.myFrogs)))
        #expect(rules.isValidLayout(BattlePreview.hiddenFrogs))
        let results = BattlePreview.shots.map { rules.result(of: $0.point, frogs: BattlePreview.hiddenFrogs) }
        #expect(results == [.splash, .ripple, .frog, .frog])
    }

    @Test func memoriaTemSoParesEErraAntesDeAcertar() {
        let board = MemoryPreview.board
        for figure in Set(board) {
            #expect(board.filter { $0 == figure }.count == 2)
        }
        let hops = MemoryPreview.hops.map { board[$0.tile] }
        #expect(hops[0] != hops[1])
        #expect(hops[2] == hops[3])
        #expect(MemoryPreview.openness(of: 5, at: MemoryPreview.start(of: 2)) == 0)
        #expect(MemoryPreview.openness(of: 0, at: MemoryPreview.duration) == 1)
    }
}

@MainActor
struct GamePickerRulesTests {
    @Test func sozinhoNuncaFicaSemSaida() {
        #expect(GamePickerView.action(for: .versus, in: .solo) == .play)
        #expect(GamePickerView.action(for: .battle, in: .solo) == .play)
        #expect(GamePickerView.action(for: .memory, in: .solo) == .play)
        #expect(GamePickerView.action(for: .leafDance, in: .solo) == .play)
        #expect(GamePickerView.action(for: .team, in: .solo) == .createRoom)
    }

    @Test(arguments: GameMode.allCases)
    func naSalaOBotaoSoEscolhe(game: GameMode) {
        #expect(GamePickerView.action(for: game, in: .room(playerCount: 1)) == .chooseForRoom)
    }

    @Test func avisaQuandoFaltaOuSobraGente() {
        #expect(GamePickerView.note(for: .battle, in: .room(playerCount: 1)) == "Precisa de 2 sapinhos na sala")
        #expect(GamePickerView.note(for: .battle, in: .room(playerCount: 2)) == nil)
        #expect(GamePickerView.note(for: .battle, in: .room(playerCount: 3)) == "Só 2 jogam por vez")
        #expect(GamePickerView.note(for: .battle, in: .solo) == "Você contra o computador")
    }
}

/// A simulação do Pega-pega usa os pontos do jogo de verdade.
struct TagPreviewRulesTests {
    @Test func pegaPegaSomaMoedasEDepoisPegaComoJacare() {
        #expect(TagPreview.score(at: 0) == 0)
        #expect(TagPreview.score(at: TagPreview.start(of: 2)) == TagRules.coinPoints * 2)
        #expect(TagPreview.catchTime > TagPreview.start(of: 2) && TagPreview.catchTime < TagPreview.duration)
        #expect(TagPreview.score(at: TagPreview.duration) == TagRules.coinPoints * 2 + TagRules.catchPoints)
    }

    @MainActor @Test func pegaPegaDaParaJogarSozinho() {
        #expect(GamePickerView.action(for: .tag, in: .solo) == .play)
        #expect(GamePickerView.note(for: .tag, in: .room(playerCount: 1)) == "Precisa de 2 sapinhos na sala")
        #expect(GamePickerView.note(for: .tag, in: .room(playerCount: 4)) == nil)
    }
}
