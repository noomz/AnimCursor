import simd

public enum Eyes: Int32, Sendable { case open, happy, sleep, squeeze, swirl }

/// The built-in body plans.
public enum Shape: Sendable { case cat, dog, cloud, star }

/// Everything the renderer needs to draw one frame of a built-in character.
/// Lengths are in body units: x forward, y up, z to the character's left. A cat is about 1.5 tall.
public struct Pose: Sendable {
    public var yaw = 0.0
    public var bank = 0.0
    public var squash = 1.0
    /// How far the body sinks toward the ground. Negative floats.
    public var low = 0.0
    /// Rears up around the hind feet.
    public var pitch = 0.0
    public var blink = 0.0
    public var spin = 0.0
    public var eyes = Eyes.open
    /// Head yaw, pitch and roll.
    public var look = SIMD3<Double>.zero
    /// Head offset, forward and up.
    public var nod = SIMD2<Double>.zero
    /// Where the pupils sit in the eyes, toward z and up, from -1 to 1.
    public var glance = SIMD2<Double>.zero
    /// Front left, front right, back left, back right. Clouds and stars use the first two as hands.
    public var feet: [SIMD3<Double>] = []
    public var tail: [SIMD3<Double>] = []

    public init(_ walker: Walker, shape: Shape) {
        yaw = walker.yaw
        blink = walker.blink
        spin = walker.time * 1.6
        let b = walker.blend
        eyes = b.sleep > 0.5 ? .sleep : b.dizzy > 0.4 ? .swirl : b.drag > 0.5 ? .squeeze : b.knead > 0.5 || b.wave > 0.5 || (shape == .cat && b.wash > 0.5) ? .happy : .open
        switch shape {
        case .cat, .dog: poseLegs(walker, shape)
        case .cloud, .star: poseFloating(walker, shape)
        }
        // Whatever the face does not cover is left to the eyes. Flat bodies cannot nod.
        let isFlat = shape == .cloud || shape == .star
        let left = SIMD2(wrapped(walker.aim.x - yaw - (isFlat ? 0 : look.x)), walker.aim.y - (isFlat ? 0 : look.y))
        glance = walker.attention * simd_clamp(left / 0.5, .init(repeating: -1), .init(repeating: 1))
    }

