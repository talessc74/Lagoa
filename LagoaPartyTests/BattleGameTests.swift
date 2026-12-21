import Foundation
import Testing
@testable import LagoaParty

struct BattleRulesTests {

    @Test func boardSizeFollowsDifficulty() {
        #expect(BattleRules(difficulty: .calm) == BattleRules(size: 5, frogCount: 3))
        #expect(BattleRules(difficulty: .breeze) == BattleRules(size: 6, frogCount: 4))
        #expect(BattleRules(difficulty: .current) == BattleRules(size: 7, frogCount: 5))
    }

    @Test func neighborsIncludeDiagonalsAndStayInside() {
        let rules = BattleRules(size: 5, frogCount: 3)
        #expect(rules.neighbors(of: GridPoint(0, 0)).count == 3)
        #expect(rules.neighbors(of: GridPoint(2, 2)).count == 8)
        #expect(rules.neighbors(of: GridPoint(4, 2)).count == 5)
    }

    @Test func frogsCannotTouchEvenDiagonally() {
        let rules = BattleRules(size: 5, frogCount: 3)
        let frogs: Set = [GridPoint(1, 1)]
        #expect(!rules.canPlace(GridPoint(2, 2), among: frogs))
        #expect(!rules.canPlace(GridPoint(1, 2), among: frogs))
        #expect(rules.canPlace(GridPoint(1, 3), among: frogs))
        #expect(!rules.canPlace(GridPoint(5, 0), among: frogs))
        #expect(!rules.isValidLayout([GridPoint(0, 0), GridPoint(1, 1), GridPoint(4, 4)]))
        #expect(rules.isValidLayout([GridPoint(0, 0), GridPoint(2, 2), GridPoint(4, 4)]))
        // Faltando ou sobrando sapinho não vale.
        #expect(!rules.isValidLayout([GridPoint(0, 0), GridPoint(2, 2)]))
    }

    @Test func shuffledLayoutsAreAlwaysValid() {
        for difficulty in Difficulty.allCases {
            let rules = BattleRules(difficulty: difficulty)
            var rng = SeededGenerator(seed: 42)
            for _ in 0..<200 {
                #expect(rules.isValidLayout(rules.completedLayout(using: &rng)))
            }
        }
    }

    @Test func shuffleKeepsFrogsAlreadyPlaced() {
        let rules = BattleRules(size: 6, frogCount: 4)
        var rng = SeededGenerator(seed: 7)
        let layout = rules.completedLayout(from: [GridPoint(0, 0)], using: &rng)
        #expect(layout.contains(GridPoint(0, 0)))
        #expect(rules.isValidLayout(layout))
    }

    @Test func shotResultsTellHowClose() {
        let rules = BattleRules(size: 5, frogCount: 3)
        let frogs: Set = [GridPoint(0, 0), GridPoint(2, 2), GridPoint(4, 4)]
        #expect(rules.result(of: GridPoint(2, 2), frogs: frogs) == .frog)
        #expect(rules.result(of: GridPoint(1, 2), frogs: frogs) == .ripple)
        #expect(rules.result(of: GridPoint(3, 3), frogs: frogs) == .ripple)
        #expect(rules.result(of: GridPoint(0, 4), frogs: frogs) == .splash)
    }

    @Test func gridLabelsReadLikeTheBoard() {
        #expect(GridPoint(0, 0).label == "A1")
        #expect(GridPoint(2, 1).label == "B3")
    }
}

struct BattleGameTests {
    let rules = BattleRules(size: 5, frogCount: 3)
    let anaFrogs: Set = [GridPoint(0, 0), GridPoint(2, 2), GridPoint(4, 4)]
    let biaFrogs: Set = [GridPoint(0, 4), GridPoint(4, 0), GridPoint(2, 4)]

    private func readyGame() -> BattleGame {
        var game = BattleGame(rules: rules, playerIds: ["ana", "bia"])
        let placed1 = game.place(anaFrogs, for: "ana")
        #expect(placed1)
        #expect(game.phase == .placing)
        let placed2 = game.place(biaFrogs, for: "bia")
        #expect(placed2)
        return game
    }

