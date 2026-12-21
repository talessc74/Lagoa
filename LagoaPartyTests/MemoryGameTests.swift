import Foundation
import Testing
@testable import LagoaParty

/// Jogo da Memória: vez de cada um, pares, fim de rodada e rede.
@MainActor
struct MemoryGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    /// Baralho fixo: folhas 0 e 1 são flor, 2 e 3 peixinho, 4 e 5 joaninha.
    private let deck: [MemoryFigure] = [.flor, .flor, .peixinho, .peixinho, .joaninha, .joaninha]

    private func engine(_ players: [String] = ["a", "b"]) -> MemoryEngine {
        let engine = MemoryEngine(players: players.map(frog), seed: 7)
        engine.start(deck: deck)
        return engine
    }

    /// Pula, espera pousar e, se já são duas folhas, espera o resultado.
    private func pick(_ engine: MemoryEngine, _ tile: Int, by player: String) {
        #expect(engine.flip(tile, by: player) == .hopping)
        engine.advance(by: MemoryEngine.hopDuration + 0.01)
        if engine.revealed.count == 2 {
            engine.advance(by: MemoryEngine.missPause + 0.01)
        }
    }

    // MARK: Tabuleiro

    @Test func cadaRitmoTemSeuNumeroDePares() {
        for (difficulty, pairs) in [(Difficulty.calm, 6), (.breeze, 8), (.current, 12)] {
            let game = MemoryEngine(players: [frog("a")], difficulty: difficulty, seed: 3)
            game.start()
            #expect(game.tiles.count == pairs * 2)
            #expect(game.pairCount == pairs)
            #expect(game.tiles.allSatisfy { $0.figure == nil && !$0.isMatched })
        }
        #expect(MemoryFigure.allCases.count >= MemoryBoard.pairCount(for: .current))
    }

    @Test func embaralhaDiferenteMasSempreEmPares() {
        let game = MemoryEngine(players: [frog("a")], difficulty: .current, seed: 11)
        game.start()
        var seen: [MemoryFigure: Int] = [:]
        for tile in game.tiles {
            #expect(game.flip(tile.id, by: "a") != .notYourTurn)
            game.advance(by: MemoryEngine.hopDuration + 0.01)
            if let figure = game.tile(tile.id)?.figure { seen[figure, default: 0] += 1 }
            game.advance(by: MemoryEngine.missPause + 0.01)
        }
        #expect(seen.values.allSatisfy { $0 == 2 })
    }

    // MARK: Regras da vez

    @Test func sapinhoPulaAntesDeRevelar() {
        let game = engine()
        #expect(game.flip(2, by: "a") == .hopping)
        #expect(game.hop?.tileId == 2)
        #expect(game.tile(2)?.figure == nil)
        #expect(game.flip(3, by: "a") == .busy)
        game.advance(by: MemoryEngine.hopDuration + 0.01)
        #expect(game.tile(2)?.figure == .peixinho)
        #expect(game.frogTileId == 2)
        #expect(game.revealed == [2])
    }

    @Test func soJogaQuemEstaNaVez() {
        let game = engine()
        #expect(game.currentPlayerId == "a")
        #expect(game.flip(0, by: "b") == .notYourTurn)
        #expect(game.hop == nil)
    }

    @Test func naoViraAMesmaFolhaDuasVezes() {
        let game = engine()
        pick(game, 0, by: "a")
        #expect(game.flip(0, by: "a") == .unavailable)
    }

    @Test func acertouFicaComOParEJogaDeNovo() {
        let game = engine()
        pick(game, 0, by: "a")
        pick(game, 1, by: "a")
        #expect(game.player("a")?.score == 1)
        #expect(game.currentPlayerId == "a")
        #expect(game.tile(0)?.matchedBy == "a")
        #expect(game.tile(1)?.figure == .flor)
        #expect(game.revealed.isEmpty)
        #expect(game.lastResult?.kind == .match)
        #expect(game.flip(0, by: "a") == .unavailable)
    }

    @Test func errouDesviraEPassaAVez() {
        let game = engine()
        pick(game, 0, by: "a")
        #expect(game.flip(2, by: "a") == .hopping)
        game.advance(by: MemoryEngine.hopDuration + 0.01)
        // As duas ficam à mostra um tempinho para todo mundo decorar.
        #expect(game.isResolving)
        #expect(game.tile(0)?.figure == .flor && game.tile(2)?.figure == .peixinho)
        #expect(game.flip(4, by: "a") == .busy)
        game.advance(by: MemoryEngine.missPause + 0.01)
        #expect(game.tile(0)?.figure == nil && game.tile(2)?.figure == nil)
        #expect(game.currentPlayerId == "b")
        #expect(game.frogTileId == nil)
        #expect(game.player("a")?.score == 0)
        #expect(game.lastResult?.kind == .miss)
        #expect(game.stats["a"]?.misses == 1)
    }

    @Test func vezGiraEntreTodosEVoltaAoPrimeiro() {
        let game = engine(["a", "b", "c"])
        for expected in ["a", "b", "c", "a"] {
            #expect(game.currentPlayerId == expected)
            pick(game, 0, by: expected)
            pick(game, 2, by: expected)
        }
    }

    @Test func achouTodosOsParesAcabaEQuemTemMaisGanha() {
        let game = engine()
        pick(game, 0, by: "a")
        pick(game, 2, by: "a")   // erra: vez da B
        pick(game, 2, by: "b")
        pick(game, 3, by: "b")   // peixinho
        pick(game, 4, by: "b")
        pick(game, 5, by: "b")   // joaninha
        #expect(game.phase == .playing)
        pick(game, 0, by: "b")
        pick(game, 1, by: "b")   // flor: acabou
        #expect(game.phase == .finished)
        #expect(game.pairsLeft == 0)
        #expect(game.player("b")?.score == 3)
        #expect(game.stats["b"]?.bestStreak == 3)
        #expect(game.flip(0, by: "b") == .notPlaying)

        let summary = RoundSummary(memoryPlayers: game.players, stats: game.stats)
        #expect(summary.placements.first?.player.id == "b")
        #expect(summary.mode == .memory)
        #expect(summary.scoreUnit == "pares")
        #expect(summary.highlights.first?.kind == .memoryStreak)
        #expect(summary.highlights.first?.value == 3)
    }

    @Test func sozinhoTambemFunciona() {
        let game = engine(["a"])
        pick(game, 0, by: "a")
        pick(game, 2, by: "a")
        #expect(game.currentPlayerId == "a")
        pick(game, 0, by: "a")
        pick(game, 1, by: "a")
        #expect(game.player("a")?.score == 1)
    }

    @Test func jogarDeNovoComecaComOProximo() {
        let game = engine()
        #expect(game.currentPlayerId == "a")
        game.start(deck: deck)
        #expect(game.currentPlayerId == "b")
        #expect(game.players.allSatisfy { $0.score == 0 })
    }

    @Test func quemSaiNaVezPassaAVezEDesvira() {
        let game = engine(["a", "b", "c"])
        pick(game, 0, by: "a")
        game.removePlayer("a")
        #expect(game.currentPlayerId == "b")
        #expect(game.revealed.isEmpty)
        #expect(game.tile(0)?.figure == nil)
        #expect(game.players.map(\.id) == ["b", "c"])
        game.removePlayer("c")
        #expect(game.currentPlayerId == "b")
    }

    // MARK: Rede

    @Test func fotoNaoEntregaFigurasEscondidas() throws {
        let game = engine()
        pick(game, 4, by: "a")
        let snapshot = game.snapshot(matchId: 1, sequence: 1)
        #expect(snapshot.tiles.compactMap(\.figure) == [.joaninha])
        let data = try NetworkPacket.memoryState(snapshot).encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("flor") && !text.contains("peixinho"))
        #expect(try NetworkPacket.decode(data) == .memoryState(snapshot))
    }

    @Test func espelhoMostraAFotoEPedeAoHost() {
        let host = engine()
        let mirror = MemoryEngine(players: [], isMirror: true)
        var requested: [Int] = []
        mirror.onFlipRequest = { requested.append($0) }
        mirror.apply(host.snapshot(matchId: 1, sequence: 1))
        #expect(mirror.tiles.count == 6)
        #expect(mirror.currentPlayerId == "a")

        // Fora da vez nem pede; na vez, pede e espera o host.
        #expect(mirror.flip(0, by: "b") == .notYourTurn)
        #expect(mirror.flip(0, by: "a") == .requested)
        #expect(requested == [0])
        #expect(mirror.flip(1, by: "a") == .busy)

        host.remoteFlip(0, by: "a")
        mirror.apply(host.snapshot(matchId: 1, sequence: 2))
        #expect(mirror.isHopping)
        host.advance(by: MemoryEngine.hopDuration + 0.01)
        mirror.apply(host.snapshot(matchId: 1, sequence: 3))
        #expect(!mirror.isHopping)
        #expect(mirror.tile(0)?.figure == .flor)
        // O espelho nunca decide nada sozinho.
        mirror.advance(by: 10)
        #expect(mirror.revealed == [0])
        #expect(mirror.remoteFlip(1, by: "a") == .notPlaying)
    }

    @Test func pedidoSemRespostaLiberaDepoisDeUmTempo() {
        let host = engine()
        let mirror = MemoryEngine(players: [], isMirror: true)
        mirror.apply(host.snapshot(matchId: 1, sequence: 1))
        #expect(mirror.flip(0, by: "a") == .requested)
        mirror.advance(by: MemoryEngine.requestTimeout + 0.1)
        #expect(mirror.flip(0, by: "a") == .requested)
    }

    @Test func pacotesDaMemoriaRespeitamOHost() {
        let flip = NetworkPacket.memoryFlip(playerId: "p", tileId: 3)
        #expect(flip.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!flip.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.memoryState(engine().snapshot(matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.requiresReliableDelivery)
    }

    @Test func memoriaEhUmModoDoLobby() {
        #expect(GameMode.allCases.contains(.memory))
        #expect(GameMode.memory.title == "Memória")
        #expect(MemoryBoard.title(for: .calm) == "6 pares")
        #expect(MemoryBoard.columns(forTiles: 12) == 4)
        #expect(MemoryBoard.columns(forTiles: 24) == 6)
    }
}
