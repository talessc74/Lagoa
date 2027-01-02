import Foundation

/// Dificuldade da Trilha do Sapo. O percurso é o mesmo; muda o que se mexe nele.
struct TrailRules: Equatable {
    /// Segundos em cima da folha rachada antes de ela começar a descer.
    let sinkDelay: Double
    /// Quanto as folhas da lagoa balançam (1 = o normal).
    let sway: Double
    /// Velocidade dos caracóis (0 = parados).
    let snailPace: Double

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm: (sinkDelay, sway, snailPace) = (1.1, 0.5, 0)
        case .breeze: (sinkDelay, sway, snailPace) = (0.6, 1, 1)
        case .current: (sinkDelay, sway, snailPace) = (0.35, 1.3, 1.6)
        }
    }

    // Física, em unidades da fase (o sapo tem uns 40 de largura) e segundos.
    static let walkSpeed = 150.0
    static let acceleration = 900.0
    static let jumpSpeed = 405.0
    static let gravity = 1_120.0
    static let maxFall = 620.0
    /// Meia largura do sapo para bater em troncos e barrancos.
    static let halfWidth = 13.0
    /// O pulo ainda vale logo depois de sair da beirada…
    static let edgeGrace = 0.1
    /// …e um toque adiantado vale assim que o sapo pousa.
    static let earlyTap = 0.13
    static let lotusSpeed = 590.0
    static let snailBounce = 340.0
}

struct TrailPoint: Equatable {
    var x: Double
    var y: Double
}

/// Percurso visto de lado. O `y` cresce para baixo, como na tela.
struct TrailLevel {
    struct Water { let x, width, y: Double }
    struct Leaf {
        enum Kind { case floating, cracked, stalk }
        let x, y, width: Double
        var kind = Kind.floating
        /// Vai e vem: quanto anda para cada lado e em quantos segundos dá a volta.
        var sway = 0.0
        var period = 4.0
    }
    struct Log {
        let x, width, height: Double
        fileprivate(set) var top = 0.0
        init(x: Double, width: Double, height: Double) { (self.x, self.width, self.height) = (x, width, height) }
    }
    struct Snail {
        let x: Double
        var range = 0.0
        var period = 6.0
    }

    /// Trechos de terra. Entre um e outro há um vale ou uma lagoa.
    let grounds: [[TrailPoint]]
    let waters: [Water]
    let leaves: [Leaf]
    private(set) var logs: [Log]
    let snails: [Snail]
    /// Flores-de-lótus que fazem de mola.
    let lotuses: [Double]
    let fireflies: [TrailPoint]
    let start: Double
    /// Próxima flor gigante. Infinito enquanto ela ainda não nasceu (ver `TrailMaker`).
    let goal: Double
    /// Todas as flores gigantes que existem, a última que passou inclusive.
    let flowers: [Double]
    /// Até onde dá para voltar.
    let leftEdge: Double
    /// Fim de cada tela já criada até a flor, inclusive. Serve para contar o caminho andado.
    let milestones: [Double]
    /// Quantas marcas haverá quando a flor nascer.
    let milestoneCount: Int
    /// Mais fundo que isto, o sapo caiu no vale.
    let bottom: Double

    init(
        grounds: [[TrailPoint]], waters: [Water], leaves: [Leaf], logs: [Log], snails: [Snail],
        lotuses: [Double], fireflies: [TrailPoint], start: Double, goal: Double, bottom: Double,
        milestones: [Double]? = nil, milestoneCount: Int = 1, flowers: [Double]? = nil, leftEdge: Double = 20
    ) {
        self.grounds = grounds
        self.waters = waters
        self.leaves = leaves
        self.logs = logs
        self.snails = snails
        self.lotuses = lotuses
        self.fireflies = fireflies
        self.start = start
        self.goal = goal
        self.milestones = milestones ?? [goal]
        self.milestoneCount = milestoneCount
        self.flowers = flowers ?? [goal]
        self.leftEdge = leftEdge
        self.bottom = bottom
        for index in logs.indices {
            self.logs[index].top = (groundY(at: logs[index].x + logs[index].width / 2) ?? 0) - logs[index].height
        }
    }

    /// Altura da terra em `x`; `nil` em cima de vale ou lagoa. As ladeiras são suaves.
    func groundY(at x: Double) -> Double? {
        // De trás para a frente: na emenda de um barranco vale o trecho da direita.
        for points in grounds.reversed() {
            guard let first = points.first, let last = points.last, x >= first.x, x <= last.x else { continue }
            for index in 1..<points.count where x <= points[index].x {
                let a = points[index - 1], b = points[index]
                return a.y + (b.y - a.y) * Self.ease((x - a.x) / (b.x - a.x))
            }
        }
        return nil
    }

