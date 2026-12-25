import SwiftUI

/// Boas-vindas ao abrir o app. Um toque em qualquer lugar leva à escolha dos jogos.
struct WelcomeView: View {
    let onEnter: () -> Void

    @AppStorage("frogColor") private var frogColor = FrogColor.esmeralda
    @AppStorage("frogAccessory") private var frogAccessory: FrogAccessory?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var openedAt = Date()
    /// Quando a pessoa tocou para entrar.
    @State private var enteredAt: Date?

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.height < 520
            ZStack(alignment: .leading) {
                pond.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    title(compact: compact)
                    Spacer(minLength: 12)
                    Button("Entrar na lagoa", action: enter)
                        .buttonStyle(ToyButtonStyle(height: compact ? 56 : 76, fontSize: compact ? 24 : 34))
                        .frame(maxWidth: compact ? 250 : 360)
                }
                .padding(.leading, compact ? 24 : 56)
                .padding(.vertical, compact ? 22 : 64)
                .frame(width: geometry.size.width * WelcomeLayout.textShare, alignment: .leading)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: enter)
        }
        .background(Palette.waterDeep.ignoresSafeArea())
    }

    private func title(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? -34 : -60) {
            Text("Bem-vindo à")
                .font(AppFont.displayFixed(compact ? 36 : 64))
                .foregroundStyle(Palette.ink)
            Text("Lagoa!")
                .font(AppFont.displayFixed(compact ? 84 : 156))
                .foregroundStyle(Palette.actionStrong)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bem-vindo à Lagoa!")
        .accessibilityAddTraits(.isHeader)
    }

    private var pond: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let time = reduceMotion ? WelcomeScene.stillTime : timeline.date.timeIntervalSince(openedAt)
            let hop = enteredAt.map { timeline.date.timeIntervalSince($0) }
            let color = frogColor
            let accessory = frogAccessory
            Canvas { context, size in
                WelcomeScene(layout: WelcomeLayout(size: size), time: time, hop: hop, frogColor: color, accessory: accessory).draw(in: context)
            }
        }
        .accessibilityHidden(true)
    }

    /// O sapo pula e a lagoa abre. Com Reduzir Movimento, entra direto.
    private func enter() {
        guard enteredAt == nil else { return }
        enteredAt = Date()
        SoundManager.shared.play(.jump)
        Haptics.play(.hop)
        guard !reduceMotion else { return onEnter() }
        Task {
            try? await Task.sleep(for: .seconds(WelcomeScene.hopDuration))
            onEnter()
        }
    }
}

#Preview(traits: .landscapeLeft) {
    WelcomeView {}
}
