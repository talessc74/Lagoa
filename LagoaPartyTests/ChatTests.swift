import Foundation
import Testing
@testable import LagoaParty

private struct SendError: Error {}

/// Aparelho de mentira: entrega na hora aos outros, e pode falhar ou guardar o que mandou.
@MainActor
private final class ChatNearby: NearbyTransport {
    let peer: Peer
    var onEvent: ((TransportEvent) -> Void)?
    var others: [ChatNearby] = []
    var isBroken = false
    private(set) var joined: [Peer] = []
    private(set) var sent: [NetworkPacket] = []

    init(_ id: String, name: String) { peer = Peer(id: id, name: name) }

    func host(name: String) {}
    func browse(name: String) {}
    func join(_ peer: Peer) { joined.append(peer) }
    func pauseHosting() {}
    func resumeHosting() {}
    func resetConnection() {}
    func takeOverHosting(name: String) {}
    func stopAfterSending() { stop() }
    func pauseBrowsing() {}
    func resumeBrowsing() {}
    func stop() {}
    func send(_ data: Data, to peers: [Peer], reliable: Bool) throws {
        if isBroken { throw SendError() }
        sent.append(try NetworkPacket.decode(data))
        for other in others where peers.contains(other.peer) { other.onEvent?(.received(data, from: peer)) }
    }

    var signals: [ChatSignal] {
        sent.compactMap { if case .chatSignal(_, let signal) = $0 { return signal } else { return nil } }
    }
}

/// Sala com a Ana de anfitriã e dois irmãos que usam o mesmo nome e a mesma cor.
@MainActor
private struct Lagoon {
    let nets = [ChatNearby("1", name: "Ana"), ChatNearby("2", name: "Leo"), ChatNearby("3", name: "Leo")]
    let host: MultipeerManager, leo: MultipeerManager, otherLeo: MultipeerManager

    init(showsSeen: Bool = true) throws {
        let rooms = nets.map { MultipeerManager(nearby: $0) }
        for room in rooms { room.familySettings = { FamilySettings(showsSeen: showsSeen) } }
        (host, leo, otherLeo) = (rooms[0], rooms[1], rooms[2])
        for net in nets { net.others = nets.filter { $0 !== net } }
        host.startHosting(name: "Ana", colorHex: FrogColor.esmeralda.hex)
        for (net, room) in zip(nets, rooms).dropFirst() {
            room.startBrowsing(name: "Leo", colorHex: FrogColor.ciano.hex)
            net.onEvent?(.roomFound(nets[0].peer, hostName: "Ana"))
            room.join(try #require(room.discoveredRooms.first))
            nets[0].onEvent?(.connected(net.peer))
            net.onEvent?(.connected(nets[0].peer))
        }
        // A lista de jogadores vem nas fotos do host; aqui basta o que a conversa usa.
        #expect(host.roster.count == 3)
    }
}

private extension MultipeerManager {
    var talk: [ChatMessage] { messages.filter { !$0.isSystemEvent } }
    func delivery(at index: Int) -> ChatDelivery { delivery(of: talk[index]) }
}

/// Espera a condição, com folga de sobra: num Mac carregado os relógios do app atrasam.
@MainActor
private func waitUntil(_ condition: () -> Bool) async throws {
    let limit = ContinuousClock.now + .seconds(60)
    while !condition(), ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(100)) }
}

@MainActor
struct ChatRoomTests {
    @Test func doisJogadoresComOMesmoNomeNaoSeMisturam() throws {
        let lagoon = try Lagoon()
        lagoon.leo.sendChat("oi")
        lagoon.otherLeo.sendChat("olá")
        for room in [lagoon.host, lagoon.leo, lagoon.otherLeo] {
            #expect(room.talk.map(\.text) == ["oi", "olá"])
            #expect(room.talk.map(\.senderId) == [lagoon.leo.localPlayerId, lagoon.otherLeo.localPlayerId])
        }
        let rows = ChatLayout.rows(for: lagoon.leo.talk, localPlayerId: lagoon.leo.localPlayerId)
        #expect(rows.map(\.isMine) == [true, false])
        #expect(rows.map(\.startsRun) == [true, true])
    }