    /// Quanto do caminho fica para trás em `x`, de 0 a 1. Conta por telas, porque o
    /// tamanho das que ainda não nasceram não existe.
    func progress(at x: Double) -> Double {
        let done = milestones.firstIndex { x < $0 } ?? milestones.count
        guard done < milestones.count else { return min(1, Double(done) / Double(milestoneCount)) }
        let from = done == 0 ? start : milestones[done - 1]
        return (Double(done) + max(0, (x - from) / (milestones[done] - from))) / Double(milestoneCount)
    }

    static func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }

    /// Trilha desenhada à mão: aparece na simulação da tela de escolha e serve de base aos
    /// testes da física. As partidas usam `TrailMaker`.
    static let first = TrailLevel(
        grounds: [
            line((-400, 300), (260, 300), (380, 258), (540, 258), (620, 290), (700, 290)),
            line((782, 290), (880, 290), (1000, 232), (1130, 232)),
            line((1500, 244), (1620, 244), (1740, 300), (1900, 300)),
            line((1900, 192), (2050, 192)),
            line((2130, 192), (2250, 192), (2400, 290), (2570, 290)),
            line((2800, 250), (2960, 250)),
            line((3230, 262), (3900, 262)),
        ],
        waters: [Water(x: 1130, width: 370, y: 275), Water(x: 2960, width: 270, y: 290)],
        leaves: [
            Leaf(x: 1192, y: 268, width: 62), Leaf(x: 1282, y: 268, width: 62, sway: 16),
            Leaf(x: 1372, y: 268, width: 62, kind: .cracked), Leaf(x: 1452, y: 268, width: 56),
            Leaf(x: 2640, y: 262, width: 66, kind: .stalk), Leaf(x: 2732, y: 240, width: 66, kind: .stalk),
            Leaf(x: 3022, y: 283, width: 62, kind: .cracked), Leaf(x: 3098, y: 283, width: 62, sway: 14, period: 3.4),
            Leaf(x: 3178, y: 283, width: 60, kind: .cracked),
        ],
        logs: [Log(x: 440, width: 46, height: 28), Log(x: 2200, width: 40, height: 26), Log(x: 2480, width: 50, height: 34)],
        snails: [Snail(x: 950), Snail(x: 1640, range: 24), Snail(x: 2900, range: 20, period: 7)],
        lotuses: [1862],
        fireflies: line(
            (200, 250), (300, 235), (463, 190), (741, 215), (1060, 180), (1237, 205), (1327, 200), (1412, 205), (1560, 195),
            (1862, 130), (1980, 145), (2090, 120), (2320, 190), (2505, 205), (2686, 190), (2766, 180), (2880, 160),
            (3060, 220), (3138, 215), (3300, 215)
        ),
        start: 60, goal: 3390, bottom: 450
    )

    private static func line(_ points: (Double, Double)...) -> [TrailPoint] {
        points.map { TrailPoint(x: $0.0, y: $0.1) }
    }
}

/// O que os dedos pedem neste instante.
struct TrailInput: Equatable {
    /// -1 esquerda, 0 parado, 1 direita.
    var direction = 0.0
    var jump = false
}

/// O que acabou de acontecer e merece som, vibração ou respingo.
enum TrailEvent: Equatable {
    case jump, land, firefly, bounce, bump, splash, fall, arrived
}

/// Uma passagem pela trilha. É só valor e conta: dá para copiar, testar e repetir igual.
struct TrailRun {
    /// Volta para a margem dentro da bolha.
    struct Rescue: Equatable {
        let from: TrailPoint
        /// Negativo: ainda no susto, antes de a bolha subir.
        var progress = -0.25
    }

    static let step = 1.0 / 120

    private(set) var level: TrailLevel
    let rules: TrailRules

    private(set) var clock = 0.0
    private(set) var x: Double
    private(set) var y: Double
    private(set) var vx = 0.0
    private(set) var vy = 0.0
    private(set) var facing = 1.0
    private(set) var isGrounded = true
    private(set) var rescue: Rescue?
    /// Vaga-lumes pegos, pelo lugar na lista da fase.
    private(set) var caught: Set<Int> = []
    /// Os que ficaram em trechos já esquecidos.
    private var caughtBefore = 0
    /// Flores gigantes alcançadas, e a hora da última.
    private(set) var flowers = 0
    private(set) var lastFlowerAt: Double?
    private(set) var falls = 0
    /// Hora da chegada, na trilha que tem fim; `nil` enquanto corre.
    private(set) var finishedAt: Double?
    /// Acontecimentos desde a última leitura (`takeEvents`).
    private(set) var events: [TrailEvent] = []

