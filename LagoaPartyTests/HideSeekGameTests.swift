import Foundation
import Testing
@testable import LagoaParty

/// Esconde-esconde de Vaga-lume: esconder, procurar, trocar a vez e guardar segredo.
@MainActor
struct HideSeekGameTests {

    private func frog(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    /// Calmaria: 4 colunas × 3 fileiras (folhas 0 a 11).
    private func engine(_ players: [String] = ["a", "b"], difficulty: Difficulty = .calm) -> HideSeekEngine {
        let engine = HideSeekEngine(players: players.map(frog), difficulty: difficulty, seed: 7)
        engine.start()
        return engine
    }

    private func hop(_ engine: HideSeekEngine, _ leaves: Int..., by player: String) {
        for leaf in leaves {
            #expect(engine.tap(leaf, by: player) == .hopping)
            engine.advance(by: HideSeekEngine.hopDuration + 0.01)
        }
    }

    private func finishReveal(_ engine: HideSeekEngine) {
        engine.advance(by: HideSeekEngine.revealTime + 0.01)
    }

    // MARK: Lagoa e brilho

    @Test func distanciaContaPulosComDiagonal() {
        let board = HideSeekBoard(difficulty: .calm)
        #expect(board.leafCount == 12)
        #expect(board.distance(from: 0, to: 5) == 1)
        #expect(board.distance(from: 0, to: 11) == 3)
        #expect(board.canHop(from: nil, to: 4))
        #expect(!board.canHop(from: nil, to: 5))
        // Fim de uma fileira e começo da outra não são vizinhas.
        #expect(!board.canHop(from: 3, to: 4))
        #expect(!board.canHop(from: 0, to: 0))
        #expect(!board.canHop(from: 0, to: -1) && !board.canHop(from: 11, to: 12))
    }

    @Test func brilhoAumentaQuandoChegaPerto() {
        #expect(HideSeekGlow(distance: 0) == nil)
        #expect((1...5).map { HideSeekGlow(distance: $0) } == [.boiling, .hot, .warm, .cold, .cold])
        let levels = HideSeekGlow.allCases
        for (colder, hotter) in zip(levels, levels.dropFirst()) {
            #expect(colder.strength < hotter.strength)
            #expect(colder.blinkPeriod > hotter.blinkPeriod)
        }
        // Piscar depressa demais faz mal.
        #expect(levels.allSatisfy { $0.blinkPeriod >= 0.5 })
    }

    // MARK: Rodada

    @Test func soOVagalumeEscondeESoDepoisProcuram() {
        let game = engine()
        #expect(game.hiderId == "a" && game.stage == .hiding)
        #expect(game.tap(0, by: "b") == .notNow)
        #expect(game.tap(7, by: "a") == .hidden)
        #expect(game.stage == .seeking)
        #expect(game.tap(6, by: "a") == .notNow)
        #expect(game.tap(6, by: "b") == .tooFar)
        #expect(game.tap(4, by: "b") == .hopping)
        #expect(game.tap(0, by: "b") == .busy)
    }

    @Test func brilhoAcompanhaOSapoAteAchar() {
        let game = engine()
        game.tap(7, by: "a")
        #expect(game.glow(for: "b") == nil)
        hop(game, 4, by: "b")
        #expect(game.glow(for: "b") == .warm)
        hop(game, 5, by: "b")
        #expect(game.glow(for: "b") == .hot)
        hop(game, 6, by: "b")
        #expect(game.glow(for: "b") == .boiling)
        #expect(game.searched == [4, 5, 6])
        hop(game, 7, by: "b")
        #expect(game.stage == .reveal)
        #expect(game.player("b")?.score == 7 && game.player("a")?.score == 0)
        #expect(game.lastResult?.hops == 4 && game.lastResult?.points == 7)
        #expect(game.finds == ["b": 1])
        #expect(game.lastResult?.finderId == "b" && game.lastResult?.leaf == 7)
        #expect(game.hiddenLeaf(for: "b") == 7)
    }

    // MARK: Pontos por saltos

    @Test func menosSaltosValemMais() {
        #expect((1...12).map(HideSeekScoring.find) == [10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 1, 1])
    }

    /// Mesmo esconderijo: quem vai direto ganha mais do que quem fica dando voltas.
    @Test func caminhoDiretoGanhaMaisQueDarVoltas() {
        func score(_ path: [Int]) -> Int? {
            let game = engine()
            game.tap(5, by: "a")
            for leaf in path { hop(game, leaf, by: "b") }
            return game.player("b")?.score
        }
        #expect(score([4, 5]) == 9)
        #expect(score([0, 4, 8, 4, 0, 5]) == 5)
    }

    @Test func premioNaTelaEOQueARodadaDa() {
        let game = engine()
        game.tap(5, by: "a")
        #expect(game.hops(of: "b") == 0 && game.prize(for: "b") == 10)
        hop(game, 4, by: "b")
        #expect(game.hops(of: "b") == 1 && game.prize(for: "b") == 9)
        // No ar, o salto já conta e o prêmio não muda até pousar.
        game.tap(5, by: "b")
        #expect(game.hops(of: "b") == 2 && game.prize(for: "b") == 9)
        game.advance(by: HideSeekEngine.hopDuration + 0.01)
        #expect(game.player("b")?.score == 9)
    }

    @Test func saltosRecomecamNaRodadaSeguinteEToqueRecusadoNaoConta() {
        let game = engine(["a", "b", "c"])
        game.tap(4, by: "a")
        #expect(game.tap(7, by: "b") == .tooFar)
        #expect(game.hops(of: "b") == 0)
        hop(game, 0, 4, by: "b")
        finishReveal(game)
        #expect(game.hiderId == "b" && game.hops(of: "c") == 0 && game.prize(for: "a") == 10)
    }

    /// Host com a versão anterior do app não manda os saltos e dava 1 ponto.
    @Test func resultadoDeVersaoAntigaAindaAbre() throws {
        let old = Data(#"{"serial":1,"hiderId":"a","finderId":"b","leaf":5}"#.utf8)
        let result = try JSONDecoder().decode(HideSeekResult.self, from: old)
        #expect(result.hops == nil && result.points == 1)
    }

    @Test func quemPousaPrimeiroGanhaMesmoNoMesmoQuadro() {
        let game = engine(["a", "b", "c"])
        game.tap(4, by: "a")
        game.tap(4, by: "c")
        game.advance(by: 0.1)
        game.tap(4, by: "b")
        // Um quadro atrasado pega os dois pousos de uma vez.
        game.advance(by: 1)
        #expect(game.lastResult?.finderId == "c")
        #expect(game.player("b")?.score == 0)
        #expect(game.frogs["b"]?.hopTo == nil)
    }

    @Test func acabouOTempoOPontoEDoVagalume() {
        let game = engine()
        game.tap(7, by: "a")
        game.advance(by: HideSeekEngine.seekTime + 0.1)
        #expect(game.stage == .reveal)
        #expect(game.player("a")?.score == HideSeekScoring.escape)
        #expect(game.lastResult?.finderId == nil && game.lastResult?.hops == nil)
        #expect(game.lastResult?.points == HideSeekScoring.escape)
        #expect(game.finds.isEmpty)
    }

    @Test func demorouParaEsconderOJogoEscolhe() {
        let game = engine()
        game.advance(by: HideSeekEngine.hideTime + 0.1)
        #expect(game.stage == .seeking)
        let leaf = game.hiddenLeaf(for: "a")
        #expect(leaf.map { game.board.column(of: $0) > 0 } == true)
    }

    @Test func aVezDeEsconderPassaParaOProximo() {
        let game = engine(["a", "b", "c"])
        var hiders: [String?] = []
        while game.phase == .playing {
            hiders.append(game.hiderId)
            game.tap(5, by: game.hiderId ?? "")
            game.advance(by: HideSeekEngine.seekTime + 0.1)
            finishReveal(game)
        }
        #expect(hiders == ["a", "b", "c"])
        #expect(game.phase == .finished)
        #expect(game.players.map(\.score) == [5, 5, 5])
        game.start()
        #expect(game.hiderId == "b")
        #expect(game.players.allSatisfy { $0.score == 0 })
    }

    @Test func emDuplaCadaUmSeEscondeDuasVezes() {
        #expect(engine().roundCount == 4)
        #expect(engine(["a", "b", "c", "d"]).roundCount == 4)
    }

    @Test func sozinhoOComputadorEsconde() {
        let game = engine(["a"])
        #expect(game.hiderId == nil && game.roundCount == HideSeekEngine.practiceRounds)
        #expect(game.tap(0, by: "a") == .notNow)
        var leaves: [Int] = []
        while game.phase == .playing {
            game.advance(by: HideSeekEngine.computerHideTime + 0.1)
            // Nem no treino a tela sabe onde ele está.
            #expect(game.hiddenLeaf(for: "a") == nil)
            game.advance(by: HideSeekEngine.seekTime + 0.1)
            leaves.append(game.hiddenLeaf(for: "a") ?? -1)
            finishReveal(game)
        }
        #expect(leaves.count == HideSeekEngine.practiceRounds)
        #expect(leaves.allSatisfy { game.board.contains($0) && game.board.column(of: $0) > 0 })
        #expect(zip(leaves, leaves.dropFirst()).allSatisfy { $0 != $1 })
        #expect(game.player("a")?.score == 0)
    }

    // MARK: Quem sai

    @Test func vagalumeSaiuPulaARodada() {
        let game = engine(["a", "b", "c"])
        game.tap(5, by: "a")
        game.removePlayer("a")
        #expect(game.hiderId == "b" && game.stage == .hiding)
        #expect(game.round == 1 && game.roundCount == 2)
        #expect(game.players.allSatisfy { $0.score == 0 })
    }

    @Test func quemProcuraSaiuARodadaContinua() {
        let game = engine(["a", "b", "c"])
        game.tap(5, by: "a")
        game.tap(4, by: "c")
        game.removePlayer("c")
        game.advance(by: 1)
        #expect(game.stage == .seeking && game.hiderId == "a")
        #expect(game.roundCount == 2)
        #expect(game.frogs["c"] == nil)
    }

    @Test func sobrouUmSoAcaba() {
        let game = engine()
        game.tap(5, by: "a")
        game.removePlayer("b")
        #expect(game.phase == .finished)
    }

    // MARK: Rede e segredo

    @Test func esconderijoNaoVaiNaFotoDeQuemProcura() throws {
        let game = engine(["a", "b", "c"])
        game.tap(7, by: "a")
        hop(game, 4, by: "b")

        let seeker = game.snapshot(for: "b", matchId: 1, sequence: 1)
        #expect(seeker.hiddenLeaf == nil && seeker.lastResult == nil)
        #expect(seeker.glow == .warm)
        let data = try NetworkPacket.hideSeekState(seeker).encoded()
        #expect(!String(decoding: data, as: UTF8.self).contains("hiddenLeaf"))
        #expect(try NetworkPacket.decode(data) == .hideSeekState(seeker))

        // Cada um recebe só o próprio brilho; quem assiste não recebe nada.
        #expect(game.snapshot(for: "c", matchId: 1, sequence: 1).glow == nil)
        let watcher = game.snapshot(for: "z", matchId: 1, sequence: 1)
        #expect(watcher.hiddenLeaf == nil && watcher.glow == nil)
        #expect(game.snapshot(for: "a", matchId: 1, sequence: 1).hiddenLeaf == 7)
    }

    /// Trocar só o esconderijo, com o mesmo brilho, não muda nada na foto.
    @Test func fotoIgualParaEsconderijosComOMesmoBrilho() {
        let snapshots = [3, 7, 11].map { leaf in
            let game = engine()
            game.tap(leaf, by: "a")
            hop(game, 4, by: "b")
            return game.snapshot(for: "b", matchId: 1, sequence: 1)
        }
        #expect(snapshots[0] == snapshots[1] && snapshots[1] == snapshots[2])
    }

    @Test func rodadaNovaNaoCarregaOEsconderijoNovo() {
        let game = engine()
        game.tap(4, by: "a")
        hop(game, 4, by: "b")
        #expect(game.snapshot(for: "b", matchId: 1, sequence: 1).hiddenLeaf == 4)
        finishReveal(game)
        #expect(game.hiderId == "b")
        game.tap(9, by: "b")
        let view = game.snapshot(for: "a", matchId: 1, sequence: 2)
        #expect(view.hiddenLeaf == nil && view.lastResult?.leaf == 4)
    }

    @Test func espelhoPedeAoHostESegueAFoto() {
        let host = engine()
        let mirror = HideSeekEngine(players: [], isMirror: true)
        var moves: [HideSeekMove] = []
        mirror.onMove = { moves.append($0) }
        host.tap(7, by: "a")
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 1), for: "b")
        #expect(mirror.tap(6, by: "b") == .tooFar)
        #expect(mirror.tap(4, by: "b") == .requested)
        #expect(mirror.tap(0, by: "b") == .busy)
        #expect(moves == [.hop(leaf: 4)])

        host.remote(.hop(leaf: 4), from: "b")
        host.advance(by: HideSeekEngine.hopDuration + 0.01)
        mirror.apply(host.snapshot(for: "b", matchId: 1, sequence: 2), for: "b")
        #expect(mirror.glow(for: "b") == .warm)
        #expect(mirror.hiddenLeaf(for: "b") == nil)
        // O espelho não decide nada sozinho, nem quando o tempo zera.
        mirror.advance(by: 100)
        #expect(mirror.stage == .seeking && mirror.timeLeft == 0)
        #expect(mirror.remote(.hop(leaf: 5), from: "b") == .notNow)
    }

