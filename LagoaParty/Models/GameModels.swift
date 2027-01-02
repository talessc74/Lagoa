import Foundation
import CoreGraphics

// MARK: - Fase da partida

enum GamePhase: String, Codable {
    case lobby
    case playing
    case finished
}

// MARK: - Jogador

/// Id longo demais ou vazio não entra na sala.
enum PlayerID {
    static let maxLength = 64

    static func isValid(_ id: String) -> Bool {
        !id.isEmpty && id.count <= maxLength
    }
}

struct PlayerState: Identifiable, Codable, Equatable {
    let id: String
    var name: String
    var colorHex: String
    var score: Int = 0
    var combo: Int = 0
    var currentPadId: Int = 0
    var position: CGPoint = .zero
    var isJumping: Bool = false
    var isInWater: Bool = false
    /// Lacinho ou gravata. Opcional para conversar com aparelhos que estão com uma
    /// versão anterior do app.
    var accessory: FrogAccessory?

    var look: FrogLook { FrogLook(colorHex: colorHex, accessory: accessory) }

    /// Só quem é o jogador, sem pontos nem posição: para começar uma partida do zero.
    var identity: PlayerState {
        PlayerState(id: id, name: name, colorHex: colorHex, accessory: accessory)
    }
}

/// Enfeite que o jogador põe no sapo; `nil` é o sapo sem enfeite.
enum FrogAccessory: String, CaseIterable, Codable, Identifiable {
    /// Lacinho na cabeça.
    case bow
    /// Gravata borboleta.
    case bowTie

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bow: return "Menina"
        case .bowTie: return "Menino"
        }
    }

    var detail: String {
        switch self {
        case .bow: return "lacinho"
        case .bowTie: return "gravatinha"
        }
    }
}

/// A aparência de um sapo: cor e enfeite.
struct FrogLook: Equatable {
    static let standard = FrogLook(colorHex: FrogColor.esmeralda.hex)

    var colorHex: String
    var accessory: FrogAccessory?
}

/// Cores de sapo que o jogador pode escolher no lobby.
enum FrogColor: String, CaseIterable, Codable, Identifiable {
    case esmeralda
    case ciano
    case solar
    case neon
    case lotus

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .esmeralda: return "Verde Esmeralda"
        case .ciano: return "Azul Ciano"
        case .solar: return "Amarelo Solar"
        case .neon: return "Roxo Neon"
        case .lotus: return "Rosa Lótus"
        }
    }

    /// A cor escolhida, ou a padrão se o texto não for uma das cores do jogo.
    static func validatedHex(_ hex: String) -> String {
        allCases.first { $0.hex == hex }?.hex ?? FrogColor.esmeralda.hex
    }

    var hex: String {
        switch self {
        // Tokens frog.* do Design/DesignSystem.md (diferem também em luminosidade).
        case .esmeralda: return "#3FA34D"
        case .ciano: return "#2BA6C4"
        case .solar: return "#F2B429"
        case .neon: return "#9B5DE5"
        case .lotus: return "#FFB3CF"
        }
    }
}

// MARK: - Vitórias-régias

enum PadType: String, Codable {
    case normal
    case unstable   // Afunda após 1.2s
    case elastic    // Impulso longo
    case golden     // Vale mais pontos
    case giant      // Modo Equipe: cabem dois sapos; os dois juntos ganham a assistência
}

// MARK: - Ajustes da partida

/// Disputa: cada um por si. Equipe: os pontos somam num placar só.
/// Batalha: Batalha dos Sapos, 2 jogadores procurando os sapinhos escondidos.
/// Memória: jogo da memória, cada um na sua vez (sempre individual).
/// Quiz: Quiz do Brejo, todos respondem à mesma pergunta pulando numa folha.
/// Dança: Dança das Folhas, quem fica sem folha quando a música para sai.
/// Corrida: cada um na sua raia; quem chega primeiro à flor gigante ganha.
/// Pega-pega: um jogador é o jacaré, os outros são sapos; os papéis giram.
/// Vaga-lume: esconde-esconde, um se esconde e os outros procuram pelo brilho.
/// Libélulas: Pesca de Libélulas, todos lançando a língua ao mesmo tempo.
/// Palavra: Palavra do Sapo, todos tentam descobrir a mesma palavra em poucos palpites.
/// Forca: Forca da Lagoa, um escolhe a palavra e os outros chutam as letras.
/// Trilha: Trilha do Sapo, percurso visto de lado, por enquanto só sozinho.
enum GameMode: String, Codable, CaseIterable, Identifiable {
    case versus
    case team
    case battle
    case memory
    case quiz
    case leafDance
    case race
    case trail
    case tag
    case hideSeek
    case dragonfly
    case frogWord
    case hangman

    var id: String { rawValue }

