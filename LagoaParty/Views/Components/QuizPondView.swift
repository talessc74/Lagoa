import SwiftUI

/// Onde ficam as folhas e os sapinhos do quiz: folhas numa fileira, margem embaixo.
struct QuizPondLayout {
    static let maxLeaf: CGFloat = 250

    let leafSize: CGFloat
    let frogSize: CGFloat
    private let size: CGSize
    private let cell: CGFloat
    private let bankHeight: CGFloat

    init(size: CGSize, leafCount: Int) {
        self.size = size
        bankHeight = min(max(size.height * 0.24, 48), 110)
        cell = size.width / CGFloat(max(leafCount, 1))
        leafSize = max(1, min(cell * 0.94, size.height - bankHeight, Self.maxLeaf))
        frogSize = min(bankHeight * 0.85, leafSize * 0.42)
    }

    func leaf(_ index: Int) -> CGPoint {
        // Uma folha mais alta, outra mais baixa, se sobrar espaço.
        let spare = max(0, size.height - bankHeight - leafSize)
        let wave = min(spare / 2, leafSize * 0.08) * (index.isMultiple(of: 2) ? -1 : 1)
        return CGPoint(x: (CGFloat(index) + 0.5) * cell, y: (size.height - bankHeight) / 2 + wave)
    }

    func bank(_ index: Int) -> CGPoint {
        CGPoint(x: (CGFloat(index) + 0.6) * frogSize * 1.15, y: size.height - bankHeight / 2)
    }

    /// Lugar do sapinho na beirada de baixo da folha, para não tapar a resposta.
    func seat(on leafIndex: Int, slot: Int, of count: Int) -> CGPoint {
        let center = leaf(leafIndex)
        let spread = min(frogSize * 0.8, leafSize / CGFloat(max(count, 1)))
        return CGPoint(
            x: center.x + (CGFloat(slot) - CGFloat(count - 1) / 2) * spread,
            y: center.y + leafSize * 0.4
        )
    }

    /// Largura livre à direita dos sapinhos na margem, para a dica.
    func hintWidth(frogs: Int) -> CGFloat {
        max(0, size.width - bank(max(frogs - 1, 0)).x - frogSize)
    }

    var bankMidY: CGFloat { size.height - bankHeight / 2 }
    var width: CGFloat { size.width }
}

/// Folhas com as respostas e os sapinhos. Mostra só o que `engine.view` traz.
struct QuizPondView: View {
    let engine: QuizEngine
    let hint: String

    var body: some View {
        let view = engine.view
        GeometryReader { geo in
            let layout = QuizPondLayout(size: geo.size, leafCount: engine.rules.leafCount)
            ZStack(alignment: .topLeading) {
                ForEach(Array(view.options.enumerated()), id: \.offset) { index, option in
                    leafButton(index, option: option, layout: layout)
                        .position(layout.leaf(index))
                        // Pergunta nova, folha nova (não reaproveita a que afundou).
                        .id("\(view.questionNumber)-\(index)")
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                ForEach(Array(view.players.enumerated()), id: \.element.id) { index, player in
                    let spot = position(of: player.id, index: index, in: layout)
                    QuizFrog(
                        player: player,
                        jump: view.jumps[player.id],
                        hasHiddenJump: view.answered.contains(player.id) && view.jumps[player.id] == nil,
                        size: layout.frogSize
                    )
                    .position(spot)
                    .animation(.easeInOut(duration: QuizEngine.hopDuration), value: spot)
                    .allowsHitTesting(false)
                }
                hintPill
                    .frame(width: layout.hintWidth(frogs: view.players.count), alignment: .trailing)
                    .position(
                        x: layout.width - layout.hintWidth(frogs: view.players.count) / 2,
                        y: layout.bankMidY
                    )
                ReactionLayer(corner: .topLeading, follow: .easeInOut(duration: QuizEngine.hopDuration)) { id in
                    guard let index = view.players.firstIndex(where: { $0.id == id }) else { return nil }
                    let spot = position(of: id, index: index, in: layout)
                    return FrogAnchor(
                        head: CGPoint(x: spot.x, y: spot.y - layout.frogSize * 0.35), height: layout.frogSize * 0.8
                    )
                }
            }
            .animation(.spring(duration: 0.45), value: view.options)
        }
    }

    private var hintPill: some View {
        Text(hint)
            .font(AppFont.body(17, weight: 800))
            .foregroundStyle(Palette.cream)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Palette.ink.opacity(0.82), in: Capsule())
            .allowsHitTesting(false)
    }

