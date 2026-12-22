import Foundation

// MARK: - Corrida da Lagoa: regras puras (sem tela, sem rede)

/// Uma folha da raia. `Int` para a pista caber num pacote pequeno.
enum RaceLeaf: Int, Codable, CaseIterable {
    /// Firme: dá para descansar.
    case firm
    /// Rachada: afunda pouco depois do pouso.
    case cracked
    /// Flor-de-lótus: o próximo pulo alcança duas colunas.
    case lotus
    /// Na correnteza: vai e vem. Longe demais, não dá para pular nela.
    case drifting
}

/// Um lugar da raia. Coluna 0 é a margem da largada; a última é a flor
/// gigante da chegada. Nas duas a fileira é sempre 0.
struct RaceSpot: Codable, Hashable {
    var col: Int
    var row: Int

    init(_ col: Int, _ row: Int) {
        self.col = col
        self.row = row
    }

    static let start = RaceSpot(0, 0)
}

/// Tamanho da pista e o quanto ela é arisca, conforme o ritmo do lobby.
struct RaceRules: Codable, Equatable {
    /// Colunas de folhas entre a margem e a flor.
    var length: Int
    /// Trechos de correnteza.
    var stretches: Int
    /// Chance de uma coluna calma ter uma folha rachada.
    var crackedRate: Double
    /// Quanto a folha da correnteza se afasta, em colunas.
    var driftAmplitude: Double
    /// Segundos para a folha ir e voltar.
    var driftPeriod: TimeInterval
    /// Tempo em cima da folha rachada antes de afundar.
    var sinkDelay: TimeInterval

    /// Alcance do pulo, em colunas.
    static let reach = 1.15
    /// Alcance saindo da flor-de-lótus.
    static let lotusReach = 2.2
    static let jumpDuration: TimeInterval = 0.38
    static let longJumpDuration: TimeInterval = 0.55
    /// Queda na água e volta nadando para a última folha segura.
    static let splashDuration: TimeInterval = 1.1
    /// "3, 2, 1": a corrida começa no relógio zero.
    static let countdown: TimeInterval = 3
    /// Depois que alguém chega, quanto tempo os outros ainda têm.
    static let lastCall: TimeInterval = 12

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm:
            length = 16; stretches = 2; crackedRate = 0.35
            driftAmplitude = 0.24; driftPeriod = 3.4; sinkDelay = 1.8
        case .breeze:
            length = 20; stretches = 3; crackedRate = 0.55
            driftAmplitude = 0.3; driftPeriod = 3; sinkDelay = 1.4
        case .current:
            length = 26; stretches = 4; crackedRate = 0.75
            driftAmplitude = 0.34; driftPeriod = 2.6; sinkDelay = 1.1
        }
    }

    static func title(for difficulty: Difficulty) -> String {
        "\(RaceRules(difficulty: difficulty).length) folhas"
    }
}

/// A pista: duas fileiras de folhas. É igual para todos, para a corrida ser justa.
struct RaceCourse: Codable, Equatable {
    static let rows = 2

    let rules: RaceRules
    /// `columns[c - 1][fileira]` é a folha da coluna `c`.
    let columns: [[RaceLeaf]]

    init(rules: RaceRules, columns: [[RaceLeaf]]) {
        self.rules = rules
        self.columns = columns
    }

    /// Sorteia a pista. Garantias (ver `RaceGameTests`): começa e termina em
    /// folha firme, e nenhuma coluna tem duas rachadas.
    init<G: RandomNumberGenerator>(rules: RaceRules, using rng: inout G) {
        var columns = Array(repeating: [RaceLeaf](repeating: .firm, count: Self.rows), count: rules.length)
        // Cada trecho ganha um pedaço da pista, com a primeira coluna sempre calma.
        let segment = (rules.length - 4) / rules.stretches
        for index in 0..<rules.stretches {
            let first = 2 + index * segment
            let size = Int.random(in: 2...3, using: &rng)
            let offset = Int.random(in: 1...(segment - size), using: &rng)
            let current = (first + offset)..<(first + offset + size)
            for col in current { columns[col] = [.drifting, .drifting] }

            let calm = (first..<(first + segment)).filter { !current.contains($0) }
            if let lotus = calm.randomElement(using: &rng) {
                columns[lotus][Int.random(in: 0..<Self.rows, using: &rng)] = .lotus
            }
            for col in calm where Double.random(in: 0..<1, using: &rng) < rules.crackedRate {
                let firm = columns[col].indices.filter { columns[col][$0] == .firm }
                if let row = firm.randomElement(using: &rng) { columns[col][row] = .cracked }
            }
        }
        self.init(rules: rules, columns: columns)
    }

    var finish: RaceSpot { RaceSpot(columns.count + 1, 0) }

    /// `nil` na margem, na flor e fora da pista.
    func leaf(at spot: RaceSpot) -> RaceLeaf? {
        guard columns.indices.contains(spot.col - 1), columns[spot.col - 1].indices.contains(spot.row) else { return nil }
        return columns[spot.col - 1][spot.row]
    }

