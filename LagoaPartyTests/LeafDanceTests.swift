import Foundation
import CoreGraphics
import Testing
@testable import LagoaParty

/// Dança das Folhas: música, corrida, quem sai, quem vence e rede.
@MainActor
struct LeafDanceTests {

    private func player(_ id: String) -> PlayerState {
        PlayerState(id: id, name: id.uppercased(), colorHex: FrogColor.esmeralda.hex)
    }

    private func engine(_ ids: [String] = ["a", "b", "c"], difficulty: Difficulty = .breeze, seed: UInt64 = 7) -> LeafDanceEngine {
        LeafDanceEngine(players: ids.map(player), difficulty: difficulty, seed: seed)
    }

    /// Avança até a etapa pedida (com limite, para um erro não travar o teste).
    private func run(_ game: LeafDanceEngine, to stage: DanceStage, limit: TimeInterval = 60) {
        var elapsed: TimeInterval = 0
        while game.stage != stage, elapsed < limit {
            game.advance(by: 0.02)
            elapsed += 0.02
        }
        #expect(game.stage == stage)
    }

    /// Uma dança inteira: os `winners` pegam uma folha cada, os outros ficam parados.
    private func playDance(_ game: LeafDanceEngine, winners: [String]) {
        run(game, to: .scramble)
        for (id, leaf) in zip(winners, game.floatingLeaves) {
            #expect(game.tap(at: leaf.position, by: id) != .out)
        }
        run(game, to: .reveal)
    }

    // MARK: Folhas

    @Test(arguments: [2, 3, 4, 5])
    func sobraUmaFolhaAMenosQueOsSapos(count: Int) {
        let game = engine((0..<count).map { "p\($0)" })
        #expect(game.floatingLeaves.count == LeafDanceEngine.leafCount(for: game.players.count))
        run(game, to: .scramble)
        #expect(game.floatingLeaves.count == count - 1)
    }

    @Test(arguments: 1...20)
    func folhaComSapoEmCimaNuncaSobra(seed: Int) {
        // Os sapos começam em cima de folhas e ficam parados a música toda.
        let game = engine(["a", "b", "c", "d"], seed: UInt64(seed))
        run(game, to: .scramble)
        for leaf in game.floatingLeaves {
            for frog in game.frogs {
                #expect(PondGeometry.distance(leaf.position, frog.position) > DanceLeaf.radius)
            }
        }
    }

    @Test(arguments: 1...20)
    func folhasNaoSeEncostamECabemNaLagoa(seed: Int) {
        let leaves = engine(seed: UInt64(seed)).leaves
        for leaf in leaves {
            #expect((0.1...0.9).contains(leaf.position.x) && (0.25...0.86).contains(leaf.position.y))
            for other in leaves where other.id != leaf.id {
                #expect(PondGeometry.distance(leaf.position, other.position) > DanceLeaf.radius * 2)
            }
        }
    }

    // MARK: Música

    @Test func comMusicaPulaParaQualquerLugar() {
        let game = engine()
        run(game, to: .music)
        let target = CGPoint(x: 0.5, y: 0.55)
        #expect(game.tap(at: target, by: "a") == .hopping)
        #expect(game.tap(at: CGPoint(x: 0.2, y: 0.55), by: "a") == .queued)
        game.advance(by: 1)
        // O toque no ar foi guardado e virou o pulo seguinte.
        game.advance(by: 1)
        #expect(game.frog("a")?.hop == nil)
        #expect(game.frog("a")?.position == CGPoint(x: 0.2, y: 0.55))
        #expect(game.frog("a")?.leafId == nil)
    }

    @Test func toqueForaDaLagoaFicaNaBeirada() {
        let game = engine()
        game.tap(at: CGPoint(x: -3, y: 9), by: "a")
        #expect(game.frog("a")?.hop?.to == CGPoint(x: 0.05, y: 0.93))
        #expect(game.tap(at: CGPoint(x: CGFloat.nan, y: 0), by: "b") == .notPlaying)
    }

    @Test func musicaDuraUmTempoSorteadoDentroDoRitmo() {
        var lengths: Set<Int> = []
        for seed in 1...12 {
            let game = engine(difficulty: .current, seed: UInt64(seed))
            run(game, to: .music)
            let start = game.clock
            run(game, to: .scramble)
            let length = game.clock - start
            #expect((2.9...8.1).contains(length))
            lengths.insert(Int(length * 10))
        }
        #expect(lengths.count > 6)
    }

    // MARK: Corrida

