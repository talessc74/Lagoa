import Foundation
import Testing
@testable import LagoaParty

private func course(_ columns: [[RaceLeaf]], difficulty: Difficulty = .breeze) -> RaceCourse {
    RaceCourse(rules: RaceRules(difficulty: difficulty), columns: columns)
}

/// Raia curta: firme/rachada, lótus/firme, firme/firme.
private let shortCourse = course([[.firm, .cracked], [.lotus, .firm], [.firm, .firm]])

struct RaceCourseTests {
    @Test(arguments: Difficulty.allCases)
    func pistaSorteadaSempreTemCaminhoSeguro(difficulty: Difficulty) {
        let rules = RaceRules(difficulty: difficulty)
        for seed in 0..<200 {
            var rng = SeededGenerator(seed: UInt64(seed))
            let course = RaceCourse(rules: rules, using: &rng)
            #expect(course.columns.count == rules.length)
            #expect(course.columns.allSatisfy { $0.count == RaceCourse.rows })
            #expect(course.columns.allSatisfy { column in column.filter { $0 == .cracked }.count <= 1 })
            #expect(course.columns.first == [.firm, .firm] && course.columns.last == [.firm, .firm])
            #expect(course.columns.flatMap { $0 }.filter { $0 == .lotus }.count == rules.stretches)
            // Correnteza sempre com folga antes e depois, em trechos de 2 ou 3 colunas.
            let runs = course.columns.split { $0 != [.drifting, .drifting] }
            #expect(runs.count == rules.stretches)
            #expect(runs.allSatisfy { (2...3).contains($0.count) })
        }
    }

    @Test(arguments: Difficulty.allCases)
    func correntezaAfastaMasSempreDevolveAFolha(difficulty: Difficulty) {
        let leaves: [[RaceLeaf]] = [[.firm, .firm], [.drifting, .drifting], [.drifting, .drifting], [.firm, .firm]]
        let course = course(leaves, difficulty: difficulty)
        let period = course.rules.driftPeriod
        let times = stride(from: 0, to: period, by: 0.02)
        for (from, to) in [(1, 2), (2, 3)] {
            for row in 0..<2 {
                let near = times.filter { course.canReach(RaceSpot(to, row), from: RaceSpot(from, 0), at: $0) }.count
                #expect(near > 0, "\(difficulty) \(from)→\(to)")
            }
        }
        let far = times.filter { !course.canReach(RaceSpot(2, 0), from: RaceSpot(1, 0), at: $0) }.count
        #expect(far > 0, "A correnteza precisa atrapalhar um pouco")
        // Sair da correnteza para folha firme também é sempre possível em algum momento.
        #expect(times.contains { course.canReach(RaceSpot(4, 0), from: RaceSpot(3, 1), at: $0) })
        // Sem lótus, nem a melhor hora da correnteza deixa pular duas colunas.
        #expect(!times.contains { course.canReach(RaceSpot(3, 1), from: RaceSpot(1, 0), at: $0) })
    }

    @Test func soPulaParaAFrenteENoAlcance() {
        #expect(shortCourse.finish == RaceSpot(4, 0))
        #expect(shortCourse.canReach(RaceSpot(1, 1), from: .start, at: 0))
        #expect(!shortCourse.canReach(RaceSpot(2, 0), from: .start, at: 0))
        #expect(!shortCourse.canReach(RaceSpot(1, 1), from: RaceSpot(1, 0), at: 0))
        #expect(!shortCourse.canReach(.start, from: RaceSpot(1, 0), at: 0))
        #expect(!shortCourse.canReach(RaceSpot(1, 5), from: .start, at: 0))
        // Da lótus dá para pular uma coluna inteira.
        #expect(shortCourse.canReach(shortCourse.finish, from: RaceSpot(2, 0), at: 0))
        #expect(!shortCourse.canReach(shortCourse.finish, from: RaceSpot(2, 1), at: 0))
    }
}

struct RaceGameTests {
    private func game() -> RaceGame {
        RaceGame(course: shortCourse, racers: [Racer(id: "ana"), Racer(id: "bia")])
    }

