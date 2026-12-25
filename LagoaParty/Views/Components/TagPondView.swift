import SwiftUI

/// Lagoa do Pega-pega: folhas, moedas, sapos e o jacaré, a 60 quadros por
/// segundo. O sapo pula com um toque na folha; o jacaré segue o dedo.
struct TagPondView: View {
    let engine: TagEngine
    /// Depois de cada quadro (sons e vibração olham o estado aqui).
    var onFrame: () -> Void = {}
    /// Resposta ao toque do próprio jogador.
    var onTap: (TagTapOutcome) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isTouching = false

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation(paused: engine.state.phase != .playing || engine.isPaused)) { timeline in
                // O Canvas desenha fora do MainActor: copia o estado antes.
                let state = engine.state
                let localPlayerId = engine.localPlayerId
                let calm = reduceMotion
                Canvas { context, size in
                    TagPondRenderer(state: state, localPlayerId: localPlayerId, layout: PondLayout(size: size), calm: calm)
                        .draw(in: &context)
                }
                .overlay {
                    ReactionLayer(topInset: 6) { Self.frogAnchor($0, state: state, layout: PondLayout(size: geo.size)) }
                }
                .onChange(of: timeline.date) { _, date in
                    engine.tick(now: date.timeIntervalSinceReferenceDate)
                    onFrame()
                }
            }
            .contentShape(Rectangle())
            .gesture(touch(in: geo.size))
            .accessibilityElement()
            .accessibilityLabel("Lagoa do Pega-pega")
            .accessibilityValue(accessibilitySummary)
        }
    }

    private func touch(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let point = Self.pondPoint(value.location, in: size)
                if engine.isLocalCroc {
                    engine.steer(to: point, ended: false)
                } else if !isTouching {
                    // O sapo pula assim que o dedo encosta.
                    onTap(engine.tap(at: point))
                }
                isTouching = true
            }
            .onEnded { value in
                isTouching = false
                engine.steer(to: Self.pondPoint(value.location, in: size), ended: true)
            }
    }

    /// Da tela para as medidas do `TagRules`.
    private static func pondPoint(_ location: CGPoint, in size: CGSize) -> CGPoint {
        let point = PondLayout(size: size).normalized(location)
        return CGPoint(x: point.x * TagRules.pondSize.width, y: point.y)
    }

    /// Cabeça do sapo ou do jacaré. Sapo pego fica fora da lagoa.
    private static func frogAnchor(_ playerId: String, state: TagState, layout: PondLayout) -> FrogAnchor? {
        func point(_ pond: CGPoint) -> CGPoint {
            layout.point(CGPoint(x: pond.x / TagRules.pondSize.width, y: pond.y))
        }
        if state.isCroc(playerId) {
            let place = point(state.croc.position)
            let reach = layout.length(0.075)
            return FrogAnchor(head: CGPoint(x: place.x, y: place.y - reach), height: reach * 2)
        }
        guard let frog = state.frog(playerId), !frog.isCaught else { return nil }
        let place = point(state.position(of: frog))
        let size = layout.length(0.12)
        let lift = CGFloat(sin((state.hopProgress(of: frog) ?? 0) * .pi))
        return FrogAnchor(
            head: CGPoint(x: place.x, y: place.y - lift * layout.length(0.09) - size * 0.5), height: size * 0.8
        )
    }

    private var accessibilitySummary: String {
        let croc = engine.state.player(engine.state.croc.playerId)?.name ?? ""
        return "\(engine.isLocalCroc ? "Você é o jacaré" : "\(croc) é o jacaré"). \(engine.state.coins.count) moedas na lagoa"
    }
}

// MARK: - Desenho

private struct TagPondRenderer {
    let state: TagState
    let localPlayerId: String
    let layout: PondLayout
    /// Reduzir Movimento: sem balanço nem moeda girando.
    let calm: Bool

    private var clock: TimeInterval { state.clock }