    @Test func startsWhenBothHid() {
        let game = readyGame()
        #expect(game.phase == .playing)
        #expect(game.turn == "ana")
    }

    @Test func cannotHideTwiceOrBreakTheRules() {
        var game = BattleGame(rules: rules, playerIds: ["ana", "bia"])
        let placed3 = game.place([GridPoint(0, 0), GridPoint(0, 1), GridPoint(4, 4)], for: "ana")
        #expect(!placed3)
        let placed4 = game.place(anaFrogs, for: "intruso")
        #expect(!placed4)
        let placed5 = game.place(anaFrogs, for: "ana")
        #expect(placed5)
        let placed6 = game.place(biaFrogs, for: "ana")
        #expect(!placed6)
    }

    @Test func missPassesTheTurnAndHitPlaysAgain() throws {
        var game = readyGame()
        let miss = try game.shoot(by: "ana", at: GridPoint(2, 0)).get()
        #expect(miss.result == .splash)
        #expect(game.turn == "bia")
        #expect(throws: BattleShotRefusal.notYourTurn) { try game.shoot(by: "ana", at: GridPoint(0, 0)).get() }

        let hit = try game.shoot(by: "bia", at: GridPoint(2, 2)).get()
        #expect(hit.result == .frog)
        #expect(game.turn == "bia")
        let near = try game.shoot(by: "bia", at: GridPoint(1, 0)).get()
        #expect(near.result == .ripple)
        #expect(game.turn == "ana")
    }

    @Test func sameLeafTwiceIsRefused() throws {
        var game = readyGame()
        _ = try game.shoot(by: "ana", at: GridPoint(0, 4)).get()
        #expect(throws: BattleShotRefusal.alreadyTried) { try game.shoot(by: "ana", at: GridPoint(0, 4)).get() }
        #expect(throws: BattleShotRefusal.outside) { try game.shoot(by: "ana", at: GridPoint(9, 9)).get() }
    }

    @Test func findingAllFrogsWins() throws {
        var game = readyGame()
        for frog in biaFrogs.sorted() {
            _ = try game.shoot(by: "ana", at: frog).get()
        }
        #expect(game.phase == .finished)
        #expect(game.winner == "ana")
        #expect(throws: BattleShotRefusal.notPlaying) { try game.shoot(by: "bia", at: GridPoint(1, 1)).get() }
    }

    @Test func leavingGivesTheWinToWhoStayed() {
        var game = readyGame()
        game.forfeit("bia")
        #expect(game.winner == "ana")
    }

    @Test func eachDeviceOnlySeesItsOwnFrogs() throws {
        var game = readyGame()
        let players = [PlayerState(id: "ana", name: "Ana", colorHex: "#3FA34D"),
                       PlayerState(id: "bia", name: "Bia", colorHex: "#2BA6C4"),
                       PlayerState(id: "caio", name: "Caio", colorHex: "#F2B429")]
        _ = try game.shoot(by: "ana", at: GridPoint(0, 4)).get()

        let bia = game.view(for: "bia", players: players, matchId: 1, sequence: 1)
        #expect(Set(bia.myFrogs) == biaFrogs)
        #expect(bia.rivalFrogs.isEmpty)
        #expect(bia.meId == "bia" && bia.rivalId == "ana")
        #expect(!bia.isSpectator)

        let caio = game.view(for: "caio", players: players, matchId: 1, sequence: 1)
        #expect(caio.isSpectator)
        #expect(caio.myFrogs.isEmpty && caio.rivalFrogs.isEmpty)
        #expect(!caio.isMyTurn)

        // Nada dos sapinhos da Ana vai no pacote da Bia.
        let data = try NetworkPacket.battleState(bia).encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(try NetworkPacket.decode(data) == .battleState(bia))
        #expect(!bia.myFrogs.contains(GridPoint(2, 2)))
        #expect(text.count < NetworkPacket.maxPayloadBytes)
    }

    @Test func everythingIsRevealedAtTheEnd() throws {
        var game = readyGame()
        for frog in biaFrogs.sorted() { _ = try game.shoot(by: "ana", at: frog).get() }
        let bia = game.view(for: "bia", players: [], matchId: 1, sequence: 9)
        #expect(Set(bia.rivalFrogs) == anaFrogs)
    }
}

