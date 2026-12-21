import SwiftUI

/// Faixa superior da arena: pausa, placar com combos, cronômetro e fase.
struct TopHUDView: View {
    let engine: GameEngine
    let localPlayerId: String
    /// Segurar o botão de pausa por 1 segundo sai da partida.
    let onExit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            pauseButton
            ForEach(leftPlayers) { ScoreCard(player: $0, isLocal: $0.id == localPlayerId) }
            TimerBadge(seconds: engine.secondsRemaining)
            ForEach(rightPlayers) { ScoreCard(player: $0, isLocal: $0.id == localPlayerId) }
            Spacer(minLength: 0)
            if engine.config.mode == .team {
                teamPill
            } else {
                stagePill
            }
        }
    }

    /// Modo Equipe: placar somado, com a fase embaixo.
    private var teamPill: some View {
        VStack(spacing: 0) {
            Text("Equipe · \(engine.teamScore)")
                .font(AppFont.displayFixed(18))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: engine.teamScore)
            Text(engine.stage.title)
                .font(AppFont.bodyFixed(11, weight: 800))
                .opacity(0.85)
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Palette.goShadow.opacity(0.92), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Placar da equipe \(engine.teamScore) pontos. \(engine.stage.title)")
    }

    private var leftPlayers: [PlayerState] { Array(engine.players.prefix((engine.players.count + 1) / 2)) }
    private var rightPlayers: [PlayerState] { Array(engine.players.dropFirst((engine.players.count + 1) / 2)) }

    /// No cliente só o host pausa; o botão serve para sair (segurando).
    private var pauseButton: some View {
        Image(systemName: engine.isMirror ? "rectangle.portrait.and.arrow.right" : (engine.isPaused ? "play.fill" : "pause.fill"))
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Palette.ink)
            .frame(width: 48, height: 48)
            .background(Palette.cream.opacity(0.92), in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 3))
            .contentShape(Circle())
            .onTapGesture { engine.togglePause() }
            .onLongPressGesture(minimumDuration: 1) { onExit() }
            .accessibilityElement()
            .accessibilityLabel(engine.isMirror ? "Sair" : (engine.isPaused ? "Continuar" : "Pausar"))
            .accessibilityHint("Segure 1 segundo para sair da partida")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { engine.togglePause() }
            .accessibilityAction(named: "Sair da partida") { onExit() }
    }

    private var stagePill: some View {
        Label(engine.stage.title, systemImage: "water.waves")
            .font(AppFont.bodyFixed(14, weight: 800))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Palette.stagePill.opacity(0.88), in: Capsule())
    }
}

private struct ScoreCard: View {
    let player: PlayerState
    let isLocal: Bool

    var body: some View {
        let tint = Color(hex: player.colorHex)
        HStack(spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 24, height: 24)
                .overlay(Circle().stroke(Palette.ink.opacity(0.3), lineWidth: 2))
            VStack(alignment: .leading, spacing: 0) {
                Text(isLocal ? "\(player.name) (você)" : player.name)
                    .font(AppFont.bodyFixed(13, weight: 800))
                    .foregroundStyle(Palette.ink.opacity(0.8))
                    .lineLimit(1)
                Text("\(player.score)")
                    .font(AppFont.displayFixed(21))
                    .foregroundStyle(Palette.ink)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: player.score)
            }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 120, minHeight: 52, alignment: .leading)
        .background(Palette.cream.opacity(0.93), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(tint, lineWidth: 3))
        .overlay(alignment: .topTrailing) {
            if player.combo >= 2 {
                Text("x\(player.combo)")
                    .font(AppFont.bodyFixed(14, weight: 800))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.actionStrong, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                    .rotationEffect(.degrees(8))
                    .offset(x: 8, y: -10)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: player.combo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(player.score) pontos" + (player.combo >= 2 ? ", combo \(player.combo)" : ""))
    }
}

private struct TimerBadge: View {
    let seconds: Int
    @State private var pulse = false

    private var isEnding: Bool { seconds <= 10 }

    var body: some View {
        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
            .font(AppFont.displayFixed(30))
            .monospacedDigit()
            .foregroundStyle(Palette.cream)
            .frame(width: 108, height: 56)
            .background(isEnding ? Palette.timerWarning : Palette.ink, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Palette.cream, lineWidth: 3))
            .scaleEffect(isEnding && pulse ? 1.06 : 1)
            .animation(isEnding ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true) : .default, value: pulse)
            .onChange(of: isEnding, initial: true) { _, ending in pulse = ending }
            .accessibilityElement()
            .accessibilityLabel("Tempo restante")
            .accessibilityValue("\(seconds / 60) minutos e \(seconds % 60) segundos")
    }
}
