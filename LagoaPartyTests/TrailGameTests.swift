import Foundation
import Testing
@testable import LagoaParty

struct TrailRunTests {
    private func run(_ difficulty: Difficulty = .breeze, from x: Double? = nil) -> TrailRun {
        TrailRun(difficulty: difficulty, startingAt: x)
    }

    private func play(_ run: inout TrailRun, _ seconds: Double, direction: Double = 0, jump: Bool = false) {
        for _ in 0..<Int((seconds / TrailRun.step).rounded()) { run.advance(TrailInput(direction: direction, jump: jump)) }
    }

    /// Procura um jeito de chegar à flor sem cair, decidindo a cada décimo de segundo.
    /// Sempre correndo para a direita: se dá assim, com calma também dá.
    /// As tentativas que caem servem para conferir a volta, em todos os vales e lagoas.
    @Test(arguments: Difficulty.allCases)
    func daParaChegarAFlorEQuemCaiVoltaParaAUltimaMargem(difficulty: Difficulty) {
        var options = [run(difficulty)]
        var farthest = 0.0
        var fallsByShore: [Int: Int] = [:]
        for _ in 0..<400 {
            var next: [String: TrailRun] = [:]
            for option in options {
                for jump in [false, true] {
                    var copy = option
                    play(&copy, 0.1, direction: 1, jump: jump)
                    if copy.falls > 0 {
                        checkReturn(copy, &fallsByShore)
                        continue
                    }
                    if copy.isFinished {
                        // As cinco margens que terminam em vale ou lagoa.
                        #expect(fallsByShore.keys.sorted() == [0, 1, 3, 4, 5])
                        return
                    }
                    farthest = max(farthest, copy.x)
                    next["\(Int(copy.x / 6)) \(Int(copy.y / 8)) \(Int(copy.vy / 60)) \(jump)"] = copy
                }
            }
            options = Array(next.values.sorted { ($0.x, $0.y, $0.vy) > ($1.x, $1.y, $1.vy) }.prefix(40))
        }
        Issue.record("Parou em \(farthest)")
    }

    /// Quem caiu volta para o trecho de terra logo antes da queda e fica de pé nele.
    private func checkReturn(_ fallen: TrailRun, _ fallsByShore: inout [Int: Int]) {
        guard let from = fallen.rescue?.from.x,
              let shore = fallen.level.grounds.lastIndex(where: { ($0.first?.x ?? 0) < from }),
              fallsByShore[shore, default: 0] < 20 else { return }
        fallsByShore[shore, default: 0] += 1
        var back = fallen
        play(&back, 3)
        let ground = fallen.level.grounds[shore]
        #expect(back.falls == 1 && back.isGrounded)
        #expect(back.x >= (ground.first?.x ?? 0) && back.x <= (ground.last?.x ?? 0), "Caiu em \(Int(from)), voltou em \(Int(back.x))")
    }

    /// Parado na margem, ninguém é jogado na água por um caracol que passa.
    @Test(arguments: Difficulty.allCases)
    func caracolNaoDerrubaQuemEstaParado(difficulty: Difficulty) {
        for start in stride(from: 2_805.0, through: 2_955, by: 5) {
            var waiting = run(difficulty, from: start)
            play(&waiting, 15)
            #expect(waiting.falls == 0, "Parado em \(Int(start))")
        }
    }

    @Test func andaParaOsDoisLadosEPara() {
        var run = run()
        play(&run, 1, direction: 1)
        #expect(run.x > 180 && run.facing == 1 && run.isGrounded)
        let far = run.x
        play(&run, 0.5, direction: -1)
        #expect(run.x < far && run.facing == -1)
        play(&run, 0.5)
        #expect(run.vx == 0)
    }

    @Test func segurarOPuloSobeMais() {
        func height(holding seconds: Double) -> Double {
            var run = run()
            var top = run.y
            for index in 0..<90 {
                run.advance(TrailInput(jump: Double(index) * TrailRun.step < seconds))
                top = min(top, run.y)
            }
            return 300 - top
        }
        #expect(height(holding: 0.5) > 65)
        #expect(height(holding: 0.05) < 40)
    }

    /// Segurar o botão não faz pular sem parar.
    @Test func umToqueUmPulo() {
        var run = run()
        play(&run, 2, jump: true)
        #expect(run.takeEvents().filter { $0 == .jump }.count == 1)
    }

