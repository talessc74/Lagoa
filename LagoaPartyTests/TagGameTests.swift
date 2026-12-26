import Foundation
import Testing
@testable import LagoaParty

private func frogs(_ count: Int) -> [PlayerState] {
    let names = ["Ana", "Bia", "Caio", "Davi", "Enzo"]
    return (0..<count).map { PlayerState(id: names[$0].lowercased(), name: names[$0], colorHex: FrogColor.allCases[$0].hex) }
}

/// Partida já na perseguição, com a Ana de jacaré.
private func chasing(_ count: Int = 2, duration: Int = 60, seed: UInt64 = 7) -> TagGame {
    var game = TagGame(players: frogs(count), difficulty: .breeze, duration: duration, seed: seed)
    game.advance(by: TagRules.readyDuration + 0.05)
    return game
}

struct TagRulesTests {
    @Test func tempoEhDivididoPorIgual() {
        let two = TagRules(difficulty: .breeze, duration: 120, playerCount: 2)
        #expect(two.turnsPerPlayer == 2 && two.turnDuration == 30)
        let three = TagRules(difficulty: .breeze, duration: 120, playerCount: 3)
        #expect(three.turnsPerPlayer == 1 && three.turnDuration == 40)
        // Nunca curta demais para uma criança.
        #expect(TagRules(difficulty: .breeze, duration: 60, playerCount: 4).turnDuration == 20)
    }

    @Test func ritmoMudaOJacare() {
        let speeds = Difficulty.allCases.map { TagRules(difficulty: $0, duration: 60, playerCount: 2).crocSpeed }
        #expect(speeds == speeds.sorted() && Set(speeds).count == 3)
    }

    @Test(arguments: 0..<50)
    func todaFolhaTemCaminhoESobraEspaco(seed: UInt64) {
        var rng = SeededGenerator(seed: seed)
        let pads = TagGame.makePads(using: &rng)
        #expect(pads.count == 12)
        for a in pads {
            for b in pads where a.id < b.id {
                #expect(TagRules.distance(a.center, b.center) > TagRules.padRadius * 2)
            }
            #expect(a.center.x > TagRules.padRadius && a.center.x < TagRules.pondSize.width - TagRules.padRadius)
            #expect(a.center.y > TagRules.padRadius && a.center.y < 1 - TagRules.padRadius)
        }
        var reached: Set<Int> = [0]
        var queue = [pads[0]]
        while let pad = queue.popLast() {
            for next in pads where !reached.contains(next.id) && TagRules.distance(pad.center, next.center) <= TagRules.hopReach {
                reached.insert(next.id)
                queue.append(next)
            }
        }
        #expect(reached.count == pads.count)
    }

    @Test func pontoForaDaLagoaVoltaParaAAgua() {
        let point = TagRules.clamped(CGPoint(x: -3, y: 9))
        #expect(point.x >= 0 && point.y <= 1)
        #expect(TagRules.clamped(CGPoint(x: CGFloat.nan, y: 0)).x.isFinite)
    }
}

struct TagGameTests {
    @Test func ninguemSeMexeAntesDeComecar() {
        var game = TagGame(players: frogs(2), difficulty: .breeze, duration: 60, seed: 1)
        #expect(game.state.stage == .ready)
        #expect(game.state.isCroc("ana") && game.state.frogs.map(\.playerId) == ["bia"])
        #expect(game.apply(.swim(to: .zero), by: "ana") == .notNow)
        #expect(game.apply(.hop(padId: 0), by: "bia") == .notNow)
        game.advance(by: TagRules.readyDuration + 0.05)
        #expect(game.state.stage == .chase)
    }

    @Test func cadaUmSoFazOSeuPapel() {
        var game = chasing()
        let pad = game.state.reachablePads(for: game.state.frogs[0])[0]
        #expect(game.apply(.swim(to: .zero), by: "bia") == .notNow)
        #expect(game.apply(.hop(padId: pad.id), by: "ana") == .notNow)
        #expect(game.apply(.hop(padId: pad.id), by: "intruso") == .notNow)
        #expect(game.apply(.hop(padId: pad.id), by: "bia") == .hopping)
    }

    @Test func puloLongeOuFolhaOcupadaNaoVale() {
        var game = chasing(3)
        game.arrange { $0.frogs[0].padId = 0; $0.frogs[1].padId = 1 }
        #expect(game.apply(.hop(padId: 11), by: "bia") == .tooFar)
        #expect(game.apply(.hop(padId: 1), by: "bia") == .taken)
        #expect(game.apply(.hop(padId: 99), by: "bia") == .notNow)
    }