    private func point(_ pond: CGPoint) -> CGPoint {
        layout.point(CGPoint(x: pond.x / TagRules.pondSize.width, y: pond.y))
    }

    func draw(in context: inout GraphicsContext) {
        PreviewBrush.water(in: context, size: layout.size)
        drawPads(in: &context)
        drawRings(in: &context)
        drawCoins(in: &context)
        if let target = state.croc.target, state.isCroc(localPlayerId) { drawTarget(target, in: &context) }
        // Quem está mais embaixo na tela fica na frente; o sapo no ar, por cima de tudo.
        let frogs = state.frogs.filter { !$0.isCaught }.sorted { state.position(of: $0).y < state.position(of: $1).y }
        for frog in frogs where frog.hop == nil { drawFrog(frog, in: &context) }
        drawCroc(in: &context)
        for frog in frogs where frog.hop != nil { drawFrog(frog, in: &context) }
        drawLabels(in: &context)
    }

    // MARK: Folhas e moedas

    private func drawPads(in context: inout GraphicsContext) {
        let mine = state.frog(localPlayerId)
        let canHop = state.isChasing && mine?.isCaught == false
        let reachable = canHop ? Set(mine.map { state.reachablePads(for: $0).map(\.id) } ?? []) : []
        let radius = layout.length(TagRules.padRadius)
        for pad in state.pads {
            let center = point(pad.center)
            context.fill(circle(CGPoint(x: center.x, y: center.y + radius * 0.14), radius), with: .color(.black.opacity(0.14)))
            var layer = context
            layer.translateBy(x: center.x, y: center.y)
            layer.rotate(by: .degrees(Double(pad.id * 47 % 360)))
            PadDrawing.draw(.normal, radius: radius, in: &layer)
            if reachable.contains(pad.id) {
                context.stroke(circle(center, radius * 1.12), with: .color(.white.opacity(0.75)),
                               style: StrokeStyle(lineWidth: max(2, radius * 0.06), dash: [radius * 0.22, radius * 0.16]))
            }
        }
    }

    private func drawCoins(in context: inout GraphicsContext) {
        for coin in state.coins {
            guard let pad = state.pad(coin.padId) else { continue }
            let center = point(pad.center)
            let grow = CGFloat(PreviewMath.pop(clock, from: coin.bornAt))
            let spin = calm ? 1 : cos((clock - coin.bornAt) * 2.5)
            CoinDrawing.draw(at: center, radius: layout.length(0.042) * grow, turn: spin, in: &context)
        }
    }

    /// Para onde o jacaré vai (só no aparelho de quem é o jacaré).
    private func drawTarget(_ target: CGPoint, in context: inout GraphicsContext) {
        context.stroke(circle(point(target), layout.length(0.045)), with: .color(.white.opacity(0.8)), lineWidth: 3)
        context.fill(circle(point(target), layout.length(0.014)), with: .color(.white.opacity(0.8)))
    }

    // MARK: Bichos

    private func drawCroc(in context: inout GraphicsContext) {
        let croc = state.croc
        let laughing = state.crocIsGiggling
        let swimming = state.isChasing && croc.target != nil && !laughing
        var layer = context
        let place = point(croc.position)
        // Rindo, ele sacode a barriga.
        let shake = laughing && !calm ? CGFloat(sin(clock * 28)) * layout.length(0.006) : 0
        layer.translateBy(x: place.x, y: place.y + shake)
        layer.rotate(by: .radians(croc.heading))
        let sway = calm ? 0 : sin(clock * (swimming ? 11 : 3)) * (swimming ? 1 : 0.4)
        CrocDrawing.drawSwimming(in: &layer, size: layout.length(0.115), sway: sway, laughing: laughing)
    }

