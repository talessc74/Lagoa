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

/// Monta a trilha de uma partida a partir da semente, tela por tela.
/// As medidas de cada tela cabem no pulo do sapo (ver `TrailRules`), e os testes percorrem
/// as trilhas prontas para garantir que todas chegam à flor.
struct TrailMaker {
    enum Screen: CaseIterable { case obstacle, valley, lagoon, stalks, bank }

    static let screenCount = 10
    static let firefliesPerScreen = 2
    static var fireflyCount: Int { screenCount * firefliesPerScreen }

    private var x = -400.0
    private var y: Double
    private var ground: [TrailPoint]
    private var grounds: [[TrailPoint]] = []
    private var waters: [TrailLevel.Water] = []
    private var leaves: [TrailLevel.Leaf] = []
    private var logs: [TrailLevel.Log] = []
    private var snails: [TrailLevel.Snail] = []
    private var lotuses: [Double] = []
    private var fireflies: [TrailPoint] = []

    /// Trilha de uma partida nova.
    static func newLevel() -> TrailLevel { level(seed: .random(in: .min ... .max)) }

    static func level(seed: UInt16) -> TrailLevel {
        var dice = TrailDice(seed: seed, screen: 0)
        var maker = TrailMaker(y: dice.pick(250...300))
        maker.flat(600)
        for (index, screen) in screens(seed: seed).enumerated() {
            var dice = TrailDice(seed: seed, screen: index + 1)
            maker.add(screen, &dice)
        }
        return maker.finish()
    }

    /// Ordem das telas: cada metade da trilha traz uma de cada tipo, embaralhadas.
    /// A primeira é sempre um obstáculo em terra, para aquecer.
    static func screens(seed: UInt16) -> [Screen] {
        var dice = TrailDice(seed: seed, screen: 0)
        let opening = [.obstacle] + dice.shuffled(Screen.allCases.filter { $0 != .obstacle })
        var closing = dice.shuffled(Screen.allCases)
        if closing.first == opening.last { closing.swapAt(0, closing.count - 1) }
        return opening + closing
    }

    private init(y: Double) {
        self.y = y
        ground = [TrailPoint(x: -400, y: y)]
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

    private mutating func add(_ screen: Screen, _ dice: inout TrailDice) {
        switch screen {
        case .obstacle: obstacle(&dice)
        case .valley: valley(&dice)
        case .lagoon: lagoon(&dice)
        case .stalks: stalks(&dice)
        case .bank: bank(&dice)
        }
    }

    /// Morro com um tronco ou um caracol no alto, e às vezes outro na descida.
    private mutating func obstacle(_ dice: inout TrailDice) {
        slope(to: dice.pick(205...250))
        let snailFirst = dice.chance(0.5)
        putObstacle(snail: snailFirst, &dice)
        slope(to: dice.pick(262...300))
        if dice.chance(0.6) {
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

    private mutating func valley(_ dice: inout TrailDice) {
        slope(to: dice.pick(200...295))
        flat(dice.pick(70...110))
        let width = dice.pick(64...86), landing = min(300, max(190, y + dice.pick(-16...34)))
        firefly(at: x + width / 2, min(y, landing) - dice.pick(50...68))
        gap(width, landingAt: landing)
        if dice.chance(0.5) {
            putObstacle(snail: dice.chance(0.6), &dice)
        } else {
            flat(90)
            firefly(at: x - 15, y - dice.pick(30...65))
        }
    }

    /// De três a cinco folhas; nunca duas que balançam em seguida.
    private mutating func lagoon(_ dice: inout TrailDice) {
        slope(to: dice.pick(222...262))
        flat(dice.pick(70...100))
        let shore = x, height = y + dice.pick(14...34)
        var leaf = x + dice.pick(54...64)
        let count = Int(dice.pick(3...5))
        var swayed = false
        for index in 0..<count {
            let cracked = index > 0 && dice.chance(0.4), sways = !cracked && !swayed && dice.chance(0.5)
            leaves.append(TrailLevel.Leaf(
                x: leaf, y: height, width: dice.pick(56...66), kind: cracked ? .cracked : .floating,
                sway: sways ? dice.pick(10...16) : 0, period: dice.pick(34...44) / 10
            ))
            swayed = sways
            if index < count - 1 {
                let step = dice.pick(76...90)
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
    private mutating func bank(_ dice: inout TrailDice) {
        slope(to: dice.pick(284...300))
        flat(dice.pick(100...140))
        let rise = dice.pick(90...108)
        lotuses.append(x - 38)
        firefly(at: x - 38, y - dice.pick(150...170))
        gap(0, landingAt: y - rise)
        if dice.chance(0.5) {
            putObstacle(snail: dice.chance(0.6), &dice)
        } else {
            flat(dice.pick(110...150))
            firefly(at: x - 40, y - dice.pick(35...65))
        }
    }

    private mutating func finish() -> TrailLevel {
        slope(to: 262)
        flat(160)
        let goal = x
        flat(510)
        grounds.append(ground)
        return TrailLevel(
            grounds: grounds, waters: waters, leaves: leaves, logs: logs, snails: snails, lotuses: lotuses,
            fireflies: fireflies, start: 60, goal: goal, bottom: 450
        )
    }
}