    /// Pula e já avança até o pouso. Devolve a hora do pouso.
    private func hop(_ game: inout RaceGame, _ id: String, to spot: RaceSpot, at clock: TimeInterval) throws -> TimeInterval {
        let jump = try game.jump(id, to: spot, at: clock).get()
        game.advance(to: jump.landsAt)
        return jump.landsAt
    }

    @Test func ninguemSaiAntesDoJa() {
        var game = game()
        #expect(game.jump("ana", to: RaceSpot(1, 0), at: -0.5) == .failure(.notRunning))
        #expect(game.targets(for: "ana", at: -0.5).isEmpty)
        #expect(game.targets(for: "ana", at: 0) == [RaceSpot(1, 0), RaceSpot(1, 1)])
    }

    @Test func noArNaoPulaDeNovo() throws {
        var game = game()
        _ = try game.jump("ana", to: RaceSpot(1, 0), at: 0).get()
        #expect(game.jump("ana", to: RaceSpot(1, 1), at: 0.1) == .failure(.busy))
        #expect(game.jump("intruso", to: RaceSpot(1, 1), at: 0.1) == .failure(.notRunning))
    }

    @Test func folhaRachadaAfundaEVoltaParaAUltimaFirme() throws {
        let twice = course([[.firm, .firm], [.cracked, .firm], [.cracked, .firm], [.firm, .firm]])
        var game = RaceGame(course: twice, racers: [Racer(id: "ana"), Racer(id: "bia")])
        var clock = try hop(&game, "ana", to: RaceSpot(1, 1), at: 0)
        clock = try hop(&game, "ana", to: RaceSpot(2, 0), at: clock)
        clock = try hop(&game, "ana", to: RaceSpot(3, 0), at: clock)
        let sink = clock + twice.rules.sinkDelay
        game.advance(to: sink - 0.01)
        #expect(game.racer("ana")?.swimsUntil == nil)
        game.advance(to: sink)
        #expect(game.racer("ana")?.falls == 1)
        #expect(game.jump("ana", to: RaceSpot(4, 0), at: sink + 0.1) == .failure(.busy))
        game.advance(to: sink + RaceRules.splashDuration)
        #expect(game.racer("ana")?.spot == RaceSpot(1, 1))
        #expect(game.racer("ana")?.isIdle == true)
    }

    @Test func pularATempoSalvaDaRachada() throws {
        var game = game()
        let clock = try hop(&game, "ana", to: RaceSpot(1, 1), at: 0)
        _ = try hop(&game, "ana", to: RaceSpot(2, 1), at: clock + 0.5)
        game.advance(to: 20)
        #expect(game.racer("ana")?.falls == 0)
        #expect(game.racer("ana")?.spot == RaceSpot(2, 1))
    }

    @Test func quemChegaPrimeiroGanhaEOsOutrosTemUmTempinho() throws {
        var game = game()
        var clock = try hop(&game, "ana", to: RaceSpot(1, 0), at: 0)
        _ = try hop(&game, "bia", to: RaceSpot(1, 0), at: clock)
        clock = try hop(&game, "ana", to: RaceSpot(2, 0), at: clock + 0.4)
        clock = try hop(&game, "ana", to: game.course.finish, at: clock)
        #expect(game.racer("ana")?.finishedAt == clock)
        #expect(!game.isFinished)
        game.advance(to: clock + RaceRules.lastCall - 0.1)
        #expect(!game.isFinished)
        game.advance(to: clock + RaceRules.lastCall)
        #expect(game.isFinished)
        #expect(game.placements.map(\.id) == ["ana", "bia"])
        #expect(game.placements.map(\.rank) == [1, 2])
    }

    @Test func acabaNaHoraQuandoTodasAsPessoasChegam() throws {
        let one = course([[.firm, .firm]])
        var game = RaceGame(course: one, racers: [Racer(id: "ana"), Racer(id: "robo", isBot: true)])
        let clock = try hop(&game, "ana", to: RaceSpot(1, 0), at: 0)
        _ = try hop(&game, "ana", to: one.finish, at: clock)
        #expect(game.isFinished)
    }

