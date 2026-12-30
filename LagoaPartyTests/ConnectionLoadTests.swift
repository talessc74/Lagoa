import CoreGraphics
import Foundation
import Testing
@testable import LagoaParty

/// Rede local de mentira, que guarda os bytes e o que a sala pediu ao anúncio.
@MainActor
private final class MeteredNearby: NearbyTransport {
    struct Shipment {
        let data: Data
        let peers: [Peer]
        let reliable: Bool
    }

    var onEvent: ((TransportEvent) -> Void)?
    private(set) var sent: [Shipment] = []
    private(set) var hosting: [String] = []

    func host(name: String) { hosting.append("host") }
    func pauseHosting() { hosting.append("pause") }
    func resumeHosting() { hosting.append("resume") }
    func browse(name: String) {}
    func join(_ peer: Peer) {}
    func resetConnection() {}
    func takeOverHosting(name: String) {}
    func stopAfterSending() { stop() }
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        sent.append(Shipment(data: data, peers: peers, reliable: reliable))
    }
    func forget() { sent = [] }
}

/// O jogo não pode pesar no Wi-Fi: foto pequena, sala calada durante a partida e
/// relógio que não volta para trás.
@MainActor
struct ConnectionLoadTests {
    /// Um pedaço de Wi-Fi leva perto de 1500 bytes; a folga é da criptografia e dos cabeçalhos.
    private static let onePieceBytes = 1350

    private let nearby = MeteredNearby()
    private let room: MultipeerManager
    private let match: MatchController

    init() {
        room = MultipeerManager(nearby: nearby)
        match = MatchController(multipeer: room)
        room.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
    }

    @discardableResult
    private func enter(_ number: Int, readsCompact: Bool? = true) throws -> Peer {
        let peer = Peer(id: "p\(number)", name: "Jogador \(number)")
        nearby.onEvent?(.connected(peer))
        let hello = NetworkPacket.hello(
            playerId: UUID().uuidString, colorHex: FrogColor.allCases[number].hex, readsCompact: readsCompact
        )
        nearby.onEvent?(.received(try hello.encoded(), from: peer))
        return peer
    }

    /// Meio minuto de partida, com todo mundo pulando.
    private func play(_ mode: GameMode, startingAt start: TimeInterval = 0) {
        match.startMatch(settings: MatchSettings(mode: mode, duration: 60))
        nearby.forget()
        var rng = SeededGenerator(seed: 7)
        let ids = room.roster.map(\.id)
        for frame in 0..<1800 {
            let now = start + Double(frame) / 60
            let id = ids[frame / 12 % ids.count]
            if let engine = match.engine {
                engine.tick(now: now)
                if frame % 12 == 0, let pad = engine.pads.randomElement(using: &rng) {
                    engine.remoteJump(playerId: id, to: pad.id, aimOffset: .zero)
                }
            } else if let tag = match.tag {
                tag.tick(now: now)
                if frame % 12 == 0, let pad = tag.state.pads.randomElement(using: &rng) {
                    tag.remote(tag.state.isCroc(id) ? .swim(to: pad.center) : .hop(padId: pad.id), from: id)
                }
            }
        }
    }

    // MARK: Tamanho

    @Test(arguments: [GameMode.versus, .team, .tag])
    func aFotoDaPartidaCabeEmUmPedacoDeWiFi(mode: GameMode) throws {
        for number in 1..<MultipeerManager.maxPlayers { try enter(number) }
        // A lagoa é sorteada; várias partidas, para uma muito cheia não decidir sozinha.
        var photos: [MeteredNearby.Shipment] = []
        for number in 0..<6 {
            play(mode, startingAt: Double(number) * 60)
            photos += nearby.sent.filter { !$0.reliable }
        }
        #expect(photos.count > 1800)
        let sizes = photos.map(\.data.count).sorted()
        // Quase todas; uma ou outra, no auge da festa, pode passar.
        #expect(sizes[sizes.count * 95 / 100] <= Self.onePieceBytes, "95% até \(sizes[sizes.count * 95 / 100]) bytes")
    }

    @Test func versaoAnteriorDoAppContinuaRecebendoJSON() throws {
        let modern = try enter(1)
        let old = try enter(2, readsCompact: nil)
        play(.versus)
        let toModern = nearby.sent.filter { $0.peers == [modern] }
        let toOld = nearby.sent.filter { $0.peers == [old] }
        #expect(!toModern.isEmpty && toModern.count == toOld.count)
        #expect(toModern.allSatisfy { CompactPacket.isPacked($0.data) })
        #expect(toOld.allSatisfy { $0.data.first == UInt8(ascii: "{") })
    }

