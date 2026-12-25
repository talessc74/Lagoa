import SwiftUI

// MARK: - Libélula

/// Libélula vista de cima, voando para a direita, na caixa 0…100 × 0…100.
enum DragonflyDrawing {
    /// `flap` vai de 0 (asas fechadas) a 1 (abertas).
    static func draw(_ kind: DragonflyKind, flap: CGFloat = 1, in context: inout GraphicsContext) {
        let golden = kind == .golden
        let outline = Palette.ink.opacity(0.55)
        let wing = golden ? Color(hex: "#FFF3C4") : Color(hex: "#D5F1F7")
        let body = golden ? Palette.gold : Color(hex: "#2B7FD0")
        let head = golden ? Palette.goldEdge : Color(hex: "#1C5C9C")

        // Duas asas de cada lado, um pouco inclinadas para trás.
        for side in [-1.0, 1.0] {
            for (x, tilt) in [(62.0, 12.0), (50.0, 34.0)] {
                var layer = context
                layer.translateBy(x: x, y: 50)
                layer.scaleBy(x: 1, y: side * (0.45 + 0.55 * flap))
                layer.rotate(by: .degrees(tilt))
                let shape = Path(ellipseIn: CGRect(x: -8, y: 2, width: 16, height: 42))
                layer.fill(shape, with: .color(wing.opacity(0.92)))
                layer.stroke(shape, with: .color(outline), lineWidth: 2.5)
            }
        }
        let tail = Path(roundedRect: CGRect(x: 6, y: 45, width: 66, height: 10), cornerRadius: 5)
        context.fill(tail, with: .color(body))
        context.stroke(tail, with: .color(outline), lineWidth: 2.5)
        let skull = Path(ellipseIn: CGRect(x: 66, y: 38, width: 24, height: 24))
        context.fill(skull, with: .color(head))
        context.stroke(skull, with: .color(outline), lineWidth: 2.5)
        for y in [42.0, 58.0] {
            context.fill(Path(ellipseIn: CGRect(x: 78, y: y - 6, width: 12, height: 12)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: 83, y: y - 3, width: 6, height: 6)), with: .color(Palette.ink))
        }
    }

    /// Centrada em `center`, com `size` pontos de lado a lado.
    static func draw(_ kind: DragonflyKind, at center: CGPoint, size: CGFloat, facingRight: Bool, time: TimeInterval, in context: GraphicsContext) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        if kind == .golden {
            let glow = Path(ellipseIn: CGRect(x: -size * 0.65, y: -size * 0.65, width: size * 1.3, height: size * 1.3))
            layer.fill(glow, with: .radialGradient(
                Gradient(colors: [Palette.glow.opacity(0.8), Palette.glow.opacity(0)]),
                center: .zero, startRadius: 0, endRadius: size * 0.65
            ))
        }
        layer.scaleBy(x: (facingRight ? 1 : -1) * size / 100, y: size / 100)
        layer.translateBy(x: -50, y: -50)
        draw(kind, flap: CGFloat(0.5 + 0.5 * sin(time * 30)), in: &layer)
    }
}

/// Libélula parada, para a lista de jogos e os destaques.
struct DragonflyEmblem: View {
    let kind: DragonflyKind

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 100, y: side / 100)
            DragonflyDrawing.draw(kind, in: &context)
        }
        .accessibilityHidden(true)
    }
}

/// Língua com a ponta redonda, igual na partida e na simulação.
enum TongueDrawing {
    static func draw(from mouth: CGPoint, to tip: CGPoint, width: CGFloat, in context: GraphicsContext) {
        var line = Path()
        line.move(to: mouth)
        line.addLine(to: tip)
        let ball = Path(ellipseIn: CGRect(x: tip.x - width * 1.1, y: tip.y - width * 1.1, width: width * 2.2, height: width * 2.2))
        let round = StrokeStyle(lineWidth: width, lineCap: .round)
        context.stroke(line, with: .color(Palette.petalEdge), style: StrokeStyle(lineWidth: width * 1.5, lineCap: .round))
        context.fill(ball, with: .color(Palette.petalEdge))
        context.stroke(line, with: .color(Palette.petal), style: round)
        context.fill(Path(ellipseIn: CGRect(x: tip.x - width * 0.8, y: tip.y - width * 0.8, width: width * 1.6, height: width * 1.6)), with: .color(Palette.petal))
    }
}

