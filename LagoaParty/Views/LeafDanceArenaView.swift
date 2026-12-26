import SwiftUI

/// Tela da Dança das Folhas: a lagoa com moldura de madeira, quem ainda está
/// na dança em cima e, quando há sala, o chat à direita.
struct LeafDanceArenaView: View {
    @Environment(MultipeerManager.self) private var multipeer
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(AppSettings.soundKey) private var soundOn = true
    let engine: LeafDanceEngine
    let localPlayerId: String
    var isPractice = false
    /// `nil` no cliente: quem recomeça é o anfitrião.
    let onRestart: (() -> Void)?
    let onExit: () -> Void

    @State private var music = LeafDanceMusic()
    @State private var isMenuOpen = false
    @State private var isChatPanelOpen = false
    /// O aviso da corrida some depressa, para não tapar os sapos no meio da lagoa.
    @State private var isRaceBannerGone = false

    private var isCompact: Bool { verticalSizeClass == .compact }
    private var localFrog: DanceFrog? { engine.frog(localPlayerId) }
    /// No treino o menu para o jogo; na sala, os outros continuam dançando.
    private var isPaused: Bool { isPractice && isMenuOpen }

    var body: some View {
        GeometryReader { geo in
            // No topo: se a coluna ao lado passar da altura (teclado aberto), o campo do chat não desce junto.
            HStack(alignment: .top, spacing: 0) {
                board.padding(isCompact ? 8 : 12)
                if multipeer.isInRoom {
                    if isCompact {
                        ChatDockView(isPanelOpen: $isChatPanelOpen).padding(.vertical, 8)
                    } else {
                        ChatSidebarView().frame(width: geo.size.width * 0.27)
                    }
                }
            }
            // Teclado aberto: o placar pode passar da altura que sobra. Presa a ela,
            // a conversa fica inteira acima do teclado.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            .overlay(alignment: .trailing) {
                if isChatPanelOpen, isCompact, multipeer.isInRoom { chatPanel(width: min(320, geo.size.width * 0.44)) }
            }
            .animation(.spring(duration: 0.3), value: isChatPanelOpen)
        }
        .background(Palette.cream.ignoresSafeArea())
        .onAppear {
            Haptics.prepare()
            music.prepare()
            SoundManager.shared.setAmbient(engine.stage != .finished)
            SoundManager.shared.play(.start)
            updateMusic()
        }
        .onDisappear {
            music.setPlaying(false)
            SoundManager.shared.setAmbient(false)
        }
        .onChange(of: engine.stage) { _, stage in stageChanged(to: stage) }
        .onChange(of: engine.frogs) { old, new in playHops(from: old, to: new) }
        .onChange(of: isPaused) { updateMusic() }
        .onChange(of: soundOn) { music.soundSettingChanged() }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func chatPanel(width: CGFloat) -> some View {
        ChatSidebarView(onClose: { isChatPanelOpen = false })
            .frame(width: width)
            .frame(maxHeight: .infinity)
            .background(Palette.cream)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Palette.wood, lineWidth: 4))
            .padding([.vertical, .trailing], 6)
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }

    // MARK: Lagoa

    private var board: some View {
        ZStack {
            LeafDancePondView(engine: engine, localPlayerId: localPlayerId, isPaused: isPaused, onTap: tapped)
            VStack(spacing: 0) {
                hud.padding(isCompact ? 12 : 18)
                Spacer(minLength: 0)
            }
            if let banner, !isRaceBannerGone {
                BannerLabel(banner: banner, compact: isCompact)
                    .id(banner.text)
                    .transition(.scale(scale: 0.7).combined(with: .opacity))
                    .allowsHitTesting(false)
                    // No meio, entre as duas fileiras de folhas.
                    .padding(.top, isCompact ? 24 : 40)
            }
            if engine.stage == .finished { finishedCard.transition(.opacity) }
            if isMenuOpen { menu.transition(.opacity) }
        }
        .animation(.spring(duration: 0.3), value: banner)
        .animation(.easeOut(duration: 0.25), value: isRaceBannerGone)
        .task(id: banner) {
            isRaceBannerGone = false
            guard engine.stage == .scramble, banner != nil else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { isRaceBannerGone = true }
        }
        .animation(.easeOut(duration: 0.25), value: isMenuOpen)
        .animation(.easeOut(duration: 0.3), value: engine.stage)
        .clipShape(RoundedRectangle(cornerRadius: isCompact ? 20 : 26))
        .overlay(RoundedRectangle(cornerRadius: isCompact ? 20 : 26).stroke(Palette.wood, lineWidth: isCompact ? 8 : 12))
        .shadow(color: Palette.woodDark, radius: 0, y: isCompact ? 3 : 5)
    }

    private var hud: some View {
        HStack(spacing: 8) {
            Button {
                isMenuOpen = true
            } label: {
                Image(systemName: "pause.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Palette.ink)
                    .frame(width: 52, height: 52)
                    .background(Palette.cream.opacity(0.92), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Menu da partida")

            ForEach(engine.players) { player in
                DancerChip(
                    player: player,
                    isLocal: player.id == localPlayerId,
                    isOut: engine.frog(player.id)?.isOut ?? false,
                    showsName: !isCompact,
                    crowded: ScoreCard.isCrowded(engine.players.count)
                )
            }
            Spacer(minLength: 0)
            // Quem já saiu troca o aviso da fase pelo botão, longe das folhas.
            if canRestartEarly { restartEarlyButton } else { stagePill }
        }
    }

    private var stagePill: some View {
        Label(stageTitle, systemImage: engine.stage == .music ? "music.note" : "leaf.fill")
            .font(AppFont.bodyFixed(15, weight: 800))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(Palette.stagePill.opacity(0.88), in: Capsule())
    }

    private var stageTitle: String {
        switch engine.stage {
        case .ready, .finished: return "Dança \(engine.danceNumber)"
        case .music: return "Música!"
        case .scramble, .reveal:
            let count = engine.floatingLeaves.count
            return "\(count) \(count == 1 ? "folha" : "folhas")"
        }
    }

    // MARK: Avisos

    private var banner: DanceBanner? {
        guard let frog = localFrog else {
            return engine.stage == .ready ? DanceBanner(text: "Você entra na próxima partida!", tone: .calm) : nil
        }
        switch engine.stage {
        case .ready:
            if frog.isOut { return nil }
            return DanceBanner(text: engine.danceNumber == 1 ? "Pule à vontade!" : "Sobraram \(engine.dancing.count) sapos!", tone: .calm)
        case .music, .finished:
            return nil
        case .scramble:
            if frog.isOut { return DanceBanner(text: "A música parou!", tone: .calm) }
            return frog.leafId == nil
                ? DanceBanner(text: "Parou! Pegue uma folha!", tone: .alert)
                : DanceBanner(text: "Você pegou uma folha!", tone: .good)
        case .reveal:
            if engine.lastOut.isEmpty { return DanceBanner(text: "Ninguém pegou folha. De novo!", tone: .calm) }
            if engine.lastOut.contains(localPlayerId) { return DanceBanner(text: "Ficou sem folha! Foi por pouco!", tone: .calm) }
            let names = engine.lastOut.compactMap { engine.player($0)?.name }.joined(separator: " e ")
            return DanceBanner(text: "\(names) \(engine.lastOut.count == 1 ? "saiu" : "saíram") da dança", tone: frog.isOut ? .calm : .good)
        }
    }

    /// No treino, quem saiu não precisa esperar os sapos do computador.
    private var canRestartEarly: Bool {
        isPractice && engine.stage != .finished && engine.stage != .reveal && localFrog?.isOut == true
    }

    private var restartEarlyButton: some View {
        Button {
            onRestart?()
        } label: {
            Label("Jogar de novo", systemImage: "arrow.clockwise")
        }
        .buttonStyle(ToyButtonStyle(kind: .go, height: 48, fontSize: 18))
        .frame(width: 184)
    }

    // MARK: Menu e fim

    private var menu: some View {
        DanceCard {
            Text(isPractice ? "Pausado" : "Sair da partida?")
                .font(AppFont.display(32))
                .accessibilityAddTraits(.isHeader)
            FeedbackToggles()
            Button("Continuar jogando") { isMenuOpen = false }
                .buttonStyle(ToyButtonStyle(kind: .primary, height: 56))
            Button("Sair da partida", action: onExit)
                .buttonStyle(ToyButtonStyle(kind: .secondary, height: 56))
        }
    }

    private var finishedCard: some View {
        let winner = engine.winnerId.flatMap(engine.player)
        let canRestart = isPractice || LeafDanceEngine.canStart(playerCount: multipeer.roster.count)
        return DanceCard {
            if let winner {
                VStack(spacing: -6) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: isCompact ? 24 : 34, weight: .bold))
                        .foregroundStyle(Palette.gold)
                        .accessibilityHidden(true)
                    FrogView(look: winner.look).frame(width: isCompact ? 70 : 104)
                }
            }
            Text(winner.map { $0.id == localPlayerId ? "Você venceu a dança!" : "\($0.name) venceu a dança!" } ?? "Fim da dança!")
                .font(AppFont.display(isCompact ? 26 : 34, relativeTo: .largeTitle))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                if let onRestart {
                    Button(action: onRestart) {
                        Label("Jogar de novo", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: 60, fontSize: 21))
                    .disabled(!canRestart)
                }
                Button(onRestart == nil ? "Voltar para a sala" : "Sair", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: 60, fontSize: 19))
            }
            if onRestart == nil {
                note("A próxima dança começa quando o anfitrião quiser.")
            } else if !canRestart {
                note("Precisa de mais um sapinho na sala.")
            }
        }
    }

    private func note(_ text: String) -> some View {
        NextMatchNote(text: text)
            .font(AppFont.body(15, weight: 600))
            .foregroundStyle(Palette.inkSoft)
            .multilineTextAlignment(.center)
    }

    // MARK: Som e vibração

    private func updateMusic() {
        music.setPlaying(engine.stage == .music && !isPaused)
    }

    private func stageChanged(to stage: DanceStage) {
        updateMusic()
        let isDancing = localFrog.map { !$0.isOut } ?? false
        switch stage {
        case .ready:
            SoundManager.shared.setAmbient(true)
            SoundManager.shared.play(.start)
        case .music:
            break
        case .scramble:
            SoundManager.shared.play(.wobble)
            if isDancing { Haptics.play(.warning) }
        case .reveal:
            SoundManager.shared.play(engine.lastOut.isEmpty ? .blocked : .splash)
            if engine.lastOut.contains(localPlayerId) { Haptics.play(.splash) }
        case .finished:
            SoundManager.shared.setAmbient(false)
            SoundManager.shared.play(.fanfare)
            Haptics.play(engine.winnerId == localPlayerId ? .win : .finish)
        }
    }

    /// Na música só o próprio pulo faz som, para não cobrir a melodia.
    private func playHops(from old: [DanceFrog], to new: [DanceFrog]) {
        for frog in new {
            guard let before = old.first(where: { $0.id == frog.id }) else { continue }
            let isLocal = frog.id == localPlayerId
            if frog.leafId != nil, before.leafId == nil {
                SoundManager.shared.play(isLocal ? .firefly : .land(combo: 1))
                if isLocal { Haptics.play(.perfect) }
            } else if let hop = frog.hop, hop != before.hop, isLocal || engine.stage == .scramble {
                SoundManager.shared.play(.jump)
                if isLocal { Haptics.play(.hop) }
            }
        }
    }

    private func tapped(_ outcome: DanceTapOutcome) {
        switch outcome {
        case .taken:
            SoundManager.shared.play(.blocked)
            Haptics.play(.blocked)
        case .water:
            SoundManager.shared.play(.drip)
        case .hopping, .queued, .requested, .safe, .out, .notPlaying:
            break
        }
    }
}

