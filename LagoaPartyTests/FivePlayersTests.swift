import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

/// Sala com cinco: limite, cores, folhas, vaga-lumes, rodadas e pódio.
@MainActor
struct FivePlayersTests {

    nonisolated private static let names = ["Ana", "Beto", "Caio", "Duda", "Enzo"]

    private func frogs(_ count: Int = 5) -> [PlayerState] {
        (0..<count).map {
            PlayerState(id: Self.names[$0].lowercased(), name: Self.names[$0], colorHex: FrogColor.allCases[$0].hex)
        }
    }

    // MARK: Sala

    @Test func salaTemCincoLugaresEUmaCorParaCada() {
        #expect(MultipeerManager.maxPlayers == 5)
        #expect(Set(FrogColor.allCases.map(\.hex)).count >= MultipeerManager.maxPlayers)
        #expect(Set(FrogColor.allCases.map(\.displayName)).count == FrogColor.allCases.count)
        for color in FrogColor.allCases { #expect(FrogColor.validatedHex(color.hex) == color.hex) }
    }

    @Test func comCincoSoABatalhaFicaDeFora() {
        for game in GameMode.roomGames where game != .battle {
            #expect(GamePickerView.note(for: game, in: .room(playerCount: 5)) == nil, "\(game)")
        }
        #expect(GamePickerView.note(for: .battle, in: .room(playerCount: 5)) == "Só 2 jogam por vez")
    }

    // MARK: Disputa e Equipe

    @Test func ateQuatroSaposALagoaNaoMuda() {
        let config = GameConfig()
        #expect(config.maxPadCount(extraFrogs: 0) == config.maxPadCount)
        #expect(config.initialPadCount(extraFrogs: 0) == config.initialPadCount)
        #expect(config.fireflyInterval(in: .calm, extraFrogs: 0) == config.fireflyIntervalCalm)
    }

    @Test func quintoSapoTrazVagaLumesNaMesmaProporcao() {
        let config = GameConfig()
        for stage in [MatchStage.calm, .current, .finalStretch] {
            let four = config.fireflyInterval(in: stage) * 4
            #expect(abs(config.fireflyInterval(in: stage, extraFrogs: 1) * 5 - four) < 0.001)
            #expect(config.maxFireflies(in: stage, extraFrogs: 1) == config.maxFireflies(in: stage) + 1)
        }
    }

    /// Média de folhas durante um minuto de partida, com todos parados.
    private func averagePads(players: Int, seed: UInt64) -> Double {
        let engine = GameEngine(players: frogs(players), seed: seed)
        engine.start()
        var total = 0.0
        for _ in 0..<120 {
            engine.advance(by: 0.5)
            total += Double(engine.pads.count)
        }
        return total / 120
    }

    @Test func comCincoCabemMaisFolhas() {
        let seeds: [UInt64] = [1, 2, 3, 4, 5, 6]
        let four = seeds.map { averagePads(players: 4, seed: $0) }.reduce(0, +) / 6
        let five = seeds.map { averagePads(players: 5, seed: $0) }.reduce(0, +) / 6
        #expect(five > four + 1.5, "\(four) folhas com 4, \(five) com 5")
    }

    @Test(arguments: [GameMode.versus, .team], [UInt64(1), 2, 3])
    func cincoSaposComecamCadaUmNaSuaFolha(mode: GameMode, seed: UInt64) {
        let engine = GameEngine(players: frogs(), config: GameConfig(settings: MatchSettings(mode: mode)), seed: seed)
        engine.start()
        #expect(Set(engine.players.map(\.currentPadId)).count == 5)
        for _ in 0..<240 {
            engine.advance(by: 0.5)
            for pad in engine.pads {
                for other in engine.pads where other.id > pad.id {
                    let distance = PondGeometry.distance(pad.position, other.position)
                    #expect(distance >= pad.radius + other.radius, "folhas \(pad.id) e \(other.id) se encostaram")
                }
            }
        }
    }

    // MARK: Dança das Folhas

    @Test(arguments: 1...20)
    func dancaTemFolhaVaziaParaTodos(seed: Int) {
        let dance = LeafDanceEngine(players: frogs(), seed: UInt64(seed))
        #expect(dance.leaves.count == 10)
        for leaf in dance.leaves {
            #expect((0.09...0.91).contains(leaf.position.x))
            for other in dance.leaves where other.id > leaf.id {
                #expect(PondGeometry.distance(leaf.position, other.position) > DanceLeaf.radius * 2)
            }
        }
        // Todos parados em cima de uma folha: nenhuma das quatro que ficam pode ter sapo.
        for _ in 0..<2000 where dance.stage != .scramble { dance.advance(by: 0.05) }
        #expect(dance.floatingLeaves.count == 4)
        for leaf in dance.floatingLeaves {
            for frog in dance.frogs {
                #expect(PondGeometry.distance(leaf.position, frog.position) > DanceLeaf.radius)
            }
        }
    }

    // MARK: Rodadas e margem

    @Test func todosTemAVezNosJogosDeRodada() {
        let hideSeek = HideSeekEngine(players: frogs(), seed: 1)
        hideSeek.start()
        #expect(hideSeek.roundCount == 5)
        let hangman = HangmanEngine(players: frogs(), seed: 1)
        hangman.start()
        #expect(hangman.roundCount == 5)
        let tag = TagGame(players: frogs(), difficulty: .breeze, duration: 120, seed: 1)
        #expect(Set(tag.state.crocOrder).count == 5)
        #expect(Set(tag.state.frogs.map(\.padId)).count == 4)
    }

    @Test func lugaresDaPescaFicamDentroDaLagoa() {
        let seats = (0..<5).map { DragonflyField.seat($0, of: 5) }
        #expect(seats.allSatisfy { (0.1...0.9).contains($0.x) })
        #expect(PondGeometry.distance(seats[0], seats[1]) > 0.2)
    }

    @Test func quintoAAcertarNoQuizTambemPontua() {
        #expect(QuizRules.points(order: 4) == QuizRules.points(order: 3))
    }

    // MARK: Pódio

    @Test func quartoEQuintoFicamEmbaixoDoPodio() {
        var players = frogs()
        for index in players.indices { players[index].score = 50 - index * 10 }
        let summary = RoundSummary(players: players, stats: [:])
        #expect(summary.podium.map(\.rank) == [2, 1, 3])
        #expect(summary.others.map(\.rank) == [4, 5])
        #expect(summary.others.map(\.player.name) == ["Duda", "Enzo"])
    }
}