    @Test func quemPousaPrimeiroFicaComAFolha() throws {
        let game = engine(["a", "b"])
        run(game, to: .music)
        // A fica perto do meio; B, no canto.
        game.tap(at: CGPoint(x: 0.5, y: 0.55), by: "a")
        game.tap(at: CGPoint(x: 0.05, y: 0.93), by: "b")
        run(game, to: .scramble)
        let leaf = try #require(game.floatingLeaves.first)
        #expect(game.tap(at: leaf.position, by: "a") == .hopping)
        run(game, to: .reveal)
        #expect(game.leaves.first { $0.id == leaf.id }?.ownerId == "a")
        #expect(game.lastOut == ["b"])
        #expect(game.frog("b")?.outInDance == 1)
        run(game, to: .finished)
        #expect(game.winnerId == "a")
        #expect(game.tap(at: leaf.position, by: "a") == .notPlaying)
    }

    @Test func quemChegaDepoisCaiDoLadoETentaOutra() throws {
        let game = engine()
        run(game, to: .scramble)
        let leaf = game.floatingLeaves[0]
        let other = game.floatingLeaves[1]
        #expect(game.tap(at: leaf.position, by: "a") == .hopping)
        #expect(game.tap(at: leaf.position, by: "b") == .hopping)
        game.advance(by: 1.2)
        let owner = try #require(game.leaves.first { $0.id == leaf.id }?.ownerId)
        let late = owner == "a" ? "b" : "a"
        #expect(game.stage == .scramble)
        #expect(game.frog(late)?.leafId == nil)
        #expect(game.tap(at: leaf.position, by: late) == .taken)
        #expect(game.tap(at: other.position, by: owner) == .safe)
        #expect(game.tap(at: other.position, by: late) == .hopping)
        run(game, to: .reveal)
        #expect(game.lastOut == ["c"])
    }

    @Test func toqueVizinhoDaFolhaValeELongeNao() {
        let game = engine()
        run(game, to: .scramble)
        let leaf = game.floatingLeaves[0]
        let near = PondGeometry.point(from: leaf.position, distance: DanceLeaf.radius * 1.3, angle: .pi / 2)
        #expect(game.tap(at: CGPoint(x: 0.5, y: -2), by: "a") == .water)
        #expect(game.frog("a")?.hop == nil)
        #expect(game.tap(at: near, by: "a") == .hopping)
        #expect(game.frog("a")?.hop?.to == leaf.position)
    }

    @Test func ninguemPegouFolhaNinguemSai() {
        let game = engine()
        run(game, to: .reveal)
        #expect(game.lastOut.isEmpty)
        #expect(game.dancing.count == 3)
        run(game, to: .ready)
        #expect(game.danceNumber == 2)
    }

    // MARK: Partida inteira

    @Test func quatroSaposDancamTresVezesAteSobrarUm() {
        let game = engine(["a", "b", "c", "d"])
        playDance(game, winners: ["a", "b", "c"])
        #expect(game.lastOut == ["d"])
        run(game, to: .music)
        #expect(game.tap(at: CGPoint(x: 0.5, y: 0.5), by: "d") == .out)
        playDance(game, winners: ["a", "b"])
        #expect(game.lastOut == ["c"])
        playDance(game, winners: ["b"])
        run(game, to: .finished)
        #expect(game.winnerId == "b")
        #expect(game.danceNumber == 3)
    }

    @Test func jogarDeNovoTrazTodoMundoDeVolta() {
        let game = engine(["a", "b"])
        playDance(game, winners: ["a"])
        run(game, to: .finished)
        game.rematch(players: ["a", "b", "c"].map(player), difficulty: .calm)
        #expect(game.stage == .ready && game.danceNumber == 1)
        #expect(game.dancing.count == 3 && game.winnerId == nil)
        #expect(game.difficulty == .calm)
    }

    @Test func quemSaiDaSalaLiberaAFolha() throws {
        let game = engine()
        run(game, to: .scramble)
        let leaf = game.floatingLeaves[0]
        game.tap(at: leaf.position, by: "a")
        game.advance(by: 1.2)
        #expect(game.frog("a")?.leafId == leaf.id)
        game.removePlayer("a")
        #expect(game.leaves.first { $0.id == leaf.id }?.ownerId == nil)
        #expect(game.stage == .scramble)
        game.removePlayer("b")
        #expect(game.stage == .finished)
        #expect(game.winnerId == "c")
    }

    // MARK: Treino

    @Test(arguments: Difficulty.allCases)
    func treinoTerminaMesmoComACriancaParada(difficulty: Difficulty) {
        let game = LeafDanceEngine.practice(player: player("local"), difficulty: difficulty, seed: 5)
        #expect(game.players.count == LeafDanceEngine.practiceFrogs)
        #expect(Set(game.players.map(\.colorHex)).count == 4)
        run(game, to: .finished, limit: 200)
        #expect(game.winnerId != nil && game.winnerId != "local")
    }

    // MARK: Rede

