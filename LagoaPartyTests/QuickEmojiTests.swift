import Foundation
import Testing
@testable import LagoaParty

/// Rede de mentira que guarda o que a sala mandou.
@MainActor
private final class RecordingNearby: NearbyTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var sent: [(packet: NetworkPacket, peers: [Peer])] = []

    var chats: [(message: ChatMessage, peers: [Peer])] {
        sent.compactMap { item in
            guard case .chat(let message) = item.packet, !message.isSystemEvent else { return nil }
            return (message, item.peers)
        }
    }

    func host(name: String) {}
    func browse(name: String) {}
    func join(_ peer: Peer) {}
    func pauseHosting() {}
    func resumeHosting() {}
    func resetConnection() {}
    func takeOverHosting(name: String) {}
    func stopAfterSending() { stop() }
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        sent.append((try NetworkPacket.decode(data), peers))
    }

    func receive(_ packet: NetworkPacket, from peer: Peer) throws {
        onEvent?(.received(try packet.encoded(), from: peer))
    }
}

@MainActor
struct QuickEmojiTests {
    private let nearby = RecordingNearby()
    private let ana = Peer(id: "1", name: "Ana"), beto = Peer(id: "2", name: "Beto"), caio = Peer(id: "3", name: "Caio")

    /// Sala da Ana com Beto ("b") e Caio ("c").
    private func hostRoom() throws -> MultipeerManager {
        let room = MultipeerManager(nearby: nearby)
        room.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        for (peer, id) in [(beto, "b"), (caio, "c")] {
            nearby.onEvent?(.connected(peer))
            try nearby.receive(.hello(playerId: id, colorHex: FrogColor.ciano.hex), from: peer)
        }
        return room
    }