    var title: String {
        switch self {
        case .versus: return "Disputa"
        case .team: return "Equipe"
        case .battle: return "Batalha"
        case .memory: return "Memória"
        case .quiz: return "Quiz"
        case .leafDance: return "Dança"
        case .race: return "Corrida"
        case .trail: return "Trilha"
        case .tag: return "Pega-pega"
        case .hideSeek: return "Vaga-lume"
        case .dragonfly: return "Libélulas"
        case .frogWord: return "Palavra"
        case .hangman: return "Forca"
        }
    }

    /// Ainda não joga em sala: fica só na tela inicial.
    var isSoloOnly: Bool { self == .trail }

    /// Jogos que a sala pode escolher, pôr na lista e votar.
    static var roomGames: [GameMode] { allCases.filter { !$0.isSoloOnly } }
}

enum Difficulty: String, Codable, CaseIterable, Identifiable {
    case calm
    case breeze
    case current

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calm: return "Calmaria"
        case .breeze: return "Brisa"
        case .current: return "Correnteza"
        }
    }
}

/// O que o anfitrião escolhe no lobby antes de começar.
struct MatchSettings: Equatable {
    static let durations = [60, 120, 180]

    var mode: GameMode = .versus
    var duration: Int = 120
    var difficulty: Difficulty = .breeze
}

struct LilyPad: Identifiable, Codable, Equatable {
    let id: Int
    var position: CGPoint // Coordenadas normalizadas (0.0 a 1.0)
    var radius: CGFloat
    var type: PadType
    var hasFirefly: Bool = false
    var isSinking: Bool = false
}

// MARK: - Vaga-lume

/// Vaga-lume que voa pela lagoa e pousa numa folha livre por alguns segundos.
/// Só vale os +100 enquanto está pousado. O host decide o voo; o cliente
/// recebe os dados e calcula a posição com o próprio relógio.
struct Firefly: Identifiable, Codable, Equatable {
    let id: Int
    var from: CGPoint
    /// Fim do voo: a folha escolhida ou um ponto fora da lagoa (indo embora).
    var to: CGPoint
    var departedAt: TimeInterval
    var flightDuration: TimeInterval
    /// `nil` quando está indo embora.
    var targetPadId: Int?
    /// Pousado até este horário.
    var perchedUntil: TimeInterval?
    /// Quantos pousos ainda faz antes de ir embora.
    var hopsLeft: Int

    var isPerched: Bool { perchedUntil != nil }

    func hasArrived(at clock: TimeInterval) -> Bool { clock >= departedAt + flightDuration }

    /// Onde está agora. `padPosition` é a posição atual da folha de destino
    /// (ela balança com a correnteza).
    func position(at clock: TimeInterval, padPosition: CGPoint?) -> CGPoint {
        let destination = padPosition ?? to
        if isPerched { return destination }
        let t = CGFloat(min(1, max(0, (clock - departedAt) / max(flightDuration, 0.01))))
        let eased = t * t * (3 - 2 * t)
        let dx = destination.x - from.x
        let dy = destination.y - from.y
        let length = max(0.0001, (dx * dx + dy * dy).squareRoot())
        // Voo em zigue-zague suave, que acalma ao chegar.
        let wobble = 0.05 * sin(t * .pi) * sin(t * .pi * 3 + CGFloat(id))
        return CGPoint(
            x: from.x + dx * eased - dy / length * wobble,
            y: from.y + dy * eased + dx / length * wobble
        )
    }
}

// MARK: - Chat

struct ChatMessage: Identifiable, Codable, Equatable {
    /// Limite de caracteres por mensagem, aplicado ao enviar e ao receber.
    static let maxLength = 200

    var id: UUID
    let senderName: String
    let senderColorHex: String
    let text: String
    let isSystemEvent: Bool
    let timestamp: Date
    /// Emoji rápido: além de entrar na conversa, aparece num balão sobre o sapo.
    let reaction: QuickEmoji?
    /// Figurinha do jogo, no lugar do texto.
    let sticker: ChatSticker?
    /// Jogador que mandou. No que chega pela rede, quem preenche é o host.
    let senderId: String?

    init(
        id: UUID = UUID(),
        senderName: String,
        senderColorHex: String,
        text: String,
        isSystemEvent: Bool = false,
        timestamp: Date = Date(),
        reaction: QuickEmoji? = nil,
        sticker: ChatSticker? = nil,
        senderId: String? = nil
    ) {
        self.id = id
        self.senderName = senderName
        self.senderColorHex = senderColorHex
        // Emoji e figurinha nunca levam texto livre junto.
        self.text = reaction?.symbol ?? sticker?.spokenName ?? String(text.prefix(Self.maxLength))
        self.isSystemEvent = isSystemEvent
        self.timestamp = timestamp
        self.reaction = reaction
        self.sticker = reaction == nil ? sticker : nil
        self.senderId = senderId
    }

