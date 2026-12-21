import Foundation
import CoreGraphics

// MARK: - Fase da partida

enum GamePhase: String, Codable {
    case lobby
    case playing
    case finished
}

// MARK: - Jogador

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
}

/// Cores de sapo que o jogador pode escolher no lobby.
enum FrogColor: String, CaseIterable, Codable, Identifiable {
    case esmeralda
    case ciano
    case solar
    case neon

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .esmeralda: return "Verde Esmeralda"
        case .ciano: return "Azul Ciano"
        case .solar: return "Amarelo Solar"
        case .neon: return "Roxo Neon"
        }
    }

    var hex: String {
        switch self {
        case .esmeralda: return "#2EAD5B"
        case .ciano: return "#1FA9D6"
        case .solar: return "#F2B705"
        case .neon: return "#9B4DDB"
        }
    }
}

// MARK: - Vitórias-régias

enum PadType: String, Codable {
    case normal
    case unstable   // Afunda após 1.2s
    case elastic    // Impulso longo
    case golden     // Vale mais pontos
}

struct LilyPad: Identifiable, Codable, Equatable {
    let id: Int
    var position: CGPoint // Coordenadas normalizadas (0.0 a 1.0)
    var radius: CGFloat
    var type: PadType
    var hasFirefly: Bool = false
    var isSinking: Bool = false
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

    init(
        id: UUID = UUID(),
        senderName: String,
        senderColorHex: String,
        text: String,
        isSystemEvent: Bool = false,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.senderName = senderName
        self.senderColorHex = senderColorHex
        self.text = String(text.prefix(Self.maxLength))
        self.isSystemEvent = isSystemEvent
        self.timestamp = timestamp
    }

    static func system(_ text: String) -> ChatMessage {
        ChatMessage(senderName: "Lagoa", senderColorHex: "#8A8A8A", text: text, isSystemEvent: true)
    }
}

// MARK: - Rede

/// Tudo o que trafega na rede via Multipeer Connectivity.
enum NetworkPacket: Codable, Equatable {
    case stateUpdate(phase: GamePhase, timeRemaining: Int, players: [PlayerState], pads: [LilyPad])
    case playerJump(playerId: String, targetPadId: Int)
    case chat(ChatMessage)
    case startGame
}

extension NetworkPacket {
    /// Tamanho máximo aceito para um pacote recebido. Um stateUpdate com 4 jogadores
    /// e dezenas de folhas fica bem abaixo disso.
    static let maxPayloadBytes = 64 * 1024

    /// `stateUpdate` contínuo pode ir sem garantia de entrega; o resto precisa chegar.
    var requiresReliableDelivery: Bool {
        if case .stateUpdate = self { return false }
        return true
    }

    /// Regra host-authoritative: o host só aceita comandos dos clientes (pulo e chat);
    /// o cliente só aceita pacotes vindos do host.
    func isAccepted(localIsHost: Bool, senderIsHost: Bool) -> Bool {
        if localIsHost {
            switch self {
            case .chat, .playerJump: return true
            case .stateUpdate, .startGame: return false
            }
        }
        guard senderIsHost else { return false }
        switch self {
        case .chat, .stateUpdate, .startGame: return true
        case .playerJump: return false
        }
    }

    func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    static func decode(_ data: Data) throws -> NetworkPacket {
        guard data.count <= maxPayloadBytes else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "Pacote maior que \(maxPayloadBytes) bytes")
            )
        }
        return try JSONDecoder().decode(NetworkPacket.self, from: data)
    }
}
