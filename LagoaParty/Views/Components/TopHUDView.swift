import SwiftUI

/// Placar da arena: pausa, placar com combos, cronômetro e fase.
/// No iPad é uma faixa por cima da lagoa (`.bar`); no iPhone deitado vira uma
/// coluna fora da lagoa (`.rail`), para não esconder as folhas de cima.
struct TopHUDView: View {
    enum Layout { case bar, rail }

    let engine: GameEngine
    let localPlayerId: String
    var layout: Layout = .bar
    /// Segurar o botão de pausa por 1 segundo sai da partida.
    let onExit: () -> Void

    var body: some View {
        switch layout {
        case .bar: bar
        case .rail: rail
        }
    }

    /// Coluna do iPhone: pausa e tempo em cima, placares no meio, fase embaixo.
    private var rail: some View {
        RailWithEmojis(canDropFooter: engine.config.mode != .team) {
            HStack(spacing: 6) {
                pauseButton(size: 44)
                TimerBadge(seconds: engine.secondsRemaining, compact: true)
            }
            ForEach(engine.players) {
                ScoreCard(player: $0, isLocal: $0.id == localPlayerId, compact: true, crowded: isCrowded)
            }
        } footer: {
            if engine.config.mode == .team {
                teamPill(compact: true)
            } else {
                stagePill(compact: true)
            }
        }
    }

    private var isCrowded: Bool { ScoreCard.isCrowded(engine.players.count) }

    /// Com cinco sapos a fase desce para uma segunda linha: na primeira só cabem os placares.
    @ViewBuilder
    private var bar: some View {
        if isCrowded {
            VStack(alignment: .trailing, spacing: 6) {
                scores
                statusPill
            }
        } else {
            HStack(spacing: 8) {
                scores
                statusPill
            }
        }
    }

