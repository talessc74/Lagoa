import Foundation

// MARK: - Figurinhas

/// Figurinhas da conversa: desenhos do próprio jogo, numa lista fixa. Um pacote
/// com qualquer outra coisa no lugar da figurinha não é aceito.
enum ChatSticker: String, Codable, CaseIterable, Identifiable {
    case festa
    case amor
    case campeao
    case soninho
    case flor
    case peixinho
    case joaninha
    case borboleta

    var id: String { rawValue }

    /// Lido pelo VoiceOver, e o que aparece em quem ainda não tem figurinhas.
    var spokenName: String {
        switch self {
        case .festa: return "Sapinho em festa"
        case .amor: return "Sapinho com corações"
        case .campeao: return "Sapinho campeão"
        case .soninho: return "Sapinho com sono"
        case .flor: return "Flor"
        case .peixinho: return "Peixinho"
        case .joaninha: return "Joaninha"
        case .borboleta: return "Borboleta"
        }
    }
}

// MARK: - Sinais da conversa

/// Reação grudada num balão da conversa. Não existe reação negativa.
enum BubbleReaction: String, Codable, CaseIterable, Identifiable {
    case heart
    case laugh
    case wow
    case strong
    case party

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .heart: return "❤️"
        case .laugh: return "😂"
        case .wow: return "😮"
        case .strong: return "💪"
        case .party: return "🎉"
        }
    }

    /// Lido pelo VoiceOver.
    var spokenName: String {
        switch self {
        case .heart: return "Coração"
        case .laugh: return "Risada"
        case .wow: return "Uau"
        case .strong: return "Força"
        case .party: return "Festa"
        }
    }
}

/// O que acontece na conversa além das mensagens. Nunca leva texto.
enum ChatSignal: Codable, Equatable {
    /// Está escrevendo (ou parou). O que está sendo escrito não vai junto.
    case typing(Bool)
    /// Aviso ao autor: as mensagens chegaram, apareceram na tela ou foram seguradas.
    case receipt(ids: [UUID], stage: ReceiptStage)
    /// Reação num balão. `nil` tira a que o jogador tinha posto.
    case bubbleReaction(messageId: UUID, reaction: BubbleReaction?)

    /// Um aviso de recebimento nunca precisa de mais que isto.
    static let maxReceiptIds = 50
}

enum ReceiptStage: String, Codable {
    /// O host não repassou, porque vieram mensagens demais em poucos segundos.
    case held
    case delivered
    case seen
}

/// Situação de uma mensagem deste aparelho.
enum ChatDelivery: Equatable {
    case sent
    case failed
    case delivered
    /// Ids de quem já viu, em ordem de chegada.
    case seen(by: [String])
}

// MARK: - Freio

/// Segura quem manda mensagens demais em poucos segundos.
struct ChatThrottle {
    let limit: Int
    let window: TimeInterval
    private var sentAt: [String: [Date]] = [:]

    init(limit: Int, window: TimeInterval) {
        self.limit = limit
        self.window = window
    }

    /// Diz se cabe mais uma mensagem deste jogador e, se couber, já conta.
    mutating func allows(_ playerId: String, now: Date) -> Bool {
        let recent = (sentAt[playerId] ?? []).filter { abs(now.timeIntervalSince($0)) < window }
        guard recent.count < limit else {
            sentAt[playerId] = recent
            return false
        }
        sentAt[playerId] = recent + [now]
        return true
    }

    mutating func reset() { sentAt = [:] }
}

// MARK: - Arrumação dos balões

/// Uma linha da conversa, com o que muda no desenho do balão.
struct ChatRow: Identifiable, Equatable {
    let message: ChatMessage
    let isMine: Bool
    /// Primeiro balão da pessoa na sequência: leva o nome.
    let startsRun: Bool
    /// Último balão da sequência: leva o biquinho e o sapinho.
    let endsRun: Bool
    /// Hora mostrada acima, só depois de uma pausa na conversa.
    let pauseTime: Date?

    var id: UUID { message.id }
}

enum ChatLayout {
    /// Silêncio que faz a hora aparecer de novo.
    static let pause: TimeInterval = 3 * 60

    /// Junta os balões seguidos da mesma pessoa. Quem fala é decidido pelo id do
    /// jogador, não pelo nome: dois irmãos podem usar o mesmo nome.
    static func rows(for messages: [ChatMessage], localPlayerId: String) -> [ChatRow] {
        let pauses = messages.indices.map { index in
            index > 0 && messages[index].timestamp.timeIntervalSince(messages[index - 1].timestamp) >= pause
        }
        func continues(_ index: Int) -> Bool {
            guard index > 0, index < messages.count, !pauses[index] else { return false }
            let previous = messages[index - 1], message = messages[index]
            return !previous.isSystemEvent && !message.isSystemEvent && speaker(previous) == speaker(message)
        }
        return messages.indices.map { index in
            let message = messages[index]
            return ChatRow(
                message: message,
                isMine: message.isFrom(localPlayerId),
                startsRun: !continues(index),
                endsRun: !continues(index + 1),
                pauseTime: pauses[index] ? message.timestamp : nil
            )
        }
    }

    /// Sem id (host numa versão antiga do app), vale o nome com a cor.
    private static func speaker(_ message: ChatMessage) -> String {
        message.senderId ?? "\(message.senderName)|\(message.senderColorHex)"
    }
}

extension ChatMessage {
    /// Toda mensagem deste aparelho já nasce com o id dele.
    func isFrom(_ playerId: String) -> Bool {
        !isSystemEvent && senderId == playerId
    }
}
