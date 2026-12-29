import AnimCursorCore
import AnimCursorToys
import AppKit

/// Anyone who can be on stage: a built-in toy, or sprites the user added.
enum Actor {
    case toy(Toy)
    case sprite(SpriteCharacter)
}

/// Puts a walker on screen.
@MainActor
protocol Performer: AnyObject {
    var layer: CALayer { get }
    /// Whether it walks on paws, and so can leave prints.
    var hasPaws: Bool { get }
    /// `feet` is in the coordinates of the parent layer. `unit` is the size of one desk unit in points.
    /// Position always updates. Artwork only updates when `redraw` is true.
    func perform(_ walker: Walker, mood: Mood, feet: CGPoint, unit: Double, look: Look, scale: Double, redraw: Bool)
}

@MainActor
final class ToyPerformer: Performer {
    private let toy: Toy
    private let renderer: ToyRenderer
    private let metal: CAMetalLayer
    var layer: CALayer { metal }
    var hasPaws: Bool { toy.shape == .cat || toy.shape == .dog }

    init(_ toy: Toy, renderer: ToyRenderer) {
        self.toy = toy
        self.renderer = renderer
        metal = renderer.makeLayer()
    }

    func perform(_ walker: Walker, mood: Mood, feet: CGPoint, unit: Double, look: Look, scale: Double, redraw: Bool) {
        metal.fit(side: ToyRenderer.boxSide * unit, scale: scale)
        metal.position = CGPoint(x: feet.x, y: feet.y + ToyRenderer.centerLift * unit).snapped(to: scale)
        if redraw { renderer.draw(toy, Pose(walker, shape: toy.shape), look, on: metal) }
    }
}

@MainActor
final class SpritePerformer: Performer {
    /// Height of a sprite in desk units, to match the toys.
    private static let height = 118.0

    private let character: SpriteCharacter
    /// Stands on the feet. Carries the hop and the direction.
    private let puppet = CALayer()
    /// Centered in the puppet. Carries the artwork and any flourish.
    private let sprite = CALayer()
    var layer: CALayer { puppet }
    var hasPaws: Bool { false }

    private var mood = Mood.idle
    private var clock = 0.0
    private var lastTime: Double?
    private var facesRight = true
    /// Seconds into a hop. The artwork turns around at the top.
    private var hop: Double?

    init(_ character: SpriteCharacter) {
        self.character = character
        puppet.anchorPoint = CGPoint(x: 0.5, y: 0)
        sprite.minificationFilter = .trilinear
        puppet.addSublayer(sprite)
    }

    func perform(_ walker: Walker, mood: Mood, feet: CGPoint, unit: Double, look: Look, scale: Double, redraw: Bool) {
        let dt = lastTime.map { walker.time - $0 } ?? 0
        lastTime = walker.time
        if mood != self.mood || (mood == .press && walker.reach == 0) {
            self.mood = mood
            clock = 0
        }
        clock += dt * (mood == .walk ? min(max(walker.speed / 220, 0.7), 2) : 1)

        let sheet = character.sheet(for: mood)
        let fit = Self.height * unit / max(sheet.cell.width, sheet.cell.height)
        let size = CGSize(width: sheet.cell.width * fit, height: sheet.cell.height * fit)
        let flourish = character.flourish(for: mood, time: clock)
        let lift = turnAround(walker, sheet, dt)

        puppet.bounds.size = size
        puppet.position = CGPoint(x: feet.x, y: feet.y + lift * Self.height * unit)
        puppet.setAffineTransform(CGAffineTransform(scaleX: facesRight ? 1 : -1, y: 1))
        sprite.bounds.size = size
        sprite.position = CGPoint(x: size.width / 2, y: size.height * (0.5 + flourish.lift))
        sprite.setAffineTransform(CGAffineTransform(rotationAngle: flourish.rotation).scaledBy(x: flourish.scaleX, y: flourish.scaleY))
        if (sprite.contents as! CGImage?) !== sheet.image { sprite.contents = sheet.image }
        sprite.contentsRect = sheet.contentsRect(sheet.cell(at: clock, looping: mood != .press, yaw: walker.yaw))
    }

