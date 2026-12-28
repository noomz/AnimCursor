import CoreGraphics

/// One character's body on the desk, towed by a target like a toy on a string.
///
/// Distances are in desk units: a character is about 110 units tall at any size setting,
/// `y` points down, and `(x, y)` is where the feet stand.
public struct Walker: Sendable {
    /// How far each held mood has blended in, from 0 to 1, so moods melt into each other.
    public struct Blend: Sendable {
        public var drag = 0.0, knead = 0.0, wave = 0.0, sleep = 0.0, dizzy = 0.0
        /// Washing the face, after standing still for a while.
        public var wash = 0.0
    }

    public internal(set) var x: Double
    public internal(set) var y: Double
    /// 0 faces right. A quarter turn faces the viewer.
    public private(set) var yaw = 0.8
    public private(set) var turnRate = 0.0
    public private(set) var headYaw = 0.0
    public private(set) var headPitch = 0.0
    /// Where the gaze is: yaw like the body's, then pitch. Only means something while `attention` is above 0.
    public private(set) var aim = SIMD2<Double>.zero
    /// 0 has nothing to look at, 1 has its eyes on it.
    public private(set) var attention = 0.0
    /// Steps taken. One unit is a full cycle of the legs.
    public private(set) var phase = 0.0
    /// 0 stands still, 1 is a full stride.
    public private(set) var stride = 0.0
    public private(set) var speed = 0.0
    public private(set) var blend = Blend()
    public private(set) var time: Double
    public private(set) var beat = 0.0
    public private(set) var blink = 0.0
    /// 0 to 1 and back while a paw reaches out.
    public var reach: Double { pat.map { sin(.pi * $0) } ?? 0 }

    /// How far in front of the screen a gaze seems to be. A gaze overhead then turns the face to the viewer, not away.
    private static let gazeDepth = 60.0
    /// Height of the eyes above the feet.
    private static let eyeLevel = 78.0
    /// How far to one side a gaze must be before a standing body turns to that side.
    private static let sideStep = 40.0

    /// Length of the string.
    let rope: Double
    var batCooldown = 0.0
    var swatIn: Double?
    private var pat: Double?
    private var stillFor = 0.0
    private var hadGaze = false
    private var nextBlink: Double

    public init(x: Double, y: Double, rope: Double = 92) {
        self.x = x
        self.y = y
        self.rope = rope
        time = .random(in: 0..<9)
        nextBlink = time + 2
    }

    public var isPatting: Bool { pat != nil }

    public mutating func startPat() { pat = 0 }

    /// - Parameters:
    ///   - gesture: a mood to hold, or nil to walk.
    ///   - gaze: a point to keep looking at, or nil to watch the target.
    ///   - avoiding: points the body may not cover, such as the click point.
    ///   - neighbor: feet of someone to keep elbow room from.
    mutating func step(toward target: CGPoint, gaze: CGPoint? = nil, avoiding: [CGPoint], neighbor: CGPoint? = nil, gesture: Mood?, bounds: CGRect, dt: Double) {
        time += dt
        beat += dt * 9
        func ease(_ value: inout Double, _ on: Bool, _ rate: Double) { value += ((on ? 1 : 0) - value) * min(1, dt * rate) }
        ease(&blend.drag, gesture == .drag, 11)
        ease(&blend.knead, gesture == .scroll, 11)
        ease(&blend.wave, gesture == .wave, 11)
        ease(&blend.dizzy, gesture == .dizzy, 11)
        ease(&blend.sleep, gesture == .sleep, 4)

        let dx = target.x - x
        let dy = target.y - (y - mix(34, 14, blend.drag))
        let isRooted = gesture == .sleep || gesture == .dizzy || gesture == .wave
        let rules = Rules(target: isRooted ? nil : target, rope: mix(rope, 66, blend.drag), lift: mix(34, 14, blend.drag),
                          avoiding: gesture == .drag ? [] : avoiding, neighbor: neighbor, bounds: bounds, prefersLeft: cos(yaw) > 0)
        move(to: rules.spot(from: CGPoint(x: x, y: y)), dt: dt)
        turn(dx: dx, dy: dy, gaze: gaze, gesture: gesture, dt: dt)
        attend(to: gaze, dt: dt)
        // A wash starts after a short rest and comes back now and then. It closes the eyes, so it waits for a gaze to end.
        let rest = stillFor - 5
        ease(&blend.wash, gesture == nil && gaze == nil && pat == nil && rest > 0 && rest.truncatingRemainder(dividingBy: 14) < 4, 5)

        if let p = pat { pat = p + dt / 0.42 > 1 ? nil : p + dt / 0.42 }
        let sinceBlink = time - nextBlink
        blink = (0..<0.16).contains(sinceBlink) ? sin(sinceBlink / 0.16 * .pi) : 0
        if sinceBlink > 0.16 { nextBlink = time + .random(in: 2..<5) }
    }