    func contains(_ spot: RaceSpot) -> Bool {
        spot == .start || spot == finish || leaf(at: spot) != nil
    }

    /// Onde a folha está agora, em colunas. Só as da correnteza saem do lugar.
    func x(of spot: RaceSpot, at clock: TimeInterval) -> Double {
        guard leaf(at: spot) == .drifting else { return Double(spot.col) }
        // Fileiras e colunas defasadas: quase sempre uma das duas está perto.
        let phase = Double(spot.col) * 0.9 + Double(spot.row) * 1.2
        return Double(spot.col) + rules.driftAmplitude * sin(clock / rules.driftPeriod * 2 * .pi + phase)
    }

    /// Altura na raia: 0 e 1 são as fileiras; margem e flor ficam no meio.
    func y(of spot: RaceSpot) -> Double {
        leaf(at: spot) == nil ? 0.5 : Double(spot.row)
    }

    func reach(from spot: RaceSpot) -> Double {
        leaf(at: spot) == .lotus ? RaceRules.lotusReach : RaceRules.reach
    }

    /// Dá para pular daqui para lá agora? Só para a frente.
    func canReach(_ target: RaceSpot, from spot: RaceSpot, at clock: TimeInterval, tolerance: Double = 0) -> Bool {
        guard contains(target), target.col > spot.col else { return false }
        return x(of: target, at: clock) - x(of: spot, at: clock) <= reach(from: spot) + tolerance
    }

    /// Folhas das duas próximas colunas (ou a flor).
    func ahead(of spot: RaceSpot) -> [RaceSpot] {
        (1...2).flatMap { step -> [RaceSpot] in
            let col = spot.col + step
            if col == finish.col { return [finish] }
            return (0..<Self.rows).map { RaceSpot(col, $0) }.filter { leaf(at: $0) != nil }
        }
    }
}

struct RaceJump: Codable, Equatable {
    var from: RaceSpot
    var to: RaceSpot
    var startedAt: TimeInterval
    var duration: TimeInterval

    var landsAt: TimeInterval { startedAt + duration }
    var isLong: Bool { to.col - from.col > 1 }
}

/// Um sapo na sua raia.
struct Racer: Codable, Equatable, Identifiable {
    let id: String
    var isBot = false
    var spot = RaceSpot.start
    /// Última folha que não afunda: é para cá que ele volta se cair.
    var safeSpot = RaceSpot.start
    var jump: RaceJump?
    /// Em cima de uma folha rachada: quando ela afunda.
    var sinksAt: TimeInterval?
    /// Na água: quando termina de voltar.
    var swimsUntil: TimeInterval?
    var finishedAt: TimeInterval?
    var falls = 0

    var isIdle: Bool { jump == nil && swimsUntil == nil && finishedAt == nil }
}

/// Onde desenhar um sapo neste instante.
struct RacePose: Equatable {
    var x: Double
    var y: Double
    /// Coluna sem o balanço da correnteza: a câmera e o mapa seguem esta.
    var progress: Double
    /// Altura do pulo, 0…1.
    var lift: Double = 0
    var inWater = false
}

enum RaceRefusal: Error, Equatable {
    case notRunning
    /// No ar, na água ou já chegou.
    case busy
    case tooFar
}

struct RacePlacement: Equatable, Identifiable {
    /// Empate no mesmo instante divide a colocação.
    let rank: Int
    let racer: Racer
    var id: String { racer.id }
}

/// Estado da corrida. O relógio vem de fora, então o valor só muda quando
/// acontece alguma coisa (pulo, pouso, queda, chegada).
struct RaceGame: Codable, Equatable {
    let course: RaceCourse
    private(set) var racers: [Racer]
    private(set) var isFinished = false
    /// Alguém já chegou: a corrida termina neste horário para todos.
    private(set) var endsAt: TimeInterval?

    init(course: RaceCourse, racers: [Racer]) {
        self.course = course
        self.racers = racers
    }

    func racer(_ id: String) -> Racer? { racers.first { $0.id == id } }

    // MARK: Jogadas

    /// `tolerance` dá uma folga ao cliente, que vê a folha com um tiquinho de atraso.
    mutating func jump(_ id: String, to target: RaceSpot, at clock: TimeInterval, tolerance: Double = 0) -> Result<RaceJump, RaceRefusal> {
        guard clock >= 0, !isFinished, let index = racers.firstIndex(where: { $0.id == id }) else { return .failure(.notRunning) }
        let racer = racers[index]
        guard racer.isIdle else { return .failure(.busy) }
        guard course.canReach(target, from: racer.spot, at: clock, tolerance: tolerance) else { return .failure(.tooFar) }
        let isLong = target.col - racer.spot.col > 1
        let jump = RaceJump(
            from: racer.spot, to: target, startedAt: clock,
            duration: isLong ? RaceRules.longJumpDuration : RaceRules.jumpDuration
        )
        racers[index].jump = jump
        racers[index].sinksAt = nil
        return .success(jump)
    }

