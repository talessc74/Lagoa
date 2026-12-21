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
        let snapshot = MatchSnapshot(
            matchId: 2, sequence: 40, phase: .playing, isPaused: false, clock: 62, duration: 120,
            players: [player], pads: [pad],
            jumps: ["p1": Jump(fromPadId: 1, toPadId: 2, origin: CGPoint(x: 0.1, y: 0.2), start: 61.9, aimedAtCenter: true)],
            padBirth: [2: 3.5], sinkDeadlines: [2: 63],
            effects: [
                PondEffect(id: 9, kind: .score("+30 centro!", big: true), position: pad.position, start: 61),
                PondEffect(id: 10, kind: .shake(playerId: "p1"), position: pad.position, start: 61.5),
            ],
            stats: ["p1": PlayerStats(jumps: 4, bestCombo: 3, centerLandings: 1, fireflies: 0)]
        )
        let packet = NetworkPacket.stateUpdate(snapshot)
        #expect(try NetworkPacket.decode(packet.encoded()) == packet)
        #expect(snapshot.timeRemaining == 58)
    }

    @MainActor @Test func fullMatchSnapshotFitsInOnePacket() throws {
        let engine = GameEngine(players: (0..<4).map { PlayerState(id: UUID().uuidString, name: "Jogador \($0)", colorHex: "#2EAD5B") }, seed: 3)
        engine.start()
        engine.advance(by: 30)
        let data = try NetworkPacket.stateUpdate(engine.snapshot(matchId: 1, sequence: 1)).encoded()
        #expect(data.count < NetworkPacket.maxPayloadBytes / 4)
    }

    @Test func jumpStartAndHelloSurviveRoundTrip() throws {
        let packets: [NetworkPacket] = [
            .playerJump(playerId: "p1", targetPadId: 7, aimOffset: CGPoint(x: 0.01, y: -0.02)),
            .startGame,
            .hello(playerId: "p1", colorHex: "#1FA9D6"),
        ]
        for packet in packets {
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
        #expect(!NetworkPacket.stateUpdate(.lobby(matchId: 0, sequence: 0, players: [])).requiresReliableDelivery)
        #expect(NetworkPacket.startGame.requiresReliableDelivery)
        #expect(NetworkPacket.playerJump(playerId: "p", targetPadId: 1, aimOffset: .zero).requiresReliableDelivery)
        #expect(NetworkPacket.hello(playerId: "p", colorHex: "#2EAD5B").requiresReliableDelivery)
    }

    // MARK: Regra host-authoritative

    @Test func hostAcceptsOnlyClientCommands() {
        let chat = NetworkPacket.chat(.system("x"))
        #expect(chat.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(NetworkPacket.playerJump(playerId: "p", targetPadId: 1, aimOffset: .zero).isAccepted(localIsHost: true, senderIsHost: false))
        #expect(NetworkPacket.hello(playerId: "p", colorHex: "#2EAD5B").isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!NetworkPacket.startGame.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!NetworkPacket.stateUpdate(.lobby(matchId: 0, sequence: 1, players: []))
            .isAccepted(localIsHost: true, senderIsHost: false))
    }

    @Test func clientAcceptsOnlyFromHost() {
        #expect(NetworkPacket.startGame.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!NetworkPacket.startGame.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!NetworkPacket.chat(.system("x")).isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!NetworkPacket.playerJump(playerId: "p", targetPadId: 1, aimOffset: .zero).isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!NetworkPacket.hello(playerId: "p", colorHex: "#2EAD5B").isAccepted(localIsHost: false, senderIsHost: true))
    }

    @Test func unknownFrogColorFallsBackToDefault() {
        #expect(FrogColor.validatedHex(FrogColor.neon.hex) == FrogColor.neon.hex)
        #expect(FrogColor.validatedHex("<script>") == FrogColor.esmeralda.hex)
    }

    @Test func playerIdLengthIsLimited() {
        #expect(PlayerID.isValid(UUID().uuidString))
        #expect(!PlayerID.isValid(""))
        #expect(!PlayerID.isValid(String(repeating: "x", count: PlayerID.maxLength + 1)))
    }

    @Test func playerNameIsSanitized() {
        #expect(MultipeerManager.sanitizedName("   ") == "Sapo")
        #expect(MultipeerManager.sanitizedName("  Lucas ") == "Lucas")
        #expect(MultipeerManager.sanitizedName(String(repeating: "x", count: 40)).count == MultipeerManager.maxNameLength)
    }
}