    private mutating func move(to spot: CGPoint, dt: Double) {
        let from = CGPoint(x: x, y: y)
        if hypot(spot.x - x, spot.y - y) < 0.5 {
            (x, y) = (spot.x, spot.y)
        } else {
            let ease = min(1, dt * mix(9, 22, blend.drag))
            x += (spot.x - x) * ease
            y += (spot.y - y) * ease
        }
        let moved = hypot(x - from.x, y - from.y)
        speed = moved / dt
        stride += (min(speed / 130, 1) * (1 - blend.drag) - stride) * min(1, dt * 10)
        phase += moved / 74
        stillFor = speed > 12 ? 0 : stillFor + dt
    }

    private mutating func turn(dx: Double, dy: Double, gaze: CGPoint?, gesture: Mood?, dt: Double) {
        let toTarget = atan2(dy * 1.25, dx)
        var goal = toTarget
        if gesture == .wave {
            goal = 1.25
        } else if stillFor > 0.5, gesture != .drag {
            // Straight above or below, the gaze has no side, so the body keeps the one it has.
            let side = gaze.map { $0.x - x }.flatMap { abs($0) > Self.sideStep ? $0 : nil } ?? cos(yaw)
            goal = side >= 0 ? 0.75 : .pi - 0.75
        }
        var error = wrapped(goal - yaw)
        // Left to right and back again swings past the viewer, so the face stays in sight.
        // Someone already facing away takes the short way, or the two rules would chase each other.
        if abs(error) > 2, sin(yaw) > -0.6, sin(yaw + error / 2) < 0 { error -= (error > 0 ? 1 : -1) * 2 * .pi }
        turnRate += (error * 60 - turnRate * 13) * dt
        yaw += turnRate * dt
        guard gaze == nil else { return }
        // Watches the target, then after a while looks up at the viewer.
        let interest = stillFor > 2.5 ? 1.35 : toTarget
        let look = min(max(wrapped(interest - yaw), -0.85), 0.85) * (1 - blend.wave)
        headYaw += (look - headYaw) * min(1, dt * (stillFor > 2.5 ? 4 : 12))
        headPitch += (min(max(-dy / 420, -0.25), 0.3) - headPitch) * min(1, dt * 8)
    }

    /// The head turns half of the way to the gaze and the eyes do the rest, so the face stays in sight.
    private mutating func attend(to gaze: CGPoint?, dt: Double) {
        let isNew = !hadGaze
        hadGaze = gaze != nil
        attention += ((gaze == nil ? 0 : 1) - attention) * min(1, dt * 14)
        guard let gaze else {
            if attention < 0.001 { attention = 0 }
            return
        }
        let dx = gaze.x - x, up = y - Self.eyeLevel - gaze.y
        let goal = SIMD2(atan2(Self.gazeDepth, dx), atan2(up, hypot(dx, Self.gazeDepth)))
        aim = isNew ? goal : aim + (goal - aim) * min(1, dt * 20)
        let look = min(max(0.55 * wrapped(aim.x - yaw), -0.85), 0.85)
        headYaw += (look - headYaw) * min(1, dt * 12)
        headPitch += (min(max(aim.y, -0.25), 0.3) - headPitch) * min(1, dt * 8)
    }
}