    @Test func anfitriaoAssinaNomeCorEHora() throws {
        let lagoon = try Lagoon()
        let forged = ChatMessage(
            senderName: "Ana", senderColorHex: "#000000", text: "sou a Ana", isSystemEvent: true,
            timestamp: Date(timeIntervalSince1970: 0), senderId: lagoon.host.localPlayerId
        )
        lagoon.nets[0].onEvent?(.received(try NetworkPacket.chat(forged).encoded(), from: lagoon.nets[1].peer))
        for room in [lagoon.host, lagoon.otherLeo] {
            let message = try #require(room.talk.last)
            #expect(message.senderName == "Leo" && message.senderId == lagoon.leo.localPlayerId)
            #expect(message.senderColorHex == FrogColor.ciano.hex)
            #expect(abs(message.timestamp.timeIntervalSinceNow) < 5)
        }
    }

    @Test func mensagemQueFalhouPodeSerReenviada() throws {
        let lagoon = try Lagoon()
        lagoon.nets[1].isBroken = true
        lagoon.leo.sendChat("oi")
        #expect(lagoon.leo.delivery(at: 0) == .failed)
        #expect(lagoon.leo.messages.allSatisfy { !$0.isSystemEvent || !$0.text.contains("enviar") })
        #expect(lagoon.host.talk.isEmpty)

        lagoon.nets[1].isBroken = false
        lagoon.leo.resend(lagoon.leo.talk[0].id)
        #expect(lagoon.leo.talk.count == 1 && lagoon.host.talk.map(\.text) == ["oi"])
        #expect(lagoon.leo.delivery(at: 0) == .delivered)
        // O que já chegou não sai de novo.
        lagoon.leo.resend(lagoon.leo.talk[0].id)
        #expect(lagoon.host.talk.count == 1)
    }

    /// Fora da conversa, a falha vira um aviso só, sem erro técnico, e não empurra o "Tentar de novo".
    @Test func sinalFracoAvisaUmaVezEmPalavrasSimples() throws {
        let lagoon = try Lagoon()
        lagoon.nets[1].isBroken = true
        let hello = NetworkPacket.hello(playerId: "leo", colorHex: "#000000", accessory: nil)
        lagoon.leo.send(hello)
        lagoon.leo.send(hello)
        #expect(lagoon.leo.messages.map(\.text).filter { $0 == MultipeerManager.lostSignalText }.count == 1)
        lagoon.leo.sendChat("oi")
        lagoon.leo.send(hello)
        #expect(lagoon.leo.messages.last?.text == "oi")
    }

    @Test func mesmaMensagemDuasVezesApareceUmaVez() throws {
        let lagoon = try Lagoon()
        lagoon.leo.sendChat("oi")
        let packet = try NetworkPacket.chat(lagoon.leo.talk[0]).encoded()
        lagoon.nets[0].onEvent?(.received(packet, from: lagoon.nets[1].peer))
        #expect(lagoon.host.talk.count == 1 && lagoon.otherLeo.talk.count == 1)
    }

    @Test func quemMandaDemaisEspera() throws {
        let lagoon = try Lagoon()
        let start = Date()
        let accepted = (0..<8).filter { lagoon.leo.sendChat("m\($0)", now: start) }
        #expect(accepted.count == 5 && lagoon.leo.isSlowedDown)
        #expect(lagoon.host.talk.count == 5)
        #expect(lagoon.leo.sendChat("agora sim", now: start.addingTimeInterval(5)))
    }

    /// Um app alterado pode ignorar o próprio freio; o anfitrião segura e avisa.
    @Test func anfitriaoSeguraEnxurrada() throws {
        let lagoon = try Lagoon()
        let start = Date()
        for step in 0..<10 { lagoon.leo.sendChat("m\(step)", now: start.addingTimeInterval(Double(step) * 10)) }
        #expect(lagoon.host.talk.count == 7 && lagoon.otherLeo.talk.count == 7)
        #expect(lagoon.leo.delivery(at: 6) == .delivered && lagoon.leo.delivery(at: 7) == .failed)
    }

    @Test func entregueEVistoSoVaoParaOAutor() throws {
        let lagoon = try Lagoon()
        lagoon.leo.sendChat("oi")
        #expect(lagoon.leo.delivery(at: 0) == .delivered)
        #expect(lagoon.otherLeo.unreadMessages.count == 1)
        lagoon.otherLeo.markAllSeen()
        #expect(lagoon.otherLeo.unreadMessages.isEmpty)
        #expect(lagoon.leo.delivery(at: 0) == .seen(by: [lagoon.otherLeo.localPlayerId]))
        lagoon.host.markAllSeen()
        #expect(lagoon.leo.delivery(at: 0) == .seen(by: [lagoon.otherLeo.localPlayerId, lagoon.host.localPlayerId]))
        #expect(lagoon.host.delivery(at: 0) == .sent && lagoon.otherLeo.delivery(at: 0) == .sent)

        lagoon.host.sendChat("oi, Leo")
        lagoon.leo.markAllSeen()
        #expect(lagoon.host.delivery(at: 1) == .seen(by: [lagoon.leo.localPlayerId]))
    }