    @Test func toqueNoMeioDoPuloSaiAoPousar() {
        var game = chasing()
        game.arrange { $0.frogs[0].padId = 1 }
        #expect(game.apply(.hop(padId: 2), by: "bia") == .hopping)
        game.advance(by: 0.2)
        #expect(game.apply(.hop(padId: 3), by: "bia") == .queued)
        game.advance(by: TagRules.hopDuration + TagRules.hopRest)
        #expect(game.state.frogs[0].padId == 3)
        #expect(game.state.frogs[0].hop != nil)
    }

    @Test func jacareNadaNaVelocidadeDoRitmo() {
        var game = chasing()
        game.arrange { $0.croc.position = CGPoint(x: 0.1, y: 0.95); $0.frogs[0].padId = 3 }
        game.apply(.swim(to: CGPoint(x: 1.2, y: 0.95)), by: "ana")
        game.advance(by: 1)
        #expect(abs(game.state.croc.position.x - 0.1 - game.state.rules.crocSpeed) < 0.02)
        game.advance(by: 4)
        #expect(game.state.croc.target == nil)
        #expect(abs(game.state.croc.position.x - 1.2) < 0.001)
    }

    @Test func jacarePegaGanhaPontosEOSapoVoltaComBolha() {
        var game = chasing()
        game.arrange { $0.croc.position = $0.position(of: $0.frogs[0]) }
        game.advance(by: 0.05)
        #expect(game.state.frogs[0].isCaught)
        #expect(game.state.player("ana")?.score == TagRules.catchPoints)
        #expect(game.state.stats["ana"]?.catches == 1)
        #expect(game.state.crocIsGiggling)
        game.advance(by: TagRules.returnDelay + 0.05)
        let frog = game.state.frogs[0]
        #expect(!frog.isCaught && game.state.hasBubble(frog))
        // Com bolha, nem encostando.
        game.arrange { $0.croc.position = $0.position(of: $0.frogs[0]) }
        game.advance(by: 0.5)
        #expect(!game.state.frogs[0].isCaught)
        game.advance(by: TagRules.bubbleDuration)
        #expect(game.state.stats["ana"]?.catches == 2)
    }

    @Test func noArOSapoEstaASalvo() {
        var game = chasing()
        game.arrange { $0.frogs[0].padId = 5 }
        game.apply(.hop(padId: 6), by: "bia")
        for _ in 0..<12 {
            game.arrange { $0.croc.position = $0.position(of: $0.frogs[0]) }
            game.advance(by: 0.03)
            #expect(!game.state.frogs[0].isCaught)
        }
    }

    @Test func moedaValePontosNoPouso() {
        var game = chasing()
        game.arrange {
            $0.croc.position = CGPoint(x: 0.05, y: 0.95)
            $0.frogs[0].padId = 2
            $0.coins = [TagCoin(id: 900, padId: 3, bornAt: 0)]
        }
        game.apply(.hop(padId: 3), by: "bia")
        #expect(game.state.player("bia")?.score == 0)
        game.advance(by: TagRules.hopDuration + 0.05)
        #expect(game.state.player("bia")?.score == TagRules.coinPoints)
        #expect(!game.state.coins.contains { $0.id == 900 })
    }

    @Test func moedasNascemEmFolhasLivresSemPassarDoLimite() {
        var game = chasing(4)
        for _ in 0..<30 {
            game.advance(by: 0.5)
            guard game.state.isChasing else { break }
            #expect(game.state.coins.count <= TagRules.maxCoins)
            #expect(Set(game.state.coins.map(\.padId)).count == game.state.coins.count)
        }
        #expect(!game.state.coins.isEmpty)
    }

    @Test func quemEscapaGanhaBonusEOsPapeisGiram() {
        var game = chasing(3, duration: 60)
        let turn = game.state.rules.turnDuration
        game.arrange { $0.frogs[1].timesCaught = 1 }
        game.advance(by: turn)
        #expect(game.state.stage == .recap)
        #expect(game.state.player("bia")?.score == TagRules.escapePoints)
        #expect(game.state.player("caio")?.score == 0)
        game.advance(by: TagRules.recapDuration + 0.05)
        #expect(game.state.stage == .ready && game.state.isCroc("bia"))
        #expect(Set(game.state.frogs.map(\.playerId)) == ["ana", "caio"])
    }

