import SwiftUI

/// Uma linha da conversa: hora depois de uma pausa, nome, balão, reações e situação.
struct ChatRowView: View {
    @Environment(MultipeerManager.self) private var multipeer
    let row: ChatRow
    /// Só a última mensagem minha diz "Entregue" ou "Visto".
    let showsDelivery: Bool
    let isPicking: Bool
    /// Abre ou fecha a escolha de reação deste balão.
    let onPick: () -> Void

    private static let avatar: CGFloat = 26

    private var message: ChatMessage { row.message }
    private var side: HorizontalAlignment { row.isMine ? .trailing : .leading }

    var body: some View {
        VStack(spacing: 6) {
            if let pauseTime = row.pauseTime {
                Text(pauseTime, format: .dateTime.hour().minute())
                    .font(AppFont.body(13, weight: 700, relativeTo: .caption))
                    .foregroundStyle(Palette.inkSoft)
                    .padding(.top, 6)
            }
            // Usa a largura toda da lista, para as cinco reações caberem.
            if isPicking {
                ReactionPicker(messageId: message.id, onDone: onPick)
                    .frame(maxWidth: .infinity, alignment: row.isMine ? .trailing : .leading)
            }
            if message.isSystemEvent { event } else { speech }
        }
        .padding(.top, row.startsRun ? 8 : 2)
    }