/// Where a character may stand.
///
/// Each rule moves a point as little as it needs to. Applying them in turn until nothing changes gives
/// one spot that satisfies all of them, and a character that already stands on such a spot stays put.
/// Pushing the body from every rule at once would make it shake when the rules disagree.
struct Rules {
    /// Half-size of the area around the body that must stay clear of the click point.
    static let clearance = CGSize(width: 78, height: 84)
    static let elbowRoom = 135.0

    /// Stay within `rope` of this. Nil when nothing pulls.
    var target: CGPoint?
    var rope: Double
    /// Height above the feet where the rope is tied.
    var lift: Double
    var avoiding: [CGPoint]
    var neighbor: CGPoint?
    var bounds: CGRect
    /// Which way to step off a point that is dead center.
    var prefersLeft: Bool

    func spot(from start: CGPoint) -> CGPoint {
        var spot = start
        for _ in 0..<40 {
            let before = spot
            follow(&spot)
            makeElbowRoom(&spot)
            for point in avoiding { uncover(point, &spot) }
            spot.x = min(max(spot.x, room.minX), room.maxX)
            spot.y = min(max(spot.y, room.minY), room.maxY)
            if hypot(spot.x - before.x, spot.y - before.y) < 0.01 { return spot }
        }
        // In a tight corner no spot may be perfect. Not covering anything matters most, then standing still.
        return avoiding.contains { covers($0, from: start) } ? spot : start
    }

    private var room: CGRect {
        CGRect(x: bounds.minX + 50, y: bounds.minY + 100, width: bounds.width - 100, height: bounds.height - 104)
    }

    private func follow(_ spot: inout CGPoint) {
        guard let target else { return }
        let dx = target.x - spot.x, dy = target.y - (spot.y - lift), distance = hypot(dx, dy)
        guard distance > rope else { return }
        spot.x += dx / distance * (distance - rope)
        spot.y += dy / distance * (distance - rope)
    }

    /// Bodies are wider than they are deep, so less room is needed above and below.
    private func makeElbowRoom(_ spot: inout CGPoint) {
        guard let neighbor else { return }
        let dx = spot.x - neighbor.x, dy = (spot.y - neighbor.y) * 1.8, gap = hypot(dx, dy)
        guard gap < Self.elbowRoom - 0.5 else { return }
        let away = gap > 0 ? CGVector(dx: dx / gap, dy: dy / gap) : CGVector(dx: prefersLeft ? -1 : 1, dy: 0)
        spot.x = neighbor.x + away.dx * Self.elbowRoom
        spot.y = neighbor.y + away.dy * Self.elbowRoom / 1.8
    }

    private func offset(_ point: CGPoint, from spot: CGPoint) -> CGVector {
        CGVector(dx: (point.x - spot.x) / Self.clearance.width, dy: (point.y - (spot.y - 58)) / Self.clearance.height)
    }

    private func covers(_ point: CGPoint, from spot: CGPoint) -> Bool {
        let e = offset(point, from: spot)
        return hypot(e.dx, e.dy) < 0.995
    }

    /// Steps sideways, to the other side when there is no room.
    private func uncover(_ point: CGPoint, _ spot: inout CGPoint) {
        guard covers(point, from: spot) else { return }
        let e = offset(point, from: spot)
        let step = sqrt(1 - e.dy * e.dy) * Self.clearance.width
        let goesLeft = e.dx == 0 ? prefersLeft : e.dx > 0
        let left = point.x - step, right = point.x + step
        spot.x = goesLeft && left >= room.minX || right > room.maxX ? left : right
    }
}

func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

/// The same angle between -pi and pi.
func wrapped(_ angle: Double) -> Double { angle - 2 * .pi * (angle / (2 * .pi)).rounded() }