    @Test func empateDivideOLugar() throws {
        let one = course([[.firm, .firm]])
        var game = RaceGame(course: one, racers: [Racer(id: "ana"), Racer(id: "bia"), Racer(id: "caio")])
        for clock in [0.0, 1.0] {
            let target = clock == 0 ? RaceSpot(1, 0) : one.finish
            _ = try game.jump("ana", to: target, at: clock).get()
            _ = try game.jump("bia", to: target, at: clock).get()
            game.advance(to: clock + 0.9)
        }
        #expect(game.placements.map(\.rank) == [1, 1, 3])
        #expect(game.placements.last?.id == "caio")
    }

    @Test func quemSobraNaCorridaGanha() {
        var game = game()
        game.remove("ninguem")
        #expect(!game.isFinished)
        game.remove("ana")
        #expect(game.isFinished)
        #expect(game.placements.map(\.id) == ["bia"])
    }

    @Test func poseSegueOPuloEAVoltaNadando() throws {
        var game = game()
        let jump = try game.jump("ana", to: RaceSpot(1, 0), at: 0).get()
        let middle = game.pose(of: try #require(game.racer("ana")), at: jump.duration / 2)
        #expect(abs(middle.x - 0.5) < 0.01 && middle.lift > 0.99)
        game.advance(to: jump.landsAt)
        #expect(game.pose(of: try #require(game.racer("ana")), at: 1) == RacePose(x: 1, y: 0, progress: 1))

        _ = try hop(&game, "bia", to: RaceSpot(1, 1), at: 1)
        game.advance(to: 1 + RaceRules.jumpDuration + game.course.rules.sinkDelay)
        let bia = try #require(game.racer("bia"))
        let end = try #require(bia.swimsUntil)
        #expect(game.pose(of: bia, at: end - RaceRules.splashDuration).progress == 1)
        #expect(game.pose(of: bia, at: end).progress == 0)
        #expect(game.pose(of: bia, at: end).inWater)
    }
}

struct RaceNetworkTests {
    @Test func pedidosSoVaoDoClienteParaOHost() throws {
        let jump = NetworkPacket.raceJump(playerId: "bia", target: RaceSpot(3, 1))
        #expect(try NetworkPacket.decode(jump.encoded()) == jump)
        #expect(jump.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(!jump.isAccepted(localIsHost: false, senderIsHost: true))

        var rng = SeededGenerator(seed: 3)
        let course = RaceCourse(rules: RaceRules(difficulty: .current), using: &rng)
        let players = (0..<4).map { PlayerState(id: UUID().uuidString, name: "Sapo \($0)", colorHex: "#3FA34D") }
        let game = RaceGame(course: course, racers: players.map { Racer(id: $0.id) })
        let state = NetworkPacket.raceState(RaceSnapshot(matchId: 1, sequence: 1, clock: 4.2, players: players, game: game))
        #expect(state.isAccepted(localIsHost: false, senderIsHost: true))
        #expect(!state.isAccepted(localIsHost: false, senderIsHost: false))
        #expect(!state.isAccepted(localIsHost: true, senderIsHost: false))
        #expect(state.requiresReliableDelivery)
        let data = try state.encoded()
        #expect(try NetworkPacket.decode(data) == state)
        // Vai várias vezes por segundo: precisa ser pequeno.
        #expect(data.count < 4 * 1024)
    }
}

@MainActor
struct RaceEngineTests {
    private let ana = PlayerState(id: "ana", name: "Ana", colorHex: FrogColor.ciano.hex)
    private let bia = PlayerState(id: "bia", name: "Bia", colorHex: FrogColor.solar.hex)
    private let frame = 1.0 / 30

    private func run(_ engine: RaceEngine, seconds: TimeInterval) {
        for _ in 0..<Int((seconds / frame).rounded()) { engine.advance(by: frame) }
    }

    @Test func treinoTemTresSaposDeOutrasCores() {
        let engine = RaceEngine(players: [ana], localPlayerId: "ana", difficulty: .calm, mode: .practice, seed: 1)
        #expect(engine.players.count == 4)
        #expect(Set(engine.players.map(\.colorHex)).count == 4)
        #expect(engine.game.racers.filter(\.isBot).count == 3)
        #expect(engine.tap(RaceSpot(1, 0)) == .refused(.notRunning))
    }

