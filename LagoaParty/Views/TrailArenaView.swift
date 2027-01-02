import SwiftUI
import UIKit

/// Tela da Trilha do Sapo: a trilha na tela toda, os botões nos cantos de baixo e, em
/// cima, só os vaga-lumes, o caminho que falta e a saída.
struct TrailArenaView: View {
    let engine: TrailEngine
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var stage = TrailStage()
    @State private var hasMoved = false

    var body: some View {
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let size = CGSize(
                width: geo.size.width + insets.leading + insets.trailing,
                height: geo.size.height + insets.top + insets.bottom
            )
            let controls = TrailControls(size: size, leading: insets.leading, trailing: insets.trailing)
            let compact = size.height < 520
            ZStack {
                TimelineView(.animation(paused: engine.isPaused || engine.phase == .finished)) { timeline in
                    ZStack(alignment: .top) {
                        Canvas { context, size in
                            TrailScene(
                                run: engine.run, look: engine.player.look, camera: stage.camera,
                                puffs: stage.puffs, calmMotion: reduceMotion
                            ).draw(in: context, size: size, zoom: TrailScene.zoom(for: size))
                            TrailControlsDrawing.draw(controls, input: engine.input, in: context)
                        }
                        .accessibilityHidden(true)
                        hud(compact: compact)
                            .padding(.leading, insets.leading + 16)
                            .padding(.trailing, insets.trailing + 76)
                            .padding(.top, compact ? 12 : 24)
                        flowerBanner(compact: compact)
                            .padding(.top, compact ? 70 : 100)
                    }
                    .onChange(of: timeline.date) { _, date in frame(at: date, size: size) }
                }
                TrailTouchPad(isActive: !engine.isPaused && engine.phase == .playing) { touches in
                    engine.input = controls.input(from: touches)
                    if !touches.isEmpty { hasMoved = true }
                }
                .accessibilityElement()
                .accessibilityLabel("Trilha. Lado esquerdo anda, lado direito pula.")
                .accessibilityAddTraits(.allowsDirectInteraction)
                hint(compact: compact)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, compact ? 70 : 100)
                    .allowsHitTesting(false)
                closeButton
                    .padding(.trailing, insets.trailing + 16)
                    .padding(.top, compact ? 10 : 22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            .frame(width: size.width, height: size.height)
            .ignoresSafeArea()
            .onAppear { stage.reset(engine.run, view: Self.view(size)) }
            .onChange(of: size) { _, new in stage.reset(engine.run, view: Self.view(new)) }
            .onChange(of: engine.id) { stage.reset(engine.run, view: Self.view(size)) }
        }
        .background(Palette.sun.ignoresSafeArea())
        .overlay {
            if engine.phase == .finished {
                resultsCard.transition(.opacity)
            } else if engine.isPaused {
                pauseCard
            }
        }
        .animation(.easeOut(duration: 0.25), value: engine.phase)
        .onAppear {
            Haptics.prepare()
            SoundManager.shared.setAmbient(true)
            SoundManager.shared.play(.start)
        }
        .onDisappear { SoundManager.shared.setAmbient(false) }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { engine.setPaused(true) }
        }
        // Dedo no canto de baixo não pode puxar o app para fora.
        .defersSystemGestures(on: .all)
        .persistentSystemOverlays(.hidden)
    }

    private static func view(_ size: CGSize) -> CGSize {
        let zoom = TrailScene.zoom(for: size)
        return CGSize(width: size.width / zoom, height: size.height / zoom)
    }

    private func frame(at date: Date, size: CGSize) {
        let events = engine.tick(now: date.timeIntervalSinceReferenceDate)
        stage.update(engine.run, events: events, view: Self.view(size))
        for event in events { play(event) }
    }

    private func restart() {
        engine.restart()
        stage.reset(engine.run, view: nil)
        SoundManager.shared.setAmbient(true)
        SoundManager.shared.play(.start)
    }

    // MARK: Placar

    private func hud(compact: Bool) -> some View {
        let caught = engine.run.fireflyCount
        return HStack(spacing: 16) {
            HStack(spacing: 8) {
                FireflyView().frame(width: 30, height: 30)
                Text("\(caught)")
                    .font(AppFont.displayFixed(24))
                    .padding(.bottom, -4)
                    .monospacedDigit()
            }
            .padding(.horizontal, 16)
            .frame(minWidth: 88, minHeight: 44)
            .background(Palette.cream, in: Capsule())
            .overlay(Capsule().strokeBorder(Palette.wood, lineWidth: 3))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(caught) vaga-lumes")
            Spacer(minLength: 0)
            TrailProgressBar(progress: engine.run.progress, look: engine.player.look)
                .frame(maxWidth: compact ? 280 : 420)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.ink)
    }

    private var closeButton: some View {
        Button {
            engine.setPaused(true)
        } label: {
            Image(systemName: "pause.fill")
                .font(.system(size: 19, weight: .heavy))
                .foregroundStyle(Palette.ink)
                .frame(width: 48, height: 48)
                .background(.white, in: Circle())
                .overlay(Circle().strokeBorder(Palette.line, lineWidth: 3))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pausar ou terminar")
    }

    @ViewBuilder
    private func hint(compact: Bool) -> some View {
        if !hasMoved {
            Text("Vá até a flor gigante! Segure Pular para ir mais alto.")
                .font(AppFont.bodyFixed(compact ? 16 : 22, weight: 800))
                .foregroundStyle(Palette.cream)
                .padding(.horizontal, 18)
                .padding(.vertical, compact ? 6 : 10)
                .background(Palette.stagePill.opacity(0.92), in: Capsule())
        }
    }

    /// Passou por uma flor: a trilha segue, e este aviso some sozinho.
    @ViewBuilder
    private func flowerBanner(compact: Bool) -> some View {
        let run = engine.run
        if let last = run.lastFlowerAt, run.clock - last < 2.6 {
            Text("\(run.flowers)ª flor! A trilha continua.")
                .font(AppFont.displayFixed(compact ? 22 : 30))
                .foregroundStyle(Palette.cream)
                .padding(.horizontal, 20)
                .padding(.vertical, compact ? 4 : 8)
                .background(Palette.stagePill.opacity(0.92), in: Capsule())
                .allowsHitTesting(false)
        }
    }

    // MARK: Pausa e resultado

    private var pauseCard: some View {
        card {
            Text("Pausa")
                .font(AppFont.display(32))
                .accessibilityAddTraits(.isHeader)
            FeedbackToggles()
            Button("Continuar") { engine.setPaused(false) }
                .buttonStyle(ToyButtonStyle(kind: .go))
            HStack(spacing: 12) {
                Button("Recomeçar", action: restart)
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
                Button("Terminar") { engine.finish() }
                    .buttonStyle(ToyButtonStyle(kind: .secondary))
            }
        }
    }

    private var resultsCard: some View {
        let run = engine.run
        return card {
            Text(Self.resultTitle(flowers: run.flowers))
                .font(AppFont.display(32, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            FrogView(look: engine.player.look).frame(height: 64)
            HStack(spacing: 10) {
                result("\(run.fireflyCount)", run.fireflyCount == 1 ? "vaga-lume" : "vaga-lumes")
                result(Self.timeText(run.finishedAt ?? run.clock), "de trilha")
                result("\(run.falls)", run.falls == 1 ? "tombo" : "tombos")
            }
            HStack(spacing: 12) {
                Button(action: restart) { Label("De novo", systemImage: "arrow.clockwise") }
                    .buttonStyle(ToyButtonStyle(kind: .go, height: 56, fontSize: 21))
                Button("Sair", action: onExit)
                    .buttonStyle(ToyButtonStyle(kind: .secondary, height: 56, fontSize: 19))
            }
        }
    }

    private func result(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(AppFont.display(22)).monospacedDigit()
            Text(label).font(AppFont.body(14, weight: 700)).foregroundStyle(Palette.inkMid)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: 60)
        .background(Palette.sand, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ZStack {
            Palette.ink.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 14, content: content)
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: 420)
                .toyCard(padding: 20)
                .padding(12)
        }
    }

    static func resultTitle(flowers: Int) -> String {
        switch flowers {
        case 0: "Boa caminhada!"
        case 1: "Você chegou a 1 flor!"
        default: "Você chegou a \(flowers) flores!"
        }
    }

    /// "42 s", "1 min 05 s".
    static func timeText(_ time: TimeInterval) -> String {
        let seconds = Int(time.rounded())
        return seconds < 60 ? "\(seconds) s" : "\(seconds / 60) min \(seconds % 60 < 10 ? "0" : "")\(seconds % 60) s"
    }

    // MARK: Som e vibração

    private func play(_ event: TrailEvent) {
        let sound = SoundManager.shared
        switch event {
        case .jump:
            sound.play(.jump)
            Haptics.play(.hop)
        case .land:
            sound.play(.land(combo: 1))
        case .firefly:
            sound.play(.firefly)
            Haptics.play(.perfect)
        case .bounce:
            sound.play(.boing)
            Haptics.play(.hop)
        case .bump:
            sound.play(.blocked)
            Haptics.play(.blocked)
        case .splash:
            sound.play(.splash)
            Haptics.play(.splash)
        case .fall:
            sound.play(.wobble)
            Haptics.play(.splash)
        case .arrived:
            sound.play(.fanfare)
            Haptics.play(.win)
        }
    }
}