    @Test func pacoteCompactoVoltaInteiro() throws {
        let engine = GameEngine(players: (0..<5).map { PlayerState(id: "\($0)", name: "Sapo \($0)", colorHex: FrogColor.neon.hex) }, seed: 3)
        engine.start()
        engine.advance(by: 25)
        let snapshot = engine.snapshot(matchId: 2, sequence: 9)
        let data = try NetworkPacket.stateUpdate(snapshot).encodedCompact()
        #expect(CompactPacket.isPacked(data))
        #expect(try NetworkPacket.decode(data) == .stateUpdate(snapshot.shortened))
        let before = try #require(snapshot.pads.first), after = try #require(snapshot.shortened.pads.first)
        #expect(PondGeometry.distance(before.position, after.position) < 0.0002)
        // Pacote pequeno vai como sempre foi.
        #expect(try !CompactPacket.isPacked(NetworkPacket.startGame.encodedCompact()))
    }

    @Test func pacoteEstragadoOuEnormeERecusado() throws {
        #expect(throws: (any Error).self) { try NetworkPacket.decode(Data([1])) }
        #expect(throws: (any Error).self) { try NetworkPacket.decode(Data([1, 200, 13, 77, 9])) }
        // Pequeno no caminho, enorme depois de aberto.
        let bomb = try #require(CompactPacket.pack(Data(repeating: 32, count: NetworkPacket.maxPayloadBytes * 20)))
        #expect(bomb.count < NetworkPacket.maxPayloadBytes)
        #expect(CompactPacket.unpack(bomb, limit: NetworkPacket.maxPayloadBytes) == nil)
    }

    // MARK: Anúncio da sala

    @Test func aSalaNaoEAnunciadaDuranteAPartida() throws {
        try enter(1)
        #expect(nearby.hosting == ["host"])
        match.startMatch(settings: MatchSettings(mode: .versus))
        #expect(nearby.hosting == ["host", "pause"])
        // Jogar de novo, ou o próximo da lista, não liga e desliga o rádio.
        match.startMatch(settings: MatchSettings(mode: .tag))
        #expect(nearby.hosting == ["host", "pause"])
        match.closeArena()
        #expect(nearby.hosting == ["host", "pause", "resume"])
    }

    @Test func quemCaiNoMeioDaPartidaAchaASalaDeNovo() throws {
        let first = try enter(1)
        let second = try enter(2)
        match.startMatch(settings: MatchSettings(mode: .versus))
        nearby.onEvent?(.disconnected(first))
        nearby.onEvent?(.disconnected(second))
        #expect(nearby.hosting == ["host", "pause", "resume"])
        match.startMatch()
        #expect(nearby.hosting.last == "resume")
        try enter(1)
        #expect(nearby.hosting.last == "resume")
        try enter(2)
        #expect(nearby.hosting == ["host", "pause", "resume", "pause"])
    }

    @Test func jogoQueNaoComecouNaoEscondeASala() {
        // Sozinho não há pega-pega.
        match.startMatch(settings: MatchSettings(mode: .tag))
        #expect(!match.isArenaOpen)
        #expect(nearby.hosting == ["host"])
    }

    // MARK: Movimento no cliente

    @Test func fotoAtrasadaNaoFazOSapoVoltar() throws {
        let host = GameEngine(players: ["a", "b"].map { PlayerState(id: $0, name: $0, colorHex: FrogColor.ciano.hex) }, seed: 1)
        let pads = (0..<3).map { LilyPad(id: $0, position: CGPoint(x: 0.3 + 0.15 * Double($0), y: 0.5), radius: 0.06, type: .normal) }
        host.start(pads: pads, startPadIds: [0, 2])
        let client = GameEngine(players: [], isMirror: true)
        #expect(host.jump(playerId: "a", to: 1) == .jumped)
        client.apply(host.snapshot(matchId: 1, sequence: 1))
        client.advance(by: 0.15)
        let before = try #require(client.player("a")?.position.x)
        // Esta foto saiu do host há 50 ms.
        host.advance(by: 0.1)
        client.apply(host.snapshot(matchId: 1, sequence: 2))
        client.advance(by: 1.0 / 60)
        #expect(try #require(client.player("a")?.position.x) >= before)
        #expect(client.clock > 0.15)
    }

    @Test func relogioMuitoLongeCopiaODoAnfitriao() {
        #expect(MirrorClock.follow(host: 10, from: 5) == 10)
        #expect(abs(MirrorClock.follow(host: 10.1, from: 10) - 10.02) < 0.0001)
    }
}
