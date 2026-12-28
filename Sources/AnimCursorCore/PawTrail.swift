import CoreGraphics

/// Decides where a walking character leaves its paw prints.
public struct PawTrail: Sendable {
    /// One print, in desk units. `angle` is the walking direction, with y pointing down.
    public struct Print: Sendable {
        public var position: CGPoint
        public var angle: Double
    }

    private var steps: Int?
    private var last = CGPoint.zero

    public init() {}

    /// A print for every half cycle of the legs, left and right in turn.
    public mutating func follow(_ walker: Walker) -> Print? {
        let step = Int(walker.phase * 2), here = CGPoint(x: walker.x, y: walker.y)
        guard step != steps else { return nil }
        let isFirst = steps == nil, dx = Double(here.x - last.x), dy = Double(here.y - last.y)
        steps = step
        last = here
        guard !isFirst, hypot(dx, dy) > 1 else { return nil }
        let angle = atan2(dy, dx), side = step % 2 == 0 ? 10.0 : -10.0
        // Well behind the body, or the character would hide the new print.
        let x = walker.x - cos(angle) * 58 - sin(angle) * side
        let y = walker.y - sin(angle) * 58 + cos(angle) * side
        return Print(position: CGPoint(x: x, y: y), angle: angle)
    }
}