    private var scores: some View {
        HStack(spacing: 8) {
            pauseButton(size: 48)
            ForEach(leftPlayers) { ScoreCard(player: $0, isLocal: $0.id == localPlayerId, crowded: isCrowded) }
            TimerBadge(seconds: engine.secondsRemaining)
            ForEach(rightPlayers) { ScoreCard(player: $0, isLocal: $0.id == localPlayerId, crowded: isCrowded) }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var statusPill: some View {
        if engine.config.mode == .team {
            teamPill(compact: false)
        } else {
            stagePill(compact: false)
        }
    }

    /// Modo Equipe: placar somado, com a fase embaixo.
    private func teamPill(compact: Bool) -> some View {
        VStack(spacing: 0) {
            Text("Equipe · \(engine.teamScore)")
                .font(AppFont.displayFixed(compact ? 16 : 18))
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
        .padding(.horizontal, compact ? 8 : 14)
        .frame(maxWidth: compact ? .infinity : nil)
        .frame(height: compact ? 44 : 48)
        .background(Palette.goShadow.opacity(0.92), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Placar da equipe \(engine.teamScore) pontos. \(engine.stage.title)")
    }

    private var leftPlayers: [PlayerState] { Array(engine.players.prefix((engine.players.count + 1) / 2)) }
    private var rightPlayers: [PlayerState] { Array(engine.players.dropFirst((engine.players.count + 1) / 2)) }

    /// No cliente só o host pausa; o botão serve para sair (segurando).
    private func pauseButton(size: CGFloat) -> some View {
        Image(systemName: engine.isMirror ? "rectangle.portrait.and.arrow.right" : (engine.isPaused ? "play.fill" : "pause.fill"))
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(Palette.ink)
            .frame(width: size, height: size)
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

    private func stagePill(compact: Bool) -> some View {
        Label(engine.stage.title, systemImage: "water.waves")
            .font(AppFont.bodyFixed(compact ? 13 : 14, weight: 800))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, compact ? 8 : 14)
            .frame(maxWidth: compact ? .infinity : nil)
            .frame(height: compact ? 34 : 40)
            .background(Palette.stagePill.opacity(0.88), in: Capsule())
    }
}

struct ScoreCard: View {
    let player: PlayerState
    let isLocal: Bool
    /// Versão do iPhone: mais baixa, cabe na coluna e o próprio jogador aparece como "Você".
    var compact = false
    /// Sala com mais de quatro: cartão mais estreito no iPad e de uma linha só no iPhone.
    var crowded = false

    static func isCrowded(_ playerCount: Int) -> Bool { playerCount > 4 }

    private var isRow: Bool { compact && crowded }

    private var label: String {
        guard isLocal else { return player.name }
        return compact || crowded ? "Você" : "\(player.name) (você)"
    }

    private var minWidth: CGFloat? {
        if compact { return nil }
        return crowded ? 84 : 120
    }

    var body: some View {
        let tint = Color(hex: player.colorHex)
        HStack(spacing: compact || crowded ? 6 : 8) {
            if crowded, player.combo >= 2 {
                // Com 5 não há canto livre: o combo toma o lugar da bolinha, e a borda guarda a cor.
                Text("\(Image(systemName: "bolt.fill"))\(player.combo)")
                    .font(AppFont.bodyFixed(13, weight: 800))
                    .foregroundStyle(Palette.actionStrong)
                    .monospacedDigit()
                    .fixedSize()
                    .transition(.scale.combined(with: .opacity))
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: compact || crowded ? 16 : 24, height: compact || crowded ? 16 : 24)
                    .overlay(Circle().stroke(Palette.ink.opacity(0.3), lineWidth: 2))
            }
            if isRow {
                name
                Spacer(minLength: 4)
                score.layoutPriority(1)
            } else {
                VStack(alignment: .leading, spacing: compact ? -3 : 0) {
                    name
                    score
                }
                .trimsBelowDigits(compact ? 19 : 21)
            }
        }
        .padding(.horizontal, compact || crowded ? 8 : 10)
        .frame(minWidth: minWidth, maxWidth: compact ? .infinity : nil, minHeight: isRow ? 32 : (compact ? 44 : 52), maxHeight: isRow ? 32 : nil, alignment: .leading)
        .background(Palette.cream.opacity(0.93), in: RoundedRectangle(cornerRadius: compact ? 12 : 16))
        .overlay(RoundedRectangle(cornerRadius: compact ? 12 : 16).stroke(tint, lineWidth: isLocal && compact ? 4 : 3))
        .overlay(alignment: .topTrailing) {
            if !crowded, player.combo >= 2 {
                // Raio, e não "x": o combo não multiplica os pontos.
                Text("\(Image(systemName: "bolt.fill"))\(player.combo)")
                    .font(AppFont.bodyFixed(14, weight: 800))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.actionStrong, in: Capsule())
                    .overlay(Capsule().stroke(Palette.cream, lineWidth: 2))
                    .rotationEffect(.degrees(8))
                    .offset(x: compact ? 4 : 8, y: compact ? -6 : -10)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.25), value: player.combo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(player.score) pontos" + (player.combo >= 2 ? ", combo \(player.combo)" : ""))
    }

    private var name: some View {
        Text(label)
            .font(AppFont.bodyFixed(compact ? 12 : 13, weight: 800))
            .foregroundStyle(Palette.ink.opacity(0.8))
            .lineLimit(1)
            .minimumScaleFactor(crowded ? 0.6 : 0.8)
    }

    private var score: some View {
        Text("\(player.score)")
            .font(AppFont.displayFixed(isRow ? 17 : (compact ? 19 : 21)))
            .foregroundStyle(Palette.ink)
            .monospacedDigit()
            .lineLimit(1)
            .contentTransition(.numericText())
            .animation(.snappy, value: player.score)
    }
}

struct TimerBadge: View {
    let seconds: Int
    var compact = false
    @State private var pulse = false

    private var isEnding: Bool { seconds <= 10 }

    var body: some View {
        Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
            .font(AppFont.displayFixed(compact ? 22 : 30))
            .monospacedDigit()
            .foregroundStyle(Palette.cream)
            .frame(maxWidth: compact ? .infinity : 108)
            .frame(height: compact ? 44 : 56)
            .background(isEnding ? Palette.timerWarning : Palette.ink, in: RoundedRectangle(cornerRadius: compact ? 14 : 18))
            .overlay(RoundedRectangle(cornerRadius: compact ? 14 : 18).stroke(Palette.cream, lineWidth: compact ? 2 : 3))
            .scaleEffect(isEnding && pulse ? 1.06 : 1)
            .animation(isEnding ? .easeInOut(duration: 0.5).repeatForever(autoreverses: true) : .default, value: pulse)
            .onChange(of: isEnding, initial: true) { _, ending in pulse = ending }
            .accessibilityElement()
            .accessibilityLabel("Tempo restante")
            .accessibilityValue("\(seconds / 60) minutos e \(seconds % 60) segundos")
    }
}
