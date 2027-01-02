import Foundation

/// Sorteio de uma tela da trilha: uma recorrência (LCG) de 32 bits, como nos cartuchos.
/// A mesma semente dá sempre os mesmos números, em qualquer aparelho.
struct TrailDice {
    private var state: UInt32

    /// Cada tela tem a sua semente, tirada da semente da partida e do número da tela.
    init(seed: UInt16, screen: Int) {
        var mixed = UInt32(seed) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: screen + 1) &* 0x85EB_CA6B
        mixed = (mixed ^ (mixed >> 15)) &* 0x2C1B_3C6D
        state = mixed ^ (mixed >> 13)
    }

    /// De 0 até quase 1. Usa os bits altos: os baixos de um LCG repetem cedo.
    private mutating func roll() -> Double {
        state = state &* 1_664_525 &+ 1_013_904_223
        return Double(state >> 8) / 16_777_216
    }

    /// Número inteiro da faixa, para a fase ser igual até a última casa.
    mutating func pick(_ range: ClosedRange<Int>) -> Double {
        Double(range.lowerBound + Int(roll() * Double(range.count)))
    }

    mutating func chance(_ odds: Double) -> Bool { roll() < odds }

    mutating func shuffled<T>(_ items: [T]) -> [T] {
        var items = items
        for index in stride(from: items.count - 1, to: 0, by: -1) { items.swapAt(index, Int(pick(0...index))) }
        return items
    }
}

/// Cria a trilha de uma partida a partir da semente, uma tela por vez.
///
/// A ideia é a de Carol Shaw em River Raid (1982): o rio não cabia no cartucho, então cada
/// bloco era calculado logo antes de aparecer. Guardavam-se só as peças de transição, e um
/// gerador de números decidia a próxima. Aqui o sapo anda, `TrailRun` pede a próxima tela, e
/// a memória guarda a semente em vez da trilha. O aperto também é dela: o sorteio não muda
/// com o avanço, só o limite do que ele pode pedir.
///
/// A cada dez telas vem uma flor gigante, que faz o papel da ponte: dela em diante começa
/// outro trecho, com outra semente, sem parar.
///
/// As medidas de cada tela cabem no pulo do sapo (ver `TrailRules`), e os testes percorrem
/// trechos prontos para garantir que todos chegam à flor.
struct TrailMaker {
    enum Screen: CaseIterable { case obstacle, valley, lagoon, stalks, bank }

    static let screenCount = 10
    static let firefliesPerScreen = 2
    /// Vaga-lumes de um trecho.
    static var fireflyCount: Int { screenCount * firefliesPerScreen }
    /// As telas e a flor.
    private static let marksPerSection = screenCount + 1
    /// Altura da terra na partida e em volta de cada flor.
    private static let shoreHeight = 262.0

    /// Até onde a trilha já existe.
    private(set) var horizon = -400.0
    private var seed: UInt16
    /// Trechos já começados antes deste.
    private var section: Int
    private var screens: [Screen]
    /// Fim de cada tela, um grupo por trecho. O primeiro grupo é o do sapo.
    private var marks: [[Double]] = [[]]
    private var start = 60.0
    private var leftEdge = 20.0
    private var flowers: [Double] = []

    private var x: Double {
        get { horizon }
        set { horizon = newValue }
    }
    private var y: Double
    private var ground: [TrailPoint]
    private var grounds: [[TrailPoint]] = []
    private var waters: [TrailLevel.Water] = []
    private var leaves: [TrailLevel.Leaf] = []
    private var logs: [TrailLevel.Log] = []
    private var snails: [TrailLevel.Snail] = []
    private var lotuses: [Double] = []
    private var fireflies: [TrailPoint] = []

    /// Começa só com a margem de partida.
    init(seed: UInt16, section: Int = 0) {
        self.seed = seed
        self.section = section
        screens = Self.screens(seed: seed)
        y = Self.shoreHeight
        ground = [TrailPoint(x: -400, y: y)]
        flat(600)
    }

    /// Cria a tela seguinte. Depois das dez do trecho, a flor; depois da flor, outro trecho.
    mutating func addScreen() {
        var index = marks[marks.count - 1].count
        if index == Self.marksPerSection {
            seed = Self.next(after: seed)
            section += 1
            screens = Self.screens(seed: seed)
            marks.append([])
            index = 0
        }
        if index == screens.count {
            addFlower()
        } else {
            var dice = TrailDice(seed: seed, screen: index + 1)
            add(screens[index], openness: Self.openness(section: section, screen: index), &dice)
            marks[marks.count - 1].append(x)
        }
    }