    @Test func pedidoSemRespostaLiberaDepoisDeUmTempo() {
        let host = engine()
        let mirror = HideSeekEngine(players: [], isMirror: true)
        mirror.apply(host.snapshot(for: "a", matchId: 1, sequence: 1), for: "a")
        #expect(mirror.tap(3, by: "a") == .requested)
        #expect(mirror.tap(3, by: "a") == .busy)
        mirror.advance(by: HideSeekEngine.requestTimeout + 0.1)
        #expect(mirror.tap(3, by: "a") == .requested)
    }

    @Test func hostRecusaPedidoForaDeHora() {
        let game = engine()
        #expect(game.remote(.hide(leaf: 3), from: "b") == .notNow)
        #expect(game.remote(.hop(leaf: 3), from: "a") == .notNow)
        #expect(game.remote(.hide(leaf: 99), from: "a") == .notNow)
        #expect(game.stage == .hiding)
        #expect(game.remote(.hide(leaf: 3), from: "a") == .hidden)
        #expect(game.remote(.hide(leaf: 5), from: "a") == .notNow)
        #expect(game.hiddenLeaf(for: "a") == 3)
    }

    @Test func pacotesRespeitamOHost() {
        let move = NetworkPacket.hideSeekMove(playerId: "p", move: .hide(leaf: 3))
        #expect(move.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!move.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.hideSeekState(engine().snapshot(for: "b", matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(move.requiresReliableDelivery && state.requiresReliableDelivery)
    }

