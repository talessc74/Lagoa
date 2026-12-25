import SwiftUI

/// Tela da Batalha dos Sapos: esconder os sapinhos, procurar os do outro e o fim.
///
/// À esquerda, a minha lagoa pequena (meus sapinhos e onde o outro já pulou);
/// à direita, grande, a lagoa onde eu toco: a minha enquanto escondo,
/// a do adversário durante a partida.
struct BattleArenaView: View {
    let engine: BattleEngine
    /// `nil` no cliente: quem recomeça é o anfitrião.
    var onRestart: (() -> Void)?
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bump = 0
    /// Fim: esconde o cartão para olhar as lagoas reveladas.
    @State private var peekingBoards = false

    private var snap: BattleSnapshot { engine.snapshot }
    private var me: PlayerState? { snap.player(snap.meId) }
    private var rival: PlayerState? { snap.player(snap.rivalId) }
    private var rivalName: String { rival?.name ?? "Adversário" }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 520
            HStack(alignment: .top, spacing: compact ? 12 : 24) {
                sidePanel(compact: compact)
                    .frame(width: geo.size.width * (compact ? 0.34 : 0.33))
                mainPanel(compact: compact)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Os sapinhos daqui são segredo: quem manda o emoji fala do canto.
                    .overlay { ReactionLayer { _ in nil } }
            }
            .padding(.horizontal, compact ? 14 : 28)
            .padding(.vertical, compact ? 8 : 20)
        }
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if snap.phase == .finished {
                if peekingBoards {
                    Button {
                        peekingBoards = false
                    } label: {
                        Label("Ver resultado", systemImage: "trophy.fill")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .primary, height: 48, fontSize: 18))
                    .frame(width: 220)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                } else {
                    finishedOverlay
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.35, dampingFraction: 0.6), value: snap.phase)
        .onAppear {
            Haptics.prepare()
            SoundManager.shared.setAmbient(true)
        }
        .onDisappear {
            engine.stop()
            SoundManager.shared.setAmbient(false)
        }
        .onChange(of: snap.lastShot?.serial) { _, serial in
            guard serial != nil, let shot = snap.lastShot else { return }
            playFeedback(for: shot)
        }
        .onChange(of: snap.phase) { _, phase in
            switch phase {
            case .playing:
                SoundManager.shared.play(.start)
            case .finished:
                let won = snap.winner == snap.meId && !snap.isSpectator
                SoundManager.shared.play(won ? .fanfare : .twinkle)
                Haptics.play(won ? .win : .finish)
            case .placing:
                peekingBoards = false
            }
        }
    }

    // MARK: Lado esquerdo

    private func sidePanel(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 14) {
            HStack(spacing: 10) {
                // Ao lado de três botões, no iPhone só cabe o nome curto.
                ViewThatFits(in: .horizontal) {
                    Text("Batalha dos Sapos")
                    Text("Batalha").minimumScaleFactor(0.7)
                }
                .font(AppFont.display(compact ? 22 : 28, relativeTo: .title2))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Batalha dos Sapos")
                .accessibilityAddTraits(.isHeader)
                // O aviso cai sobre o placar, longe das folhas de tocar.
                ChatButton(toastTop: compact ? 58 : 74)
                EmojiButton()
                Button {
                    onExit()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .heavy))
                        .frame(width: 44, height: 44)
                        .background(.white, in: Circle())
                        .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sair da partida")
            }
            // O quadrinho de emojis abre por cima do placar.
            .zIndex(1)

            scoreRow(player: me, found: snap.found(by: snap.meId), you: !snap.isSpectator, compact: compact)
            scoreRow(player: rival, found: snap.found(by: snap.rivalId), you: false, compact: compact)

            if snap.phase != .placing {
                VStack(alignment: .leading, spacing: 4) {
                    Text(snap.isSpectator ? "Lagoa de \(me?.name ?? "")" : "Sua lagoa")
                        .font(AppFont.body(compact ? 14 : 16, weight: 800))
                    BattlePondView(
                        rules: snap.rules,
                        cells: ownCells,
                        onTap: nil,
                        accessibilityName: snap.isSpectator ? "Lagoa de \(me?.name ?? "")" : "Sua lagoa, com os pulos de \(rivalName)",
                        showsLabels: false
                    )
                    .frame(maxWidth: compact ? 150 : 260, maxHeight: compact ? 150 : 260)
                }
            }
            Spacer(minLength: 0)
            if !compact {
                legend
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func scoreRow(player: PlayerState?, found: Int, you: Bool, compact: Bool) -> some View {
        let isTurn = snap.phase == .playing && snap.turn == player?.id
        return HStack(spacing: 8) {
            FrogView(look: player?.look ?? .standard, showsBelly: false)
                .frame(width: compact ? 28 : 36)
            VStack(alignment: .leading, spacing: 0) {
                Text(you ? "\(player?.name ?? "") (você)" : player?.name ?? "")
                    .font(AppFont.body(compact ? 14 : 16, weight: 800))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 2) {
                    ForEach(0..<snap.rules.frogCount, id: \.self) { index in
                        Image(systemName: index < found ? "star.fill" : "star")
                            .font(.system(size: compact ? 11 : 13, weight: .bold))
                            .foregroundStyle(index < found ? Palette.goldEdge : Palette.lineStrong)
                    }
                }
            }
            Spacer(minLength: 0)
            if isTurn {
                Text("na vez")
                    .font(AppFont.body(12, weight: 800, relativeTo: .caption))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Palette.goText, in: Capsule())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 4 : 8)
        .background(Color(hex: player?.colorHex ?? "#FFFFFF").opacity(isTurn ? 0.22 : 0.1), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player?.name ?? ""): achou \(found) de \(snap.rules.frogCount) sapinhos\(isTurn ? ", na vez" : "")")
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 6) {
            legendRow(icon: "drop.fill", tint: Palette.water, text: "Respingo: nada por perto")
            legendRow(icon: "wind", tint: Palette.leafUnstableRim, text: "Folha balançando: sapinho encostado")
            legendRow(icon: "exclamationmark", tint: Palette.action, text: "Sapo surpreso: achou! Joga de novo")
        }
        .font(AppFont.body(13, weight: 700))
        .foregroundStyle(Palette.inkMid)
    }

    private func legendRow(icon: String, tint: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 13, weight: .heavy)).foregroundStyle(tint).frame(width: 18)
            Text(text)
        }
    }

    // MARK: Lado direito

    @ViewBuilder
    private func mainPanel(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 12) {
            banner(compact: compact)
            switch snap.phase {
            case .placing:
                placingBoard(compact: compact)
            case .playing, .finished:
                BattlePondView(
                    rules: snap.rules,
                    cells: targetCells,
                    onTap: snap.isMyTurn ? { tapTarget($0) } : nil,
                    accessibilityName: "Lagoa de \(rivalName)"
                )
                .modifier(Shake(amount: CGFloat(bump)))
                .animation(.linear(duration: 0.3), value: bump)
            }
        }
    }

    private func banner(compact: Bool) -> some View {
        Text(bannerText)
            .font(AppFont.display(compact ? 18 : 24, relativeTo: .title3))
            .foregroundStyle(snap.isMyTurn ? .white : Palette.ink)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, compact ? 4 : 8)
            .frame(maxWidth: .infinity)
            .background(snap.isMyTurn ? Palette.goText : Palette.sand, in: RoundedRectangle(cornerRadius: 16))
            .accessibilityAddTraits(.updatesFrequently)
    }

    private var bannerText: String {
        switch snap.phase {
        case .placing:
            if snap.isSpectator { return "Os dois estão escondendo os sapinhos…" }
            if snap.meReady {
                return snap.rivalReady ? "Começando…" : "Pronto! Esperando \(rivalName) esconder os sapinhos…"
            }
            let left = snap.rules.frogCount - engine.draft.count
            return left > 0
                ? "Esconda \(left == 1 ? "mais 1 sapinho" : "\(left) sapinhos") na sua lagoa"
                : "Tudo escondido! Toque em Pronto"
        case .playing:
            if snap.isSpectator { return "Vez de \(snap.player(snap.turn)?.name ?? "")" }
            if snap.isMyTurn {
                if let last = snap.lastShot, last.by == snap.meId, last.result == .frog { return "Achou! Pule de novo" }
                return "Sua vez: pule numa folha da lagoa de \(rivalName)"
            }
            return "Vez de \(rivalName)…"
        case .finished:
            return snap.winner == snap.meId ? "Você achou todos!" : "\(snap.player(snap.winner ?? "")?.name ?? "") achou todos!"
        }
    }

    private func placingBoard(compact: Bool) -> some View {
        HStack(alignment: .center, spacing: compact ? 10 : 18) {
            BattlePondView(
                rules: snap.rules,
                cells: placingCells,
                onTap: engine.canEditDraft ? { point in
                    let before = engine.draft.count
                    engine.toggleDraft(point)
                    if engine.draft.count > before {
                        SoundManager.shared.play(.land(combo: engine.draft.count))
                        Haptics.play(.land(combo: 1))
                    } else if engine.draft.count < before {
                        SoundManager.shared.play(.jump)
                    } else {
                        SoundManager.shared.play(.blocked)
                        Haptics.play(.blocked)
                    }
                } : nil,
                accessibilityName: "Sua lagoa: toque para esconder ou tirar um sapinho"
            )
            if !snap.isSpectator {
                VStack(spacing: compact ? 8 : 12) {
                    Button {
                        engine.shuffleDraft()
                        SoundManager.shared.play(.boing)
                    } label: {
                        Label("Embaralhar", systemImage: "shuffle")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: compact ? 44 : 52, fontSize: compact ? 16 : 18))
                    Button {
                        engine.clearDraft()
                    } label: {
                        Label("Limpar", systemImage: "arrow.counterclockwise")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: compact ? 44 : 52, fontSize: compact ? 16 : 18))
                    .disabled(engine.draft.isEmpty)
                    Button {
                        engine.confirmDraft()
                        SoundManager.shared.play(.stageChime)
                    } label: {
                        Label(snap.meReady ? "Pronto!" : "Pronto", systemImage: "checkmark")
                    }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: compact ? 48 : 60, fontSize: compact ? 18 : 22))
                    .disabled(!engine.canEditDraft || !snap.rules.isValidLayout(engine.draft))
                    Text("Sapinhos não podem ficar encostados, nem na diagonal.")
                        .font(AppFont.body(13, weight: 600))
                        .foregroundStyle(Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: compact ? 150 : 190)
                .disabled(!engine.canEditDraft)
            }
        }
    }

    // MARK: Células

    /// Minha lagoa pequena: meus sapinhos e os pulos do adversário.
    private var ownCells: [GridPoint: BattlePondView.Cell] {
        var cells: [GridPoint: BattlePondView.Cell] = [:]
        let myLook = me?.look ?? .standard
        for frog in snap.myFrogs { cells[frog] = .init(content: .hiddenFrog(myLook)) }
        for shot in snap.shots(by: snap.rivalId) {
            cells[shot.at] = .init(content: .result(shot.result, frog: myLook), isFresh: shot.serial == snap.lastShot?.serial)
        }
        return cells
    }

    /// Lagoa do adversário: meus pulos; no fim, os sapinhos que faltaram.
    private var targetCells: [GridPoint: BattlePondView.Cell] {
        var cells: [GridPoint: BattlePondView.Cell] = [:]
        let rivalLook = rival?.look ?? FrogLook(colorHex: FrogColor.ciano.hex)
        if snap.isMyTurn {
            for point in snap.rules.allPoints { cells[point] = .init(content: .target) }
        }
        for frog in snap.rivalFrogs { cells[frog] = .init(content: .revealedFrog(rivalLook)) }
        for shot in snap.shots(by: snap.meId) {
            cells[shot.at] = .init(content: .result(shot.result, frog: rivalLook), isFresh: shot.serial == snap.lastShot?.serial)
        }
        return cells
    }

    /// Escondendo: sapinhos do rascunho, folhas livres e as bloqueadas.
    private var placingCells: [GridPoint: BattlePondView.Cell] {
        let look = me?.look ?? .standard
        let frogs = snap.meReady ? Set(snap.myFrogs) : engine.draft
        var cells: [GridPoint: BattlePondView.Cell] = [:]
        for point in snap.rules.allPoints {
            if frogs.contains(point) {
                cells[point] = .init(content: .hiddenFrog(look))
            } else if !engine.canEditDraft {
                cells[point] = .init(content: .pad)
            } else if snap.rules.neighbors(of: point).contains(where: frogs.contains) {
                cells[point] = .init(content: .blocked)
            } else {
                cells[point] = .init(content: frogs.count < snap.rules.frogCount ? .target : .pad)
            }
        }
        return cells
    }

    // MARK: Ações e retorno

    private func tapTarget(_ point: GridPoint) {
        switch engine.shoot(point) {
        case .refused(.alreadyTried):
            SoundManager.shared.play(.blocked)
            Haptics.play(.blocked)
            bump += 1
        case .refused:
            SoundManager.shared.play(.blocked)
        case .requested, .shot:
            SoundManager.shared.play(.jump)
            Haptics.play(.hop)
        }
    }

    private func playFeedback(for shot: BattleShot) {
        let mine = shot.by == snap.meId && !snap.isSpectator
        switch shot.result {
        case .splash:
            SoundManager.shared.play(.splash)
            if mine { Haptics.play(.splash) }
        case .ripple:
            SoundManager.shared.play(.wobble)
            if mine { Haptics.play(.blocked) }
        case .frog:
            SoundManager.shared.play(.firefly)
            Haptics.play(mine ? .perfect : .warning)
        }
    }

    // MARK: Fim

    private var finishedOverlay: some View {
        let won = snap.winner == snap.meId && !snap.isSpectator
        let winner = snap.player(snap.winner ?? "")
        let myShots = snap.shots(by: snap.meId)
        let hits = myShots.filter { $0.result == .frog }.count
        return ZStack {
            Palette.ink.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14) {
                if let winner {
                    FrogView(look: winner.look).frame(width: 90)
                }
                Text(won ? "Você venceu!" : "\(winner?.name ?? "") venceu!")
                    .font(AppFont.display(36, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                if !snap.isSpectator {
                    Text("Você pulou \(myShots.count) \(myShots.count == 1 ? "vez" : "vezes") e achou \(hits) de \(snap.rules.frogCount) sapinhos.")
                        .font(AppFont.body(17, weight: 700))
                        .foregroundStyle(Palette.inkMid)
                        .multilineTextAlignment(.center)
                    if !won {
                        Text("Os sapinhos que faltaram aparecem na lagoa de \(rivalName).")
                            .font(AppFont.body(15, weight: 600))
                            .foregroundStyle(Palette.inkSoft)
                            .multilineTextAlignment(.center)
                    }
                }
                Button {
                    peekingBoards = true
                } label: {
                    Label("Ver as lagoas", systemImage: "eye")
                        .font(AppFont.body(16, weight: 800))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.actionDark)
                HStack(spacing: 12) {
                    if let onRestart {
                        Button {
                            onRestart()
                        } label: {
                            Label("Jogar de novo", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(ToyButtonStyle(kind: .go, height: 56, fontSize: 21))
                    }
                    Button(onRestart == nil ? "Voltar para a sala" : "Sair") { onExit() }
                        .buttonStyle(ToyButtonStyle(kind: .secondary, height: 56, fontSize: 19))
                }
                if onRestart == nil {
                    NextMatchNote(text: "A revanche começa quando o anfitrião tocar em Jogar de novo.")
                        .font(AppFont.body(14, weight: 600))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: 460)
            .toyCard()
            .padding(20)
        }
    }
}

/// Tremidinha quando toca numa folha que já tentou.
private struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 4), y: 0))
    }
}
