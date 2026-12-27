import Foundation
import Testing
@testable import LagoaParty

/// Rede local de mentira: entrega na hora, de um aparelho para o outro.
@MainActor
private final class LinkedNearby: NearbyTransport {
    let peer: Peer
    var onEvent: ((TransportEvent) -> Void)?
    var others: [LinkedNearby] = []

    init(_ name: String) { peer = Peer(id: name, name: name) }

    func host(name: String) {}
    func browse(name: String) {}
    func join(_ peer: Peer) {}
    func pauseHosting() {}
    func resumeHosting() {}
    func resetConnection() {}
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        for other in others where peers.contains(other.peer) { other.onEvent?(.received(data, from: peer)) }
    }
}

/// Todo mundo da sala escolhe o jogo, e o Quiz espera todos os aparelhos.
@MainActor
struct RoomGameTests {
    private struct Device {
        let link: LinkedNearby
        let room: MultipeerManager
        let match: MatchController

        @MainActor init(_ name: String) {
            link = LinkedNearby(name)
            room = MultipeerManager(nearby: link)
            match = MatchController(multipeer: room)
        }
    }

    private let host = Device("Ana")
    private let guest = Device("Beto")

    init() {
        host.room.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        host.match.openRoom(with: .versus)
        enter(guest)
    }

    private func enter(_ device: Device) {
        device.link.others = [host.link]
        host.link.others.append(device.link)
        device.room.startBrowsing(name: device.link.peer.name, colorHex: FrogColor.ciano.hex)
        device.room.join(.init(peer: host.link.peer, hostName: "Ana"))
        host.link.onEvent?(.connected(device.link.peer))
        device.link.onEvent?(.connected(host.link.peer))
    }

    @Test func quemEntraFicaSabendoOJogo() {
        #expect(guest.match.room?.game == .versus)
        host.match.ask(.choose(.race))
        #expect(guest.match.room?.game == .race)
        let late = Device("Caio")
        enter(late)
        #expect(late.match.room?.game == .race)
    }

    @Test func convidadoTrocaOJogoParaTodos() {
        let third = Device("Caio")
        enter(third)
        guest.match.ask(.choose(.quiz))
        #expect([host, guest, third].allSatisfy { $0.match.room?.game == .quiz })
        #expect(third.room.messages.last?.text == "Beto escolheu o jogo: Quiz")
        // O mesmo jogo de novo não enche a conversa.
        let count = host.room.messages.count
        third.match.ask(.choose(.quiz))
        #expect(host.room.messages.count == count)
    }

    @Test func convidadoNaoFalaPorOutroNemComecaAPartida() {
        guest.room.send(.roomMove(playerId: host.match.localPlayerId, move: .choose(.memory)))
        #expect(host.match.room?.game == .versus)
        guest.match.startMatch(settings: MatchSettings(mode: .memory))
        #expect(!host.match.isArenaOpen && !guest.match.isArenaOpen)
    }

    @Test func escolherNaoMexeNaPartidaQueEstaRolando() {
        host.match.startMatch(settings: MatchSettings(mode: .memory))
        guest.match.closeArena()
        guest.match.ask(.choose(.quiz))
        #expect(host.match.memory != nil && host.match.quiz == nil)
        #expect(host.match.room?.game == .quiz)
    }

    @Test func sairDaSalaEsqueceOJogo() {
        guest.room.leave()
        #expect(guest.match.room == nil)
    }

    @Test func pacotesDaEscolhaRespeitamOHost() throws {
        let game = NetworkPacket.roomState(RoomState(game: .quiz, queue: [.race], vote: RoomVote(votes: ["p": .tag], secondsLeft: 9)))
        #expect(game.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!game.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!game.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(try NetworkPacket.decode(game.encoded()) == game)
        for request in [NetworkPacket.roomMove(playerId: "p", move: .enqueue(.race)), .quizReady(playerId: "p", question: 3)] {
            #expect(request.isAccepted(localIsHost: true, senderIsHost: false))
            #expect(!request.isAccepted(localIsHost: false, senderIsHost: true))
            #expect(request.requiresReliableDelivery)
            #expect(try NetworkPacket.decode(request.encoded()) == request)
        }
    }

    @Test func folhasDoQuizEsperamATelaDoConvidado() throws {
        host.match.startMatch(settings: MatchSettings(mode: .quiz, difficulty: .calm))
        let quiz = try #require(host.match.quiz)
        let mirror = try #require(guest.match.quiz)
        // A tela do convidado ainda não abriu: nada de folhas em nenhum aparelho.
        quiz.advance(by: 4)
        #expect(quiz.view.options.isEmpty && mirror.view.options.isEmpty)
        #expect(mirror.view.isWaiting == true)
        // Abriu: o tempo de ler corre e as folhas sobem para os dois.
        mirror.advance(by: 0.03)
        #expect(mirror.view.isWaiting == nil)
        quiz.advance(by: quiz.rules.readingTime + 0.01)
        #expect(!mirror.view.options.isEmpty && mirror.view.options == quiz.view.options)
    }

    // MARK: Lista de próximos

    /// Joga a memória (um par só) até o pódio.
    private func playToTheEnd() throws {
        host.match.startMatch(settings: MatchSettings(mode: .memory, difficulty: .calm))
        let memory = try #require(host.match.memory)
        let figure = try #require(MemoryFigure.allCases.first)
        memory.start(deck: [figure, figure])
        let player = try #require(memory.currentPlayerId)
        for tile in 0...1 {
            memory.remoteFlip(tile, by: player)
            memory.advance(by: MemoryEngine.hopDuration + 0.01)
        }
        memory.advance(by: MemoryEngine.matchPause + 0.01)
        #expect(host.match.isMatchOver && guest.match.isMatchOver)
    }