    @Test(arguments: 2...5)
    func todosSaoJacareOMesmoNumeroDeVezes(count: Int) {
        var game = TagGame(players: frogs(count), difficulty: .calm, duration: 120, firstCroc: 1, seed: 3)
        #expect(game.state.isCroc("bia"))
        var seen: [Int: String] = [:]
        for _ in 0..<4000 where game.state.phase == .playing {
            seen[game.state.turnIndex] = game.state.croc.playerId
            game.advance(by: 0.1)
        }
        #expect(game.state.phase == .finished)
        let turns = Dictionary(grouping: seen.values, by: { $0 }).mapValues(\.count)
        #expect(turns.count == count && Set(turns.values).count == 1)
    }

    @Test func jacareSaiuComecaARodadaDoProximo() {
        var game = chasing(3)
        game.removePlayer("ana")
        #expect(game.state.phase == .playing && game.state.stage == .ready)
        #expect(game.state.isCroc("bia") && game.state.frogs.map(\.playerId) == ["caio"])
        game.removePlayer("caio")
        #expect(game.state.phase == .finished)
    }

    @Test func sapoSaiuARodadaContinua() {
        var game = chasing(3)
        game.removePlayer("bia")
        #expect(game.state.stage == .chase && game.state.isCroc("ana"))
        #expect(!game.state.crocOrder.contains("bia"))
    }
}

struct TagBotTests {
    /// Só computadores jogando: as partidas acabam e os dois lados pontuam.
    @Test(arguments: Difficulty.allCases)
    func partidaDeComputadoresEhEquilibrada(difficulty: Difficulty) {
        var catches = 0
        var coins = 0
        var turns = 0
        for seed in 0..<20 {
            var rng = SeededGenerator(seed: UInt64(seed) + 100)
            var game = TagGame(players: frogs(3), difficulty: difficulty, duration: 120, seed: UInt64(seed))
            var bots = game.state.players.map { TagBot(playerId: $0.id, difficulty: difficulty) }
            turns += game.state.crocOrder.count
            while game.state.phase == .playing {
                for index in bots.indices {
                    if let move = bots[index].move(in: game.state, using: &rng) { game.apply(move, by: bots[index].playerId) }
                }
                game.advance(by: 1.0 / 30.0)
            }
            catches += game.state.stats.values.reduce(0) { $0 + $1.catches }
            coins += game.state.stats.values.reduce(0) { $0 + $1.coins }
        }
        let perTurn = Double(catches) / Double(turns)
        #expect((0.5...8).contains(perTurn), "\(perTurn) sapos por rodada")
        #expect(Double(coins) / Double(turns) > 3)
    }
}

@MainActor
struct TagEngineTests {
    private let ana = frogs(1)

    @Test func treinoTemComputadorDeJacareEDepoisEuSou() {
        let engine = TagEngine(players: ana, localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .practice, seed: 5)
        #expect(engine.state.players.count == 3)
        #expect(!engine.isLocalCroc)
        #expect(Set(engine.state.players.map(\.colorHex)).count == 3)
        #expect(engine.state.crocOrder.contains("ana"))
    }

    @Test func pausaParaORelogioSoNoTreino() {
        let practice = TagEngine(players: ana, localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .practice, seed: 5)
        practice.setPaused(true)
        practice.tick(now: 10)
        practice.tick(now: 10.2)
        #expect(practice.state.clock == 0)
        let host = TagEngine(players: frogs(2), localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .host, seed: 5)
        host.setPaused(true)
        #expect(!host.isPaused)
    }

    @Test func clienteSoPedeEMostraAFotoDoHost() {
        let host = TagEngine(players: frogs(2), localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .host, seed: 5)
        host.advance(by: TagRules.readyDuration + 0.05)
        let client = TagEngine(mirroring: TagSnapshot(matchId: 1, sequence: 1, state: host.state), localPlayerId: "bia")
        var sent: [TagMove] = []
        client.onMove = { sent.append($0) }
        let pad = client.state.reachablePads(for: client.state.frogs[0])[0]
        #expect(client.tap(at: pad.center) == .requested)
        #expect(sent == [.hop(padId: pad.id)])
        #expect(client.state.frogs[0].hop == nil)
        // Longe demais: avisa na hora, sem incomodar o host.
        let origin = client.state.position(of: client.state.frogs[0])
        let far = client.state.pads.max { TagRules.distance($0.center, origin) < TagRules.distance($1.center, origin) }!
        #expect(client.tap(at: far.center) == .tooFar)
        #expect(sent.count == 1)
        host.remote(sent[0], from: "bia")
        host.advance(by: 0.03)
        client.apply(TagSnapshot(matchId: 1, sequence: 2, state: host.state))
        #expect(client.state.frogs[0].padId == pad.id)
        // Sem foto nova, o relógio do cliente não passa do fim da rodada.
        client.advance(by: 500)
        #expect(client.state.stage == .chase && client.state.secondsLeft == 0)
    }