    static func system(_ text: String) -> ChatMessage {
        ChatMessage(senderName: "Lagoa", senderColorHex: "#8A8A8A", text: text, isSystemEvent: true)
    }
}

// MARK: - Rede

/// Foto completa da partida que o host transmite. O cliente desenha a lagoa
/// só a partir disto: nada de pontuação, tempo ou folha é decidido no cliente.
struct MatchSnapshot: Codable, Equatable {
    /// Número da rodada; muda a cada "Iniciar" ou "Jogar de novo".
    var matchId: Int
    /// Cresce a cada envio do host. O cliente descarta fotos mais velhas
    /// (o envio contínuo não garante ordem de chegada).
    var sequence: Int
    var phase: GamePhase
    var isPaused: Bool
    /// Relógio do jogo no host, em segundos desde o início da rodada.
    var clock: TimeInterval
    var duration: TimeInterval
    var players: [PlayerState]
    var pads: [LilyPad]
    var jumps: [String: Jump]
    var padBirth: [Int: TimeInterval]
    var sinkDeadlines: [Int: TimeInterval]
    var effects: [PondEffect]
    var stats: [String: PlayerStats]
    var mode: GameMode = .versus
    var fireflies: [Firefly] = []

    /// Segundos inteiros para o cronômetro.
    var timeRemaining: Int { Int(max(0, duration - clock).rounded(.up)) }

    /// Sala de espera: só a lista de jogadores.
    static func lobby(matchId: Int, sequence: Int, players: [PlayerState]) -> MatchSnapshot {
        MatchSnapshot(
            matchId: matchId, sequence: sequence, phase: .lobby, isPaused: false,
            clock: 0, duration: 0, players: players, pads: [], jumps: [:],
            padBirth: [:], sinkDeadlines: [:], effects: [], stats: [:]
        )
    }
}

/// Tudo o que trafega na rede, seja qual for o transporte (ver RoomTransport).
enum NetworkPacket: Codable, Equatable {
    /// Host → clientes: estado da partida (~16 vezes por segundo).
    case stateUpdate(MatchSnapshot)
    /// Cliente → host: "quero pular nesta folha". `aimOffset` é onde o dedo
    /// tocou em relação ao centro da folha (vale para o bônus de centro).
    case playerJump(playerId: String, targetPadId: Int, aimOffset: CGPoint)
    case chat(ChatMessage)
    /// Host → clientes: uma rodada nova vai começar.
    case startGame
    /// Cliente → host, logo ao entrar: quem é este jogador.
    /// `readsCompact`: este aparelho entende `CompactPacket`.
    case hello(playerId: String, colorHex: String, accessory: FrogAccessory? = nil, readsCompact: Bool? = nil)
    /// Host → um cliente: a Batalha dos Sapos do jeito que esse aparelho pode ver.
    case battleState(BattleSnapshot)
    /// Cliente → host: esconder os sapinhos ou pular numa folha.
    case battleMove(playerId: String, move: BattleMove)
    /// Host → clientes: estado do jogo da memória (a cada mudança).
    case memoryState(MemorySnapshot)
    /// Cliente → host: "meu sapinho quer pular nesta folha".
    case memoryFlip(playerId: String, tileId: Int)
    /// Host → um cliente: o Quiz do Brejo do jeito que esse aparelho pode ver.
    case quizState(QuizSnapshot)
    /// Cliente → host: "meu sapinho quer pular nesta folha, nesta pergunta".
    case quizJump(playerId: String, question: Int, leaf: Int)
    /// Cliente → host: "esta pergunta já apareceu na minha tela".
    /// `seen`: perguntas que esse aparelho já mostrou (`QuizHistory.digest`), para o host não repetir.
    case quizReady(playerId: String, question: Int, seen: Data? = nil)
    /// Host → clientes: estado da Dança das Folhas.
    case danceState(DanceSnapshot)
    /// Cliente → host: "meu sapo quer pular para cá".
    case danceHop(playerId: String, point: CGPoint)
    /// Host → clientes: estado da Corrida da Lagoa (a cada mudança e a cada meio segundo).
    case raceState(RaceSnapshot)
    /// Cliente → host: "meu sapo quer pular para esta folha da raia".
    case raceJump(playerId: String, target: RaceSpot)
    /// Host → clientes: o Pega-pega do Jacaré (~16 vezes por segundo).
    case tagState(TagSnapshot)
    /// Cliente → host: pular numa folha ou nadar até um ponto.
    case tagMove(playerId: String, move: TagMove)
    /// Host → um cliente: o Esconde-esconde do jeito que esse aparelho pode ver.
    case hideSeekState(HideSeekSnapshot)
    /// Cliente → host: esconder o vaga-lume ou pular numa folha.
    case hideSeekMove(playerId: String, move: HideSeekMove)
    /// Host → clientes: estado da Pesca de Libélulas (a cada acontecimento e para acertar o relógio).
    case dragonflyState(DragonflySnapshot)
    /// Cliente → host: "meu sapinho quer lançar a língua até aqui".
    case dragonflyTongue(playerId: String, target: CGPoint)
    /// Host → um cliente: a Palavra do Sapo do jeito que esse aparelho pode ver.
    case frogWordState(FrogWordSnapshot)
    /// Cliente → host: um palpite.
    case frogWordMove(playerId: String, move: FrogWordMove)
    /// Host → um cliente: a Forca do jeito que esse aparelho pode ver.
    case hangmanState(HangmanSnapshot)
    /// Cliente → host: escolher a palavra ou chutar uma letra.
    case hangmanMove(playerId: String, move: HangmanMove)
    /// Host → clientes: o jogo da sala, a lista de próximos e a votação.
    case roomState(RoomState)
    /// Cliente → host: escolher um jogo, mexer na lista ou votar.
    case roomMove(playerId: String, move: RoomMove)
    /// O anfitrião está saindo e diz quem assume a sala.
    case roomHandover(heirId: String)
    /// Quem assumiu a sala se apresenta aos outros. Só vale para quem ouviu o mesmo nome no `roomHandover`.
    case roomTakeover(playerId: String)
    /// Conversa: digitando, entregue, visto e reação no balão. O cliente fala do
    /// próprio jogador; o host confere e repassa a quem interessa.
    case chatSignal(playerId: String, signal: ChatSignal)
}