    /// Segundos que o sapo já ficou em cima de cada folha rachada.
    private var weight: [Double]
    private var leafUnder: Int?
    private var safeX: Double
    private var edgeGrace = 0.0
    private var earlyTap = 0.0
    private var knocked = 0.0
    private var jumpHeld = false
    /// Impulso de mola: soltar o botão não encurta.
    private var isSprung = false
    /// Quem cria as próximas telas; `nil` quando a trilha veio pronta e acaba na flor.
    private var maker: TrailMaker?

    /// Distância à frente do sapo que precisa existir: mais do que a tela mais larga mostra.
    static let lookAhead = 1_000.0

    init(level: TrailLevel = .first, difficulty: Difficulty, startingAt start: Double? = nil) {
        self.level = level
        rules = TrailRules(difficulty: difficulty)
        x = start ?? level.start
        y = level.groundY(at: start ?? level.start) ?? 0
        safeX = start ?? level.start
        weight = level.leaves.map { _ in 0 }
    }

    /// Partida que cria a trilha enquanto o sapo anda, a partir da semente.
    init(seed: UInt16, difficulty: Difficulty) {
        let maker = TrailMaker(seed: seed)
        self.init(level: maker.level, difficulty: difficulty)
        self.maker = maker
        growTrail()
    }

    /// Como no River Raid: a próxima tela só nasce quando está para aparecer.
    private mutating func growTrail() {
        guard var maker, x + Self.lookAhead > maker.horizon else { return }
        while x + Self.lookAhead > maker.horizon { maker.addScreen() }
        level = maker.level
        weight += Array(repeating: 0, count: level.leaves.count - weight.count)
        self.maker = maker
    }

    /// A flor é a ponte: dela em diante é outro trecho, e o que ficou longe atrás some.
    private mutating func passFlower() {
        flowers += 1
        lastFlowerAt = clock
        events.append(.arrived)
        guard var maker else {
            finishedAt = clock
            return
        }
        let forgotten = maker.passFlower()
        level = maker.level
        weight.removeFirst(forgotten.leaves)
        caughtBefore += caught.filter { $0 < forgotten.fireflies }.count
        caught = Set(caught.filter { $0 >= forgotten.fireflies }.map { $0 - forgotten.fireflies })
        safeX = max(safeX, level.leftEdge)
        self.maker = maker
    }

    var fireflyCount: Int { caughtBefore + caught.count }

    var isFinished: Bool { finishedAt != nil }

    /// Quanto do caminho já foi, de 0 a 1.
    var progress: Double { level.progress(at: x) }

    mutating func takeEvents() -> [TrailEvent] {
        defer { events = [] }
        return events
    }

    // MARK: O que se mexe

    func leafX(_ index: Int) -> Double { leafX(index, at: clock) }

    private func leafX(_ index: Int, at time: Double) -> Double {
        let leaf = level.leaves[index]
        return leaf.sway == 0 ? leaf.x : leaf.x + leaf.sway * rules.sway * sin(time / leaf.period * 2 * .pi)
    }

    /// Quanto a folha rachada já desceu.
    func leafDrop(_ index: Int) -> Double { max(0, weight[index] - rules.sinkDelay) * 26 }

    func snailX(_ index: Int) -> Double {
        let snail = level.snails[index]
        return snail.x + snail.range * sin(clock * rules.snailPace / snail.period * 2 * .pi) * (rules.snailPace == 0 ? 0 : 1)
    }

    /// Para que lado o caracol olha: parado, espera de frente para quem chega.
    func snailFacing(_ index: Int) -> Double {
        let snail = level.snails[index]
        guard snail.range > 0, rules.snailPace > 0 else { return -1 }
        return cos(clock * rules.snailPace / snail.period * 2 * .pi) < 0 ? -1 : 1
    }

    // MARK: Um passo

