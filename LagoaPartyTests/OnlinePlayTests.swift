import Foundation
import Testing
@testable import LagoaParty

/// Internet de mentira: liga os aparelhos do teste sem Game Center e sem conta.
/// Os bytes ficam na fila até `deliver()`, como numa rede de verdade.
@MainActor
private final class FakeInternet {
    private(set) var devices: [FakeOnline] = []
    private var queue: [(to: FakeOnline, data: Data, from: Peer)] = []

    func add(_ name: String, openedRoom: Bool = false, allowsChat: Bool = true) -> FakeOnline {
        let device = FakeOnline(net: self, name: name, openedRoom: openedRoom, allowsChat: allowsChat)
        devices.append(device)
        return device
    }

    func connectEveryone() {
        for device in devices { device.connect(to: devices.filter { $0 !== device }.map(\.peer)) }
    }

    func enqueue(_ data: Data, from: Peer, to peers: [Peer]) {
        for device in devices where peers.contains(device.peer) { queue.append((device, data, from)) }
    }

    func deliver() {
        while !queue.isEmpty {
            let next = queue.removeFirst()
            next.to.session?.receive(next.data, from: next.from)
        }
    }

    func drop(_ gone: FakeOnline) {
        devices.removeAll { $0 === gone }
        queue.removeAll { $0.to === gone }
        for device in devices { device.session?.disconnected(gone.peer) }
    }
}

@MainActor
private final class FakeOnline: OnlineTransport {
    let peer: Peer
    let openedRoom: Bool
    let allowsChat: Bool
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var session: OnlineSession?
    private(set) var roomsOpened = 0
    private(set) var stops = 0
    private let net: FakeInternet

    init(net: FakeInternet, name: String, openedRoom: Bool, allowsChat: Bool) {
        self.net = net
        peer = Peer(id: name, name: name)
        self.openedRoom = openedRoom
        self.allowsChat = allowsChat
    }

    var playerName: String { peer.name }
    func prepare() {}
    func openRoom() { roomsOpened += 1 }
    func stop() {
        stops += 1
        session = nil
    }

    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        try session?.send(data, to: peers, reliable: reliable)
    }

    func connect(to others: [Peer]) {
        session = OnlineSession(
            openedRoom: openedRoom, draw: peer.name,
            transmit: { [net, peer] data, peers, _ in net.enqueue(data, from: peer, to: peers) },
            onEvent: { [weak self] in self?.onEvent?($0) }
        )
        session?.everyoneConnected(others)
    }
}

/// Rede local de mentira, que só anota o que a sala pediu.
@MainActor
private final class FakeNearby: NearbyTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var calls: [String] = []
    private(set) var sent: [(NetworkPacket, [Peer])] = []

    func host(name: String) { calls.append("host \(name)") }
    func browse(name: String) { calls.append("browse \(name)") }
    func join(_ peer: Peer) { calls.append("join \(peer.name)") }
    func pauseHosting() { calls.append("pauseHosting") }
    func resumeHosting() { calls.append("resumeHosting") }
    func resetConnection() {}
    func takeOverHosting(name: String) {}
    func stopAfterSending() { stop() }
    func pauseBrowsing() { calls.append("pause") }
    func resumeBrowsing() { calls.append("resume") }
    func stop() { calls.append("stop") }
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        sent.append((try NetworkPacket.decode(data), peers))
    }
}

@MainActor
struct OnlinePlayTests {
    private let net = FakeInternet()

    private func room(_ device: FakeOnline) -> MultipeerManager {
        let room = MultipeerManager(nearby: FakeNearby(), online: device)
        room.startOnline(colorHex: FrogColor.ciano.hex)
        return room
    }

    @Test func jogoOnlineComecaDesligado() {
        #expect(!FeatureFlags.onlinePlay)
        let room = MultipeerManager(nearby: FakeNearby())
        #expect(!room.canPlayOnline)
        room.startOnline(colorHex: FrogColor.ciano.hex)
        #expect(room.role == .idle && !room.isOnline)
    }