    @Test(arguments: Difficulty.allCases)
    func computadorSempreChegaENaoVoa(difficulty: Difficulty) throws {
        for seed in 0..<12 {
            let engine = RaceEngine(players: [ana], localPlayerId: "ana", difficulty: difficulty, mode: .practice, seed: UInt64(seed))
            var elapsed = 0.0
            while !engine.game.isFinished, elapsed < 180 {
                engine.advance(by: frame)
                elapsed += frame
            }
            #expect(engine.game.isFinished, "\(difficulty) semente \(seed)")
            let best = try #require(engine.game.placements.first?.racer.finishedAt)
            // Uma criança precisa ter chance: pelo menos meio segundo por folha.
            #expect(best > Double(engine.game.course.rules.length) * 0.5)
        }
    }

    @Test func treinoAcabaQuandoACriancaChega() {
        let engine = RaceEngine(players: [ana], localPlayerId: "ana", difficulty: .calm, mode: .practice, seed: 2)
        run(engine, seconds: 3.1)
        var elapsed = 0.0
        while !engine.game.isFinished, elapsed < 60 {
            if let target = engine.game.targets(for: "ana", at: engine.clock).last { engine.tap(target) }
            engine.advance(by: frame)
            elapsed += frame
        }
        #expect(engine.game.racer("ana")?.finishedAt != nil)
        #expect(engine.game.placements.first?.id == "ana")
        let oldCourse = engine.game.course
        engine.restartPractice(difficulty: .current)
        #expect(!engine.game.isFinished && engine.clock < 0)
        #expect(engine.game.course != oldCourse)
        #expect(engine.players.count == 4)
    }

    @Test func toqueNoArValeNoPouso() {
        let engine = RaceEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 4)
        run(engine, seconds: 3.1)
        #expect(engine.tap(RaceSpot(1, 0)) == .hopping)
        #expect(engine.tap(RaceSpot(2, 1)) == .queued)
        run(engine, seconds: RaceRules.jumpDuration + 0.1)
        #expect(engine.game.racer("ana")?.jump?.to == RaceSpot(2, 1))
    }

    @Test func hostAvisaNasMudancasEDeTemposEmTempos() {
        let engine = RaceEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 5)
        var sent = 0
        engine.onChange = { sent += 1 }
        run(engine, seconds: 3.1)
        #expect((5...8).contains(sent), "\(sent)")
        sent = 0
        engine.remoteJump(RaceSpot(1, 0), by: "bia")
        #expect(sent == 1)
        #expect(engine.game.racer("bia")?.jump?.to == RaceSpot(1, 0))
        // Ninguém pula pelo sapo do host.
        engine.remoteJump(RaceSpot(1, 0), by: "ana")
        #expect(engine.game.racer("ana")?.jump == nil)
    }

    @Test func espelhoPedeEsperaEAcompanha() {
        let host = RaceEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 6)
        let client = RaceEngine(mirroring: host.snapshot(matchId: 1, sequence: 1), localPlayerId: "bia")
        var asked: [RaceSpot] = []
        client.onJumpRequest = { asked.append($0) }
        run(host, seconds: 3.1)
        client.apply(host.snapshot(matchId: 1, sequence: 2))
        #expect(client.clock == host.clock)

        #expect(client.tap(RaceSpot(2, 0)) == .refused(.tooFar))
        #expect(client.tap(RaceSpot(1, 0)) == .requested)
        #expect(client.game.racer("bia")?.jump == nil)
        // Toque adiantado enquanto espera: fica guardado.
        #expect(client.tap(RaceSpot(2, 0)) == .queued)
        #expect(asked == [RaceSpot(1, 0)])

        host.remoteJump(RaceSpot(1, 0), by: "bia")
        client.apply(host.snapshot(matchId: 1, sequence: 3))
        #expect(client.game == host.game)
        run(host, seconds: 0.5)
        run(client, seconds: 0.4)
        client.apply(host.snapshot(matchId: 1, sequence: 4))
        #expect(client.game.racer("bia")?.spot == RaceSpot(1, 0))
        client.advance(by: frame)
        #expect(asked == [RaceSpot(1, 0), RaceSpot(2, 0)])

        // Foto velha não volta o estado.
        client.apply(host.snapshot(matchId: 1, sequence: 2))
        #expect(client.game == host.game)
        // Rodada nova troca tudo.
        host.start(players: [ana, bia], difficulty: .current)
        client.apply(host.snapshot(matchId: 2, sequence: 5))
        #expect(client.game == host.game && client.clock < 0)
    }

    @Test func pedidoSemRespostaDestravaSozinho() {
        let host = RaceEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 7)
        run(host, seconds: 3.1)
        let client = RaceEngine(mirroring: host.snapshot(matchId: 1, sequence: 1), localPlayerId: "bia")
        #expect(client.tap(RaceSpot(1, 0)) == .requested)
        run(client, seconds: RaceEngine.requestTimeout + 0.1)
        #expect(client.tap(RaceSpot(1, 0)) == .requested)
    }

    @Test func quemEntraNoMeioAssisteEQuemSaiSome() {
        let caio = PlayerState(id: "caio", name: "Caio", colorHex: FrogColor.neon.hex)
        let host = RaceEngine(players: [ana, bia], localPlayerId: "ana", difficulty: .calm, mode: .host, seed: 8)
        host.rosterChanged([ana, bia, caio])
        #expect(host.players.count == 3 && host.game.racers.count == 2)
        let watcher = RaceEngine(mirroring: host.snapshot(matchId: 1, sequence: 1), localPlayerId: "caio")
        #expect(watcher.isSpectator && watcher.followedId != nil)
        host.rosterChanged([ana, caio])
        #expect(host.game.isFinished)
        #expect(host.game.placements.map(\.id) == ["ana"])
    }

    @Test func precisaDeDois() {
        #expect(!RaceEngine.canStart(playerCount: 1))
        #expect(RaceEngine.canStart(playerCount: 2))
    }
}

