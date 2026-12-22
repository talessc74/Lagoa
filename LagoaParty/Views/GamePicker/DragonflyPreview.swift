import SwiftUI

/// Pesca de Libélulas: mirar e soltar, pegar várias seguidas e a dourada.
/// Usa as mesmas contas de voo, língua e pontos da partida.
enum DragonflyPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Mire e solte a língua!", duration: 3.2, still: 1.95),
        GameStep(caption: "Pegue sem errar para valer mais!", duration: 3.8, still: 1.35),
        GameStep(caption: "A dourada vale muito mais!", duration: 3.4, still: 1.75),
    ]

    /// Uma libélula e o instante em que a língua sai para pegá-la.
    struct Shot {
        let dragonfly: Dragonfly
        let launch: TimeInterval

        var catchTime: TimeInterval { launch + FrogTongue.outDuration }
        var target: CGPoint { dragonfly.position(at: catchTime) }
    }

    static let shots = [
        shot(1, .common, fromLeft: true, y: 0.35, departs: 0, launch: 1.6),
        shot(2, .common, fromLeft: false, y: 0.28, departs: 2.6, launch: 4.2),
        shot(3, .common, fromLeft: true, y: 0.42, departs: 3.6, launch: 5.6),
        shot(4, .golden, fromLeft: false, y: 0.3, departs: 7, launch: 8.4),
    ]

    private static func shot(_ id: Int, _ kind: DragonflyKind, fromLeft: Bool, y: CGFloat, departs: TimeInterval, launch: TimeInterval) -> Shot {
        let dragonfly = Dragonfly(
            id: id, kind: kind,
            from: CGPoint(x: fromLeft ? -0.1 : 1.1, y: y), to: CGPoint(x: fromLeft ? 1.1 : -0.1, y: y),
            departedAt: departs, crossing: kind == .golden ? 3 : 4, sway: 0.05, waves: 2
        )
        return Shot(dragonfly: dragonfly, launch: launch)
    }

    /// Pontos da pega de número `index`: todas seguidas, sem erro no meio.
    static func points(_ index: Int) -> Int {
        DragonflyScoring.points(for: shots[index].dragonfly.kind, combo: index + 1)
    }

    static func score(at time: TimeInterval) -> Int {
        shots.indices.filter { shots[$0].catchTime <= time }.reduce(0) { $0 + points($1) }
    }

    private static let hex = FrogColor.esmeralda.hex
    private static let mouth = CGPoint(x: 0.5, y: 0.82)

    /// Da lagoa normalizada para o palco de 160 × 100.
    private static func stage(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x * 160, y: point.y * 100) }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        let mouthOnStage = stage(mouth)
        brush.leaf(at: CGPoint(x: mouthOnStage.x, y: mouthOnStage.y + 5), radius: 15)
        brush.frog(at: CGPoint(x: mouthOnStage.x, y: mouthOnStage.y + 1), size: 20, hex: hex)

        for (index, shot) in shots.enumerated() {
            let fly = shot.dragonfly
            if time >= fly.departedAt, time < shot.catchTime {
                drawDragonfly(brush, fly, at: stage(fly.position(at: time)))
            }
            drawTongue(brush, shot, at: time)
            brush.tap(at: stage(shot.target), action: shot.launch, now: time)
            brush.sparkles(at: stage(shot.target), start: shot.catchTime, now: time)
            brush.points("+\(points(index))", above: stage(shot.target), start: shot.catchTime, now: time)
        }
        // No canto, para não cobrir o "+10" que sobe.
        brush.pill("\(score(at: time))", at: CGPoint(x: 26, y: 10), size: 8, color: Palette.ink, frogs: [hex])
    }

    private static func drawTongue(_ brush: PreviewBrush, _ shot: Shot, at time: TimeInterval) {
        var tongue = FrogTongue(serial: 0, playerId: "", origin: mouth, target: shot.target, launchedAt: shot.launch)
        if time >= shot.catchTime {
            tongue.caught = FrogTongue.Catch(
                dragonflyId: shot.dragonfly.id, kind: shot.dragonfly.kind, at: shot.target,
                time: shot.catchTime, points: 0, combo: 0
            )
        }
        guard time >= shot.launch, time < tongue.endsAt else { return }
        let tip = stage(tongue.tip(at: time))
        TongueDrawing.draw(from: stage(mouth), to: tip, width: 2.4, in: brush.context)
        if tongue.caught != nil { drawDragonfly(brush, shot.dragonfly, at: tip) }
    }

    private static func drawDragonfly(_ brush: PreviewBrush, _ dragonfly: Dragonfly, at point: CGPoint) {
        DragonflyDrawing.draw(dragonfly.kind, at: point, size: 21, facingRight: dragonfly.fliesRight, time: brush.time, in: brush.context)
    }
}
