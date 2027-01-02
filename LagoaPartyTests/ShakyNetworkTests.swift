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
    @Test func versaoAnteriorIgnoraABatida() throws {
        let ask = KeepAlive.ask(now: 12)
        guard case .ask(let reply)? = KeepAlive.read(ask, now: 0) else { Issue.record("não leu a batida"); return }
        for beat in [ask, reply] {
            #expect(throws: (any Error).self) { try NetworkPacket.decode(beat) }
            #expect(!CompactPacket.isPacked(beat))
        }
        #expect(KeepAlive.read(Data([0]), now: 0) == .old)
    }

    @Test func respostaDizQuantoDemorouAIdaEVolta() {
        guard case .ask(let reply)? = KeepAlive.read(KeepAlive.ask(now: 100), now: 5_000),
              case .reply(let roundTrip)? = KeepAlive.read(reply, now: 100.25) else { Issue.record("não leu a resposta"); return }
        #expect(abs(roundTrip - 0.25) < 0.0001)
    }

    @Test func pacoteDoJogoNaoViraBatida() throws {
        #expect(KeepAlive.read(try NetworkPacket.startGame.encoded(), now: 0) == nil)
        #expect(KeepAlive.read(try NetworkPacket.startGame.encodedCompact(), now: 0) == nil)
    }

    @Test func umAtrasoIsoladoNaoEnfraqueceOSinal() {
        var pulse = LinkPulse()
        for roundTrip in [0.03, 0.9, 0.04] { pulse.measured(roundTrip) }
        #expect(LinkSignal(pulse) == .good)
        for _ in 0..<3 { pulse.measured(0.6) }
        #expect(LinkSignal(pulse) == .weak)
    }
}

/// Dois aparelhos de verdade nas regras, com um fio que o teste corta e emenda.
@MainActor
private final class CutNearby: NearbyTransport {
    let peer: Peer
    weak var other: CutNearby?
    var isCut = false
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var joins = 0
    private(set) var isAnnounced = false
    private(set) var received: [NetworkPacket] = []

    init(_ name: String) { peer = Peer(id: name, name: name) }

    func host(name: String) { isAnnounced = true }
    func browse(name: String) {}
    func join(_ peer: Peer) { joins += 1 }
    func resetConnection() {}
    func pauseHosting() { isAnnounced = false }
    func resumeHosting() { isAnnounced = true }
    func takeOverHosting(name: String) {}
    func stopAfterSending() {}
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        guard !isCut, let other, peers.contains(other.peer) else { return }
        other.received.append(try NetworkPacket.decode(data))
        other.onEvent?(.received(data, from: peer))
    }

    func beat(silent beats: Int) {
        guard let other else { return }
        var pulse = LinkPulse()
        for _ in 0..<beats { pulse.beat() }
        onEvent?(.pulse(other.peer, pulse))
    }

    func forget() { received = [] }
}

/// O convidado que perde o sinal não sai do jogo.
@MainActor
struct HeldMatchTests {
    private let ana = CutNearby("Ana"), bento = CutNearby("Bento")
    private let host: MultipeerManager, guest: MultipeerManager
    private let hostMatch: MatchController, guestMatch: MatchController
    private let defaults: UserDefaults