    /// "Me escondi na folha 3" só pode sair do cliente para o host.
    @Test func clienteSoMandaJogadaParaOHost() {
        let host = Peer(id: "h", name: "host")
        let sibling = Peer(id: "i", name: "irmão")
        #expect(MultipeerManager.recipients(role: .client, connected: [sibling, host], host: host) == [host])
        #expect(MultipeerManager.recipients(role: .client, connected: [sibling], host: nil).isEmpty)
        #expect(MultipeerManager.recipients(role: .host, connected: [sibling, host], host: nil) == [sibling, host])
    }

    // MARK: Pódio e simulação

    @Test func podioDestacaQuemAchouMais() {
        var a = frog("a")
        var b = frog("b")
        a.score = 1
        b.score = 3
        let summary = RoundSummary(hideSeekPlayers: [a, b], finds: ["b": 3])
        #expect(summary.placements.first?.player.id == "b")
        #expect(summary.mode == .hideSeek)
        #expect(summary.highlights.map(\.kind) == [.fireflyHunter])
        #expect(summary.highlights.first?.value == 3)
    }

    @Test func simulacaoSegueAsRegras() {
        var leaf: Int?
        for hop in HideSeekPreview.hops {
            #expect(HideSeekPreview.board.canHop(from: leaf, to: hop.leaf))
            leaf = hop.leaf
        }
        #expect(leaf == HideSeekPreview.hiddenLeaf)
        #expect(HideSeekPreview.hidesAt < HideSeekPreview.hops[0].at)
        let glows = HideSeekPreview.hops.dropLast().compactMap { HideSeekPreview.glow(at: $0.at + 0.6)?.rawValue }
        #expect(glows == [2, 3, 4])
        #expect(HideSeekPreview.foundAt >= HideSeekPreview.start(of: 2))
        #expect(HideSeekPreview.foundAt < HideSeekPreview.duration)
        #expect(HideSeekPreview.points == 7)
    }
}