    @Test func puloAindaValeLogoDepoisDaBeirada() {
        var run = run(from: 640)
        while run.isGrounded { run.advance(TrailInput(direction: 1)) }
        play(&run, 0.05, direction: 1)
        run.advance(TrailInput(direction: 1, jump: true))
        #expect(run.vy < -300)
    }

    @Test func toqueAdiantadoValeAoPousar() {
        var run = run()
        play(&run, 0.1, jump: true)
        while run.vy < 0 || run.y < 285 { run.advance(TrailInput()) }
        play(&run, 0.12, jump: true)
        #expect(run.takeEvents().filter { $0 == .jump }.count == 2)
    }

    @Test func troncoBarraQuemNaoPula() {
        var run = run(from: 380)
        play(&run, 2, direction: 1)
        #expect(run.x == 440 - TrailRules.halfWidth)
    }

    @Test func barrancoSoSeVenceComAFlorDeLotus() {
        var run = run(from: 1780)
        play(&run, 1.6, direction: 1)
        #expect(run.x > 1900 && run.y <= 192)
    }

    @Test func quemCaiVoltaParaAMargemSemPerderNada() {
        var run = run(from: 560)
        play(&run, 2, direction: 1)
        #expect(run.falls == 1 && run.rescue != nil)
        let caught = run.caught
        play(&run, 2)
        #expect(run.rescue == nil && run.isGrounded)
        #expect(run.x > 600 && run.x < 700)
        #expect(run.caught == caught && !run.isFinished)
    }

    @Test func lagoaMolhaEValeNao() {
        var lagoon = run(from: 1060)
        play(&lagoon, 1.5, direction: 1)
        // A primeira folha fica longe da margem: andando, o sapo cai na água.
        let events = lagoon.takeEvents()
        #expect(events.contains(.splash) && !events.contains(.fall))
        var valley = run(from: 640)
        play(&valley, 1.5, direction: 1)
        #expect(valley.takeEvents().contains(.fall))
    }

    @Test func caracolEmpurraDeLadoEServeDeMolaPorCima() {
        var walking = run(.calm, from: 860)
        play(&walking, 0.7, direction: 1)
        #expect(walking.takeEvents().contains(.bump))
        #expect(walking.falls == 0)
        let bounced = stride(from: 840.0, through: 900, by: 10).contains { start in
            var jumping = run(.calm, from: start)
            play(&jumping, 0.9, direction: 1, jump: true)
            return jumping.takeEvents().contains(.bounce)
        }
        #expect(bounced)
    }

    @Test func folhaRachadaDesceMaisDevagarNaCalmaria() {
        let waits = Difficulty.allCases.map { TrailRules(difficulty: $0).sinkDelay }
        #expect(waits == waits.sorted(by: >))
    }

    @Test func mesmaJogadaMesmoResultado() {
        func result() -> [Double] {
            var run = run()
            for index in 0..<1_200 { run.advance(TrailInput(direction: 1, jump: index % 90 < 30)) }
            return [run.x, run.y, run.vy, Double(run.falls), Double(run.caught.count)]
        }
        #expect(result() == result())
    }

    /// Todo vaga-lume fica acima de um lugar onde o sapo pode estar.
    @Test func vagaLumesDentroDaTrilha() {
        let level = TrailLevel.first
        for firefly in level.fireflies {
            #expect(firefly.x > level.start && firefly.x < level.goal)
            if let ground = level.groundY(at: firefly.x) { #expect(firefly.y < ground) }
        }
    }
}

struct TrailCameraTests {
    @Test func naoSobeComUmPuloComum() {
        var run = TrailRun(difficulty: .breeze)
        var camera = TrailCamera()
        camera.follow(run, width: 650, height: 300)
        let before = camera.y
        for _ in 0..<40 {
            run.advance(TrailInput(jump: true))
            camera.follow(run, width: 650, height: 300)
        }
        #expect(run.y < 240)
        #expect(camera.y == before)
    }
}

struct TrailControlsTests {
    private let phone = CGSize(width: 844, height: 390)
    private let pad = CGSize(width: 1180, height: 820)

    private func touch(_ x: CGFloat, _ y: CGFloat = 300, from start: CGFloat? = nil) -> TrailControls.Touch {
        TrailControls.Touch(start: CGPoint(x: start ?? x, y: y), current: CGPoint(x: x, y: y))
    }

