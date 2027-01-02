import Foundation
import CoreGraphics

/// Setas à esquerda e pulo à direita, em pontos da tela.
///
/// O desenho tem tamanho de polegar, igual no iPhone e no iPad; a área que aceita o
/// toque é a metade inteira da tela, para o dedo poder escorregar sem olhar.
struct TrailControls: Equatable {
    struct Button: Equatable {
        let center: CGPoint
        let radius: CGFloat
    }

    /// Um dedo na tela: onde encostou e onde está agora.
    struct Touch: Equatable {
        let start: CGPoint
        var current: CGPoint
    }

    let left: Button
    let right: Button
    let jump: Button
    private let middle: CGFloat

    /// `leading` e `trailing`: margens do recorte da tela.
    init(size: CGSize, leading: CGFloat = 0, trailing: CGFloat = 0) {
        // No iPad a mão segura mais perto do meio da lateral, então os botões sobem.
        let base = size.height - (size.height < 520 ? 26 : 84)
        left = Button(center: CGPoint(x: leading + 54, y: base - 44), radius: 38)
        right = Button(center: CGPoint(x: leading + 146, y: base - 44), radius: 38)
        jump = Button(center: CGPoint(x: size.width - trailing - 66, y: base - 52), radius: 50)
        middle = size.width * 0.45
    }

    /// O lado em que o dedo encostou decide o que ele faz até sair da tela.
    func input(from touches: [Touch]) -> TrailInput {
        var input = TrailInput()
        for touch in touches {
            if touch.start.x > middle {
                input.jump = true
            } else {
                input.direction = touch.current.x < (left.center.x + right.center.x) / 2 ? -1 : 1
            }
        }
        return input
    }
}