    init() throws {
        host = MultipeerManager(nearby: ana)
        guest = MultipeerManager(nearby: bento)
        hostMatch = MatchController(multipeer: host)
        guestMatch = MatchController(multipeer: guest)
        defaults = try #require(UserDefaults(suiteName: "HeldMatchTests.\(UUID().uuidString)"))
        guest.diary = ConnectionDiary(defaults: defaults, isOnWifi: { false })
        ana.other = bento
        bento.other = ana
        host.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        hostMatch.openRoom(with: .memory)
        guest.startBrowsing(name: "Bento", colorHex: FrogColor.ciano.hex)
        bento.onEvent?(.roomFound(ana.peer, hostName: "Ana"))
        guest.join(try #require(guest.discoveredRooms.first))
        connect()
    }

    private func connect() {
        ana.onEvent?(.connected(bento.peer))
        bento.onEvent?(.connected(ana.peer))
    }

    private func cut() {
        ana.isCut = true
        bento.isCut = true
    }

    private func mend() {
        ana.isCut = false
        bento.isCut = false
    }

    @Test(arguments: [GameMode.versus, .battle, .memory, .quiz, .leafDance, .race, .tag, .hideSeek, .dragonfly, .frogWord, .hangman])
    func jogoFicaNaTelaERecebeAFotoNovaAoVoltar(mode: GameMode) throws {
        hostMatch.startMatch(settings: MatchSettings(mode: mode))
        #expect(guestMatch.isArenaOpen)
        cut()
        bento.onEvent?(.disconnected(ana.peer))
        #expect(guest.isHoldingMatch && guest.showsRoom && !guest.isInRoom)
        #expect(guestMatch.isArenaOpen && guest.roster.count == 2)

        ana.onEvent?(.disconnected(bento.peer))
        mend()
        bento.forget()
        // A sala reaparece e ele entra sozinho.
        bento.onEvent?(.roomFound(ana.peer, hostName: "Ana"))
        #expect(bento.joins == 2)
        connect()
        #expect(!guest.isHoldingMatch && guest.isInRoom && guestMatch.isArenaOpen)
        #expect(host.roster.count == 2 && guest.roster.count == 2)
        #expect(bento.received.contains { packet in
            switch packet {
            case .stateUpdate(let snapshot): snapshot.phase != .lobby
            case .battleState, .memoryState, .quizState, .danceState, .raceState, .tagState,
                 .hideSeekState, .dragonflyState, .frogWordState, .hangmanState: true
            default: false
            }
        })
    }

    /// O convidado nota a queda antes do anfitrião, que ainda o vê conectado.
    @Test func voltaMesmoSeOAnfitriaoNaoNotouAQueda() throws {
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        cut()
        bento.onEvent?(.disconnected(ana.peer))
        mend()
        bento.onEvent?(.roomFound(ana.peer, hostName: "Ana"))
        connect()
        #expect(host.roster.count == 2 && host.connectedPeers.count == 1)
        #expect(guest.isInRoom && guestMatch.memory?.players.count == 2)
    }

    @Test func partidaQueAcabouEnquantoEleEstavaForaFechaNaVolta() throws {
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        cut()
        bento.onEvent?(.disconnected(ana.peer))
        ana.onEvent?(.disconnected(bento.peer))
        hostMatch.closeArena()
        mend()
        bento.onEvent?(.roomFound(ana.peer, hostName: "Ana"))
        connect()
        #expect(guest.isInRoom && !guestMatch.isArenaOpen)
    }

    @Test func seNaoVoltarAtempoOJogoFechaMasAEsperaContinua() async throws {
        guest.matchHold = .milliseconds(20)
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        cut()
        bento.onEvent?(.disconnected(ana.peer))
        try await waitUntil { !guest.isHoldingMatch }
        #expect(!guestMatch.isArenaOpen && guest.roster.isEmpty && guest.isWaitingForHost)
    }

    @Test func sairDaSalaFechaOJogoParado() {
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        cut()
        bento.onEvent?(.disconnected(ana.peer))
        guest.leave()
        #expect(!guest.isHoldingMatch && !guestMatch.isArenaOpen && guest.status == .idle)
    }

    @Test func semJogoAbertoAQuedaFechaASala() {
        bento.onEvent?(.disconnected(ana.peer))
        #expect(!guest.isHoldingMatch && guest.roster.isEmpty && guest.isWaitingForHost)
    }

    // MARK: Silêncio

    @Test func silencioLongoDoAnfitriaoContaComoQueda() {
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        bento.beat(silent: MultipeerManager.lostBeats - 1)
        #expect(guest.isInRoom && guest.signal == .weak)
        bento.beat(silent: MultipeerManager.lostBeats)
        #expect(!guest.isInRoom && guest.isHoldingMatch)
    }

    @Test func anfitriaoAnunciaASalaEnquantoOConvidadoEstaCalado() {
        #expect(ana.isAnnounced)
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        #expect(!ana.isAnnounced)
        ana.beat(silent: MultipeerManager.quietBeats)
        #expect(ana.isAnnounced)
        // O anfitrião não derruba ninguém por silêncio.
        ana.beat(silent: 60)
        #expect(host.connectedPeers.count == 1)
        ana.beat(silent: 0)
        #expect(!ana.isAnnounced && host.signal == .good)
    }

    // MARK: Diário

    @Test func diarioContaAQuedaSemNomes() throws {
        hostMatch.startMatch(settings: MatchSettings(mode: .memory))
        bento.beat(silent: MultipeerManager.lostBeats)
        bento.onEvent?(.roomFound(ana.peer, hostName: "Ana"))
        connect()
        let text = guest.diary.report
        #expect(text.contains("silêncio de 8 s") && text.contains("Voltou para a sala depois de") && text.contains("[sem Wi-Fi]"))
        #expect(!text.contains("Ana") && !text.contains("Bento"))
    }

    @Test func diarioContinuaDepoisDeFecharOApp() {
        guest.diary.note("antes")
        #expect(ConnectionDiary(defaults: defaults).lines == guest.diary.lines)
    }

    @Test func diarioNaoCresceSemFim() {
        for number in 0..<(ConnectionDiary.maxLines + 30) { guest.diary.note("linha \(number)") }
        #expect(guest.diary.lines.count == ConnectionDiary.maxLines)
        #expect(guest.diary.lines.last?.contains("linha \(ConnectionDiary.maxLines + 29)") == true)
    }
}
