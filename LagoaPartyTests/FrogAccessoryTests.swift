import Foundation
import Testing
@testable import LagoaParty

/// Lacinho e gravata borboleta: viajam na rede e continuam no sapo em todos os jogos.
struct FrogAccessoryPacketTests {
    private let ana = PlayerState(id: "a", name: "Ana", colorHex: FrogColor.neon.hex, accessory: .bow)
    private let beto = PlayerState(id: "b", name: "Beto", colorHex: FrogColor.solar.hex, accessory: .bowTie)

    @Test func helloAndStateCarryTheAccessory() throws {
        let packets: [NetworkPacket] = [
            .hello(playerId: "a", colorHex: FrogColor.neon.hex, accessory: .bow),
            .hello(playerId: "a", colorHex: FrogColor.neon.hex),
            .stateUpdate(.lobby(matchId: 1, sequence: 1, players: [ana, beto])),
        ]
        for packet in packets {
            #expect(try NetworkPacket.decode(packet.encoded()) == packet)
        }
    }

    /// Um aparelho com a versão anterior do app não manda o enfeite.
    @Test func packetsFromOlderVersionsStillOpen() throws {
        let hello = Data(##"{"hello":{"playerId":"p","colorHex":"#2BA6C4"}}"##.utf8)
        #expect(try NetworkPacket.decode(hello) == .hello(playerId: "p", colorHex: "#2BA6C4"))

        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(ana)) as? [String: Any])
        #expect(object.removeValue(forKey: "accessory") != nil)
        let old = try JSONDecoder().decode(PlayerState.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.name == "Ana" && old.accessory == nil)
    }

    @Test func identityKeepsTheLookAndDropsTheMatch() {
        var player = ana
        player.score = 90
        player.combo = 3
        player.isInWater = true
        #expect(player.identity == ana)
        #expect(player.identity.look == FrogLook(colorHex: FrogColor.neon.hex, accessory: .bow))
    }

    @MainActor @Test func accessorySurvivesTheStartOfEveryGame() {
        let players = [ana, beto]
        let expected: [FrogAccessory?] = [.bow, .bowTie]

        let pond = GameEngine(players: players, seed: 1)
        pond.start()
        #expect(pond.players.map(\.accessory) == expected)
        let battle = BattleEngine(players: players, localPlayerId: "a", difficulty: .calm, mode: .host, seed: 1)
        #expect(battle.snapshot.players.map(\.accessory) == expected)
        let memory = MemoryEngine(players: players, difficulty: .calm)
        memory.start()
        #expect(memory.players.map(\.accessory) == expected)
        let quiz = QuizEngine(players: players, localPlayerId: "a", difficulty: .calm)
        quiz.start()
        #expect(quiz.view.players.map(\.accessory) == expected)
        let dance = LeafDanceEngine(players: players, difficulty: .calm, seed: 1)
        #expect(dance.players.map(\.accessory) == expected)
        let race = RaceEngine(players: players, localPlayerId: "a", difficulty: .calm, mode: .host)
        #expect(race.players.map(\.accessory) == expected)
        let tag = TagEngine(players: players, localPlayerId: "a", difficulty: .calm, duration: 60, mode: .host)
        #expect(tag.state.players.map(\.accessory) == expected)
        let hideSeek = HideSeekEngine(players: players, difficulty: .calm)
        hideSeek.start()
        #expect(hideSeek.players.map(\.accessory) == expected)
        let dragonfly = DragonflyEngine(players: players, settings: MatchSettings(mode: .dragonfly))
        dragonfly.start()
        #expect(dragonfly.players.map(\.accessory) == expected)
        let frogWord = FrogWordEngine(players: [], difficulty: .calm)
        frogWord.setPlayers(players)
        frogWord.start()
        #expect(frogWord.players.map(\.accessory) == expected)
        let hangman = HangmanEngine(players: [], difficulty: .calm)
        hangman.setPlayers(players)
        hangman.start()
        #expect(hangman.players.map(\.accessory) == expected)
    }
}

/// Rede local de mentira, que só anota o que a sala mandou.
@MainActor
private final class QuietNearby: NearbyTransport {
    var onEvent: ((TransportEvent) -> Void)?
    private(set) var sent: [NetworkPacket] = []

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
        sent.append(try NetworkPacket.decode(data))
    }
}

@MainActor
struct FrogAccessoryRoomTests {
    private let nearby = QuietNearby()

    @Test func hostSeesTheAccessoryOfEveryone() throws {
        let room = MultipeerManager(nearby: nearby)
        room.startHosting(name: "Ana", colorHex: FrogColor.neon.hex, accessory: .bow)
        #expect(room.roster.map(\.accessory) == [.bow])

        let beto = Peer(id: "2", name: "Beto")
        nearby.onEvent?(.connected(beto))
        let hello = NetworkPacket.hello(playerId: "b", colorHex: FrogColor.solar.hex, accessory: .bowTie)
        nearby.onEvent?(.received(try hello.encoded(), from: beto))
        #expect(room.roster.map(\.accessory) == [.bow, .bowTie])
    }

    @Test func clientIntroducesItselfAndSeesTheOthers() throws {
        let ana = Peer(id: "1", name: "Ana")
        let room = MultipeerManager(nearby: nearby)
        room.startBrowsing(name: "Beto", colorHex: FrogColor.solar.hex, accessory: .bowTie)
        nearby.onEvent?(.roomFound(ana, hostName: "Ana"))
        room.join(try #require(room.discoveredRooms.first))
        nearby.onEvent?(.connected(ana))
        #expect(nearby.sent.first == .hello(playerId: room.localPlayerId, colorHex: FrogColor.solar.hex, accessory: .bowTie, readsCompact: true))
        #expect(room.roster.map(\.accessory) == [.bowTie])

        let players = [
            PlayerState(id: "a", name: "Ana", colorHex: FrogColor.neon.hex, accessory: .bow),
            PlayerState(id: room.localPlayerId, name: "Beto", colorHex: FrogColor.solar.hex, accessory: .bowTie),
        ]
        nearby.onEvent?(.received(try NetworkPacket.stateUpdate(.lobby(matchId: 0, sequence: 1, players: players)).encoded(), from: ana))
        #expect(room.roster.map(\.accessory) == [.bow, .bowTie])
    }
}