struct BattleNetworkTests {
    @Test func movesTravelOnlyFromClientToHost() throws {
        let move = NetworkPacket.battleMove(playerId: "bia", move: .shoot(GridPoint(1, 2)))
        #expect(try NetworkPacket.decode(move.encoded()) == move)
        #expect(move.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!move.isAccepted(localIsHost: false, senderIsHost: true))

        let game = BattleGame(rules: BattleRules(size: 5, frogCount: 3), playerIds: ["ana", "bia"])
        let state = NetworkPacket.battleState(game.view(for: "bia", players: [], matchId: 1, sequence: 1))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.requiresReliableDelivery)
    }
}

struct BattleBotTests {

    @Test func cluesRuleOutLeaves() {
        let rules = BattleRules(size: 5, frogCount: 3)
        let shots = [
            BattleShot(by: "bot", at: GridPoint(0, 0), result: .splash, serial: 1),
            BattleShot(by: "bot", at: GridPoint(4, 4), result: .frog, serial: 2),
        ]
        let scores = BattleBot.scores(rules: rules, shots: shots)
        #expect(scores[GridPoint(0, 1)] == nil)
        #expect(scores[GridPoint(1, 1)] == nil)
        #expect(scores[GridPoint(3, 3)] == nil)
        #expect(scores[GridPoint(2, 2)] != nil)
    }

    @Test func rippleWithOnlyOneOptionIsTheBestGuess() {
        let rules = BattleRules(size: 5, frogCount: 3)
        // A1 balançou. O respingo em C1 descarta B1 e B2: só sobra A2.
        let shots = [
            BattleShot(by: "bot", at: GridPoint(0, 0), result: .ripple, serial: 1),
            BattleShot(by: "bot", at: GridPoint(0, 2), result: .splash, serial: 2),
        ]
        let scores = BattleBot.scores(rules: rules, shots: shots)
        #expect(scores[GridPoint(0, 1)] == nil)
        #expect(scores[GridPoint(1, 1)] == nil)
        let best = scores.max { $0.value < $1.value }?.key
        #expect(best == GridPoint(1, 0))
    }

    @Test func rippleClueFocusesTheSearch() {
        let rules = BattleRules(size: 6, frogCount: 4)
        let shots = [BattleShot(by: "bot", at: GridPoint(3, 3), result: .ripple, serial: 1)]
        let scores = BattleBot.scores(rules: rules, shots: shots)
        let best = scores.max { $0.value < $1.value }!
        #expect(rules.neighbors(of: GridPoint(3, 3)).contains(best.key))
    }

    @Test func smartBotAlwaysFinishesAndBeatsRandomOnAverage() throws {
        let rules = BattleRules(difficulty: .current)
        var rng = SeededGenerator(seed: 2026)
        var smartTotal = 0
        var calmTotal = 0
        for _ in 0..<30 {
            let hidden = rules.completedLayout(using: &rng)
            smartTotal += try shotsToWin(BattleBot(rules: rules, difficulty: .current), hidden: hidden, rng: &rng)
            calmTotal += try shotsToWin(BattleBot(rules: rules, difficulty: .calm), hidden: hidden, rng: &rng)
        }
        #expect(smartTotal < calmTotal)
    }

    private func shotsToWin(_ bot: BattleBot, hidden: Set<GridPoint>, rng: inout SeededGenerator) throws -> Int {
        var shots: [BattleShot] = []
        while shots.filter({ $0.result == .frog }).count < bot.rules.frogCount {
            let target = try #require(bot.nextShot(after: shots, using: &rng))
            #expect(!shots.contains { $0.at == target })
            shots.append(BattleShot(by: "bot", at: target, result: bot.rules.result(of: target, frogs: hidden), serial: shots.count + 1))
        }
        return shots.count
    }
}

@MainActor
struct BattleEngineTests {
    private let ana = PlayerState(id: "ana", name: "Ana", colorHex: "#3FA34D")
    private let bia = PlayerState(id: "bia", name: "Bia", colorHex: "#2BA6C4")