// MARK: - Lagoa

/// Lagoa da pesca: arrastar mostra a mira, soltar lança a língua.
struct DragonflyPondView: View {
    let engine: DragonflyEngine
    let localPlayerId: String
    let feedback: DragonflyFeedback

    /// Onde o dedo está (`nil` quando não há dedo, ou se o sistema cancelou o toque).
    @GestureState private var finger: CGPoint?

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: engine.phase != .playing)) { timeline in
                // O Canvas desenha fora do MainActor: copia o estado do motor antes.
                let scene = DragonflyScene(engine: engine, localPlayerId: localPlayerId, pops: feedback.pops, finger: finger)
                Canvas { context, size in
                    scene.draw(in: context, layout: PondLayout(size: size), time: timeline.date.timeIntervalSinceReferenceDate)
                }
                .overlay {
                    // Os sapos ficam embaixo: quem só assiste fala do lado esquerdo.
                    ReactionLayer(corner: .leading) { scene.frogAnchor($0, layout: PondLayout(size: geo.size)) }
                }
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                    feedback.update(with: engine)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($finger) { value, state, _ in state = value.location }
                    .onEnded { value in
                        engine.launch(localPlayerId, at: PondLayout(size: geo.size).normalized(value.location))
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Lagoa com \(engine.dragonflies.count) libélulas")
            .accessibilityHint("Lança a língua na libélula mais perto")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                guard let target = engine.easiestTarget(for: localPlayerId) else { return }
                engine.launch(localPlayerId, at: target)
            }
        }
    }
}

/// Cópia do estado para um quadro, segura para usar no Canvas.
private struct DragonflyScene: Sendable {
    let clock: TimeInterval
    let players: [PlayerState]
    let dragonflies: [Dragonfly]
    let tongues: [FrogTongue]
    let pops: [DragonflyFeedback.Pop]
    let localPlayerId: String
    let finger: CGPoint?

    private static let frogSize: CGFloat = 0.15
    private static let dragonflySize: CGFloat = 0.13

    @MainActor
    init(engine: DragonflyEngine, localPlayerId: String, pops: [DragonflyFeedback.Pop], finger: CGPoint?) {
        clock = engine.clock
        players = engine.players
        dragonflies = engine.dragonflies
        tongues = engine.tongues
        self.pops = pops
        self.localPlayerId = localPlayerId
        self.finger = engine.phase == .playing && !engine.isPaused ? finger : nil
    }

    func draw(in context: GraphicsContext, layout: PondLayout, time: TimeInterval) {
        PreviewBrush.water(in: context, size: layout.size)
        for player in players { drawFrog(player, in: context, layout: layout) }
        drawAim(in: context, layout: layout)
        for dragonfly in dragonflies {
            DragonflyDrawing.draw(
                dragonfly.kind, at: layout.point(dragonfly.position(at: clock)), size: layout.length(Self.dragonflySize),
                facingRight: dragonfly.fliesRight, time: time + Double(dragonfly.id), in: context
            )
        }
        for tongue in tongues { drawTongue(tongue, in: context, layout: layout, time: time) }
        for pop in pops { drawPop(pop, in: context, layout: layout) }
    }

    func frogAnchor(_ playerId: String, layout: PondLayout) -> FrogAnchor? {
        guard let player = players.first(where: { $0.id == playerId }) else { return nil }
        let mouth = layout.point(DragonflyField.mouth(of: player.position))
        let size = layout.length(Self.frogSize)
        return FrogAnchor(head: CGPoint(x: mouth.x, y: mouth.y - size * 0.42), height: size)
    }