    private var event: some View {
        Text(message.text)
            .font(AppFont.body(13, weight: 700, relativeTo: .caption))
            .foregroundStyle(Palette.inkMid)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Palette.sand, in: Capsule())
            .frame(maxWidth: .infinity)
    }

    private var speech: some View {
        HStack(alignment: .bottom, spacing: 4) {
            if !row.isMine {
                FrogView(look: multipeer.look(of: message), showsBelly: false)
                    .frame(width: Self.avatar)
                    .opacity(row.endsRun ? 1 : 0)
            }
            VStack(alignment: side, spacing: 3) {
                if row.startsRun, !row.isMine {
                    Text(message.senderName)
                        .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                        .foregroundStyle(Palette.inkMid)
                        .padding(.leading, 10)
                }
                bubble
                status
            }
            .frame(maxWidth: .infinity, alignment: row.isMine ? .trailing : .leading)
            .padding(row.isMine ? .leading : .trailing, 20)
        }
    }

    private var bubble: some View {
        let tally = multipeer.ledger.tally(for: message.id)
        return Button(action: tapped) {
            bubbleBody
                .overlay(alignment: row.isMine ? .topLeading : .topTrailing) {
                    if !tally.isEmpty {
                        TallyBadge(tally: tally)
                            .offset(x: row.isMine ? -10 : 10, y: -13)
                    }
                }
        }
        .buttonStyle(.plain)
        .padding(.top, tally.isEmpty ? 0 : 13)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(tally))
        .accessibilityHint(isFailed ? "Toque duas vezes para mandar de novo" : "Toque duas vezes para reagir")
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private var bubbleBody: some View {
        if let sticker = message.sticker {
            ChatStickerView(sticker: sticker, colorHex: message.senderColorHex)
                .frame(width: 88, height: 88)
        } else if message.reaction != nil {
            Text(message.text).font(.system(size: 34))
        } else {
            let shape = ChatBubbleShape(tail: row.endsRun ? (row.isMine ? .trailing : .leading) : nil)
            Text(message.text)
                .font(AppFont.body(15, weight: 600, relativeTo: .callout))
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(Color(hex: message.senderColorHex).opacity(row.isMine ? 0.34 : 0.18), in: shape)
        }
    }

    // MARK: Situação

    private var isFailed: Bool { row.isMine && multipeer.delivery(of: message) == .failed }

    @ViewBuilder
    private var status: some View {
        if row.isMine {
            switch multipeer.delivery(of: message) {
            case .failed:
                Button(action: tapped) {
                    Label("Não enviada. Tentar de novo", systemImage: "arrow.clockwise.circle.fill")
                        .font(AppFont.body(13, weight: 800, relativeTo: .caption))
                        .foregroundStyle(Palette.actionDark)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            case .delivered where showsDelivery:
                caption("Entregue")
            case .seen(let viewers) where showsDelivery:
                HStack(spacing: 3) {
                    caption("Visto")
                    ForEach(viewers, id: \.self) { id in
                        if let player = multipeer.roster.first(where: { $0.id == id }) {
                            FrogView(look: player.look, showsBelly: false).frame(width: 18)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Visto por \(names(viewers))")
            default:
                EmptyView()
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(AppFont.body(12, weight: 700, relativeTo: .caption))
            .foregroundStyle(Palette.inkSoft)
    }

    private func names(_ ids: [String]) -> String {
        ids.compactMap { id in multipeer.roster.first { $0.id == id }?.name }.formatted(.list(type: .and))
    }

    private func tapped() {
        if isFailed { multipeer.resend(message.id) } else { onPick() }
    }

    private func spoken(_ tally: [(reaction: BubbleReaction, count: Int)]) -> String {
        let reactions = tally.map { "\($0.reaction.spokenName), \($0.count)" }
        let words = message.reaction?.spokenName ?? message.text
        return ([(row.isMine ? "Você" : message.senderName) + ": " + words] + (isFailed ? ["Não enviada"] : []) + reactions)
            .joined(separator: ". ")
    }
}

/// Balão arredondado; o último de cada sequência tem um biquinho embaixo, do lado de quem fala.
struct ChatBubbleShape: Shape {
    /// Lado do biquinho. `nil`: sem biquinho.
    let tail: HorizontalEdge?

    func path(in rect: CGRect) -> Path {
        let body = Path(roundedRect: rect, cornerRadius: min(18, rect.height / 2))
        guard let tail else { return body }
        // Desenhado do lado direito; do outro lado é o espelho.
        var beak = Path()
        beak.move(to: CGPoint(x: rect.maxX - 4, y: rect.maxY - 17))
        beak.addCurve(
            to: CGPoint(x: rect.maxX + 6, y: rect.maxY),
            control1: CGPoint(x: rect.maxX - 3, y: rect.maxY - 8), control2: CGPoint(x: rect.maxX + 1, y: rect.maxY - 2)
        )
        beak.addCurve(
            to: CGPoint(x: rect.maxX - 16, y: rect.maxY - 3),
            control1: CGPoint(x: rect.maxX - 3, y: rect.maxY + 1), control2: CGPoint(x: rect.maxX - 11, y: rect.maxY)
        )
        beak.closeSubpath()
        if tail == .leading {
            beak = beak.applying(CGAffineTransform(translationX: rect.minX + rect.maxX, y: 0).scaledBy(x: -1, y: 1))
        }
        return body.union(beak)
    }
}

/// Reações do balão, juntas num canto.
private struct TallyBadge: View {
    let tally: [(reaction: BubbleReaction, count: Int)]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(tally, id: \.reaction) { item in
                Text(item.reaction.symbol).font(.system(size: 13))
                if item.count > 1 {
                    Text("\(item.count)").font(AppFont.bodyFixed(12, weight: 800)).foregroundStyle(Palette.inkMid)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(minHeight: 22)
        .background(.white, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.lineStrong, lineWidth: 1.5))
        .fixedSize()
    }
}

/// As cinco reações, em cima do balão tocado.
private struct ReactionPicker: View {
    @Environment(MultipeerManager.self) private var multipeer
    let messageId: UUID
    let onDone: () -> Void

    var body: some View {
        keys
            .padding(.horizontal, 4)
            .background(Palette.cream, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.wood, lineWidth: 2))
            .clipShape(Capsule())
            .transition(.scale(scale: 0.8).combined(with: .opacity))
    }

    private var keys: some View {
        HStack(spacing: 0) {
            ForEach(BubbleReaction.allCases) { reaction in
                let isOn = multipeer.ledger.reaction(to: messageId, by: multipeer.localPlayerId) == reaction
                Button {
                    multipeer.toggleBubbleReaction(reaction, on: messageId)
                    onDone()
                } label: {
                    Text(reaction.symbol)
                        .font(.system(size: 22))
                        // Em painel estreito os botões se juntam: as cinco ficam sempre à vista.
                        .frame(minWidth: 30, maxWidth: 44, minHeight: 44)
                        .background(isOn ? Palette.lineStrong : .clear, in: Circle())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(reaction.spokenName)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}

/// Quem está escrevendo agora: os sapinhos e os três pontinhos.
struct TypingRow: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let players = multipeer.roster.filter { multipeer.typingPlayers.contains($0.id) }
        if !players.isEmpty {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(players) { FrogView(look: $0.look, showsBelly: false).frame(width: 26) }
                dots
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .background(Palette.sand, in: ChatBubbleShape(tail: .leading))
                    .padding(.leading, 2)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(players.map(\.name).formatted(.list(type: .and))): escrevendo")
        }
    }

    private var dots: some View {
        TimelineView(.periodic(from: .now, by: 0.35)) { timeline in
            let step = Int(timeline.date.timeIntervalSinceReferenceDate / 0.35) % 3
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Palette.inkSoft)
                        .frame(width: 7, height: 7)
                        .opacity(reduceMotion || index == step ? 1 : 0.4)
                }
            }
        }
    }
}