private struct DanceBanner: Equatable {
    enum Tone { case calm, alert, good }
    let text: String
    let tone: Tone
}

private struct BannerLabel: View {
    let banner: DanceBanner
    let compact: Bool

    var body: some View {
        Text(banner.text)
            .font(AppFont.display(compact ? 22 : 34))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 24)
            .padding(.vertical, compact ? 4 : 8)
            .background(background, in: Capsule())
            .overlay(Capsule().stroke(Palette.cream, lineWidth: 4))
            .padding(.horizontal, 20)
    }

    private var background: Color {
        switch banner.tone {
        case .calm: return Palette.stagePill
        case .alert: return Palette.actionStrong
        case .good: return Palette.goShadow
        }
    }
}

/// Um sapo no placar: colorido enquanto dança, apagado depois que sai.
private struct DancerChip: View {
    let player: PlayerState
    let isLocal: Bool
    let isOut: Bool
    let showsName: Bool
    /// Mais de quatro na sala: cartão mais justo.
    let crowded: Bool

    var body: some View {
        HStack(spacing: crowded ? 4 : 6) {
            FrogView(look: player.look, showsBelly: false).frame(width: crowded ? 26 : 32)
            if showsName {
                Text(isLocal ? "Você" : player.name)
                    .font(AppFont.bodyFixed(15, weight: 800))
                    .foregroundStyle(Palette.ink)
                    .strikethrough(isOut)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, crowded ? 7 : 10)
        .frame(minHeight: 52)
        .background(Palette.cream.opacity(isOut ? 0.6 : 1), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(isLocal ? .white : Color(hex: player.colorHex), lineWidth: 3))
        .saturation(isOut ? 0 : 1)
        .opacity(isOut ? 0.7 : 1)
        .animation(.easeOut(duration: 0.3), value: isOut)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(isOut ? "saiu da dança" : "na dança")")
    }
}

private struct DanceCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
            VStack(spacing: 14) { content }
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: 440)
                .padding(24)
                .background(Palette.cream, in: RoundedRectangle(cornerRadius: 28))
                .overlay(RoundedRectangle(cornerRadius: 28).stroke(Palette.wood, lineWidth: 4))
                .padding(12)
        }
    }
}

#Preview(traits: .landscapeLeft) {
    LeafDanceArenaView(
        engine: .practice(player: PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex), difficulty: .breeze),
        localPlayerId: "local",
        isPractice: true,
        onRestart: {},
        onExit: {}
    )
    .environment(MultipeerManager())
}