    private func drawFrog(_ player: PlayerState, in context: GraphicsContext, layout: PondLayout) {
        let mouth = layout.point(DragonflyField.mouth(of: player.position))
        let size = layout.length(Self.frogSize)
        var pad = context
        pad.translateBy(x: mouth.x, y: mouth.y + size * 0.28)
        PadDrawing.draw(.normal, radius: size * 0.72, in: &pad)

        var frog = context
        // A boca do desenho fica em (50, 56) na caixa do sapo.
        frog.translateBy(x: mouth.x - size * 0.5, y: mouth.y - size * 0.56)
        frog.scaleBy(x: size / 100, y: size / 100)
        FrogDrawing.draw(in: &frog, tint: Color(hex: player.colorHex), showsBelly: true)
        if tongues.contains(where: { $0.playerId == player.id }) {
            frog.fill(Path(ellipseIn: CGRect(x: 38, y: 47, width: 24, height: 18)), with: .color(Palette.ink))
        }

        let isLocal = player.id == localPlayerId
        let name = context.resolve(
            Text(isLocal ? "Você" : player.name)
                .font(AppFont.bodyFixed(max(13, layout.length(0.032)), weight: 800))
                .foregroundStyle(isLocal ? Palette.ink : Palette.cream)
        )
        let measured = name.measure(in: layout.size)
        // Acima da moldura de madeira, para o nome não ser cortado.
        let lowest = layout.size.height - measured.height / 2 - 8
        let center = CGPoint(x: mouth.x, y: min(lowest, layout.point(CGPoint(x: 0, y: 0.97)).y))
        let plate = CGRect(x: center.x - measured.width / 2 - 8, y: center.y - measured.height / 2, width: measured.width + 16, height: measured.height)
        context.fill(Path(roundedRect: plate, cornerRadius: plate.height / 2), with: .color(isLocal ? Palette.cream : Palette.stagePill.opacity(0.85)))
        context.draw(name, at: center)
    }

    /// Linha tracejada da boca até o dedo, com o círculo de onde a língua gruda.
    private func drawAim(in context: GraphicsContext, layout: PondLayout) {
        guard let finger, let me = players.first(where: { $0.id == localPlayerId }) else { return }
        let mouth = DragonflyField.mouth(of: me.position)
        let target = layout.point(FrogTongue.clampedTarget(layout.normalized(finger), from: mouth))
        let radius = layout.length(FrogTongue.stickiness)
        var line = Path()
        line.move(to: layout.point(mouth))
        line.addLine(to: target)
        context.stroke(line, with: .color(.white.opacity(0.8)), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [4, 12]))
        let ring = Path(ellipseIn: CGRect(x: target.x - radius, y: target.y - radius, width: radius * 2, height: radius * 2))
        context.fill(ring, with: .color(.white.opacity(0.15)))
        context.stroke(ring, with: .color(.white), lineWidth: 4)
    }

    private func drawTongue(_ tongue: FrogTongue, in context: GraphicsContext, layout: PondLayout, time: TimeInterval) {
        guard clock < tongue.endsAt else { return }
        let tip = layout.point(tongue.tip(at: clock))
        TongueDrawing.draw(from: layout.point(tongue.origin), to: tip, width: layout.length(0.018), in: context)
        if let caught = tongue.caught {
            DragonflyDrawing.draw(caught.kind, at: tip, size: layout.length(Self.dragonflySize) * 0.85, facingRight: true, time: time, in: context)
        }
    }

    /// "+15" que sobe, ou os anéis na água de quem errou.
    private func drawPop(_ pop: DragonflyFeedback.Pop, in context: GraphicsContext, layout: PondLayout) {
        let t = (clock - pop.start) / DragonflyFeedback.popDuration
        guard t >= 0, t < 1 else { return }
        let point = layout.point(pop.at)
        var layer = context
        layer.opacity = min(1, (1 - t) * 2.5)
        guard let points = pop.points else {
            let radius = layout.length(0.02 + 0.05 * CGFloat(t))
            layer.stroke(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)), with: .color(.white), lineWidth: 3)
            return
        }
        let label = context.resolve(
            Text("+\(points)").font(AppFont.displayFixed(max(20, layout.length(0.06)))).foregroundStyle(.white)
        )
        let measured = label.measure(in: layout.size)
        let center = CGPoint(x: point.x, y: point.y - layout.length(0.03 + 0.06 * CGFloat(t)))
        let plate = CGRect(x: center.x - measured.width / 2 - 10, y: center.y - measured.height / 2, width: measured.width + 20, height: measured.height)
        layer.fill(Path(roundedRect: plate, cornerRadius: plate.height / 2), with: .color(Color(hex: pop.golden ? "#8A5A00" : "#B8481A")))
        layer.draw(label, at: center)
    }
}