    /// O sapo chegou à flor: o trecho seguinte passa a ser o dele. Esquece o que já não
    /// aparece e diz quantas folhas e quantos vaga-lumes saíram do começo das listas.
    mutating func passFlower() -> (leaves: Int, fireflies: Int) {
        guard let flower = marks.removeFirst().last else { return (0, 0) }
        if marks.isEmpty {
            marks = [[]]
            seed = Self.next(after: seed)
            section += 1
            screens = Self.screens(seed: seed)
        }
        start = flower
        leftEdge = flower - 200
        let edge = flower - 700
        let counts = (leaves.count, fireflies.count)
        grounds.removeAll { ($0.last?.x ?? 0) < edge }
        waters.removeAll { $0.x + $0.width < edge }
        leaves.removeAll { $0.x < edge }
        logs.removeAll { $0.x < edge }
        snails.removeAll { $0.x < edge }
        lotuses.removeAll { $0 < edge }
        fireflies.removeAll { $0.x < edge }
        flowers.removeAll { $0 < edge }
        return (counts.0 - leaves.count, counts.1 - fireflies.count)
    }

    /// O que existe da trilha agora. O último trecho de terra ainda vai crescer.
    var level: TrailLevel {
        let current = marks[0]
        return TrailLevel(
            grounds: grounds + [ground], waters: waters, leaves: leaves, logs: logs, snails: snails, lotuses: lotuses,
            fireflies: fireflies, start: start, goal: current.count == Self.marksPerSection ? current[current.count - 1] : .infinity,
            bottom: 450, milestones: current, milestoneCount: Self.marksPerSection, flowers: flowers, leftEdge: leftEdge
        )
    }

    /// Um trecho inteiro de uma vez, com fim na flor, para conferir e testar.
    static func level(seed: UInt16, section: Int = 0) -> TrailLevel {
        var maker = TrailMaker(seed: seed, section: section)
        for _ in 0..<marksPerSection { maker.addScreen() }
        return maker.level
    }

    /// Semente do trecho seguinte: um registrador de 16 bits que desloca e mistura, como nos
    /// cartuchos. Passa por todos os 65.535 valores antes de repetir; o zero fica de fora.
    static func next(after seed: UInt16) -> UInt16 {
        let shifted = seed >> 1
        return seed & 1 == 1 ? shifted ^ 0xB400 : shifted
    }

    /// Semente de uma partida nova.
    static func newSeed() -> UInt16 { .random(in: 1 ... .max) }

    /// Quanto os vãos podem abrir, de 0 a 1. Cresce a cada tela até o fim do terceiro trecho.
    static func openness(section: Int, screen: Int) -> Double {
        min(1, Double(section * screenCount + screen) / Double(3 * screenCount - 1))
    }

    /// Ordem das telas: cada metade do trecho traz uma de cada tipo, embaralhadas.
    /// A primeira é sempre um obstáculo em terra, para aquecer.
    static func screens(seed: UInt16) -> [Screen] {
        var dice = TrailDice(seed: seed, screen: 0)
        let opening = [.obstacle] + dice.shuffled(Screen.allCases.filter { $0 != .obstacle })
        var closing = dice.shuffled(Screen.allCases)
        if closing.first == opening.last { closing.swapAt(0, closing.count - 1) }
        return opening + closing
    }

    // MARK: Terra

    private mutating func flat(_ width: Double) {
        x += width
        ground.append(TrailPoint(x: x, y: y))
    }

    /// Ladeira suave até a altura pedida.
    private mutating func slope(to height: Double) {
        guard abs(height - y) >= 6 else { return }
        x += max(80, (abs(height - y) * 1.7).rounded())
        y = height
        ground.append(TrailPoint(x: x, y: y))
    }

    /// Abre um vão e recomeça a terra do outro lado.
    private mutating func gap(_ width: Double, landingAt height: Double) {
        grounds.append(ground)
        x += width
        y = height
        ground = [TrailPoint(x: x, y: y)]
    }

    private mutating func firefly(at x: Double, _ y: Double) { fireflies.append(TrailPoint(x: x, y: y)) }

    // MARK: Telas

    /// `openness`: quanto os vãos podem abrir, de 0 a 1.
    private mutating func add(_ screen: Screen, openness: Double, _ dice: inout TrailDice) {
        switch screen {
        case .obstacle: obstacle(openness, &dice)
        case .valley: valley(openness, &dice)
        case .lagoon: lagoon(openness, &dice)
        case .stalks: stalks(&dice)
        case .bank: bank(openness, &dice)
        }
    }

