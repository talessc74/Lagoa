import Foundation
import Testing
@testable import LagoaParty

/// O anfitrião troca de jogo: no aparelho do cliente fica aberto só o jogo novo.
@MainActor
struct GameSwitchTests {
    private let multipeer = MultipeerManager()
    private let match: MatchController
    private let host = Peer(id: "h", name: "Anfitrião")
    private let players = [
        PlayerState(id: "a", name: "Ana", colorHex: FrogColor.esmeralda.hex),
        PlayerState(id: "b", name: "Beto", colorHex: FrogColor.ciano.hex),
    ]

    init() {
        match = MatchController(multipeer: multipeer)
    }

    /// Jogos abertos agora no aparelho.
    private var open: [GameMode] {
        [
            match.engine != nil ? .versus : nil, match.battle != nil ? .battle : nil,
            match.memory != nil ? .memory : nil, match.quiz != nil ? .quiz : nil,
            match.dance != nil ? .leafDance : nil, match.race != nil ? .race : nil,
            match.tag != nil ? .tag : nil, match.hideSeek != nil ? .hideSeek : nil,
            match.dragonfly != nil ? .dragonfly : nil, match.frogWord != nil ? .frogWord : nil,
            match.hangman != nil ? .hangman : nil,
        ].compactMap { $0 }
    }

    /// Foto que o host mandaria ao começar este jogo.
    private func packet(_ mode: GameMode, number: Int) throws -> NetworkPacket {
        switch mode {
        case .trail:
            return try #require(nil as NetworkPacket?, "A Trilha não joga em sala")
        case .versus, .team:
            let engine = GameEngine(players: players)
            engine.start()
            return .stateUpdate(engine.snapshot(matchId: number, sequence: number))
        case .battle:
            let engine = BattleEngine(players: players, localPlayerId: "a", difficulty: .calm, mode: .host)
            return .battleState(try #require(engine.snapshot(for: "b", matchId: number, sequence: number)))
        case .memory:
            let engine = MemoryEngine(players: players, difficulty: .calm)
            return .memoryState(engine.snapshot(matchId: number, sequence: number))
        case .quiz:
            let engine = QuizEngine(players: players, localPlayerId: "a", difficulty: .calm)
            return .quizState(engine.snapshot(for: "b", matchId: number, sequence: number))
        case .leafDance:
            let engine = LeafDanceEngine(players: players, difficulty: .calm)
            return .danceState(engine.snapshot(matchId: number, sequence: number))
        case .race:
            let engine = RaceEngine(players: players, localPlayerId: "a", difficulty: .calm, mode: .host)
            return .raceState(engine.snapshot(matchId: number, sequence: number))
        case .tag:
            let engine = TagEngine(players: players, localPlayerId: "a", difficulty: .calm, duration: 60, mode: .host)
            return .tagState(TagSnapshot(matchId: number, sequence: number, state: engine.state))
        case .hideSeek:
            let engine = HideSeekEngine(players: players, difficulty: .calm)
            return .hideSeekState(engine.snapshot(for: "b", matchId: number, sequence: number))
        case .dragonfly:
            let engine = DragonflyEngine(players: players, settings: MatchSettings(mode: .dragonfly))
            return .dragonflyState(engine.snapshot(matchId: number, sequence: number))
        case .frogWord:
            let engine = FrogWordEngine(players: players, difficulty: .calm)
            return .frogWordState(engine.snapshot(for: "b", matchId: number, sequence: number))
        case .hangman:
            let engine = HangmanEngine(players: players, difficulty: .calm)
            return .hangmanState(engine.snapshot(for: "b", matchId: number, sequence: number))
        }
    }

    @Test func trocarDeJogoFechaOAnterior() throws {
        let receive = try #require(multipeer.onGamePacket)
        let modes = GameMode.roomGames.filter { $0 != .team }
        var number = 0
        // Todos os pares: sai de cada jogo e entra em cada um dos outros.
        for from in modes {
            for to in modes where to != from {
                for mode in [from, to] {
                    number += 1
                    receive(try packet(mode, number: number), host)
                    #expect(open == [mode], "de \(from) para \(to)")
                }
            }
        }
    }

    @Test func voltarParaASalaFechaQualquerJogo() throws {
        let receive = try #require(multipeer.onGamePacket)
        var number = 0
        for mode in GameMode.roomGames {
            number += 1
            receive(try packet(mode, number: number), host)
            #expect(match.isArenaOpen)
            number += 1
            receive(.stateUpdate(.lobby(matchId: number, sequence: number, players: players)), host)
            #expect(open.isEmpty)
            #expect(!match.canRejoin)
        }
    }

    @Test func fecharEVoltarReabreOMesmoJogo() throws {
        let receive = try #require(multipeer.onGamePacket)
        var number = 0
        for mode in GameMode.roomGames where mode != .team {
            number += 1
            receive(try packet(mode, number: number), host)
            match.closeArena()
            #expect(open.isEmpty)
            #expect(match.canRejoin)
            match.rejoin()
            #expect(open == [mode])
        }
    }
}