    @Test func fotoVaiEVoltaENaoContaOSegredo() throws {
        let game = engine()
        run(game, to: .music)
        game.tap(at: CGPoint(x: 0.4, y: 0.5), by: "a")
        let snapshot = game.snapshot(matchId: 1, sequence: 2)
        let data = try NetworkPacket.danceState(snapshot).encoded()
        #expect(try NetworkPacket.decode(data) == .danceState(snapshot))
        #expect(data.count < NetworkPacket.maxPayloadBytes / 4)
        // Com a música tocando, todas as folhas parecem iguais e não há hora de parar.
        #expect(snapshot.leaves.allSatisfy { $0.sankAt == nil })
        #expect(!String(decoding: data, as: UTF8.self).contains("EndsAt"))
        let hop = NetworkPacket.danceHop(playerId: "b", point: CGPoint(x: 0.25, y: 0.5))
        #expect(try NetworkPacket.decode(hop.encoded()) == hop)
    }

    @Test func espelhoPedeAoHostENaoDecideNada() throws {
        let host = engine()
        let mirror = LeafDanceEngine(players: [], isMirror: true)
        var requests: [CGPoint] = []
        mirror.onHopRequest = { requests.append($0) }
        run(host, to: .scramble)
        mirror.apply(host.snapshot(matchId: 1, sequence: 1))
        let leaf = try #require(mirror.floatingLeaves.first)

        #expect(mirror.tap(at: CGPoint(x: 0.5, y: -2), by: "b") == .water)
        #expect(mirror.tap(at: leaf.position, by: "b") == .requested)
        #expect(requests == [leaf.position])
        #expect(mirror.frog("b")?.hop == nil)
        #expect(mirror.remoteTap(at: leaf.position, by: "b") == .notPlaying)

        #expect(host.remoteTap(at: requests[0], by: "b") == .hopping)
        mirror.apply(host.snapshot(matchId: 1, sequence: 2))
        #expect(mirror.frog("b")?.hop?.leafId == leaf.id)
        // O relógio do espelho anda, mas quem pousa o sapo é o host.
        mirror.advance(by: 20)
        #expect(mirror.stage == .scramble)
        #expect(mirror.frog("b")?.leafId == nil)
    }

    @Test func hostMandaFotoQuandoMudaEAoMenosUmaPorSegundo() {
        let game = engine()
        var count = 0
        game.onChange = { count += 1 }
        game.advance(by: 0.02)
        count = 0
        game.tap(at: CGPoint(x: 0.5, y: 0.5), by: "a")
        #expect(count == 1)
        run(game, to: .music)
        count = 0
        for _ in 0..<150 { game.advance(by: 0.02) }
        #expect((2...6).contains(count))
    }

    @Test func pacotesDaDancaRespeitamOHost() {
        let hop = NetworkPacket.danceHop(playerId: "p", point: .zero)
        #expect(hop.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!hop.isAccepted(localIsHost: false, senderIsHost: true))
        let state = NetworkPacket.danceState(engine().snapshot(matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.requiresReliableDelivery)
    }
}

/// Música e simulação da tela de escolha.
struct LeafDanceTuneTests {
    @Test func musicaTemOTamanhoCertoENaoEstoura() {
        let samples = LeafDanceTune.samples()
        #expect(samples.count == Int(LeafDanceTune.duration * SoundSynth.sampleRate))
        let peak = samples.map(abs).max() ?? 0
        #expect(peak > 0.5 && peak <= 0.56)
        #expect(LeafDanceTune.melody.allSatisfy { $0.beat < Double(LeafDanceTune.beats) })
    }

    @Test func wavTemCabecalhoCerto() {
        let data = LeafDanceTune.wav([0, 1, -1], sampleRate: 44_100)
        #expect(data.count == 44 + 6)
        #expect(String(decoding: data.prefix(4), as: UTF8.self) == "RIFF")
        #expect(Array(data[40..<44]) == [6, 0, 0, 0])
        #expect(Array(data[44..<50]) == [0, 0, 0xFF, 0x7F, 0x01, 0x80])
    }

    @Test func simulacaoSegueAsRegras() {
        #expect(LeafDancePreview.kept.count == LeafDancePreview.dancers.count - 1)
        #expect(Set(LeafDancePreview.dancers.compactMap(\.leaf)) == Set(LeafDancePreview.kept))
        #expect(LeafDancePreview.musicStops == LeafDancePreview.start(of: 1))
        for dancer in LeafDancePreview.dancers {
            // Quando a música para, ninguém está em cima de uma folha que vai sobrar.
            let spot = dancer.track.pose(at: LeafDancePreview.musicStops).point
            for index in LeafDancePreview.kept {
                let leaf = LeafDancePreview.leaves[index]
                #expect(hypot(spot.x - leaf.x, spot.y - leaf.y) > 15)
            }
            if let leaf = dancer.leaf {
                #expect(dancer.track.pose(at: LeafDancePreview.start(of: 2)).point == LeafDancePreview.leaves[leaf])
            }
        }
    }
}