    @Test func quemAbriuASalaViraOAnfitriao() {
        // "zeca" perderia no sorteio, mas foi ele que convidou.
        let rooms = [net.add("ana"), net.add("beto"), net.add("caio"), net.add("zeca", openedRoom: true)].map(room)
        #expect(rooms.allSatisfy { $0.status == .gathering && !$0.isInRoom })
        net.connectEveryone()
        net.deliver()
        #expect(rooms.map(\.role) == [.client, .client, .client, .host])
        #expect(rooms[0].status == .connected(hostName: "zeca"))
        #expect(rooms[3].roster.map(\.name) == ["zeca", "ana", "beto", "caio"])
        #expect(rooms[3].roster.allSatisfy { $0.colorHex == FrogColor.ciano.hex })
    }

    @Test func semDonoDaSalaTodosEscolhemOMesmo() {
        let rooms = [net.add("caio"), net.add("ana"), net.add("beto")].map(room)
        net.connectEveryone()
        net.deliver()
        #expect(rooms.map(\.role) == [.client, .host, .client])
    }

    /// Um cliente decide antes do host e já se apresenta: o pacote espera na fila.
    @Test func pacoteQueChegaCedoNaoSePerde() throws {
        var events: [String] = []
        let host = Peer(id: "h", name: "h"), slow = Peer(id: "s", name: "s")
        let session = OnlineSession(openedRoom: true, draw: "x", transmit: { _, _, _ in }, onEvent: {
            switch $0 {
            case .roomReady: events.append("pronta")
            case .connected(let peer): events.append("entrou \(peer.id)")
            case .received(let data, let peer): events.append("\(peer.id): \(String(decoding: data, as: UTF8.self))")
            default: events.append("outro")
            }
        })
        func ticket(_ draw: String) throws -> Data {
            try Data([0]) + JSONEncoder().encode(OnlineSession.Ticket(openedRoom: false, draw: draw))
        }
        session.receive(try ticket("a"), from: host)
        session.receive(Data([1]) + Data("oi".utf8), from: host)
        session.everyoneConnected([host, slow])
        #expect(events.isEmpty)
        session.receive(try ticket("b"), from: slow)
        #expect(events == ["pronta", "entrou h", "entrou s", "h: oi"])
    }

    @Test func quemSaiAntesDeComecarNaoTravaASala() {
        let gone = net.add("ana")
        let rooms = [net.add("beto"), net.add("caio", openedRoom: true)].map(room)
        // "ana" conta como convidada, mas cai antes de mandar a ficha.
        for device in net.devices where device !== gone {
            device.connect(to: net.devices.filter { $0 !== device }.map(\.peer))
        }
        net.deliver()
        #expect(rooms.allSatisfy { $0.status == .gathering })
        net.drop(gone)
        net.deliver()
        #expect(rooms.map(\.role) == [.client, .host])
    }

    @Test func todosSaindoMostraOMotivo() {
        let gone = net.add("ana"), mine = net.add("beto")
        let room = room(mine)
        mine.connect(to: [gone.peer])
        net.drop(gone)
        #expect(room.status == .failed("Os outros jogadores saíram."))
        #expect(room.isOnline && !room.isInRoom)
        room.leave()
        #expect(room.role == .idle && room.status == .idle && !room.isOnline)
    }

    /// A partida inteira passa pelo caminho novo: começar, jogar, conversar e o host cair.
    @Test func partidaOnlineDoComecoAoFim() throws {
        let hostDevice = net.add("ana", openedRoom: true)
        let hostRoom = room(hostDevice), clientRoom = room(net.add("beto"))
        let host = MatchController(multipeer: hostRoom), client = MatchController(multipeer: clientRoom)
        net.connectEveryone()
        net.deliver()

        host.startMatch(settings: MatchSettings(mode: .memory))
        net.deliver()
        #expect(client.memory != nil)
        #expect(client.memory?.players.map(\.name) == ["ana", "beto"])

        clientRoom.sendChat("Boa!")
        net.deliver()
        #expect(hostRoom.messages.last?.senderName == "beto")
        #expect(hostRoom.messages.last?.text == "Boa!")

        net.drop(hostDevice)
        #expect(!client.isArenaOpen)
        #expect(clientRoom.status == .failed("A sala foi fechada ou a conexão caiu."))
    }