    private func position(of playerId: String, index: Int, in layout: QuizPondLayout) -> CGPoint {
        guard let jump = engine.view.jumps[playerId] else { return layout.bank(index) }
        let together = engine.view.players.map(\.id).filter { engine.view.jumps[$0]?.leaf == jump.leaf }
        return layout.seat(on: jump.leaf, slot: together.firstIndex(of: playerId) ?? 0, of: together.count)
    }

    private func leafButton(_ index: Int, option: String, layout: QuizPondLayout) -> some View {
        let state = engine.view.leafState(index, for: engine.localPlayerId)
        let label = QuizOptionLabel(option)
        return Button {
            engine.jump(to: index)
        } label: {
            QuizLeaf(label: label, state: state, size: layout.leafSize)
        }
        .buttonStyle(LeafPressStyle())
        .disabled(engine.refusal(for: engine.localPlayerId) != nil)
        .accessibilityLabel(spoken(label.words, state: state))
    }

    private func spoken(_ words: String, state: QuizSnapshot.LeafState) -> String {
        switch state {
        case .open: return words
        case .right: return "\(words), resposta certa"
        case .sunk: return "\(words), afundou"
        }
    }
}

private struct LeafPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct QuizLeaf: View {
    let label: QuizOptionLabel
    let state: QuizSnapshot.LeafState
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(Palette.waterDeep.opacity(0.35))
                .padding(size * 0.05)
                .offset(y: size * 0.04)
            PadSwatch(type: state == .right ? .golden : .normal)
                // Recorte da folha para cima, longe da resposta.
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                if let picture = label.picture {
                    Text(picture).font(.system(size: size * 0.3))
                }
                Text(label.words)
                    .font(AppFont.displayFixed(wordSize))
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: size * 0.82, height: size * 0.6)
            .offset(y: -size * 0.02)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .scaleEffect(state == .sunk ? 0.72 : (state == .right ? 1.05 : 1))
        .opacity(state == .sunk ? 0.4 : 1)
        .offset(y: state == .sunk ? size * 0.06 : 0)
        .animation(.easeInOut(duration: 0.5), value: state)
    }

    /// Número e palavra curtinha ficam bem grandes.
    private var wordSize: CGFloat {
        if label.picture != nil { return size * 0.15 }
        return label.words.count <= 3 ? size * 0.36 : size * 0.17
    }
}

/// Sapinho na margem ou na folha; pula em arco quando a folha dele aparece.
private struct QuizFrog: View {
    let player: PlayerState
    let jump: QuizJump?
    /// Já pulou, mas este aparelho ainda não sabe para onde.
    let hasHiddenJump: Bool
    let size: CGFloat

    private struct Pose {
        var lift: CGFloat = 0
    }

    private var fell: Bool { jump?.isCorrect == false }

    var body: some View {
        FrogView(colorHex: player.colorHex)
            .frame(width: size)
            .scaleEffect(fell ? 0.8 : 1)
            .opacity(fell ? 0.6 : 1)
            .offset(y: fell ? size * 0.15 : 0)
            .animation(.easeInOut(duration: 0.5), value: fell)
            .keyframeAnimator(initialValue: Pose(), trigger: jump != nil) { content, pose in
                content.offset(y: -pose.lift)
            } keyframes: { _ in
                KeyframeTrack(\.lift) {
                    CubicKeyframe(size * 0.8, duration: QuizEngine.hopDuration * 0.5)
                    CubicKeyframe(0, duration: QuizEngine.hopDuration * 0.5)
                }
            }
            .overlay(alignment: .top) { badge.fixedSize().offset(y: -size * 0.3) }
            .accessibilityElement(children: .ignore)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var badge: some View {
        if let jump, jump.isCorrect == true {
            Text("+\(jump.points)")
                .font(AppFont.displayFixed(max(15, size * 0.32)))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .background(Palette.goText, in: Capsule())
                .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                .transition(.scale.combined(with: .opacity))
        } else if hasHiddenJump {
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Palette.goText, in: Circle())
                .overlay(Circle().stroke(Palette.cream, lineWidth: 2))
        }
    }
}
