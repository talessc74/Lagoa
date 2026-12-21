import SwiftUI

/// Palco da simulação: o desenho animado, a frase do momento e o botão de pausa.
struct GamePreviewView: View {
    let info: GameInfo
    let compact: Bool
    /// `false` enquanto uma partida cobre a tela.
    var isActive = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt = Date()
    /// Tempo corrido no momento da pausa (`nil` = tocando).
    @State private var pausedAt: TimeInterval?

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : nil, paused: pausedAt != nil || !isActive)) { timeline in
            let elapsed = pausedAt ?? max(0, timeline.date.timeIntervalSince(startedAt))
            let looped = info.scene.looped(elapsed)
            let time = reduceMotion ? info.scene.stillTime(at: looped) : looped
            VStack(spacing: 0) {
                stage(time: time, clock: reduceMotion ? 0 : elapsed)
                captionBar(step: info.scene.stepIndex(at: looped))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.wood, lineWidth: compact ? 4 : 6))
        .overlay(alignment: .topTrailing) { pauseButton }
        .accessibilityElement(children: .contain)
    }

    private func stage(time: TimeInterval, clock: TimeInterval) -> some View {
        let scene = info.scene
        return Canvas { context, size in
            PreviewBrush.water(in: context, size: size)
            scene.draw(PreviewBrush(context: context, size: size, time: clock), at: time)
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Simulação do jogo \(info.title)")
        .accessibilityValue(info.spokenSummary)
    }

    private func captionBar(step: Int) -> some View {
        let steps = info.scene.steps
        return HStack(spacing: 12) {
            Text(steps.indices.contains(step) ? steps[step].caption : "")
                .font(AppFont.display(compact ? 18 : 28, relativeTo: .title3))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { index in
                    Capsule()
                        .fill(index == step ? Palette.action : Palette.lineStrong)
                        .frame(width: index == step ? 22 : 10, height: 10)
                }
            }
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, compact ? 16 : 24)
        .frame(minHeight: compact ? 42 : 64)
        .background(Palette.cream)
        // O resumo da simulação já traz todas as frases.
        .accessibilityHidden(true)
    }

    private var pauseButton: some View {
        Button {
            togglePause()
        } label: {
            Image(systemName: pausedAt == nil ? "pause.fill" : "play.fill")
                .font(.system(size: compact ? 15 : 20, weight: .bold))
                .foregroundStyle(Palette.cream)
                .frame(width: compact ? 34 : 44, height: compact ? 34 : 44)
                .background(Palette.stagePill.opacity(0.75), in: Circle())
                .frame(width: 52, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(compact ? 2 : 8)
        .accessibilityLabel(pausedAt == nil ? "Pausar simulação" : "Continuar simulação")
    }

    private func togglePause() {
        if let pausedAt {
            startedAt = Date().addingTimeInterval(-pausedAt)
            self.pausedAt = nil
        } else {
            pausedAt = max(0, Date().timeIntervalSince(startedAt))
        }
    }
}