/// O que a tela guarda entre um quadro e outro: câmera e bolinhas.
@MainActor
private final class TrailStage {
    private(set) var camera = TrailCamera()
    private(set) var puffs: [TrailPuff] = []
    private var view = CGSize(width: 650, height: 300)
    private var lastClock = 0.0

    func reset(_ run: TrailRun, view newView: CGSize?) {
        if let newView { view = newView }
        camera = TrailCamera()
        camera.follow(run, width: view.width, height: view.height)
        puffs = []
        lastClock = run.clock
    }

    func update(_ run: TrailRun, events: [TrailEvent], view newView: CGSize) {
        view = newView
        camera.follow(run, width: view.width, height: view.height, dt: max(0, run.clock - lastClock))
        lastClock = run.clock
        puffs.removeAll { run.clock - $0.start > TrailPuff.duration }
        puffs += events.compactMap { TrailPuff($0, run: run) }
    }
}

/// Caminho até a flor, com o sapinho andando por cima.
private struct TrailProgressBar: View {
    let progress: Double
    let look: FrogLook

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.cream).overlay(Capsule().strokeBorder(Palette.wood, lineWidth: 3)).frame(height: 22)
                Capsule().fill(Palette.padBase).frame(width: max(12, (width - 12) * progress), height: 12).padding(.leading, 6)
                PadSwatch(type: .giant).frame(width: 34, height: 34).offset(x: width - 26)
                FrogView(look: look, showsBelly: false).frame(width: 36).offset(x: (width - 36) * progress)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Caminho")
        .accessibilityValue("\(Int((progress * 100).rounded())) por cento")
    }
}