// MARK: - Sons, vibração e avisos

/// Liga os acontecimentos da pesca aos sons, à vibração e aos "+10" na tela.
/// Olha só o estado, então funciona igual no host e no cliente.
@MainActor
final class DragonflyFeedback {
    /// Aviso que aparece na lagoa por um instante. `points` vazio: errou.
    struct Pop: Equatable {
        let at: CGPoint
        let start: TimeInterval
        let points: Int?
        let golden: Bool
    }

    nonisolated static let popDuration: TimeInterval = 0.9
    /// Espera a foto do host antes de dizer que errou.
    private static let missGrace: TimeInterval = 0.08

    private(set) var pops: [Pop] = []
    private let localPlayerId: String
    /// Última língua que já fez som de saída e a última com resultado, por sapo.
    private var launched: [String: Int] = [:]
    private var resolved: [String: Int] = [:]
    private var lastClock: TimeInterval = 0
    private var lastSecond = Int.max

    init(localPlayerId: String) {
        self.localPlayerId = localPlayerId
    }

    /// Chamar depois de cada quadro.
    func update(with engine: DragonflyEngine) {
        // Rodada nova: o relógio voltou para o começo.
        if engine.clock < lastClock - 1 {
            pops = []
            lastSecond = .max
        }
        lastClock = engine.clock
        pops.removeAll { engine.clock - $0.start > Self.popDuration }
        for tongue in engine.tongues { follow(tongue, clock: engine.clock) }

        let second = engine.secondsRemaining
        if engine.phase == .playing, second < lastSecond, (1...5).contains(second) {
            SoundManager.shared.play(.tick(final: second <= 3))
            if second <= 3 { Haptics.play(.countdown) }
        }
        lastSecond = second
    }

    private func follow(_ tongue: FrogTongue, clock: TimeInterval) {
        let mine = tongue.playerId == localPlayerId
        if launched[tongue.playerId] != tongue.serial {
            launched[tongue.playerId] = tongue.serial
            SoundManager.shared.play(.jump)
            if mine { Haptics.play(.hop) }
        }
        guard resolved[tongue.playerId] != tongue.serial else { return }
        if let caught = tongue.caught {
            resolved[tongue.playerId] = tongue.serial
            let golden = caught.kind == .golden
            pops.append(Pop(at: caught.at, start: clock, points: caught.points, golden: golden))
            SoundManager.shared.play(golden ? .firefly : .land(combo: caught.combo))
            if mine { Haptics.play(golden ? .perfect : .land(combo: caught.combo)) }
        } else if clock >= tongue.turnsAt + Self.missGrace {
            resolved[tongue.playerId] = tongue.serial
            pops.append(Pop(at: tongue.target, start: clock, points: nil, golden: false))
            if mine { SoundManager.shared.play(.drip) }
        }
    }
}