    @Test func acabouUmComecaOProximoDaLista() throws {
        guest.match.ask(.enqueue(.race))
        host.match.ask(.enqueue(.quiz))
        guest.match.ask(.enqueue(.race))
        #expect(guest.match.room?.queue == [.race, .quiz])

        try playToTheEnd()
        host.match.advanceRoom(by: 1)
        #expect(guest.match.room?.secondsToNext == Int(MatchController.nextGameDelay) - 1)
        host.match.advanceRoom(by: MatchController.nextGameDelay)
        #expect(host.match.race != nil && guest.match.race != nil)
        #expect(host.match.memory == nil && guest.match.memory == nil)
        #expect(guest.match.room == RoomState(game: .race, queue: [.quiz]))
        // Partida rolando: a lista espera.
        host.match.advanceRoom(by: 60)
        #expect(host.match.race != nil && host.match.room?.queue == [.quiz])
    }

    @Test func listaVaziaNaoComecaNadaEDaParaEscolherNoPodio() throws {
        try playToTheEnd()
        host.match.advanceRoom(by: 60)
        #expect(host.match.isMatchOver && guest.match.room?.secondsToNext == nil)
        guest.match.ask(.enqueue(.dragonfly))
        host.match.advanceRoom(by: MatchController.nextGameDelay + 1)
        #expect(guest.match.dragonfly != nil)
    }

    @Test func jogoQuePedeMaisGenteEsperaNaLista() throws {
        host.match.ask(.enqueue(.battle))
        host.match.ask(.enqueue(.quiz))
        guest.room.leave()
        host.link.onEvent?(.disconnected(guest.link.peer))
        host.match.startMatch(settings: MatchSettings(mode: .memory))
        let memory = try #require(host.match.memory)
        let figure = try #require(MemoryFigure.allCases.first)
        memory.start(deck: [figure, figure])
        for tile in 0...1 {
            memory.remoteFlip(tile, by: host.match.localPlayerId)
            memory.advance(by: MemoryEngine.hopDuration + 0.01)
        }
        memory.advance(by: MemoryEngine.matchPause + 0.01)
        host.match.advanceRoom(by: MatchController.nextGameDelay + 1)
        #expect(host.match.quiz != nil && host.match.room?.queue == [.battle])
    }

    @Test func voltarParaASalaDeixaOProximoEscolhido() throws {
        host.match.ask(.enqueue(.tag))
        try playToTheEnd()
        host.match.closeArena()
        #expect(guest.match.room == RoomState(game: .tag))
        host.match.advanceRoom(by: 60)
        #expect(!host.match.isArenaOpen)
    }

    @Test func jogarDeNovoParaAContagemEGuardaALista() throws {
        host.match.ask(.enqueue(.tag))
        try playToTheEnd()
        host.match.advanceRoom(by: 3)
        host.match.startMatch()
        #expect(host.match.memory?.phase == .playing)
        #expect(guest.match.room?.secondsToNext == nil && guest.match.room?.queue == [.tag])
    }

    // MARK: Votação

    @Test func votacaoAcabaQuandoTodosVotamEVemPrimeiroNaLista() throws {
        host.match.ask(.enqueue(.tag))
        try playToTheEnd()
        guest.match.ask(.openVote)
        #expect(host.match.room?.vote != nil && guest.match.room?.vote != nil)
        // Com a votação aberta, o próximo não começa.
        host.match.advanceRoom(by: MatchController.nextGameDelay + 1)
        #expect(host.match.isMatchOver)
        host.match.ask(.vote(.quiz))
        guest.match.ask(.vote(.quiz))
        #expect(guest.match.room?.vote == nil && guest.match.room?.queue == [.quiz, .tag])
        host.match.advanceRoom(by: MatchController.nextGameDelayAfterVote + 0.1)
        #expect(guest.match.quiz != nil)
    }

    @Test func votoPodeMudarEOTempoFechaAVotacao() {
        guest.match.ask(.openVote)
        guest.match.ask(.vote(.tag))
        // Não fecha: falta o anfitrião. Mudou de ideia.
        guest.match.ask(.vote(.race))
        #expect(host.match.room?.vote?.votes == [guest.match.localPlayerId: .race])
        host.match.advanceRoom(by: MatchController.voteDuration + 0.1)
        // Na sala, o vencedor vira o jogo escolhido.
        #expect(guest.match.room == RoomState(game: .race))
        #expect(!host.match.isArenaOpen)
    }

    @Test func empateSorteiaEntreOsMaisVotados() {
        host.match.ask(.openVote)
        host.match.ask(.vote(.quiz))
        guest.match.ask(.vote(.tag))
        #expect([.quiz, .tag].contains(host.match.room?.game))
        #expect(RoomVote(votes: ["a": .tag, "b": .quiz, "c": .race, "d": .quiz], secondsLeft: 1).leaders == [.quiz])
        #expect(RoomVote(secondsLeft: 1).leaders.isEmpty)
    }

    @Test func semVotoNadaMuda() {
        host.match.ask(.openVote)
        host.match.advanceRoom(by: MatchController.voteDuration + 0.1)
        #expect(guest.match.room == RoomState(game: .versus))
    }

    @Test func quemSaiNaoSeguraAVotacao() {
        host.match.ask(.openVote)
        host.match.ask(.vote(.quiz))
        #expect(host.match.room?.vote != nil)
        host.link.onEvent?(.disconnected(guest.link.peer))
        #expect(host.match.room?.vote == nil && host.match.room?.game == .quiz)
    }

    @Test func ninguemAbreVotacaoNoMeioDaPartida() {
        host.match.startMatch(settings: MatchSettings(mode: .memory))
        guest.match.ask(.openVote)
        #expect(host.match.room?.vote == nil)
    }
}
