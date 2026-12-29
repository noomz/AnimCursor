import CoreGraphics

/// Everyone on the desk: the character, maybe a friend, maybe a ball of yarn.
public struct Scene: Sendable {
    /// Seconds of play before the yarn is put away.
    static let playTime = 120.0

    public private(set) var lead: Walker
    public private(set) var friend: Walker?
    public private(set) var yarn: Yarn?
    private var lastPointer: CGPoint?

    public init(pointer: CGPoint) {
        lead = Walker(x: pointer.x - 80, y: pointer.y + 34)
    }

    public var hasFriend: Bool {
        get { friend != nil }
        set {
            guard newValue != hasFriend else { return }
            friend = newValue ? Walker(x: lead.x - 130, y: lead.y + 10, rope: 170) : nil
        }
    }

    public mutating func throwYarn(in bounds: CGRect) {
        let fromLeft = lead.x > bounds.midX
        yarn = Yarn(x: fromLeft ? lead.x - 240 : lead.x + 240, y: lead.y + 30,
                    velocity: CGVector(dx: fromLeft ? -260 : 260, dy: 60))
    }

    public mutating func putYarnAway() { yarn = nil }

    /// Keeps everyone in place on screen when the size setting changes.
    public mutating func rescale(by factor: Double) {
        lead.x *= factor
        lead.y *= factor
        friend?.x *= factor
        friend?.y *= factor
        lead.cancelJump()
        friend?.cancelJump()
        yarn = nil
        lastPointer = nil
    }

    /// `gaze` is something to look at other than the pointer. Yarn and every held mood come first.
    /// `text` is the line someone types on. Whoever covers it jumps away.
    public mutating func update(pointer: CGPoint, gaze: CGPoint? = nil, text: CGRect? = nil, clicked: Bool, gesture: Mood?, bounds: CGRect, dt: Double) {
        guard dt > 0 else { return }
        if clicked { lead.startPat() }

        if var ball = yarn {
            if let lastPointer, hypot(pointer.x - ball.center.x, pointer.y - ball.center.y) < Yarn.radius + 14 {
                ball.bump(by: CGVector(dx: (pointer.x - lastPointer.x) / dt, dy: (pointer.y - lastPointer.y) / dt))
            }
            ball.step(bounds: bounds, dt: dt)
            yarn = ball.age > Self.playTime ? nil : ball
        }
        let hasMoved = lastPointer.map { hypot(pointer.x - $0.x, pointer.y - $0.y) > 0.5 } ?? true
        lastPointer = pointer

        let isPlaying = yarn != nil && (gesture == nil || gesture == .press || gesture == .sleep)
        let mood = isPlaying ? nil : gesture
        let gaze = isPlaying || (gesture != nil && gesture != .press) ? nil : gaze
        let text = isPlaying ? nil : text, isCalled = isPlaying || hasMoved
        let avoiding = [pointer] + (yarn.map { [CGPoint(x: $0.x, y: $0.y - Yarn.radius)] } ?? [])

        if isPlaying { Self.play(&lead, &yarn!, dt) }
        let leadTarget = isPlaying ? CGPoint(x: yarn!.x, y: yarn!.y - 30) : pointer
        lead.step(toward: leadTarget, gaze: gaze, avoiding: avoiding, text: text, isCalled: isCalled, gesture: mood, bounds: bounds, dt: dt)

        guard var pal = friend else { return }
        if isPlaying { Self.play(&pal, &yarn!, dt) }
        let heel = CGPoint(x: lead.x, y: lead.y - 34)
        // Only one of them can hold on to the pointer.
        pal.step(toward: isPlaying ? leadTarget : heel, gaze: gaze, avoiding: avoiding, text: text, isCalled: isCalled, neighbor: CGPoint(x: lead.x, y: lead.y),
                 gesture: mood == .drag ? nil : mood, bounds: bounds, dt: dt)
        friend = pal
    }

    /// Reaches for a nearby ball, and sends it off when the paw lands.
    private static func play(_ walker: inout Walker, _ ball: inout Yarn, _ dt: Double) {
        let dx = ball.x - walker.x, dy = ball.y - walker.y
        walker.batCooldown -= dt
        if hypot(dx, dy * 1.4) < 112, walker.batCooldown < 0, ball.z < 40 {
            walker.startPat()
            walker.batCooldown = .random(in: 0.9..<2.2)
            walker.swatIn = 0.16
        }
        if let wait = walker.swatIn {
            walker.swatIn = wait > dt ? wait - dt : nil
            if wait <= dt { ball.hit(angle: atan2(dy, dx) + .random(in: -0.75..<0.75), power: .random(in: 260..<520)) }
        }
    }
}