    @Test func doisDedosAndamEPulamJuntos() {
        let controls = TrailControls(size: phone, leading: 50, trailing: 50)
        #expect(controls.input(from: []) == TrailInput())
        #expect(controls.input(from: [touch(controls.right.center.x), touch(700)]) == TrailInput(direction: 1, jump: true))
        #expect(controls.input(from: [touch(controls.left.center.x)]) == TrailInput(direction: -1))
    }

    @Test func dedoEscorregaDeUmaSetaParaAOutra() {
        let controls = TrailControls(size: phone)
        #expect(controls.input(from: [touch(30, from: 150)]).direction == -1)
        // Passou do meio sem soltar: continua andando, não vira pulo.
        #expect(controls.input(from: [touch(600, from: 150)]) == TrailInput(direction: 1))
    }

    @Test func botoesCabemETemTamanhoDeDedo() {
        for size in [phone, pad, CGSize(width: 667, height: 375)] {
            let controls = TrailControls(size: size)
            for button in [controls.left, controls.right, controls.jump] {
                #expect(button.radius * 2 >= 44)
                #expect(button.center.x - button.radius >= 8 && button.center.x + button.radius <= size.width - 8)
                #expect(button.center.y + button.radius <= size.height - 20)
            }
            #expect(controls.right.center.x - controls.left.center.x > controls.left.radius + controls.right.radius)
        }
    }
}

struct TrailMakerTests {
    private static let seeds: [UInt16] = [1, 2, 4_096, 9_973, 20_011, 31_337, 40_507, 52_021, 60_013, .max]

    @Test func mesmaSementeMesmaTrilha() {
        for seed in Self.seeds {
            let one = TrailMaker.level(seed: seed), other = TrailMaker.level(seed: seed)
            #expect(one.grounds == other.grounds && one.fireflies == other.fireflies && one.goal == other.goal)
            #expect(one.leaves.map(\.x) == other.leaves.map(\.x) && one.logs.map(\.x) == other.logs.map(\.x))
        }
    }

    @Test func cadaSementeUmCaminho() {
        let trails = Set((1..<500).map { seed in
            TrailMaker.level(seed: seed).grounds.flatMap { $0 }.map { "\($0.x) \($0.y)" }.joined(separator: " ")
        })
        #expect(trails.count == 499)
    }

    @Test func sementesPassamPorTodosOsValores() {
        var seed: UInt16 = 1, count = 0
        repeat {
            seed = TrailMaker.next(after: seed)
            count += 1
        } while seed != 1 && count < 70_000
        #expect(count == 65_535)
    }