    /// Flat art cannot turn, so it hops and lands facing the other way.
    private func turnAround(_ walker: Walker, _ sheet: SpriteSheet, _ dt: Double) -> Double {
        guard character.pack.flips, sheet.directions == 1 else {
            facesRight = true
            return 0
        }
        let heading = cos(walker.yaw)
        if hop == nil, abs(heading) > 0.25, (heading > 0) != facesRight { hop = 0 }
        guard let t = hop else { return 0 }
        let next = t + dt / 0.22
        if t < 0.5, next >= 0.5 { facesRight.toggle() }
        hop = next < 1 ? next : nil
        return 0.16 * sin(.pi * min(next, 1))
    }
}

/// Little drawings over a character's head: Zs while asleep, stars while dizzy.
@MainActor
final class Doodles {
    let layer = CALayer()
    private let letters: [CATextLayer]
    private let stars: [CAShapeLayer]

    init() {
        letters = (0..<3).map { _ in
            let text = CATextLayer()
            text.string = NSAttributedString(string: "z", attributes: [
                .font: NSFont.systemFont(ofSize: 24, weight: .heavy).rounded,
                .foregroundColor: NSColor.white, .strokeColor: NSColor(red: 0.09, green: 0.20, blue: 0.29, alpha: 1), .strokeWidth: -6,
            ])
            text.bounds.size = CGSize(width: 24, height: 32)
            return text
        }
        stars = (0..<4).map { _ in
            let star = CAShapeLayer(), path = CGMutablePath()
            for i in 0..<10 {
                let a = Double(i) * .pi / 5 + .pi / 2, r = i % 2 == 0 ? 6.5 : 3.25
                let point = CGPoint(x: r * cos(a), y: r * sin(a))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            star.path = path
            star.fillColor = CGColor(srgbRed: 1, green: 0.83, blue: 0.37, alpha: 1)
            star.strokeColor = CGColor(srgbRed: 0.48, green: 0.29, blue: 0.09, alpha: 1)
            star.lineWidth = 1.75
            star.lineJoin = .round
            return star
        }
        for sublayer in letters + stars { layer.addSublayer(sublayer) }
    }

    func update(_ walker: Walker, feet: CGPoint, unit: Double, scale: Double) {
        // They are rarely on screen, and moving layers that nobody sees still costs work on every frame.
        let isHidden = max(walker.blend.sleep, walker.blend.dizzy) < 0.01
        if layer.isHidden != isHidden { layer.isHidden = isHidden }
        guard !isHidden else { return }
        layer.position = feet
        for (i, text) in letters.enumerated() {
            let u = (walker.time * 0.38 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            text.opacity = Float(walker.blend.sleep * min(1, u * 5, (1 - u) * 3))
            text.contentsScale = scale * 2
            text.position = CGPoint(x: (46 + 26 * u + 5 * sin(u * 7)) * unit, y: (86 + 62 * u) * unit)
            text.setAffineTransform(CGAffineTransform(scaleX: (0.6 + 0.6 * u) * unit, y: (0.6 + 0.6 * u) * unit))
        }
        for (i, star) in stars.enumerated() {
            let a = walker.time * 4.4 + Double(i) * .pi / 2, size = (1 + 0.28 * sin(a)) * unit
            star.opacity = Float(walker.blend.dizzy)
            star.contentsScale = scale
            star.position = CGPoint(x: (cos(walker.yaw) * 22 + cos(a) * 46) * unit, y: (118 - sin(a) * 11) * unit)
            star.setAffineTransform(CGAffineTransform(rotationAngle: a * 0.4).scaledBy(x: size, y: size))
        }
    }
}

extension CAMetalLayer {
    /// Sizes the layer to whole pixels, so the artwork is never resampled.
    func fit(side: Double, scale: Double) {
        let pixels = (side * scale).rounded()
        guard drawableSize.width != pixels || contentsScale != scale else { return }
        contentsScale = scale
        drawableSize = CGSize(width: pixels, height: pixels)
        bounds.size = CGSize(width: pixels / scale, height: pixels / scale)
    }
}

extension CGPoint {
    func snapped(to scale: Double) -> CGPoint { CGPoint(x: (x * scale).rounded() / scale, y: (y * scale).rounded() / scale) }
}

private extension NSFont {
    var rounded: NSFont { fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: pointSize) } ?? self }
}
