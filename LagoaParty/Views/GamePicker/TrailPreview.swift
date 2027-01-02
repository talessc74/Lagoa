import SwiftUI

/// Trilha do Sapo: uma corrida de verdade, gravada pelo próprio jogo. Assim a simulação
/// nunca mostra um pulo que não dá para dar.
enum TrailPreview: GamePreviewScene {
    static let steps = [
        GameStep(caption: "Ande e pule os obstáculos!", duration: 2.9, still: 1.9),
        GameStep(caption: "Segure o pulo para ir mais longe!", duration: 3.1, still: 0.75),
        GameStep(caption: "Atravesse a lagoa pelas folhas!", duration: 3.2, still: 1.1),
        GameStep(caption: "Chegue à flor gigante!", duration: 3, still: 1.6),
    ]

    struct Frame {
        let run: TrailRun
        let camera: TrailCamera
        let input: TrailInput
    }

    /// Quando o dedo aperta o pulo, e por quanto tempo segura.
    static let jumps = [0.2, 1.5, 3.4, 4.6, 6.6, 7.4, 8.4]
    static let hold = 0.5
    private static let framesPerSecond = 60.0
    /// O que aparece da fase, em unidades dela.
    private static let view = CGSize(width: 560, height: 350)

    /// Do começo até a margem da primeira lagoa; depois, a chegada.
    static let frames: [Frame] =
        record(from: 200, for: start(of: 3), jumps: jumps) + record(from: 3_240, for: steps[3].duration, jumps: [])

    private static func record(from x: Double, for duration: TimeInterval, jumps: [Double]) -> [Frame] {
        var run = TrailRun(difficulty: .breeze, startingAt: x)
        var camera = TrailCamera()
        camera.follow(run, width: view.width, height: view.height)
        let stepsPerFrame = Int(1 / framesPerSecond / TrailRun.step)
        return (0..<Int((duration * framesPerSecond).rounded())).map { frame in
            let time = Double(frame) / framesPerSecond
            let input = TrailInput(direction: 1, jump: jumps.contains { time >= $0 && time < $0 + hold })
            for _ in 0..<stepsPerFrame { run.advance(input) }
            camera.follow(run, width: view.width, height: view.height, dt: 1 / framesPerSecond)
            return Frame(run: run, camera: camera, input: run.isFinished ? TrailInput() : input)
        }
    }

    static func frame(at time: TimeInterval) -> Frame {
        frames[min(frames.count - 1, max(0, Int(time * framesPerSecond)))]
    }

    static func draw(_ brush: PreviewBrush, at time: TimeInterval) {
        let frame = frame(at: time)
        // Cobre a tela toda, não só o palco: sobra céu e terra para os lados.
        let visible = brush.context.clipBoundingRect
        let area = visible.isEmpty || visible.isInfinite ? CGRect(origin: .zero, size: PreviewBrush.stage) : visible
        let zoom = PreviewBrush.stage.width / view.width
        var layer = brush.context
        layer.translateBy(x: area.minX, y: area.minY)
        let camera = frame.camera.shifted(
            x: (view.width - area.width / zoom) * 0.4, y: (view.height - area.height / zoom) * 0.62
        )
        TrailScene(run: frame.run, look: .standard, camera: camera).draw(in: layer, size: area.size, zoom: zoom)
        let scale: CGFloat = 0.2
        layer.scaleBy(x: scale, y: scale)
        let controls = TrailControls(size: CGSize(width: area.width / scale, height: min(519, area.height / scale)))
        layer.translateBy(x: 0, y: area.height / scale - min(519, area.height / scale))
        TrailControlsDrawing.draw(controls, input: frame.input, in: layer)
    }
}

/// Sapinho pulando um vale.
struct TrailEmblem: View {
    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 100, y: side / 100)
            let tile = Path(roundedRect: CGRect(x: 3, y: 3, width: 94, height: 94), cornerRadius: 26)
            context.drawLayer { layer in
                layer.clip(to: tile)
                layer.fill(tile, with: .linearGradient(
                    Gradient(colors: [Palette.creamDeep, Palette.sun]), startPoint: .zero, endPoint: CGPoint(x: 0, y: 100)
                ))
                for x in [-12.0, 68] {
                    layer.fill(Path(roundedRect: CGRect(x: x, y: 68, width: 44, height: 50), cornerRadius: 8), with: .color(Palette.wood))
                    layer.fill(Path(roundedRect: CGRect(x: x, y: 66, width: 44, height: 13), cornerRadius: 6), with: .color(Palette.leafDark))
                    layer.fill(Path(roundedRect: CGRect(x: x, y: 66, width: 44, height: 6), cornerRadius: 3), with: .color(Palette.padBase))
                }
                layer.translateBy(x: 52, y: 62)
                layer.scaleBy(x: 0.62, y: 0.62)
                FrogSideDrawing.draw(look: .standard, pose: .rising, isSurprised: false, isBlinking: false, in: layer)
            }
            context.stroke(tile, with: .color(Palette.padRim), lineWidth: 5)
        }
        .accessibilityHidden(true)
    }
}
