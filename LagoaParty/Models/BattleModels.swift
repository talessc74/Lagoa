import Foundation

// MARK: - Batalha dos Sapos: regras puras (sem tela, sem rede)

/// Uma folha da grade: linha e coluna, a partir de 0.
struct GridPoint: Codable, Hashable, Comparable {
    var row: Int
    var col: Int

    init(_ row: Int, _ col: Int) {
        self.row = row
        self.col = col
    }

    static func < (lhs: GridPoint, rhs: GridPoint) -> Bool {
        (lhs.row, lhs.col) < (rhs.row, rhs.col)
    }

    /// "B3": letra da coluna e número da linha (para o VoiceOver e o chat).
    var label: String {
        let letter = Character(UnicodeScalar(UInt8(65 + max(0, min(25, col)))))
        return "\(letter)\(row + 1)"
    }
}

/// O que acontece quando um sapo pula numa folha da lagoa do adversário.
enum ShotResult: String, Codable {
    /// Errou: nenhum sapinho ali nem nas folhas encostadas.
    case splash
    /// Errou, mas tem sapinho numa folha encostada (de lado ou na diagonal).
    case ripple
    /// Achou um sapinho.
    case frog
}

/// Um pulo já feito: quem pulou, onde e o que deu.
struct BattleShot: Codable, Equatable {
    var by: String
    var at: GridPoint
    var result: ShotResult
    /// Ordem do pulo na partida (começa em 1). Serve para animar só o último.
    var serial: Int
}

/// Tamanho da lagoa e quantos sapinhos cada um esconde.
struct BattleRules: Codable, Equatable {
    let size: Int
    let frogCount: Int

    init(size: Int, frogCount: Int) {
        self.size = size
        self.frogCount = frogCount
    }

    init(difficulty: Difficulty) {
        switch difficulty {
        case .calm: self.init(size: 5, frogCount: 3)
        case .breeze: self.init(size: 6, frogCount: 4)
        case .current: self.init(size: 7, frogCount: 5)
        }
    }

    var allPoints: [GridPoint] {
        (0..<size).flatMap { row in (0..<size).map { GridPoint(row, $0) } }
    }

    func contains(_ point: GridPoint) -> Bool {
        (0..<size).contains(point.row) && (0..<size).contains(point.col)
    }

    /// As até 8 folhas encostadas (de lado e na diagonal).
    func neighbors(of point: GridPoint) -> [GridPoint] {
        var result: [GridPoint] = []
        for dr in -1...1 {
            for dc in -1...1 where dr != 0 || dc != 0 {
                let next = GridPoint(point.row + dr, point.col + dc)
                if contains(next) { result.append(next) }
            }
        }
        return result
    }

    /// Dá para pôr um sapinho aqui sem encostar nos que já estão?
    func canPlace(_ point: GridPoint, among frogs: Set<GridPoint>) -> Bool {
        contains(point)
            && !frogs.contains(point)
            && frogs.count < frogCount
            && neighbors(of: point).allSatisfy { !frogs.contains($0) }
    }

    /// Esconderijo completo e dentro das regras.
    func isValidLayout(_ frogs: Set<GridPoint>) -> Bool {
        guard frogs.count == frogCount, frogs.allSatisfy(contains) else { return false }
        return frogs.allSatisfy { frog in neighbors(of: frog).allSatisfy { !frogs.contains($0) } }
    }

    /// Esconde os sapinhos que faltam em folhas sorteadas, respeitando as regras.
    func completedLayout<G: RandomNumberGenerator>(from start: Set<GridPoint> = [], using rng: inout G) -> Set<GridPoint> {
        for _ in 0..<200 {
            var frogs = start.filter(contains)
            var free = allPoints.filter { canPlace($0, among: frogs) }
            while frogs.count < frogCount, !free.isEmpty {
                let pick = free.remove(at: Int.random(in: 0..<free.count, using: &rng))
                frogs.insert(pick)
                free.removeAll { !canPlace($0, among: frogs) }
            }
            if isValidLayout(frogs) { return frogs }
        }
        // Os sapinhos já postos bloqueiam demais: recomeça do zero.
        return start.isEmpty ? [] : completedLayout(using: &rng)
    }

    /// Resultado de um pulo numa lagoa com estes sapinhos.
    func result(of point: GridPoint, frogs: Set<GridPoint>) -> ShotResult {
        if frogs.contains(point) { return .frog }
        return neighbors(of: point).contains(where: frogs.contains) ? .ripple : .splash
    }
}

enum BattlePhase: String, Codable {
    /// Cada um escondendo os sapinhos.
    case placing
    case playing
    case finished
}

/// Por que um pulo foi recusado.
enum BattleShotRefusal: Error, Equatable {
    case notPlaying
    case notYourTurn
    case outside
    case alreadyTried
}