    private mutating func poseLegs(_ w: Walker, _ shape: Shape) {
        let leap = w.leap ?? 0, air = sin(.pi * leap)
        let b = w.blend, t = w.time, step = w.phase * 2 * .pi, awake = 1 - b.sleep
        // Only cats wash. The paw goes between the mouth and the ear.
        let wash = shape == .cat ? b.wash : 0, wipe = 0.5 - 0.5 * cos(t * 4.5)
        low = 0.10 * b.drag + 0.03 * b.knead + 0.25 * b.sleep
        pitch = 0.62 * b.wave + 0.16 * b.knead - 0.05 * b.drag + 0.30 * wash + 0.30 * sin(2 * .pi * leap)
        nod = [0.09 * b.sleep + 0.03 * b.drag, -0.15 * b.sleep - 0.05 * b.drag]
        nod += SIMD2(-0.04, -0.14) * wash
        bank = min(max(-w.turnRate * 0.03, -0.12), 0.12) + 0.07 * b.dizzy * sin(t * 5)
        let breath = mix(0.008 * sin(t * 2.4) * (1 - w.stride), 0.022 * sin(t * 1.6), b.sleep)
        squash = 1 + 0.03 * w.reach + 0.02 * w.stride * cos(step * 2) + breath + 0.018 * b.knead * cos(w.beat * 2) + 0.05 * air - 0.10 * w.thump
        look = [
            mix(w.headYaw, 0.25 * sin(t * 5), b.dizzy) * awake,
            w.headPitch * awake + 0.03 * w.stride * sin(step * 2) - 0.5 * b.wave - 0.10 * b.knead - 0.10 * b.sleep + 0.14 * b.dizzy * cos(t * 5),
            0.05 * sin(t * 0.9) * awake + 0.16 * b.sleep + 0.10 * b.wave * sin(t * 6.5),
        ]
        look = simd_mix(look, [0.10 * wipe, -0.34 + 0.30 * wipe + 0.05 * sin(t * 14), 0.06 + 0.22 * wipe], .init(repeating: wash))

        for i in 0..<4 {
            let isFront = i < 2, side = i % 2 == 0 ? 1.0 : -1.0
            let a = step + (i == 0 || i == 3 ? 0 : .pi)
            var foot = SIMD3(
                (isFront ? 0.17 : -0.38) + 0.17 * w.stride * cos(a),
                0.10 + 0.13 * w.stride * max(0, -sin(a)),
                side * 0.155
            )
            if i == 0 { foot = simd_mix(foot, [0.64, 0.46, 0.17], .init(repeating: w.reach)) }
            func ease(_ goal: SIMD3<Double>, _ amount: Double) { foot = simd_mix(foot, goal, .init(repeating: amount)) }
            if isFront {
                ease([0.80, 0.20, side * 0.10], b.drag)
                ease([0.34, 0.10 + 0.17 * max(0, side * sin(w.beat)), side * 0.13], b.knead)
                ease([0.30, 0.09, side * 0.12], b.sleep)
            } else {
                ease([-0.62 + 0.05 * sin(t * 9 + side), 0.10, side * 0.19], b.drag)
                ease([-0.20, 0.10, side * 0.21], b.knead * 0.8)
                ease([-0.26, 0.09, side * 0.20], b.sleep)
            }
            foot.z *= 1 + 0.45 * b.dizzy
            // The body rears and sinks, but planted feet stay on the ground.
            let dx = foot.x + 0.38, dy = foot.y - 0.10, c = cos(pitch), s = sin(pitch)
            foot.x = dx * c + dy * s - 0.38
            foot.y = -dx * s + dy * c + 0.10 + low
            // Legs stretch out in the air.
            ease(isFront ? [0.44, 0.22, side * 0.15] : [-0.64, 0.22, side * 0.16], air)
            if i == 0 { ease([0.55, 0.70 + 0.04 * cos(t * 13), 0.49 + 0.06 * sin(t * 13)], b.wave) }
            if i == 1 { ease([0.24, 0.24, -0.12], b.wave) }
            if i == 0 { ease(simd_mix([0.82, 0.62, 0.16], [0.70, 0.88, 0.52], .init(repeating: wipe)), wash) }
            feet.append(foot)
        }

        let isDog = shape == .dog, wag = isDog ? 9.5 : 2.1, segment = isDog ? 0.052 : 0.074
        let sway = ((isDog ? 0.8 : 0.55) * sin(t * wag) * (1 - 0.4 * w.stride) - w.turnRate * 0.5) * awake
        var joint = SIMD3(-0.50, 0.50, 0.0), up = mix(mix(0.55, -0.75, b.sleep), 0.60, b.wave), side = 0.0
        for i in 0..<10 {
            tail.append(joint)
            side += (sway * 0.14 + 0.045 * awake * sin(t * wag - Double(i) * 0.32)) * (1 - b.wave) + 0.34 * b.sleep
            up += mix(0.135, 0.085, b.sleep) * (1 - b.wave)
            joint += segment * SIMD3(-cos(up) * cos(side), sin(up), sin(side) * 0.95 * mix(1, cos(up), b.sleep))
        }
    }

    private mutating func poseFloating(_ w: Walker, _ shape: Shape) {
        let b = w.blend, t = w.time
        // Flat bodies would vanish edge-on, so they glance toward the target and keep facing the viewer.
        yaw = .pi / 2 + 0.75 * sin(w.yaw - .pi / 2 + w.headYaw * 0.5 * (1 - b.wave))
        low = -mix(0.17 + 0.045 * sin(t * 2.2), -0.02, b.sleep) - 0.12 * b.knead * abs(sin(w.beat * 0.5))
        pitch = -0.16 * w.stride - 0.28 * b.drag + 0.12 * b.wave - 0.10 * b.sleep
        bank = min(max(-w.turnRate * 0.05, -0.2), 0.2) + 0.16 * b.dizzy * sin(t * 5) + 0.10 * b.wave * sin(t * 6.5)
        squash = 1 + 0.02 * sin(t * 2.2 + 1) + 0.05 * w.reach + 0.07 * b.knead * cos(w.beat) + mix(0, -0.07 + 0.02 * sin(t * 1.6), b.sleep) - 0.04 * w.stride
            + 0.06 * sin(.pi * (w.leap ?? 0)) - 0.10 * w.thump
        for side in [1.0, -1.0] {
            var hand: SIMD3<Double> = shape == .cloud ? [0.16, 0.42, side * 0.60] : [0.0, 0.70, side * 0.30]
            func ease(_ goal: SIMD3<Double>, _ amount: Double) { hand = simd_mix(hand, goal, .init(repeating: amount)) }
            if side > 0 { ease([0.80, 0.55, 0.22], w.reach) }
            ease([0.74, 0.46, side * 0.20], b.drag)
            ease([0.46, 0.34 + 0.20 * max(0, side * sin(w.beat)), side * 0.24], b.knead)
            if side > 0 { ease([0.18, 1.02 + 0.05 * cos(t * 13), 0.84 + 0.10 * sin(t * 13)], b.wave) }
            feet.append(hand)
        }
        feet += [.zero, .zero]
        tail = Array(repeating: .zero, count: 10)
    }
}