    @Test func telasVariadasSemRepetirEmSeguida() {
        for seed in UInt16(1)..<500 {
            let screens = TrailMaker.screens(seed: seed)
            #expect(screens.count == TrailMaker.screenCount && screens.first == .obstacle)
            for kind in TrailMaker.Screen.allCases { #expect(screens.filter { $0 == kind }.count == 2) }
            #expect(!zip(screens, screens.dropFirst()).contains { $0 == $1 })
            #expect(TrailMaker.level(seed: seed, section: 3).fireflies.count == TrailMaker.fireflyCount)
        }
    }

    /// Todo trecho chega à flor sem nenhum tombo, só correndo e pulando para a direita.
    /// Uma amostra pequena, para a suíte não demorar. Ao mudar uma faixa do sorteio, teste
    /// muito mais sementes (ver `Design/TrilhaDoSapo.md`).
    @Test(arguments: zip(seeds.prefix(9), Difficulty.allCases + Difficulty.allCases + Difficulty.allCases))
    func todoTrechoChegaAFlor(seed: UInt16, difficulty: Difficulty) {
        let level = TrailMaker.level(seed: seed, section: Int(seed % 4))
        #expect(crossing(TrailRun(level: level, difficulty: difficulty)) != nil)
    }

    /// A tela nasce antes de aparecer, a trilha segue depois da flor e a memória não cresce.
    @Test func trilhaNasceEnquantoOSapoAnda() throws {
        var run = TrailRun(seed: 777, difficulty: .breeze)
        #expect(!run.level.goal.isFinite)
        let whole = TrailMaker.level(seed: 777)
        for flower in 1...3 {
            run = try #require(crossing(run))
            #expect(run.flowers == flower && !run.isFinished && run.falls == 0)
            #expect(try #require(run.level.grounds.last?.last).x >= run.x + TrailRun.lookAhead)
            #expect(run.level.grounds.count < 12 && run.level.leaves.count < 20 && run.level.fireflies.count < 30)
            #expect(run.progress < 0.1)
            if flower == 1 { #expect(run.level.start == whole.goal) }
        }
        #expect(run.fireflyCount > TrailMaker.fireflyCount)
        // Dá para voltar um pouco, mas não para o que já foi esquecido.
        for _ in 0..<600 { run.advance(TrailInput(direction: -1)) }
        #expect(run.x == run.level.leftEdge && run.isGrounded && run.falls == 0)
    }

    /// Procura em profundidade um jeito de chegar à próxima flor sem cair.
    private func crossing(_ start: TrailRun) -> TrailRun? {
        var open = [(run: start, jump: false)]
        var seen: Set<Int> = []
        while let (run, held) = open.popLast(), seen.count < 20_000 {
            for jump in [!held, held] {
                var copy = run
                for _ in 0..<12 { copy.advance(TrailInput(direction: 1, jump: jump)) }
                _ = copy.takeEvents()
                if copy.flowers > start.flowers { return copy }
                let key = (Int(copy.x / 5) * 400 + Int(copy.y / 6 + 50)) * 100 + Int(copy.vy / 40 + 25) * 2 + (jump ? 1 : 0)
                if copy.falls == start.falls, seen.insert(key).inserted { open.append((copy, jump)) }
            }
        }
        return nil
    }
}

@MainActor
struct TrailEngineTests {
    private let player = PlayerState(id: "local", name: "Lia", colorHex: FrogColor.ciano.hex, accessory: .bow)

    @Test func pausaCongelaESoltaOsBotoes() {
        let engine = TrailEngine(player: player, difficulty: .breeze)
        engine.input.direction = 1
        engine.advance(by: 0.5)
        let x = engine.run.x
        engine.setPaused(true)
        engine.advance(by: 1)
        #expect(engine.run.x == x)
        #expect(engine.input == TrailInput())
        let path = engine.run.level.fireflies
        engine.restart()
        #expect(!engine.isPaused && engine.run.clock == 0)
        #expect(engine.run.level.fireflies != path)
        engine.setPaused(true)
        engine.finish()
        #expect(engine.phase == .finished && !engine.isPaused)
        #expect(engine.player.look.accessory == .bow)
    }
}

/// A simulação é uma corrida de verdade: não pode cair, esbarrar nem parar no meio.
struct TrailPreviewTests {
    @Test func simulacaoAtravessaALagoaSemCair() throws {
        let crossing = TrailPreview.frame(at: TrailPreview.start(of: 3) - 0.05).run
        #expect(crossing.falls == 0 && crossing.x > 1_500 && crossing.isGrounded)
        let events = crossing.events
        #expect(!events.contains(.bump))
        #expect(events.filter { $0 == .jump }.count == TrailPreview.jumps.count)
    }

    @Test func simulacaoTerminaNaFlor() {
        #expect(TrailPreview.frame(at: TrailPreview.duration).run.isFinished)
        #expect(!TrailPreview.frame(at: TrailPreview.start(of: 3)).run.isFinished)
    }
}

@MainActor
struct TrailPickerTests {
    @Test func sozinhoNaTelaInicialEForaDaSala() {
        #expect(GamePickerView.action(for: .trail, in: .solo) == .play)
        #expect(!GameMode.roomGames.contains(.trail))
        for game in GameMode.allCases { #expect(game.isSoloOnly == (game.info.players.upperBound == 1)) }
        for count in 1...5 { #expect(!MatchController.canStart(.trail, playerCount: count)) }
    }

    @Test func tituloDoResultado() {
        #expect(TrailArenaView.resultTitle(flowers: 0) == "Boa caminhada!")
        #expect(TrailArenaView.resultTitle(flowers: 1) == "Você chegou a 1 flor!")
        #expect(TrailArenaView.resultTitle(flowers: 4) == "Você chegou a 4 flores!")
    }

    @Test func tempoDaTrilhaPorExtenso() {
        #expect(TrailArenaView.timeText(41.6) == "42 s")
        #expect(TrailArenaView.timeText(65) == "1 min 05 s")
    }
}