/// Estado completo da partida. Só existe no host (ou no treino): os sapinhos
/// do adversário nunca saem deste aparelho.
struct BattleGame: Equatable {
    let rules: BattleRules
    /// Os dois jogadores; o primeiro começa.
    let playerIds: [String]
    private(set) var phase: BattlePhase = .placing
    private(set) var frogs: [String: Set<GridPoint>] = [:]
    private(set) var shots: [BattleShot] = []
    private(set) var turn: String
    private(set) var winner: String?

    init(rules: BattleRules, playerIds: [String]) {
        precondition(playerIds.count == 2, "A Batalha dos Sapos é para 2 jogadores")
        self.rules = rules
        self.playerIds = playerIds
        self.turn = playerIds[0]
    }

    func opponent(of playerId: String) -> String? {
        guard playerIds.contains(playerId) else { return nil }
        return playerIds.first { $0 != playerId }
    }

    func isReady(_ playerId: String) -> Bool { frogs[playerId] != nil }

    func shots(by playerId: String) -> [BattleShot] { shots.filter { $0.by == playerId } }

    func frogsFound(by playerId: String) -> Int { shots(by: playerId).filter { $0.result == .frog }.count }

    /// Esconde os sapinhos de um jogador. Quando os dois estão prontos, começa.
    @discardableResult
    mutating func place(_ layout: Set<GridPoint>, for playerId: String) -> Bool {
        guard phase == .placing, playerIds.contains(playerId), !isReady(playerId),
              rules.isValidLayout(layout) else { return false }
        frogs[playerId] = layout
        if playerIds.allSatisfy(isReady) { phase = .playing }
        return true
    }

    /// Pulo na lagoa do adversário. Achou sapinho: joga de novo. Senão, passa a vez.
    mutating func shoot(by playerId: String, at point: GridPoint) -> Result<BattleShot, BattleShotRefusal> {
        guard phase == .playing else { return .failure(.notPlaying) }
        guard turn == playerId, let rival = opponent(of: playerId), let hidden = frogs[rival] else {
            return .failure(.notYourTurn)
        }
        guard rules.contains(point) else { return .failure(.outside) }
        guard !shots.contains(where: { $0.by == playerId && $0.at == point }) else { return .failure(.alreadyTried) }

        let shot = BattleShot(by: playerId, at: point, result: rules.result(of: point, frogs: hidden), serial: shots.count + 1)
        shots.append(shot)
        if shot.result == .frog {
            if frogsFound(by: playerId) == rules.frogCount {
                phase = .finished
                winner = playerId
            }
        } else {
            turn = rival
        }
        return .success(shot)
    }

    /// O adversário saiu: quem ficou ganha.
    mutating func forfeit(_ playerId: String) {
        guard phase != .finished, let rival = opponent(of: playerId) else { return }
        phase = .finished
        winner = rival
    }

    /// O que um aparelho pode ver. Quem não está jogando assiste sem ver
    /// nenhum sapinho escondido.
    func view(for viewerId: String, players: [PlayerState], matchId: Int, sequence: Int) -> BattleSnapshot {
        let isPlayer = playerIds.contains(viewerId)
        let me = isPlayer ? viewerId : playerIds[0]
        let rival = opponent(of: me) ?? playerIds[1]
        let finished = phase == .finished
        return BattleSnapshot(
            matchId: matchId,
            sequence: sequence,
            rules: rules,
            phase: phase,
            players: players,
            viewerId: viewerId,
            meId: me,
            rivalId: rival,
            myFrogs: isPlayer || finished ? Array(frogs[me] ?? []).sorted() : [],
            rivalFrogs: finished ? Array(frogs[rival] ?? []).sorted() : [],
            meReady: isReady(me),
            rivalReady: isReady(rival),
            shots: shots,
            turn: turn,
            winner: winner
        )
    }
}

// MARK: - Rede

/// Foto da Batalha para um aparelho. "Eu" é o jogador da esquerda (quem está
/// vendo, ou o anfitrião para quem só assiste); "rival" é a lagoa-alvo.
struct BattleSnapshot: Codable, Equatable {
    var matchId: Int
    var sequence: Int
    var rules: BattleRules
    var phase: BattlePhase
    var players: [PlayerState]
    var viewerId: String
    var meId: String
    var rivalId: String
    /// Os meus sapinhos (vazio para quem assiste, até o fim).
    var myFrogs: [GridPoint]
    /// Os sapinhos do rival: só chegam quando a partida acaba.
    var rivalFrogs: [GridPoint]
    var meReady: Bool
    var rivalReady: Bool
    var shots: [BattleShot]
    var turn: String
    var winner: String?

    var isSpectator: Bool { viewerId != meId }
    var isMyTurn: Bool { phase == .playing && turn == meId && !isSpectator }
    var lastShot: BattleShot? { shots.last }

    func shots(by playerId: String) -> [BattleShot] { shots.filter { $0.by == playerId } }
    func found(by playerId: String) -> Int { shots(by: playerId).filter { $0.result == .frog }.count }
    func player(_ id: String) -> PlayerState? { players.first { $0.id == id } }
}

/// Cliente → host: o que o jogador fez na Batalha.
enum BattleMove: Codable, Equatable {
    case place([GridPoint])
    case shoot(GridPoint)
}