    @Test func arrastarNaoEntopeARede() {
        let host = TagEngine(players: frogs(2), localPlayerId: "bia", difficulty: .breeze, duration: 60, mode: .host, seed: 5)
        host.advance(by: TagRules.readyDuration + 0.05)
        let client = TagEngine(mirroring: TagSnapshot(matchId: 1, sequence: 1, state: host.state), localPlayerId: "ana")
        var sent = 0
        client.onMove = { _ in sent += 1 }
        for _ in 0..<60 {
            client.steer(to: CGPoint(x: 0.6, y: 0.4), ended: false)
            client.advance(by: 1.0 / 60.0)
        }
        #expect((5...11).contains(sent))
        client.steer(to: CGPoint(x: 0.7, y: 0.4), ended: true)
        #expect((6...12).contains(sent))
    }

    @Test func quemAssisteNaoJoga() {
        let host = TagEngine(players: frogs(2), localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .host, seed: 5)
        host.advance(by: TagRules.readyDuration + 0.05)
        let guest = TagEngine(mirroring: TagSnapshot(matchId: 1, sequence: 1, state: host.state), localPlayerId: "zeca")
        #expect(guest.isWatching)
        #expect(guest.tap(at: guest.state.pads[0].center) == .notNow)
        #expect(guest.steer(to: .zero, ended: true) == .notNow)
    }

    @Test func outraPartidaTrocaQuemComecaDeJacare() {
        let host = TagEngine(players: frogs(3), localPlayerId: "ana", difficulty: .breeze, duration: 60, mode: .host, seed: 5)
        #expect(host.state.isCroc("ana"))
        host.restart(players: frogs(3), difficulty: .calm, duration: 60)
        #expect(host.state.isCroc("bia"))
        #expect(host.state.players.allSatisfy { $0.score == 0 })
    }
}

struct TagNetworkTests {
    @Test func pacotesVaoEVoltamIguais() throws {
        var game = chasing(4)
        game.advance(by: 5)
        let packets: [NetworkPacket] = [
            .tagState(TagSnapshot(matchId: 2, sequence: 9, state: game.state)),
            .tagMove(playerId: "bia", move: .hop(padId: 3)),
            .tagMove(playerId: "ana", move: .swim(to: CGPoint(x: 0.5, y: 0.25))),
        ]
        for packet in packets {
            let data = try packet.encoded()
            #expect(try NetworkPacket.decode(data) == packet)
            #expect(data.count < NetworkPacket.maxPayloadBytes / 4)
        }
    }

    @Test func soOHostMandaOEstado() {
        let state = NetworkPacket.tagState(TagSnapshot(matchId: 1, sequence: 1, state: chasing().state))
        let move = NetworkPacket.tagMove(playerId: "bia", move: .hop(padId: 1))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(move.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!move.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.requiresReliableDelivery && move.requiresReliableDelivery)
    }

    @Test func cadaAcontecimentoTocaUmaVezSo() {
        var game = chasing()
        var reader = TagEventReader()
        _ = reader.fresh(in: game.state)
        game.arrange { $0.frogs[0].padId = 1 }
        game.apply(.hop(padId: 2), by: "bia")
        #expect(reader.fresh(in: game.state).map(\.kind) == [.hop])
        game.advance(by: 0.1)
        #expect(reader.fresh(in: game.state).isEmpty)
        // Partida nova: a contagem recomeça e os sons também.
        var other = chasing()
        other.arrange { $0.clock = 0; $0.frogs[0].padId = 1 }
        game.advance(by: 5)
        _ = reader.fresh(in: game.state)
        other.apply(.hop(padId: 2), by: "bia")
        #expect(reader.fresh(in: other.state).contains { $0.kind == .hop })
    }
}

struct TagSummaryTests {
    @Test func podioEDestaquesDoPegaPega() {
        var players = frogs(3)
        players[0].score = 60
        players[1].score = 90
        let stats = ["ana": TagStats(coins: 0, catches: 2, escapes: 0), "bia": TagStats(coins: 4, catches: 0, escapes: 1)]
        let summary = RoundSummary(tagPlayers: players, stats: stats)
        #expect(summary.mode == .tag)
        #expect(summary.placements.map(\.player.id) == ["bia", "ana", "caio"])
        #expect(summary.highlights.map(\.kind) == [.tagCatches, .tagCoins])
        #expect(summary.highlights.map(\.value) == [2, 4])
        #expect(summary.scoreUnit == "pts")
    }
}