    /// Beto dentro da sala da Ana.
    private func clientRoom() throws -> MultipeerManager {
        let room = MultipeerManager(nearby: nearby)
        room.startBrowsing(name: "Beto", colorHex: FrogColor.ciano.hex)
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        room.join(try #require(room.discoveredRooms.first))
        nearby.onEvent?(.connected(ana))
        return room
    }

    private func reaction(_ emoji: QuickEmoji, name: String = "x", senderId: String?) -> NetworkPacket {
        .chat(ChatMessage(senderName: name, senderColorHex: FrogColor.ciano.hex, text: "", reaction: emoji, senderId: senderId))
    }

    @Test func emojiSobrevivePelaRede() throws {
        for emoji in QuickEmoji.allCases {
            let packet = reaction(emoji, senderId: "b")
            #expect(try NetworkPacket.decode(packet.encoded()) == packet)
        }
        #expect(Set(QuickEmoji.allCases.map(\.symbol)).count == QuickEmoji.allCases.count)
    }

    /// Reação não é porta para texto livre, nem para emoji fora da lista.
    @Test func soValeEmojiDaLista() throws {
        let message = ChatMessage(senderName: "Beto", senderColorHex: "#000000", text: "texto escondido", reaction: .laugh)
        #expect(message.text == "😂")
        let json = String(decoding: try reaction(.laugh, senderId: "b").encoded(), as: UTF8.self)
        let forged = json.replacingOccurrences(of: "\"laugh\"", with: "\"outro\"")
        #expect(forged != json)
        #expect(throws: DecodingError.self) { try NetworkPacket.decode(Data(forged.utf8)) }
    }

    /// Mensagem de uma versão do app sem emojis rápidos continua entrando.
    @Test func mensagemDeVersaoAntigaContinuaValendo() throws {
        let json = String(decoding: try NetworkPacket.chat(ChatMessage(senderName: "Beto", senderColorHex: "#000000", text: "oi")).encoded(), as: UTF8.self)
        #expect(!json.contains("reaction") && !json.contains("senderId"))
    }

    @Test func emojiEntraNaConversaENoSapo() throws {
        let room = try hostRoom()
        room.sendReaction(.clap)
        #expect(room.reactions.map(\.senderId) == [room.localPlayerId])
        #expect(room.messages.last?.reaction == .clap)
        let sent = try #require(nearby.chats.last)
        #expect(sent.message.reaction == .clap && sent.message.senderId == room.localPlayerId)
        #expect(sent.peers == [beto, caio])
    }

    @Test func foraDaSalaNaoManda() {
        let room = MultipeerManager(nearby: nearby)
        room.sendReaction(.clap)
        #expect(room.reactions.isEmpty && nearby.sent.isEmpty)
    }

    @Test func anfitriaoRepassaComORemetenteCerto() throws {
        let room = try hostRoom()
        // Beto diz que é o Caio: vale o aparelho de onde veio.
        try nearby.receive(reaction(.wow, name: "Caio", senderId: "c"), from: beto)
        #expect(room.reactions.map(\.senderId) == ["b"])
        let relayed = try #require(nearby.chats.last)
        #expect(relayed.message.senderId == "b" && relayed.message.senderName == "Beto")
        #expect(relayed.peers == [caio])
    }

    @Test func quemNaoSeApresentouNaoReage() throws {
        let room = try hostRoom()
        let stranger = Peer(id: "9", name: "Zeca")
        nearby.onEvent?(.connected(stranger))
        try nearby.receive(reaction(.wow, senderId: "b"), from: stranger)
        #expect(room.reactions.isEmpty && nearby.chats.isEmpty)
    }

    @Test func clienteMostraSoOQueVemDoAnfitriao() throws {
        let room = try clientRoom()
        try nearby.receive(reaction(.heart, senderId: "c"), from: caio)
        #expect(room.reactions.isEmpty)
        try nearby.receive(reaction(.heart, name: "Caio", senderId: "c"), from: ana)
        #expect(room.reactions.map(\.senderId) == ["c"])
        #expect(room.reactions.first?.senderName == "Caio")
    }

    @Test func umBalaoPorSapo() throws {
        let room = try hostRoom()
        let start = Date()
        room.sendReaction(.laugh, now: start)
        room.sendReaction(.sad, now: start.addingTimeInterval(MultipeerManager.reactionCooldown + 0.1))
        #expect(room.reactions.map(\.reaction) == [.sad])
        try nearby.receive(reaction(.like, senderId: "b"), from: beto)
        #expect(room.reactions.map(\.senderId) == [room.localPlayerId, "b"])
    }

    @Test func toquesSeguidosNaoInundamASala() throws {
        let room = try hostRoom()
        let start = Date()
        for step in 0..<4 { room.sendReaction(.laugh, now: start.addingTimeInterval(Double(step) * 0.1)) }
        #expect(nearby.chats.count == 1)
        // O anfitrião também segura um aparelho que mande sem parar.
        for _ in 0..<5 { try nearby.receive(reaction(.like, senderId: "b"), from: beto) }
        #expect(nearby.chats.count == 2)
        #expect(room.messages.filter { $0.reaction != nil }.count == 2)
    }

    @Test func balaoSomeSozinhoEAoSairDaSala() async throws {
        let room = try hostRoom()
        room.sendReaction(.laugh)
        room.leave()
        #expect(room.reactions.isEmpty)

        let other = try hostRoom()
        other.sendReaction(.laugh)
        #expect(other.reactions.count == 1)
        try await Task.sleep(for: MultipeerManager.reactionDuration + .seconds(1))
        #expect(other.reactions.isEmpty)
        #expect(other.messages.last?.reaction == .laugh)
    }

    // MARK: Favoritos

    @Test func semEscolhaValeOPadrao() {
        #expect(QuickFavorites.list(from: "") == QuickFavorites.standard)
        #expect(Set(QuickFavorites.standard).count == 6)
    }

    @Test func favoritosGuardadosVoltamIguais() {
        let list: [QuickEmoji] = [.frog, .fire, .heart, .party, .croc, .wave]
        #expect(QuickFavorites.list(from: QuickFavorites.stored(list)) == list)
    }

    /// Texto estragado, repetido ou comprido ainda dá seis emojis diferentes.
    @Test func textoEstragadoAindaDaSeis() {
        #expect(QuickFavorites.list(from: "frog,frog,xyz") == [.frog, .laugh, .wow, .sad, .like, .clap])
        let all = QuickFavorites.stored(QuickEmoji.allCases)
        #expect(QuickFavorites.list(from: all) == QuickFavorites.standard)
    }

    @Test func trocarUmFavorito() {
        let list = QuickFavorites.standard
        #expect(QuickFavorites.placing(.frog, at: 0, in: list) == [.frog, .wow, .sad, .like, .clap, .heart])
        #expect(QuickFavorites.placing(.heart, at: 0, in: list) == [.heart, .wow, .sad, .like, .clap, .laugh])
        #expect(QuickFavorites.placing(.frog, at: 9, in: list) == list)
    }

    // MARK: Lugar do balão

    private let pond = CGSize(width: 800, height: 600)
    private let bubble = CGSize(width: 60, height: 70)

    @Test func balaoFicaEmCimaDoSapo() {
        let place = BubblePlacement(anchor: FrogAnchor(head: CGPoint(x: 400, y: 300), height: 50), bubble: bubble, in: pond, topInset: 72)
        #expect(!place.isBelow)
        #expect(place.center == CGPoint(x: 400, y: 265))
    }

    @Test func pertoDoPlacarOBalaoVaiParaBaixo() {
        let place = BubblePlacement(anchor: FrogAnchor(head: CGPoint(x: 400, y: 120), height: 50), bubble: bubble, in: pond, topInset: 72)
        #expect(place.isBelow)
        #expect(place.center.y == 205)
    }

    @Test func balaoNaoSaiDaLagoa() {
        for x in [0.0, 800.0] {
            let place = BubblePlacement(anchor: FrogAnchor(head: CGPoint(x: x, y: 300), height: 50), bubble: bubble, in: pond, topInset: 0)
            #expect(place.center.x >= 30 && place.center.x <= 770)
        }
        #expect(BubblePlacement.side(forHeight: 300) == 44)
        #expect(BubblePlacement.side(forHeight: 900) == 64)
    }
}
