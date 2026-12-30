import Foundation
import Testing
@testable import LagoaParty

/// Rede de mentira em que o teste decide quando a conexão cai e volta.
@MainActor
private final class ShakyNearby: NearbyTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var calls: [String] = []
    private(set) var sent: [NetworkPacket] = []

    func host(name: String) {}
    func browse(name: String) {}
    func join(_ peer: Peer) { calls.append("join") }
    func resetConnection() { calls.append("reset") }
    func pauseHosting() {}
    func resumeHosting() {}
    func takeOverHosting(name: String) {}
    func stopAfterSending() { stop() }
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws { sent.append(try NetworkPacket.decode(data)) }
    func forget() { sent = [] }
}

/// Espera a condição, com folga de sobra: num Mac carregado os relógios do app atrasam.
@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    let limit = ContinuousClock.now + .seconds(60)
    while !condition(), ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(10)) }
}

/// Anfitrião numa rede que cai toda hora (roteamento do celular, restaurante).
@MainActor
struct HeldSeatTests {
    private let nearby = ShakyNearby()
    private let room: MultipeerManager
    private let match: MatchController
    private let bento = Peer(id: "1", name: "Bento"), bia = Peer(id: "2", name: "Bia")

    init() throws {
        room = MultipeerManager(nearby: nearby)
        match = MatchController(multipeer: room)
        room.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        try enter(bento, as: "bento")
    }

    private func enter(_ peer: Peer, as playerId: String) throws {
        nearby.onEvent?(.connected(peer))
        let hello = NetworkPacket.hello(playerId: playerId, colorHex: FrogColor.ciano.hex, readsCompact: true)
        nearby.onEvent?(.received(try hello.encoded(), from: peer))
    }

    @Test func quemCaiEVoltaContinuaNaMesmaPartida() throws {
        match.startMatch(settings: MatchSettings(mode: .memory))
        let memory = try #require(match.memory)
        nearby.onEvent?(.disconnected(bento))
        #expect(room.connectedPeers.isEmpty && room.playerId(for: bento) == nil)
        #expect(memory.players.map(\.id) == [room.localPlayerId, "bento"])

        nearby.forget()
        try enter(bento, as: "bento")
        #expect(match.memory === memory && memory.players.map(\.id) == [room.localPlayerId, "bento"])
        #expect(room.roster.count == 2 && room.playerId(for: bento) == "bento")
        #expect(room.messages.last?.text == "Bento voltou para a sala")
        // Recebe a partida de novo assim que se apresenta.
        #expect(nearby.sent.contains { if case .memoryState = $0 { true } else { false } })
    }

    @Test(arguments: [GameMode.versus, .battle, .quiz, .leafDance, .race, .tag, .hideSeek, .dragonfly, .frogWord, .hangman])
    func quedaCurtaNaoTiraDeNenhumJogo(mode: GameMode) throws {
        match.startMatch(settings: MatchSettings(mode: mode))
        #expect(match.isArenaOpen)
        nearby.onEvent?(.disconnected(bento))
        try enter(bento, as: "bento")
        #expect(match.isArenaOpen && !match.isMatchOver)
        #expect(room.roster.map(\.id) == [room.localPlayerId, "bento"])
    }

    @Test func quemNaoVoltaPerdeOLugar() async throws {
        room.seatHold = .milliseconds(20)
        match.startMatch(settings: MatchSettings(mode: .memory))
        nearby.onEvent?(.disconnected(bento))
        #expect(room.roster.count == 2)
        try await waitUntil { room.roster.count == 1 }
        #expect(match.memory?.players.map(\.id) == [room.localPlayerId])
        #expect(room.messages.last?.text == "Bento saiu da sala")
    }

    @Test func quemVoltouNaoPerdeOLugarDepois() async throws {
        room.seatHold = .milliseconds(20)
        match.startMatch(settings: MatchSettings(mode: .memory))
        nearby.onEvent?(.disconnected(bento))
        try enter(bento, as: "bento")
        try await Task.sleep(for: .milliseconds(200))
        #expect(room.roster.count == 2 && match.memory?.players.count == 2)
    }