    @Test func vistoDesligadoNaoContaNemMostra() throws {
        let lagoon = try Lagoon(showsSeen: false)
        lagoon.leo.sendChat("oi")
        lagoon.host.markAllSeen()
        lagoon.otherLeo.markAllSeen()
        #expect(lagoon.host.unreadMessages.isEmpty)
        #expect(lagoon.leo.delivery(at: 0) == .delivered)
        #expect(!lagoon.nets[2].signals.contains { if case .receipt(_, .seen) = $0 { return true } else { return false } })
    }

    @Test func digitandoApareceESomeComAMensagem() throws {
        let lagoon = try Lagoon()
        let start = Date()
        lagoon.leo.draftChanged(isEmpty: false, now: start)
        for step in 1...10 { lagoon.leo.draftChanged(isEmpty: false, now: start.addingTimeInterval(Double(step) * 0.1)) }
        #expect(lagoon.nets[1].signals.filter { $0 == .typing(true) }.count == 1)
        #expect(lagoon.host.typingPlayers == [lagoon.leo.localPlayerId])
        #expect(lagoon.otherLeo.typingPlayers == [lagoon.leo.localPlayerId])
        #expect(lagoon.leo.typingPlayers.isEmpty)
        lagoon.leo.sendChat("oi")
        #expect(lagoon.host.typingPlayers.isEmpty && lagoon.otherLeo.typingPlayers.isEmpty)

        lagoon.host.draftChanged(isEmpty: false)
        #expect(lagoon.leo.typingPlayers == [lagoon.host.localPlayerId])
        lagoon.host.draftChanged(isEmpty: true)
        #expect(lagoon.leo.typingPlayers.isEmpty)
    }

    @Test func digitandoSomeSozinho() async throws {
        let lagoon = try Lagoon()
        lagoon.leo.draftChanged(isEmpty: false)
        #expect(!lagoon.host.typingPlayers.isEmpty && !lagoon.otherLeo.typingPlayers.isEmpty)
        try await waitUntil { lagoon.host.typingPlayers.isEmpty && lagoon.otherLeo.typingPlayers.isEmpty }
        #expect(lagoon.host.typingPlayers.isEmpty && lagoon.otherLeo.typingPlayers.isEmpty)
    }

    @Test func reacaoNoBalaoChegaATodos() throws {
        let lagoon = try Lagoon()
        lagoon.host.sendChat("oi")
        let id = lagoon.host.talk[0].id
        lagoon.leo.toggleBubbleReaction(.heart, on: id)
        lagoon.otherLeo.toggleBubbleReaction(.heart, on: id)
        for room in [lagoon.host, lagoon.leo, lagoon.otherLeo] {
            #expect(room.ledger.tally(for: id).map(\.reaction) == [.heart])
            #expect(room.ledger.tally(for: id).map(\.count) == [2])
        }
        lagoon.leo.toggleBubbleReaction(.party, on: id)
        #expect(lagoon.host.ledger.tally(for: id).map(\.reaction) == [.heart, .party])
        lagoon.leo.toggleBubbleReaction(.party, on: id)
        #expect(lagoon.otherLeo.ledger.tally(for: id).map(\.count) == [1])
        lagoon.leo.toggleBubbleReaction(.wow, on: UUID())
        #expect(lagoon.nets[1].signals.filter { if case .bubbleReaction = $0 { return true } else { return false } }.count == 3)
    }

