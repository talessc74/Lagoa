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
        #expect(guest.match.roomGame == .versus)
        host.match.chooseGame(.race)
        #expect(guest.match.roomGame == .race)
        let late = Device("Caio")
        enter(late)
        #expect(late.match.roomGame == .race)
    }

    @Test func convidadoTrocaOJogoParaTodos() {
        let third = Device("Caio")
        enter(third)
        guest.match.chooseGame(.quiz)
        #expect([host, guest, third].allSatisfy { $0.match.roomGame == .quiz })
        #expect(third.room.messages.last?.text == "Beto escolheu o jogo: Quiz")
        // O mesmo jogo de novo não enche a conversa.
        let count = host.room.messages.count
        third.match.chooseGame(.quiz)
        #expect(host.room.messages.count == count)
    }

    @Test func convidadoNaoFalaPorOutroNemComecaAPartida() {
        guest.room.send(.chooseGame(playerId: host.match.localPlayerId, mode: .memory))
        #expect(host.match.roomGame == .versus)
        guest.match.startMatch(settings: MatchSettings(mode: .memory))
        #expect(!host.match.isArenaOpen && !guest.match.isArenaOpen)
    }

    @Test func escolherNaoMexeNaPartidaQueEstaRolando() {
        host.match.startMatch(settings: MatchSettings(mode: .memory))
        guest.match.closeArena()
        guest.match.chooseGame(.quiz)
        #expect(host.match.memory != nil && host.match.quiz == nil)
        #expect(host.match.roomGame == .quiz)
    }

    @Test func sairDaSalaEsqueceOJogo() {
        guest.room.leave()
        #expect(guest.match.roomGame == nil)
    }

    @Test func pacotesDaEscolhaRespeitamOHost() throws {
        let game = NetworkPacket.roomGame(.quiz)
        #expect(game.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!game.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!game.isAccepted(localIsHost: true, senderIsHost: false))
        for request in [NetworkPacket.chooseGame(playerId: "p", mode: .race), .quizReady(playerId: "p", question: 3)] {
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
}