    /// Anda `dt` segundos. Use passos de `TrailRun.step` para o resultado sair sempre igual.
    mutating func advance(_ request: TrailInput, by dt: Double = TrailRun.step) {
        clock += dt
        for index in weight.indices where level.leaves[index].kind == .cracked {
            weight[index] = max(0, weight[index] + (isGrounded && leafUnder == index ? dt : -dt * 0.7))
        }
        if rescue != nil {
            floatBack(by: dt)
            jumpHeld = request.jump
            return
        }
        let input = isFinished ? TrailInput() : request
        readJump(input, dt)
        knocked = max(0, knocked - dt)
        if knocked == 0 {
            let change = input.direction * TrailRules.walkSpeed - vx
            vx += min(TrailRules.acceleration * dt, max(-TrailRules.acceleration * dt, change))
        }
        if input.direction != 0 { facing = input.direction }

        let previousY = y
        moveSideways(by: dt)
        fall(from: previousY, by: dt)
        rememberSafePlace()
        touchThings()
        growTrail()
    }

    private mutating func readJump(_ input: TrailInput, _ dt: Double) {
        let pressed = input.jump && !jumpHeld
        // Soltou cedo: pulo mais baixo.
        if !input.jump, jumpHeld, vy < -150, !isSprung { vy *= 0.45 }
        jumpHeld = input.jump
        earlyTap = pressed ? TrailRules.earlyTap : max(0, earlyTap - dt)
        edgeGrace = isGrounded ? TrailRules.edgeGrace : max(0, edgeGrace - dt)
        guard earlyTap > 0, edgeGrace > 0 else { return }
        launch(TrailRules.jumpSpeed, sprung: false)
        earlyTap = 0
        events.append(.jump)
    }

    private mutating func launch(_ speed: Double, sprung: Bool) {
        vy = -speed
        isGrounded = false
        leafUnder = nil
        edgeGrace = 0
        isSprung = sprung
    }

    private mutating func moveSideways(by dt: Double) {
        let before = x
        // A folha leva o sapo junto.
        if isGrounded, let leafUnder { x += leafX(leafUnder) - leafX(leafUnder, at: clock - dt) }
        var next = x + vx * dt
        let side: Double = vx > 0 ? 1 : vx < 0 ? -1 : 0
        if let wall = level.groundY(at: next + side * TrailRules.halfWidth), wall < y - 16,
           // Compara com onde o sapo está, não com onde estaria: senão ele entra na terra na emenda.
           abs((level.groundY(at: x) ?? 999) - wall) > 16 {
            next = x
            vx = 0
        }
        for log in level.logs where y > log.top + 6
            && next + TrailRules.halfWidth > log.x && next - TrailRules.halfWidth < log.x + log.width {
            next = before < log.x + log.width / 2 ? log.x - TrailRules.halfWidth : log.x + log.width + TrailRules.halfWidth
            vx = 0
        }
        x = max(level.leftEdge, next)
    }

    private mutating func fall(from previousY: Double, by dt: Double) {
        let wasGrounded = isGrounded, wasOnLeaf = leafUnder != nil
        vy = min(TrailRules.maxFall, vy + TrailRules.gravity * dt)
        var next = y + vy * dt
        isGrounded = false
        if vy >= 0 {
            var floor: (y: Double, leaf: Int?)?
            if let ground = level.groundY(at: x), previousY <= ground + 18,
               // Na descida da ladeira, o pé acompanha o chão em vez de sair voando.
               next >= ground || (wasGrounded && !wasOnLeaf && next > ground - 7) {
                floor = (ground, nil)
            }
            for log in level.logs where x + 9 > log.x && x - 9 < log.x + log.width && previousY <= log.top + 7 && next >= log.top {
                floor = (log.top, nil)
            }
            for (index, leaf) in level.leaves.enumerated() {
                let drop = leafDrop(index), top = leaf.y + drop
                if drop < 24, abs(x - leafX(index)) < leaf.width / 2 + 5, previousY <= top + 7, next >= top { floor = (top, index) }
            }
            if let floor {
                if !wasGrounded, vy > 120 { events.append(.land) }
                next = floor.y
                vy = 0
                isGrounded = true
                isSprung = false
                leafUnder = floor.leaf
            }
        }
        if !isGrounded { leafUnder = nil }
        y = next
    }

    /// Último lugar firme, longe de beirada, tronco e caracol: é para lá que a bolha leva.
    private mutating func rememberSafePlace() {
        if isGrounded, leafUnder == nil { rememberShore() }
        guard isGrounded, leafUnder == nil, level.groundY(at: x - 24) != nil, level.groundY(at: x + 24) != nil,
              !level.logs.contains(where: { abs($0.x + $0.width / 2 - x) < 50 }),
              !level.snails.contains(where: { abs($0.x - x) < 75 }) else { return }
        safeX = x
    }