/// Recebe todos os dedos ao mesmo tempo. Em UIKit, para andar e pular juntos sem um
/// gesto cancelar o outro.
private struct TrailTouchPad: UIViewRepresentable {
    let isActive: Bool
    let onChange: ([TrailControls.Touch]) -> Void

    func makeUIView(context: Context) -> Pad {
        let pad = Pad()
        pad.isMultipleTouchEnabled = true
        pad.backgroundColor = .clear
        pad.onChange = onChange
        return pad
    }

    func updateUIView(_ pad: Pad, context: Context) {
        pad.onChange = onChange
        pad.isUserInteractionEnabled = isActive
        if !isActive { pad.forget() }
    }

    final class Pad: UIView {
        var onChange: (([TrailControls.Touch]) -> Void)?
        private var touches: [ObjectIdentifier: TrailControls.Touch] = [:]

        /// A pausa já soltou os botões; aqui só esquece os dedos.
        func forget() { touches = [:] }

        override func touchesBegan(_ new: Set<UITouch>, with event: UIEvent?) {
            for touch in new {
                let point = touch.location(in: self)
                touches[ObjectIdentifier(touch)] = TrailControls.Touch(start: point, current: point)
            }
            report()
        }

        override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
            for touch in moved { touches[ObjectIdentifier(touch)]?.current = touch.location(in: self) }
            report()
        }

        override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) { lift(ended) }
        override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) { lift(cancelled) }

        private func lift(_ lifted: Set<UITouch>) {
            for touch in lifted { touches[ObjectIdentifier(touch)] = nil }
            report()
        }

        private func report() { onChange?(Array(touches.values)) }
    }
}

#Preview(traits: .landscapeLeft) {
    TrailArenaView(
        engine: TrailEngine(player: PlayerState(id: "local", name: "Lia", colorHex: FrogColor.esmeralda.hex), difficulty: .breeze),
        onExit: {}
    )
}