    @Test func practiceComputerHidesRightAway() {
        let engine = BattleEngine(players: [ana], localPlayerId: "ana", difficulty: .calm, mode: .practice, seed: 3)
        #expect(engine.snapshot.rivalId == BattleEngine.botPlayerId)
        #expect(engine.snapshot.rivalReady)
        #expect(engine.snapshot.phase == .placing)
        #expect(engine.snapshot.player(BattleEngine.botPlayerId)?.colorHex != ana.colorHex)

        engine.toggleDraft(GridPoint(0, 0))
        engine.toggleDraft(GridPoint(0, 1)) // encostada: não entra
        #expect(engine.draft == [GridPoint(0, 0)])
        engine.shuffleDraft()
        #expect(engine.rules.isValidLayout(engine.draft))
        engine.confirmDraft()
        #expect(engine.snapshot.phase == .playing)
        #expect(engine.snapshot.isMyTurn)
        #expect(!engine.canEditDraft)
        engine.stop()
    }

    @Test func practiceShotsUpdateTheBoard() {
        let engine = BattleEngine(players: [ana], localPlayerId: "ana", difficulty: .calm, mode: .practice, seed: 5)
        engine.shuffleDraft()
        engine.confirmDraft()
        let outcome = engine.shoot(GridPoint(2, 2))
        guard case .shot = outcome else {
            Issue.record("Pulo deveria ter acontecido: \(outcome)")
            return
        }
        #expect(engine.snapshot.shots(by: "ana").count == 1)
        #expect(engine.shoot(GridPoint(2, 2)) == .refused(engine.snapshot.isMyTurn ? .alreadyTried : .notYourTurn))
        engine.stop()
    }

    @Test func hostAppliesClientMovesAndSendsPrivateViews() {
        var changes = 0
        let host = BattleEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 9)
        host.onChange = { changes += 1 }
        host.shuffleDraft()
        host.confirmDraft()
        #expect(changes == 1)

        var rng = SeededGenerator(seed: 1)
        let biaLayout = host.rules.completedLayout(using: &rng)
        host.remote(.place(Array(biaLayout)), from: "bia")
        #expect(host.snapshot.phase == .playing)
        #expect(changes == 2)

        // Bia não pode jogar na vez da Ana, nem se passar pela Ana.
        host.remote(.shoot(GridPoint(0, 0)), from: "bia")
        host.remote(.shoot(GridPoint(0, 0)), from: "ana")
        #expect(host.snapshot.shots.isEmpty)

        let biaView = host.snapshot(for: "bia", matchId: 1, sequence: 1)
        #expect(Set(biaView?.myFrogs ?? []) == biaLayout)
        #expect(biaView?.rivalFrogs.isEmpty == true)
    }

    @Test func mirrorAsksTheHostAndWaits() {
        let host = BattleEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 4)
        let first = host.snapshot(for: "bia", matchId: 1, sequence: 1)!
        let client = BattleEngine(mirroring: first, localPlayerId: "bia")
        var sent: [BattleMove] = []
        client.onMove = { sent.append($0) }

        client.shuffleDraft()
        let layout = client.draft
        client.confirmDraft()
        #expect(sent == [.place(Array(layout).sorted())])
        #expect(client.isWaitingHost)
        #expect(!client.canEditDraft)

        host.remote(.place(Array(layout)), from: "bia")
        client.apply(host.snapshot(for: "bia", matchId: 1, sequence: 2)!)
        #expect(!client.isWaitingHost)
        #expect(client.snapshot.meReady)
        #expect(Set(client.snapshot.myFrogs) == layout)

        // Foto velha não volta o estado.
        client.apply(first)
        #expect(client.snapshot.meReady)
    }

    @Test func rematchLetsTheLoserStart() throws {
        let host = BattleEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 8)
        host.rosterChanged([ana]) // Bia saiu: Ana ganha
        #expect(host.snapshot.phase == .finished)
        #expect(host.snapshot.winner == "ana")
        host.rematch(players: [ana, bia])
        #expect(host.snapshot.phase == .placing)
        #expect(host.game?.playerIds == ["bia", "ana"])
    }

    @Test func battleNeedsTwoPlayers() {
        #expect(!BattleEngine.canStart(playerCount: 1))
        #expect(BattleEngine.canStart(playerCount: 2))
    }
}
