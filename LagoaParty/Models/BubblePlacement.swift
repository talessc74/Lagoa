import CoreGraphics

/// Onde está um sapo na tela: o alto da cabeça e a altura do desenho.
struct FrogAnchor: Equatable {
    var head: CGPoint
    var height: CGFloat
}

/// Lugar do balão: em cima do sapo ou, se não couber, embaixo.
struct BubblePlacement: Equatable {
    let center: CGPoint
    let isBelow: Bool

    /// Tamanho do balão conforme a altura da lagoa (iPhone menor, iPad maior).
    static func side(forHeight height: CGFloat) -> CGFloat { min(64, max(44, height * 0.1)) }

    init(anchor: FrogAnchor, bubble: CGSize, in size: CGSize, topInset: CGFloat) {
        let top = anchor.head.y - bubble.height
        isBelow = top < topInset
        let y = isBelow ? anchor.head.y + anchor.height + bubble.height / 2 : top + bubble.height / 2
        center = CGPoint(
            x: max(bubble.width / 2, min(anchor.head.x, size.width - bubble.width / 2)),
            y: max(bubble.height / 2, min(y, size.height - bubble.height / 2))
        )
    }
}
