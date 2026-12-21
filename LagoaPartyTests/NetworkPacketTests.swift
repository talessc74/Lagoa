import Foundation
import Testing
@testable import LagoaParty

struct NetworkPacketTests {

    @Test func chatPacketSurvivesRoundTrip() throws {
        let message = ChatMessage(senderName: "Lucas", senderColorHex: "#2EAD5B", text: "Boa!")
        let decoded = try NetworkPacket.decode(NetworkPacket.chat(message).encoded())
        #expect(decoded == .chat(message))
    }

    @Test func stateUpdateSurvivesRoundTrip() throws {
        let player = PlayerState(id: "p1", name: "Ana", colorHex: "#1FA9D6", score: 40, combo: 3,
                                 currentPadId: 2, position: CGPoint(x: 0.25, y: 0.75))
        let pad = LilyPad(id: 2, position: CGPoint(x: 0.25, y: 0.75), radius: 0.06, type: .golden, hasFirefly: true)
        let packet = NetworkPacket.stateUpdate(phase: .playing, timeRemaining: 58, players: [player], pads: [pad])
        #expect(try NetworkPacket.decode(packet.encoded()) == packet)
    }

    @Test func jumpAndStartSurviveRoundTrip() throws {
        for packet in [NetworkPacket.playerJump(playerId: "p1", targetPadId: 7), .startGame] {
            #expect(try NetworkPacket.decode(packet.encoded()) == packet)
        }
    }

    @Test func oversizedPayloadIsRejected() {
        let data = Data(repeating: 0x20, count: NetworkPacket.maxPayloadBytes + 1)
        #expect(throws: DecodingError.self) { try NetworkPacket.decode(data) }
    }

    @Test func garbageIsRejected() {
        #expect(throws: (any Error).self) { try NetworkPacket.decode(Data("oi".utf8)) }
    }

    @Test func chatTextIsClippedToLimit() {
        let long = String(repeating: "a", count: ChatMessage.maxLength + 50)
        let message = ChatMessage(senderName: "Bia", senderColorHex: "#F2B705", text: long)
        #expect(message.text.count == ChatMessage.maxLength)
    }

    @Test func onlyStateUpdateIsUnreliable() {
        #expect(!NetworkPacket.stateUpdate(phase: .lobby, timeRemaining: 0, players: [], pads: []).requiresReliableDelivery)
        #expect(NetworkPacket.startGame.requiresReliableDelivery)
        #expect(NetworkPacket.playerJump(playerId: "p", targetPadId: 1).requiresReliableDelivery)
    }

    // MARK: Regra host-authoritative

    @Test func hostAcceptsOnlyClientCommands() {
        let chat = NetworkPacket.chat(.system("x"))
        #expect(chat.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(NetworkPacket.playerJump(playerId: "p", targetPadId: 1).isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!NetworkPacket.startGame.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!NetworkPacket.stateUpdate(phase: .playing, timeRemaining: 1, players: [], pads: [])
            .isAccepted(localIsHost: true, senderIsHost: false))
    }

    @Test func clientAcceptsOnlyFromHost() {
        #expect(NetworkPacket.startGame.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!NetworkPacket.startGame.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!NetworkPacket.chat(.system("x")).isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!NetworkPacket.playerJump(playerId: "p", targetPadId: 1).isAccepted(localIsHost: false, senderIsHost: true))
    }

    @Test func playerNameIsSanitized() {
        #expect(MultipeerManager.sanitizedName("   ") == "Sapo")
        #expect(MultipeerManager.sanitizedName("  Lucas ") == "Lucas")
        #expect(MultipeerManager.sanitizedName(String(repeating: "x", count: 40)).count == MultipeerManager.maxNameLength)
    }
}
