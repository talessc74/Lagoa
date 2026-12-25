import SwiftUI

/// Tela da Corrida da Lagoa: em cima, o mapa com todos os sapos; embaixo,
/// bem grande, a raia deste jogador. Tocar numa folha faz o sapo pular.
struct RaceArenaView: View {
    let engine: RaceEngine
    /// `nil` no cliente: quem recomeça é o anfitrião.
    var onRestart: (() -> Void)?
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmingExit = false
    @State private var shakes = 0
    /// Quadro anterior, para saber o que tocar.
    @State private var lastFrame: (game: RaceGame, clock: TimeInterval)?

    private var localId: String { engine.localPlayerId }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 520
            TimelineView(.animation(paused: engine.game.isFinished)) { timeline in
                VStack(spacing: compact ? 6 : 14) {
                    header(clock: engine.clock, compact: compact)
                        // O quadrinho de emojis abre por cima da raia.
                        .zIndex(1)
                    track(clock: engine.clock, compact: compact)
                }
                .padding(.horizontal, compact ? 10 : 22)
                .padding(.vertical, compact ? 6 : 18)
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                    playFeedback()
                }
            }
        }
        .background(Palette.cream.ignoresSafeArea())
        .overlay {
            if engine.game.isFinished {
                RaceResultsCard(engine: engine, onRestart: onRestart, onExit: onExit)
                    .transition(.opacity)
            } else if confirmingExit {
                exitCard
            }
        }
        .animation(.easeOut(duration: 0.25), value: engine.game.isFinished)
        .onAppear {
            Haptics.prepare()
            SoundManager.shared.setAmbient(true)
            lastFrame = (engine.game, engine.clock)
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        // No cliente o fim chega por foto do host, e aí a linha do tempo já parou.
        .onChange(of: engine.game.isFinished) {
            confirmingExit = false
            playFeedback()
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    // MARK: Mapa

    private func header(clock: TimeInterval, compact: Bool) -> some View {
        HStack(alignment: .top, spacing: compact ? 10 : 18) {
            RaceLanesView(game: engine.game, players: engine.players, localPlayerId: localId, clock: clock, compact: compact)
            ChatButton(size: compact ? 44 : 56)
            EmojiButton(size: compact ? 44 : 56)
            Button {
                confirmingExit = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: compact ? 17 : 22, weight: .heavy))
                    .foregroundStyle(Palette.ink)
                    .frame(width: compact ? 44 : 56, height: compact ? 44 : 56)
                    .background(.white, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Sair da corrida")
        }
    }

    // MARK: Raia

    @ViewBuilder
    private func track(clock: TimeInterval, compact: Bool) -> some View {
        let game = engine.game
        if let id = engine.followedId, let racer = game.racer(id) {
            let targets = game.targets(for: localId, at: clock)
            let renderer = RaceTrackRenderer(
                game: game, racer: racer,
                colorHex: engine.player(id)?.colorHex ?? FrogColor.esmeralda.hex,
                clock: clock, targets: Set(targets), calmMotion: reduceMotion
            )
            GeometryReader { geo in
                let layout = RaceLayout(size: geo.size, camera: game.pose(of: racer, at: clock).progress)
                ZStack {
                    Canvas { context, size in
                        renderer.draw(in: &context, size: size)
                    }
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap(at: $0.location, size: geo.size) })
                    .accessibilityHidden(true)
                    ForEach(targets, id: \.self) { spot in
                        accessibleLeaf(spot, layout: layout, clock: clock)
                    }
                    // Aqui só aparece o sapo desta raia; os rivais falam do canto.
                    ReactionLayer(corner: .topTrailing) { $0 == id ? renderer.frogAnchor(layout: layout) : nil }
                }
            }
            .modifier(RaceShake(amount: CGFloat(shakes)))
            .animation(.linear(duration: 0.3), value: shakes)
            .overlay(alignment: .bottom) { hintPill(racer: racer, targets: targets, clock: clock, compact: compact) }
            .overlay { countdown(clock: clock, compact: compact) }
            .clipShape(RoundedRectangle(cornerRadius: compact ? 20 : 26))
            .overlay(RoundedRectangle(cornerRadius: compact ? 20 : 26).strokeBorder(Palette.wood, lineWidth: compact ? 6 : 10))
        } else {
            Color.clear
        }
    }

    /// VoiceOver: cada folha alcançável vira um botão.
    private func accessibleLeaf(_ spot: RaceSpot, layout: RaceLayout, clock: TimeInterval) -> some View {
        let course = engine.game.course
        let name = course.leaf(at: spot)?.spokenName ?? "Flor da chegada"
        let place = spot == course.finish ? "" : spot.row == 0 ? ", em cima" : ", embaixo"
        return Color.clear
            .frame(width: layout.cell * 0.7, height: layout.cell * 0.7)
            .position(layout.point(x: course.x(of: spot, at: clock), y: course.y(of: spot)))
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(name + place)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { react(to: engine.tap(spot)) }
    }

    private func tap(at location: CGPoint, size: CGSize) {
        let game = engine.game
        guard let racer = game.racer(localId) else { return }
        let layout = RaceLayout(size: size, camera: game.pose(of: racer, at: engine.clock).progress)
        // No ar, o toque já vale para a próxima folha.
        let base = racer.jump?.to ?? racer.spot
        guard let target = layout.target(at: location, from: base, on: game.course, clock: engine.clock) else { return }
        react(to: engine.tap(target))
    }

    /// O pulo em si toca pelo estado (`playFeedback`); aqui, só a recusa.
    private func react(to outcome: RaceTapOutcome) {
        guard outcome == .refused(.tooFar) else { return }
        SoundManager.shared.play(.blocked)
        Haptics.play(.blocked)
        if !reduceMotion { shakes += 1 }
    }

    // MARK: Avisos

    @ViewBuilder
    private func countdown(clock: TimeInterval, compact: Bool) -> some View {
        if clock < 0.7 {
            let text = clock < 0 ? "\(min(3, RaceEvent.secondsLeft(clock)))" : "Já!"
            Text(text)
                .font(AppFont.displayFixed(compact ? 110 : 180))
                .foregroundStyle(Palette.cream)
                .shadow(color: Palette.ink.opacity(0.6), radius: 0, y: 6)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func hintPill(racer: Racer, targets: [RaceSpot], clock: TimeInterval, compact: Bool) -> some View {
        if let hint = hint(racer: racer, targets: targets, clock: clock) {
            Text(hint)
                .font(AppFont.bodyFixed(compact ? 16 : 22, weight: 800))
                .foregroundStyle(Palette.cream)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 18)
                .padding(.vertical, compact ? 5 : 9)
                .background(Palette.stagePill.opacity(0.92), in: Capsule())
                .padding(.bottom, compact ? 10 : 18)
                .allowsHitTesting(false)
        }
    }

    private func hint(racer: Racer, targets: [RaceSpot], clock: TimeInterval) -> String? {
        let game = engine.game
        if engine.isSpectator { return "Você está assistindo. Entra na próxima corrida!" }
        if let place = game.placements.first(where: { $0.id == localId }), place.racer.finishedAt != nil {
            return "Você chegou em \(place.rank)º! Esperando os outros…"
        }
        if let endsAt = game.endsAt, let winner = game.placements.first {
            let seconds = max(0, Int((endsAt - clock).rounded(.up)))
            return "\(engine.player(winner.id)?.name ?? "Um sapo") chegou! Corra: \(seconds)"
        }
        if clock < 0 { return "Pule até a flor gigante!" }
        if racer.swimsUntil != nil { return "Splash! Voltando para a última folha firme" }
        guard racer.isIdle else { return nil }
        if racer.spot == .start { return "Toque numa folha para pular!" }
        if racer.sinksAt != nil { return "Rápido! Essa folha afunda" }
        if targets.isEmpty { return "Espere uma folha chegar perto…" }
        if game.course.leaf(at: racer.spot) == .lotus { return "Pulo longo! Passe por cima de uma folha" }
        return nil
    }

    private var exitCard: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                Text("Sair da corrida?")
                    .font(AppFont.display(32))
                    .accessibilityAddTraits(.isHeader)
                FeedbackToggles()
                Button("Continuar correndo") { confirmingExit = false }
                    .buttonStyle(ToyButtonStyle(kind: .primary))
                Button("Sair da corrida", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: 380)
            .toyCard()
            .padding(16)
        }
    }

    // MARK: Som e vibração

    private func playFeedback() {
        let game = engine.game
        let clock = engine.clock
        defer { lastFrame = (game, clock) }
        guard let old = lastFrame else { return }
        for event in RaceEvent.events(from: old.game, at: old.clock, to: game, at: clock, localId: localId) { play(event) }
    }

    private func play(_ event: RaceEvent) {
        let sound = SoundManager.shared
        switch event {
        case .countdown:
            sound.play(.tick(final: false))
            Haptics.play(.countdown)
        case .go:
            sound.play(.start)
        case .hop(let long):
            sound.play(long ? .boing : .jump)
            Haptics.play(.hop)
        case .land(.cracked):
            sound.play(.wobble)
            Haptics.play(.warning)
        case .land(.lotus):
            sound.play(.firefly)
            Haptics.play(.perfect)
        case .land:
            sound.play(.land(combo: 1))
            Haptics.play(.land(combo: 1))
        case .fall:
            sound.play(.splash)
            Haptics.play(.splash)
        case .arrived(let place):
            sound.play(place == 1 ? .fanfare : .twinkle)
            Haptics.play(place == 1 ? .win : .finish)
        case .rivalArrived:
            sound.play(.stageChime)
        case .finished:
            sound.setAmbient(false)
        }
    }
}