    @Test func aparelhoRestritoNaoConversa() {
        let hostRoom = room(net.add("ana", openedRoom: true, allowsChat: false))
        let writer = room(net.add("beto")), reader = room(net.add("caio"))
        net.connectEveryone()
        net.deliver()
        writer.sendChat("oi")
        net.deliver()
        #expect(!hostRoom.isChatAllowed)
        #expect(!hostRoom.messages.contains { !$0.isSystemEvent })
        // O host restrito não lê, mas continua entregando a conversa dos outros.
        #expect(reader.messages.last?.text == "oi")
        hostRoom.sendChat("não sai")
        net.deliver()
        #expect(reader.messages.last?.text == "oi")
        hostRoom.leave()
        #expect(hostRoom.isChatAllowed)
    }

    @Test func conviteAceitoSaiDaSalaLocalSemPerderOConvite() {
        let device = net.add("ana"), nearby = FakeNearby()
        let room = MultipeerManager(nearby: nearby, online: device)
        room.startHosting(name: "Ana", colorHex: FrogColor.ciano.hex)
        device.onEvent?(.invited)
        #expect(room.hasInvite && room.role == .host)
        room.startOnline(colorHex: FrogColor.ciano.hex)
        #expect(!room.hasInvite && room.isOnline)
        #expect(nearby.calls.last == "stop")
        #expect(device.roomsOpened == 1 && device.stops == 0)
    }

    @Test func conviteAceitoDentroDeOutraSalaOnline() {
        let device = net.add("ana")
        let room = room(device)
        device.onEvent?(.invited)
        room.startOnline(colorHex: FrogColor.ciano.hex)
        // Parar o transporte aqui apagaria o convite.
        #expect(device.roomsOpened == 2 && device.stops == 0)
    }

    @Test func fecharOConviteVoltaParaOInicio() {
        let device = net.add("ana")
        let room = room(device)
        device.onEvent?(.cancelled)
        #expect(room.role == .idle && room.status == .idle && !room.isOnline)
    }
}

/// O modo na mesma rede continua igual depois da separação do transporte.
@MainActor
struct NearbyRoomTests {
    private let nearby = FakeNearby()
    private let ana = Peer(id: "1", name: "Ana"), beto = Peer(id: "2", name: "Beto")

    @Test func clienteEntraSeApresentaEVoltaAProcurar() throws {
        let room = MultipeerManager(nearby: nearby)
        var closed = 0
        room.onRoomClosed = { closed += 1 }
        room.startBrowsing(name: " Beto ", colorHex: FrogColor.ciano.hex)
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        #expect(room.discoveredRooms.count == 1)
        room.join(try #require(room.discoveredRooms.first))
        #expect(room.status == .connecting(hostName: "Ana"))
        nearby.onEvent?(.connected(ana))
        #expect(room.status == .connected(hostName: "Ana"))
        #expect(nearby.sent.first?.0 == .hello(playerId: room.localPlayerId, colorHex: FrogColor.ciano.hex, readsCompact: true))
        nearby.onEvent?(.disconnected(ana))
        #expect(room.status == .failed("A sala foi fechada ou a conexão caiu."))
        #expect(closed == 1)
        #expect(nearby.calls == ["stop", "browse Beto", "join Ana", "pause", "resume"])
    }

    @Test func anfitriaoMontaAListaEAvisaQuemSaiu() throws {
        let room = MultipeerManager(nearby: nearby)
        room.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        nearby.onEvent?(.connected(beto))
        nearby.onEvent?(.received(try NetworkPacket.hello(playerId: "b", colorHex: FrogColor.ciano.hex).encoded(), from: beto))
        #expect(room.roster.map(\.name) == ["Ana", "Beto"])
        #expect(room.playerId(for: beto) == "b")
        nearby.onEvent?(.disconnected(beto))
        #expect(room.roster.map(\.name) == ["Ana"])
        #expect(room.messages.last?.text == "Beto saiu da sala")
        room.leave()
        nearby.onEvent?(.connected(beto))
        #expect(room.connectedPeers.isEmpty)
    }
}
