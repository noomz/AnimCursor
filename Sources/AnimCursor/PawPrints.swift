import AppKit

/// Paw prints that fade away. A few layers are used again and again.
@MainActor
final class PawPrints {
    let layer = CALayer()
    private let pool: [CAShapeLayer]
    private var next = 0

    init() {
        // A pad and four toes, in desk units. Drawn with the toes up, then turned to point right.
        let up = CGMutablePath()
        up.addEllipse(in: CGRect(x: -5.5, y: -8, width: 11, height: 9))
        for (x, y) in [(-8.0, 0.0), (-4.0, 4.5), (1.0, 4.5), (4.5, 0.0)] {
            up.addEllipse(in: CGRect(x: x, y: y, width: 3.8, height: 4.8))
        }
        var turn = CGAffineTransform(rotationAngle: -.pi / 2)
        let paw = up.copy(using: &turn)!
        pool = (0..<24).map { _ in
            let print = CAShapeLayer()
            print.path = paw
            print.fillColor = CGColor(srgbRed: 0.93, green: 0.45, blue: 0.58, alpha: 0.85)
            print.strokeColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            print.lineWidth = 1.6
            print.opacity = 0
            return print
        }
        for print in pool { layer.addSublayer(print) }
    }

    /// `point` is in the coordinates of the parent layer. `angle` is counterclockwise from the right.
    func stamp(at point: CGPoint, angle: Double, unit: Double, scale: Double) {
        let print = pool[next]
        next = (next + 1) % pool.count
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        print.position = point
        print.contentsScale = scale
        print.setAffineTransform(CGAffineTransform(rotationAngle: angle).scaledBy(x: unit, y: unit))
        CATransaction.commit()
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.35, 1]
        fade.duration = 1.1
        print.add(fade, forKey: "fade")
    }

    func clear() { pool.forEach { $0.removeAllAnimations() } }
}