    /// Trecho de terra novo: já vale a beirada por onde o sapo chegou, mesmo que ele
    /// atravesse o trecho inteiro sem passar por um lugar folgado.
    private mutating func rememberShore() {
        guard let ground = level.grounds.last(where: { $0[0].x <= x && x <= $0[$0.count - 1].x }) else { return }
        let first = ground[0].x, last = ground[ground.count - 1].x
        if safeX < first { safeX = first + 30 } else if safeX > last { safeX = last - 30 }
    }

    private mutating func touchThings() {
        for lotus in level.lotuses where vy >= 0 && abs(x - lotus) < 24 && y > (level.groundY(at: lotus) ?? 0) - 12 {
            launch(TrailRules.lotusSpeed, sprung: true)
            events.append(.bounce)
        }
        for index in level.snails.indices {
            let snail = snailX(index), ground = level.groundY(at: snail) ?? 0
            guard abs(x - snail) <= 25, y >= ground - 30, y <= ground + 8 else { continue }
            // Quicar no caracol também é ter chegado à margem dele.
            rememberShore()
            if vy > 40, y < ground - 9 {
                launch(TrailRules.snailBounce, sprung: true)
                events.append(.bounce)
            } else if knocked == 0 {
                // Esbarrão: um pulinho para trás, sem castigo.
                launch(190, sprung: true)
                let push: Double = x < snail ? -1 : 1
                // Perto da beirada o pulinho é no lugar, para o caracol não derrubar ninguém.
                vx = level.groundY(at: x + push * 75) == nil ? 0 : push * 170
                knocked = 0.35
                events.append(.bump)
            }
        }
        for (index, firefly) in level.fireflies.enumerated()
            where abs(firefly.x - x) < 24 && abs(firefly.y - (y - 18)) < 30 && !caught.contains(index) {
            caught.insert(index)
            events.append(.firefly)
        }
        let isWet = level.waters.contains { x > $0.x - 5 && x < $0.x + $0.width + 5 && y > $0.y + 12 }
        if isWet || y > level.bottom {
            events.append(isWet ? .splash : .fall)
            falls += 1
            rescue = Rescue(from: TrailPoint(x: x, y: min(y, level.bottom)))
        } else if !isFinished, x >= level.goal {
            passFlower()
        }
    }

    private mutating func floatBack(by dt: Double) {
        guard var rescue else { return }
        rescue.progress += dt / 1.1
        let shore = level.groundY(at: safeX) ?? 0
        let k = TrailLevel.ease(min(1, max(0, rescue.progress)))
        x = rescue.from.x + (safeX - rescue.from.x) * k
        y = rescue.from.y + (shore - rescue.from.y) * k - sin(k * .pi) * 70
        guard rescue.progress >= 1 else {
            self.rescue = rescue
            return
        }
        self.rescue = nil
        (x, y, vx, vy) = (safeX, shore, 0, 0)
        isGrounded = true
        leafUnder = nil
        isSprung = false
        knocked = 0
    }
}

/// Câmera: acompanha o sapo pela altura do último chão. Se subisse com cada pulo,
/// os botões cobririam as folhas.
struct TrailCamera: Equatable {
    private(set) var x = 0.0
    private(set) var y = 0.0
    private var floor: Double?

    /// `width` e `height`: tamanho do que aparece, em unidades da fase. Sem `dt`, vai direto.
    mutating func follow(_ run: TrailRun, width: Double, height: Double, dt: Double? = nil) {
        if run.isGrounded || run.rescue != nil || floor == nil { floor = run.y }
        let base = max(floor ?? run.y, min(run.y, (floor ?? run.y) + 60))
        let end = (run.level.grounds.last?.last?.x ?? run.level.goal) - 340
        let targetX = max(-40, min(end - width, run.x - width * (0.4 - 0.05 * run.facing)))
        // Num impulso bem alto (flor-de-lótus), sobe o bastante para o sapo não sair da tela.
        let targetY = min(run.level.bottom - 30 - height, min(base, run.y + 105) - height * 0.62)
        let pull = dt.map { 1 - exp(-5.6 * $0) } ?? 1
        x += (targetX - x) * pull
        y += (targetY - y) * pull
    }

    /// A mesma câmera, deslocada (a simulação da tela de escolha tem outro formato).
    func shifted(x dx: Double, y dy: Double) -> TrailCamera {
        var copy = self
        copy.x += dx
        copy.y += dy
        return copy
    }
}
