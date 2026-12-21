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
            stagePill
        }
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
            .font(.system(size: 14, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Palette.waterDeep.opacity(0.88), in: Capsule())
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
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Palette.ink.opacity(0.8))
                    .lineLimit(1)
                Text("\(player.score)")
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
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
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.action, in: Capsule())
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
            .font(.system(size: 30, weight: .heavy, design: .rounded))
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