    private func drawFrog(_ frog: TagFrog, in context: inout GraphicsContext) {
        guard let player = state.player(frog.playerId) else { return }
        let place = point(state.position(of: frog))
        let size = layout.length(0.12)
        let lift = CGFloat(sin((state.hopProgress(of: frog) ?? 0) * .pi))
        let shadow = size * (0.85 - 0.3 * lift)
        context.fill(
            Path(ellipseIn: CGRect(x: place.x - shadow / 2, y: place.y + size * 0.12, width: shadow, height: size * 0.22)),
            with: .color(.black.opacity(0.22))
        )
        let grown = size * (1 + 0.15 * lift)
        let bottom = place.y - lift * layout.length(0.09)
        var layer = context
        layer.translateBy(x: place.x - grown / 2, y: bottom - grown * 0.62)
        layer.scaleBy(x: grown / 100, y: grown / 100)
        FrogDrawing.draw(in: &layer, tint: Color(hex: player.colorHex), showsBelly: true)

        if state.hasBubble(frog) {
            let left = frog.bubbleUntil - clock
            // Nos últimos instantes a bolha vai sumindo.
            let opacity = min(1, left / 0.5)
            let bubble = circle(CGPoint(x: place.x, y: bottom - size * 0.16), size * 0.74)
            context.fill(bubble, with: .color(.white.opacity(0.22 * opacity)))
            context.stroke(bubble, with: .color(.white.opacity(0.9 * opacity)), lineWidth: 3)
        }
        if frog.playerId == localPlayerId {
            // Etiqueta creme: dá para ler em cima da folha e da água.
            let tag = context.resolve(Text("você").font(AppFont.displayFixed(max(12, size * 0.22))).foregroundColor(Palette.ink))
            let area = tag.measure(in: CGSize(width: 200, height: 60))
            let rect = CGRect(x: place.x - area.width / 2 - 7, y: bottom - size * 0.86 - area.height * 0.4, width: area.width + 14, height: area.height * 0.8)
            context.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(Palette.cream.opacity(0.92)))
            context.draw(tag, at: CGPoint(x: rect.midX, y: rect.midY))
        }
    }

    // MARK: Efeitos

    /// Anéis na água quando o jacaré pega um sapo.
    private func drawRings(in context: inout GraphicsContext) {
        for event in state.events where event.kind == .caught {
            let age = (clock - event.at) / 0.9
            for index in 0..<3 {
                let t = age - Double(index) * 0.15
                guard t > 0, t < 1 else { continue }
                context.stroke(circle(point(event.position), layout.length(0.2) * CGFloat(t)),
                               with: .color(.white.opacity(0.8 * (1 - t))), lineWidth: 4)
            }
        }
    }

    private func drawLabels(in context: inout GraphicsContext) {
        for event in state.events where event.points > 0 {
            let t = (clock - event.at) / TagEvent.lifetime
            guard t >= 0, t < 1 else { continue }
            let place = point(event.position)
            let rise = layout.length(0.1 + (calm ? 0 : 0.05 * CGFloat(t)))
            let tint = state.player(event.playerId).map { Color(hex: $0.colorHex) } ?? Palette.wood
            let text = context.resolve(
                Text(event.kind == .caught ? "Peguei! +\(event.points)" : "+\(event.points)")
                    .font(AppFont.displayFixed(max(15, layout.length(0.045))))
                    .foregroundColor(Palette.ink)
            )
            let size = text.measure(in: CGSize(width: 300, height: 60))
            // Na fileira de cima o aviso encosta na borda, sem ser cortado.
            let top = max(8, place.y - rise - size.height / 2)
            let rect = CGRect(x: place.x - size.width / 2 - 10, y: top, width: size.width + 20, height: size.height)
            var layer = context
            layer.opacity = t < 0.7 ? 1 : (1 - t) / 0.3
            layer.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(Palette.cream))
            layer.stroke(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(tint), lineWidth: 3)
            layer.draw(text, at: CGPoint(x: rect.midX, y: rect.midY))
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        PreviewBrush.circle(center, radius)
    }
}