    /// Ninguém escreve, vê ou reage no lugar de outro.
    @Test func sinalEmNomeDeOutroNaoVale() throws {
        let lagoon = try Lagoon()
        lagoon.host.sendChat("oi")
        let id = lagoon.host.talk[0].id
        let signals: [ChatSignal] = [.typing(true), .receipt(ids: [id], stage: .seen), .bubbleReaction(messageId: id, reaction: .wow)]
        for signal in signals {
            let packet = try NetworkPacket.chatSignal(playerId: lagoon.otherLeo.localPlayerId, signal: signal).encoded()
            lagoon.nets[0].onEvent?(.received(packet, from: lagoon.nets[1].peer))
        }
        let held = NetworkPacket.chatSignal(playerId: lagoon.leo.localPlayerId, signal: .receipt(ids: [id], stage: .held))
        lagoon.nets[0].onEvent?(.received(try held.encoded(), from: lagoon.nets[1].peer))
        #expect(lagoon.host.typingPlayers.isEmpty)
        #expect(lagoon.host.delivery(at: 0) == .delivered)
        #expect(lagoon.host.ledger.tally(for: id).isEmpty)
    }

    @Test func figurinhaChegaInteiraESemTextoLivre() throws {
        let lagoon = try Lagoon()
        lagoon.leo.sendSticker(.festa)
        #expect(lagoon.otherLeo.talk.first?.sticker == .festa)
        #expect(lagoon.otherLeo.talk.first?.text == ChatSticker.festa.spokenName)
        #expect(ChatMessage(senderName: "x", senderColorHex: "#000000", text: "escondido", sticker: .flor).text == "Flor")
    }

    @Test func sairDaSalaLimpaAConversa() throws {
        let lagoon = try Lagoon()
        lagoon.host.sendChat("oi")
        lagoon.leo.draftChanged(isEmpty: false)
        lagoon.host.leave()
        #expect(lagoon.host.messages.isEmpty && lagoon.host.typingPlayers.isEmpty && lagoon.host.ledger == ChatLedger())
    }
}

@MainActor
struct RoomReturnTests {
    @Test func convidadoVoltaSozinhoQuandoASalaReaparece() throws {
        let lagoon = try Lagoon()
        let net = lagoon.nets[1], ana = lagoon.nets[0].peer
        lagoon.host.sendChat("oi")
        net.onEvent?(.disconnected(ana))
        #expect(lagoon.leo.isWaitingForHost && !lagoon.leo.isInRoom)
        lagoon.leo.appReturned()
        #expect(lagoon.leo.status == .connecting(hostName: "Ana"))
        net.onEvent?(.roomFound(ana, hostName: "Ana"))
        #expect(net.joined.count == 2)
        net.onEvent?(.connected(ana))
        #expect(lagoon.leo.isInRoom && !lagoon.leo.isWaitingForHost)
        // A conversa continua de onde estava.
        #expect(lagoon.leo.talk.map(\.text) == ["oi"])
    }

    @Test func anfitriaoVoltaEOsConvidadosEntramSozinhos() throws {
        let lagoon = try Lagoon()
        for net in lagoon.nets.dropFirst() {
            net.onEvent?(.disconnected(lagoon.nets[0].peer))
            lagoon.nets[0].onEvent?(.disconnected(net.peer))
        }
        #expect(lagoon.host.isInRoom && lagoon.host.roster.count == 1)
        for net in lagoon.nets.dropFirst() {
            net.onEvent?(.roomFound(lagoon.nets[0].peer, hostName: "Ana"))
            lagoon.nets[0].onEvent?(.connected(net.peer))
            net.onEvent?(.connected(lagoon.nets[0].peer))
        }
        #expect(lagoon.host.roster.map(\.id) == [lagoon.host, lagoon.leo, lagoon.otherLeo].map(\.localPlayerId))
    }

    @Test func naoEntraSozinhoEmOutraSalaNemDepoisDeSair() throws {
        let lagoon = try Lagoon()
        let net = lagoon.nets[1], ana = lagoon.nets[0].peer
        net.onEvent?(.disconnected(ana))
        net.onEvent?(.roomFound(Peer(id: "9", name: "Ana"), hostName: "Ana"))
        #expect(net.joined.count == 1)
        lagoon.leo.leave()
        lagoon.leo.appReturned()
        net.onEvent?(.roomFound(ana, hostName: "Ana"))
        #expect(net.joined.count == 1 && lagoon.leo.status == .idle)
    }

    @Test func salaQueFechouAvisaComClareza() async throws {
        let lagoon = try Lagoon()
        lagoon.nets[1].onEvent?(.disconnected(lagoon.nets[0].peer))
        lagoon.leo.appReturned()
        #expect(lagoon.leo.isWaitingForHost)
        try await waitUntil { !lagoon.leo.isWaitingForHost }
        #expect(lagoon.leo.status == .failed("A sala de Ana não está mais aberta."))
        #expect(!lagoon.leo.isWaitingForHost)
    }
}