    /// Resolve tudo o que aconteceu até `clock`: pousos, folhas que afundam e chegadas.
    mutating func advance(to clock: TimeInterval) {
        guard !isFinished else { return }
        for index in racers.indices {
            while resolveNext(index, until: clock) {}
        }
        updateFinish(at: clock)
    }

    private mutating func resolveNext(_ index: Int, until clock: TimeInterval) -> Bool {
        let racer = racers[index]
        if let jump = racer.jump {
            guard jump.landsAt <= clock else { return false }
            racers[index].jump = nil
            racers[index].spot = jump.to
            if jump.to == course.finish {
                racers[index].finishedAt = jump.landsAt
            } else if course.leaf(at: jump.to) == .cracked {
                racers[index].sinksAt = jump.landsAt + course.rules.sinkDelay
            } else {
                racers[index].safeSpot = jump.to
            }
            return true
        }
        if let sinksAt = racer.sinksAt, sinksAt <= clock {
            racers[index].sinksAt = nil
            racers[index].swimsUntil = sinksAt + RaceRules.splashDuration
            racers[index].falls += 1
            return true
        }
        if let swimsUntil = racer.swimsUntil, swimsUntil <= clock {
            racers[index].swimsUntil = nil
            racers[index].spot = racer.safeSpot
            return true
        }
        return false
    }

    /// Acaba quando todas as pessoas chegaram, ou um tempinho depois do primeiro.
    private mutating func updateFinish(at clock: TimeInterval) {
        guard let first = racers.compactMap(\.finishedAt).min() else { return }
        if endsAt == nil { endsAt = first + RaceRules.lastCall }
        let people = racers.filter { !$0.isBot }
        if people.allSatisfy({ $0.finishedAt != nil }) || clock >= first + RaceRules.lastCall {
            isFinished = true
        }
    }

    /// Alguém saiu da sala. Se sobrou um só, a corrida é dele.
    mutating func remove(_ id: String) {
        guard !isFinished, racers.contains(where: { $0.id == id }) else { return }
        racers.removeAll { $0.id == id }
        if racers.count < 2 { isFinished = true }
    }

    // MARK: Leitura

    /// Quem chegou antes vem primeiro; depois, quem foi mais longe.
    var placements: [RacePlacement] {
        func key(_ racer: Racer) -> (TimeInterval, Int) { (racer.finishedAt ?? .infinity, -racer.spot.col) }
        let ordered = racers.sorted { key($0) < key($1) }
        var result: [RacePlacement] = []
        for (index, racer) in ordered.enumerated() {
            let tied = index > 0 && key(ordered[index - 1]) == key(racer)
            result.append(RacePlacement(rank: tied ? result[index - 1].rank : index + 1, racer: racer))
        }
        return result
    }

    /// Folhas que este sapo alcança agora.
    func targets(for id: String, at clock: TimeInterval) -> [RaceSpot] {
        guard clock >= 0, !isFinished, let racer = racer(id), racer.isIdle else { return [] }
        return course.ahead(of: racer.spot).filter { course.canReach($0, from: racer.spot, at: clock) }
    }

    func pose(of racer: Racer, at clock: TimeInterval) -> RacePose {
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        func smooth(_ t: Double) -> Double { let c = min(1, max(0, t)); return c * c * (3 - 2 * c) }

        if let jump = racer.jump {
            let raw = min(1, max(0, (clock - jump.startedAt) / jump.duration))
            let t = smooth(raw)
            return RacePose(
                x: mix(course.x(of: jump.from, at: clock), course.x(of: jump.to, at: clock), t),
                y: mix(course.y(of: jump.from), course.y(of: jump.to), t),
                progress: mix(Double(jump.from.col), Double(jump.to.col), t),
                lift: sin(raw * .pi)
            )
        }
        if let swimsUntil = racer.swimsUntil {
            // Metade do tempo se debatendo, metade nadando de volta.
            let elapsed = clock - (swimsUntil - RaceRules.splashDuration)
            let t = smooth(elapsed / RaceRules.splashDuration * 2 - 1)
            return RacePose(
                x: mix(course.x(of: racer.spot, at: clock), course.x(of: racer.safeSpot, at: clock), t),
                y: mix(course.y(of: racer.spot), course.y(of: racer.safeSpot), t),
                progress: mix(Double(racer.spot.col), Double(racer.safeSpot.col), t),
                inWater: true
            )
        }
        return RacePose(x: course.x(of: racer.spot, at: clock), y: course.y(of: racer.spot), progress: Double(racer.spot.col))
    }
}

// MARK: - Rede

/// Foto da corrida que o host manda quando algo muda (e de tempos em tempos,
/// para acertar o relógio de quem assiste).
struct RaceSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var clock: TimeInterval
    var players: [PlayerState]
    var game: RaceGame
}
