import Foundation

/// Caderno da conversa: o que aconteceu com cada mensagem depois de enviada.
struct ChatLedger: Equatable {
    private var failed: Set<UUID> = []
    private var delivered: [UUID: Set<String>] = [:]
    private var seen: [UUID: [String]] = [:]
    /// Mensagem → jogador → reação.
    private var reactions: [UUID: [String: BubbleReaction]] = [:]

    mutating func markFailed(_ id: UUID) {
        // Se alguém já recebeu, a mensagem saiu deste aparelho.
        guard delivered[id] == nil else { return }
        failed.insert(id)
    }

    mutating func clearFailure(_ id: UUID) { failed.remove(id) }

    mutating func record(_ stage: ReceiptStage, of id: UUID, by playerId: String) {
        switch stage {
        case .held:
            markFailed(id)
        case .delivered, .seen:
            failed.remove(id)
            delivered[id, default: []].insert(playerId)
            if stage == .seen, seen[id]?.contains(playerId) != true { seen[id, default: []].append(playerId) }
        }
    }

    func delivery(of id: UUID, showsSeen: Bool) -> ChatDelivery {
        if failed.contains(id) { return .failed }
        if showsSeen, let viewers = seen[id] { return .seen(by: viewers) }
        return delivered[id] == nil ? .sent : .delivered
    }

    mutating func react(_ reaction: BubbleReaction?, to id: UUID, by playerId: String) {
        reactions[id, default: [:]][playerId] = reaction
        if reactions[id]?.isEmpty == true { reactions[id] = nil }
    }

    func reaction(to id: UUID, by playerId: String) -> BubbleReaction? { reactions[id]?[playerId] }

    /// Reações do balão, na ordem da lista, com quantos jogadores puseram cada uma.
    func tally(for id: UUID) -> [(reaction: BubbleReaction, count: Int)] {
        guard let votes = reactions[id] else { return [] }
        return BubbleReaction.allCases.compactMap { reaction in
            let count = votes.values.filter { $0 == reaction }.count
            return count == 0 ? nil : (reaction, count)
        }
    }
}