struct ChatLayoutTests {
    private func message(_ sender: String?, at seconds: TimeInterval = 0, system: Bool = false) -> ChatMessage {
        ChatMessage(
            senderName: "Leo", senderColorHex: "#000000", text: "x", isSystemEvent: system,
            timestamp: Date(timeIntervalSince1970: seconds), senderId: sender
        )
    }

    @Test func seguidasDaMesmaPessoaFicamJuntas() {
        let rows = ChatLayout.rows(for: [message("a"), message("a"), message("a"), message("b"), message("a")], localPlayerId: "b")
        #expect(rows.map(\.startsRun) == [true, false, false, true, true])
        #expect(rows.map(\.endsRun) == [false, false, true, true, true])
        #expect(rows.map(\.isMine) == [false, false, false, true, false])
    }

    @Test func horaSoDepoisDeUmaPausa() {
        let rows = ChatLayout.rows(for: [message("a"), message("a", at: 60), message("a", at: 60 + ChatLayout.pause)], localPlayerId: "b")
        #expect(rows.map { $0.pauseTime != nil } == [false, false, true])
        #expect(rows.map(\.endsRun) == [false, true, true])
    }

    @Test func avisoDaSalaSeparaOsBaloes() {
        let rows = ChatLayout.rows(for: [message("a"), message(nil, system: true), message("a")], localPlayerId: "a")
        #expect(rows.map(\.startsRun) == [true, true, true])
        #expect(rows.map(\.isMine) == [true, false, true])
        #expect(ChatLayout.rows(for: [], localPlayerId: "a").isEmpty)
    }

    @Test func sinaisSobrevivemPelaRede() throws {
        let id = UUID()
        let signals: [ChatSignal] = [
            .typing(true), .receipt(ids: [id], stage: .seen),
            .bubbleReaction(messageId: id, reaction: .strong), .bubbleReaction(messageId: id, reaction: nil),
        ]
        for signal in signals {
            let packet = NetworkPacket.chatSignal(playerId: "p", signal: signal)
            #expect(try NetworkPacket.decode(packet.encoded()) == packet)
            #expect(packet.isAccepted(localIsHost: true, senderIsHost: false))
            #expect(packet.isAccepted(localIsHost: false, senderIsHost: true))
            #expect(!packet.isAccepted(localIsHost: false, senderIsHost: false))
        }
        #expect(!NetworkPacket.chatSignal(playerId: "p", signal: .typing(true)).requiresReliableDelivery)
        #expect(NetworkPacket.chatSignal(playerId: "p", signal: signals[1]).requiresReliableDelivery)
    }
}

struct FamilySettingsTests {
    @Test func silencioAtravessaAMeiaNoite() {
        let settings = FamilySettings()
        #expect((0..<24).filter { !settings.isQuiet(hour: $0) } == Array(8..<20))
        #expect((0..<24).filter { FamilySettings(quietStart: 13, quietEnd: 15).isQuiet(hour: $0) } == [13, 14])
        #expect(!(0..<24).contains { FamilySettings(quietStart: 9, quietEnd: 9).isQuiet(hour: $0) })
    }

    @Test func lembreteSoQuandoUmAdultoLigou() {
        #expect(!FamilySettings().shouldRemind(isInNearbyRoom: true, hour: 12))
        let on = FamilySettings(remindsRoom: true)
        #expect(on.shouldRemind(isInNearbyRoom: true, hour: 12))
        #expect(!on.shouldRemind(isInNearbyRoom: false, hour: 12))
        #expect(!on.shouldRemind(isInNearbyRoom: true, hour: 21))
    }

    @Test func leOQueFoiGuardado() throws {
        let name = "FamilySettingsTests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        #expect(FamilySettings.load(from: defaults) == FamilySettings())
        defaults.set(true, forKey: FamilySettings.reminderKey)
        defaults.set(22, forKey: FamilySettings.quietStartKey)
        defaults.set(false, forKey: FamilySettings.seenKey)
        #expect(FamilySettings.load(from: defaults) == FamilySettings(remindsRoom: true, quietStart: 22, showsSeen: false))
        defaults.removePersistentDomain(forName: name)
    }

    @Test func contaDoAdulto() {
        let question = AdultQuestion(first: 7, second: 13)
        #expect(question.accepts(" 91 ") && !question.accepts("90") && !question.accepts(""))
    }
}