    @Test func foraDaPartidaOLugarNaoEspera() throws {
        nearby.onEvent?(.disconnected(bento))
        #expect(room.roster.count == 1)
        try enter(bento, as: "bento")
        match.startMatch(settings: MatchSettings(mode: .memory))
        nearby.onEvent?(.disconnected(bento))
        match.closeArena()
        #expect(room.roster.count == 1)
    }

    @Test func outroAparelhoNaoPegaOLugarGuardado() throws {
        match.startMatch(settings: MatchSettings(mode: .memory))
        nearby.onEvent?(.disconnected(bento))
        try enter(bia, as: "bento")
        #expect(room.playerId(for: bia) == nil)
        try enter(bento, as: "bento")
        #expect(room.playerId(for: bento) == "bento")
    }

    @Test func salaNuncaPassaDoLimiteComLugarGuardado() throws {
        match.startMatch(settings: MatchSettings(mode: .memory))
        nearby.onEvent?(.disconnected(bento))
        for number in 1..<MultipeerManager.maxPlayers {
            try enter(Peer(id: "n\(number)", name: "Novo"), as: "n\(number)")
        }
        #expect(room.roster.count == MultipeerManager.maxPlayers)
        #expect(!room.roster.contains { $0.id == "bento" })
    }
}

/// Convidado tentando entrar numa rede ruim.
@MainActor
struct JoinRetryTests {
    private let nearby = ShakyNearby()
    private let room: MultipeerManager
    private let ana = Peer(id: "1", name: "Ana")

    init() throws {
        room = MultipeerManager(nearby: nearby)
        room.joinPause = .milliseconds(5)
        room.startBrowsing(name: "Bento", colorHex: FrogColor.ciano.hex)
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        room.join(try #require(room.discoveredRooms.first))
    }

    private var joins: Int { nearby.calls.filter { $0 == "join" }.count }

    @Test func conviteRecusadoTentaDeNovoComConexaoNova() async throws {
        nearby.onEvent?(.disconnected(ana))
        // Para quem joga, é uma entrada só.
        #expect(room.status == .connecting(hostName: "Ana"))
        try await waitUntil { joins == 2 }
        #expect(nearby.calls == ["join", "reset", "join"])
        nearby.onEvent?(.connected(ana))
        #expect(room.isInRoom)
    }

    @Test func entradaPresaTemPrazoEDepoisExplica() async throws {
        room.joinLimit = .milliseconds(5)
        nearby.onEvent?(.disconnected(ana))
        // Nenhuma resposta da rede daqui em diante.
        try await waitUntil { room.status == .failed(MultipeerManager.couldNotJoinText) }
        #expect(room.status == .failed(MultipeerManager.couldNotJoinText))
        #expect(joins == MultipeerManager.maxJoinTries && nearby.calls.last == "reset")
        // Pode tocar na sala de novo.
        room.join(try #require(room.discoveredRooms.first))
        #expect(room.status == .connecting(hostName: "Ana"))
    }

    @Test func sairParaDeTentar() async throws {
        nearby.onEvent?(.disconnected(ana))
        room.leave()
        try await Task.sleep(for: .milliseconds(100))
        #expect(joins == 1 && room.status == .idle)
    }

    @Test func quemCaiVoltaPorUmaConexaoNova() throws {
        nearby.onEvent?(.connected(ana))
        nearby.onEvent?(.disconnected(ana))
        #expect(nearby.calls == ["join", "reset"] && room.isWaitingForHost)
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        #expect(nearby.calls == ["join", "reset", "join"])
    }

    @Test func telaFicaAcesaSoEnquantoHaSala() {
        #expect(room.needsScreenOn)
        nearby.onEvent?(.connected(ana))
        #expect(room.needsScreenOn)
        nearby.onEvent?(.disconnected(ana))
        #expect(room.needsScreenOn)
        room.leave()
        #expect(!room.needsScreenOn)
    }
}

struct KeepAliveTests {
    /// Quem está com uma versão anterior recebe a batida e a descarta como pacote estragado.
    @Test func versaoAnteriorIgnoraABatida() {
        #expect(throws: (any Error).self) { try NetworkPacket.decode(KeepAlive.beat) }
        #expect(!CompactPacket.isPacked(KeepAlive.beat))
    }
}