struct RaceEventTests {
    private func events(_ old: RaceGame, _ oldClock: TimeInterval, _ new: RaceGame, _ clock: TimeInterval) -> [RaceEvent] {
        RaceEvent.events(from: old, at: oldClock, to: new, at: clock, localId: "ana")
    }

    @Test func contagemTocaUmaVezPorNumero() {
        let game = RaceGame(course: shortCourse, racers: [Racer(id: "ana")])
        #expect(events(game, -3, game, -2.98).isEmpty)
        #expect(events(game, -2.01, game, -1.99) == [.countdown(2)])
        #expect(events(game, -0.01, game, 0.01) == [.go])
        #expect(events(game, 0.01, game, 0.03).isEmpty)
    }

    @Test func puloPousoEChegada() throws {
        var game = RaceGame(course: shortCourse, racers: [Racer(id: "ana"), Racer(id: "bia")])
        var old = game
        _ = try game.jump("ana", to: RaceSpot(1, 1), at: 0).get()
        #expect(events(old, 0, game, 0) == [.hop(long: false)])
        old = game
        game.advance(to: 0.5)
        #expect(events(old, 0, game, 0.5) == [.land(.cracked)])
        old = game
        game.advance(to: 0.5 + game.course.rules.sinkDelay)
        #expect(events(old, 0.5, game, 2) == [.fall])
        old = game
        game.advance(to: 6)
        // Voltar nadando não é pouso.
        #expect(events(old, 2, game, 6).isEmpty)

        _ = try game.jump("bia", to: RaceSpot(1, 0), at: 6).get()
        game.advance(to: 7)
        _ = try game.jump("bia", to: RaceSpot(2, 0), at: 7).get()
        game.advance(to: 8)
        _ = try game.jump("bia", to: game.course.finish, at: 8).get()
        old = game
        game.advance(to: 9)
        #expect(events(old, 8, game, 9) == [.rivalArrived])
        old = game
        game.advance(to: 30)
        #expect(events(old, 9, game, 30) == [.finished])
    }

    @Test func rodadaNovaNaoTocaNada() {
        let old = RaceGame(course: shortCourse, racers: [Racer(id: "ana")])
        let new = RaceGame(course: course([[.firm, .firm]]), racers: [Racer(id: "ana")])
        #expect(events(old, 9, new, -3).isEmpty)
    }
}