extension NetworkPacket {
    /// Tamanho máximo aceito para um pacote recebido. Um stateUpdate com 5 jogadores,
    /// 20 folhas e os efeitos do momento fica na casa de poucos KB.
    static let maxPayloadBytes = 64 * 1024

    /// `stateUpdate` contínuo pode ir sem garantia de entrega; o resto precisa chegar.
    /// Mudanças de fase e pausa o host manda com entrega garantida (ver MatchController).
    var requiresReliableDelivery: Bool {
        if case .stateUpdate = self { return false }
        if case .tagState = self { return false }
        // Se um "digitando" se perder, ele some sozinho em segundos.
        if case .chatSignal(_, .typing) = self { return false }
        return true
    }

    /// Regra host-authoritative: o host só aceita comandos dos clientes (pulo e chat);
    /// o cliente só aceita pacotes vindos do host.
    func isAccepted(localIsHost: Bool, senderIsHost: Bool) -> Bool {
        if localIsHost {
            switch self {
            case .chat, .chatSignal, .playerJump, .hello, .battleMove, .memoryFlip, .quizJump, .quizReady, .roomMove, .danceHop, .raceJump, .tagMove, .hideSeekMove, .dragonflyTongue, .frogWordMove, .hangmanMove: return true
            case .stateUpdate, .startGame, .roomState, .roomHandover, .roomTakeover, .battleState, .memoryState, .quizState, .danceState, .raceState, .tagState, .hideSeekState, .dragonflyState, .frogWordState, .hangmanState: return false
            }
        }
        guard senderIsHost else {
            // O novo anfitrião ainda é um convidado para quem recebe.
            if case .roomTakeover = self { return true }
            return false
        }
        switch self {
        case .chat, .chatSignal, .stateUpdate, .startGame, .roomState, .roomHandover, .battleState, .memoryState, .quizState, .danceState, .raceState, .tagState, .hideSeekState, .dragonflyState, .frogWordState, .hangmanState: return true
        case .playerJump, .hello, .battleMove, .memoryFlip, .quizJump, .quizReady, .roomMove, .roomTakeover, .danceHop, .raceJump, .tagMove, .hideSeekMove, .dragonflyTongue, .frogWordMove, .hangmanMove: return false
        }
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Para aparelhos que leem `CompactPacket`. Pacote pequeno sai igual a `encoded()`.
    func encodedCompact() throws -> Data {
        var packet = self
        if case .stateUpdate(let snapshot) = self { packet = .stateUpdate(snapshot.shortened) }
        // Chaves sempre na mesma ordem repetem mais, e a compressão rende mais.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try encoder.encode(packet)
        return CompactPacket.pack(json) ?? json
    }

    static func decode(_ data: Data) throws -> NetworkPacket {
        guard data.count <= maxPayloadBytes,
              let json = CompactPacket.isPacked(data) ? CompactPacket.unpack(data, limit: maxPayloadBytes) : data else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Pacote estragado ou maior que \(maxPayloadBytes) bytes")
            )
        }
        return try JSONDecoder().decode(NetworkPacket.self, from: json)
    }
}