    /// Morro com um tronco ou um caracol no alto, e às vezes outro na descida.
    private mutating func obstacle(_ openness: Double, _ dice: inout TrailDice) {
        slope(to: dice.pick(205...250))
        let snailFirst = dice.chance(0.5)
        putObstacle(snail: snailFirst, &dice)
        slope(to: dice.pick(262...300))
        if dice.chance(0.4 + 0.5 * openness) {
            putObstacle(snail: !snailFirst, &dice)
        } else {
            flat(70)
            firefly(at: x - 20, y - dice.pick(45...70))
        }
    }

    private mutating func putObstacle(snail: Bool, _ dice: inout TrailDice) {
        flat(snail ? 90 : 70)
        if snail {
            snails.append(TrailLevel.Snail(x: x, range: dice.pick(0...24), period: dice.pick(5...8)))
            firefly(at: x, y - dice.pick(75...95))
            flat(100)
        } else {
            let width = dice.pick(38...52), height = dice.pick(24...34)
            logs.append(TrailLevel.Log(x: x, width: width, height: height))
            firefly(at: x + width / 2, y - height - dice.pick(40...58))
            flat(width + 80)
        }
    }

    private mutating func valley(_ openness: Double, _ dice: inout TrailDice) {
        slope(to: dice.pick(200...295))
        flat(dice.pick(70...110))
        let width = min(dice.pick(64...86), (72 + 14 * openness).rounded()), landing = min(300, max(190, y + dice.pick(-16...34)))
        firefly(at: x + width / 2, min(y, landing) - dice.pick(50...68))
        gap(width, landingAt: landing)
        if dice.chance(0.3 + 0.5 * openness) {
            putObstacle(snail: dice.chance(0.6), &dice)
        } else {
            flat(90)
            firefly(at: x - 15, y - dice.pick(30...65))
        }
    }

    /// De três a cinco folhas; nunca duas que balançam em seguida.
    private mutating func lagoon(_ openness: Double, _ dice: inout TrailDice) {
        slope(to: dice.pick(222...262))
        flat(dice.pick(70...100))
        let shore = x, height = y + dice.pick(14...34)
        var leaf = x + dice.pick(54...64)
        let count = Int(dice.pick(3...5))
        var swayed = false
        for index in 0..<count {
            let cracked = index > 0 && dice.chance(0.25 + 0.3 * openness), sways = !cracked && !swayed && dice.chance(0.5)
            leaves.append(TrailLevel.Leaf(
                x: leaf, y: height, width: dice.pick(56...66), kind: cracked ? .cracked : .floating,
                sway: sways ? dice.pick(10...16) : 0, period: dice.pick(34...44) / 10
            ))
            swayed = sways
            if index < count - 1 {
                let step = min(dice.pick(76...90), (80 + 10 * openness).rounded())
                if index == 0 || index == count - 2 { firefly(at: leaf + step / 2, height - dice.pick(55...70)) }
                leaf += step
            }
        }
        let width = leaf + dice.pick(44...54) - shore
        waters.append(TrailLevel.Water(x: shore, width: width, y: height + 7))
        gap(width, landingAt: height - dice.pick(6...24))
        flat(90)
    }

    /// Vale largo, atravessado por folhas altas em alturas diferentes.
    private mutating func stalks(_ dice: inout TrailDice) {
        slope(to: dice.pick(240...292))
        flat(dice.pick(70...100))
        let shore = x
        var leaf = x + dice.pick(60...72), height = y
        let count = Int(dice.pick(2...3))
        for index in 0..<count {
            height = min(290, max(205, height - dice.pick(-20...28)))
            leaves.append(TrailLevel.Leaf(x: leaf, y: height, width: dice.pick(62...70), kind: .stalk))
            if index < Self.firefliesPerScreen { firefly(at: leaf, height - dice.pick(50...72)) }
            if index < count - 1 { leaf += dice.pick(82...94) }
        }
        gap(leaf + dice.pick(60...70) - shore, landingAt: height + dice.pick(-14...20))
        flat(90)
    }

    /// Barranco alto demais para um pulo: só se sobe pela flor-de-lótus.
    private mutating func bank(_ openness: Double, _ dice: inout TrailDice) {
        slope(to: dice.pick(284...300))
        flat(dice.pick(100...140))
        let rise = dice.pick(90...108)
        lotuses.append(x - 38)
        firefly(at: x - 38, y - dice.pick(150...170))
        gap(0, landingAt: y - rise)
        if dice.chance(0.3 + 0.5 * openness) {
            putObstacle(snail: dice.chance(0.6), &dice)
        } else {
            flat(dice.pick(110...150))
            firefly(at: x - 40, y - dice.pick(35...65))
        }
    }

    private mutating func addFlower() {
        slope(to: Self.shoreHeight)
        flat(160)
        flowers.append(x)
        marks[marks.count - 1].append(x)
        flat(300)
    }
}