/// Fim: quem chegou em que lugar, com o tempo de cada um.
struct RaceResultsCard: View {
    let engine: RaceEngine
    let onRestart: (() -> Void)?
    let onExit: () -> Void

    var body: some View {
        let placements = engine.game.placements
        let won = placements.first { $0.id == engine.localPlayerId }?.rank == 1
        let winner = placements.first.flatMap { engine.player($0.id) }
        ZStack {
            Palette.ink.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(won ? "Você venceu a corrida!" : "\(winner?.name ?? "Um sapo") venceu a corrida!")
                    .font(AppFont.display(32, relativeTo: .largeTitle))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 6) {
                    ForEach(placements) { row($0) }
                }
                HStack(spacing: 12) {
                    if let onRestart {
                        Button(action: onRestart) {
                            Label("Correr de novo", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(ToyButtonStyle(kind: .go, height: 56, fontSize: 21))
                    }
                    Button(onRestart == nil ? "Voltar para a sala" : "Sair", action: onExit)
                        .buttonStyle(ToyButtonStyle(kind: .secondary, height: 56, fontSize: 19))
                }
                if onRestart == nil {
                    Text("A próxima corrida começa quando o anfitrião quiser.")
                        .font(AppFont.body(14, weight: 600))
                        .foregroundStyle(Palette.inkSoft)
                }
            }
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: 480)
            .toyCard(padding: 18)
            .padding(12)
        }
    }

    private func row(_ placement: RacePlacement) -> some View {
        let player = engine.player(placement.id)
        let isLocal = placement.id == engine.localPlayerId
        return HStack(spacing: 12) {
            Text("\(placement.rank)º")
                .font(AppFont.display(22))
                .frame(width: 40, alignment: .leading)
            FrogView(colorHex: player?.colorHex ?? FrogColor.esmeralda.hex, showsBelly: false).frame(width: 34)
            Text(isLocal ? "\(player?.name ?? "") (você)" : player?.name ?? "Sapo")
                .font(AppFont.body(17, weight: 800))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Text(Self.result(of: placement.racer, on: engine.game.course))
                .font(AppFont.body(16, weight: 700))
                .foregroundStyle(Palette.inkMid)
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 40)
        .background(isLocal ? Palette.creamDeep : Palette.sand, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    /// "12,4 s" para quem chegou; quanto faltou para os outros.
    static func result(of racer: Racer, on course: RaceCourse) -> String {
        if let time = racer.finishedAt {
            let tenths = Int((time * 10).rounded())
            return "\(tenths / 10),\(tenths % 10) s"
        }
        let left = course.finish.col - racer.spot.col
        return left == 1 ? "faltou 1 pulo" : "faltaram \(left) pulos"
    }
}

/// Tremidinha quando a folha tocada está longe demais.
private struct RaceShake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 6 * sin(amount * .pi * 4), y: 0))
    }
}

#Preview(traits: .landscapeLeft) {
    RaceArenaView(
        engine: RaceEngine(
            players: [PlayerState(id: "local", name: "Lucas", colorHex: FrogColor.esmeralda.hex)],
            localPlayerId: "local", difficulty: .breeze, mode: .practice
        ),
        onRestart: {},
        onExit: {}
    )
    .environment(MultipeerManager())
}
