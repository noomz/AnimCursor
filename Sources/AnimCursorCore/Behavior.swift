import CoreGraphics

public enum Mood: String, CaseIterable, Sendable {
    case idle, walk, press, wave, drag, scroll, sleep, dizzy
}

public struct PointerSample: Sendable {
    public var time: Double
    public var position: CGPoint
    /// The main button is held.
    public var isDown: Bool
    /// The main button went down since the previous sample.
    public var clicked: Bool
    /// The secondary button went down since the previous sample.
    public var rightClicked: Bool
    /// The wheel moved since the previous sample.
    public var scrolled: Bool
    /// A key went down since the previous sample.
    public var typed: Bool

    public init(time: Double, position: CGPoint, isDown: Bool = false, clicked: Bool = false, rightClicked: Bool = false,
                scrolled: Bool = false, typed: Bool = false) {
        self.time = time
        self.position = position
        self.isDown = isDown
        self.clicked = clicked
        self.rightClicked = rightClicked
        self.scrolled = scrolled
        self.typed = typed
    }
}

/// Reads what the hand is doing. Holds no clocks and touches no system API.
public struct Behavior: Sendable {
    public struct Timing: Sendable {
        public var press = 0.42
        public var wave = 1.9
        public var scroll = 0.6
        public var dizzy = 2.6
        public var typing = 2.0
        public var sleepAfter = 30.0
        public init() {}
    }

    /// Nil while the pointer only moves or rests. Never `idle` or `walk`: those depend on the character's own feet.
    public private(set) var gesture: Mood?
    /// Keys went down a moment ago. Not a mood: characters keep walking or standing, and only look elsewhere.
    public private(set) var isTyping = false
    /// Where the pointer was when the last key went down.
    public private(set) var typingPosition = CGPoint.zero

    private let timing: Timing
    private var previous: PointerSample?
    private var lastActivity = 0.0
    private var clickedAt = -Double.infinity
    private var clickPosition = CGPoint.zero
    private var wavedAt = -Double.infinity
    private var scrolledAt = -Double.infinity
    private var typedAt = -Double.infinity
    private var dizzyUntil = -Double.infinity
    private var shake = Shake()

    public init(timing: Timing = Timing()) { self.timing = timing }

    public mutating func update(_ sample: PointerSample) {
        defer { previous = sample }
        if sample.typed {
            typedAt = sample.time
            typingPosition = sample.position
        }
        isTyping = sample.time - typedAt < timing.typing
        guard let previous else {
            lastActivity = sample.time
            return
        }
        let dx = sample.position.x - previous.position.x
        let dy = sample.position.y - previous.position.y
        if dx != 0 || dy != 0 || sample.isDown || sample.clicked || sample.rightClicked || sample.scrolled || sample.typed {
            lastActivity = sample.time
        }
        if sample.scrolled { scrolledAt = sample.time }
        if sample.rightClicked { wavedAt = sample.time }
        if sample.clicked {
            clickedAt = sample.time
            clickPosition = sample.position
        }
        if shake.add(dx: dx, at: sample.time), !sample.isDown { dizzyUntil = sample.time + timing.dizzy }
        gesture = read(sample)
    }

    public mutating func forgetTyping() {
        typedAt = -.infinity
        isTyping = false
    }

    private func read(_ sample: PointerSample) -> Mood? {
        let sinceClick = sample.time - clickedAt
        let pulled = hypot(sample.position.x - clickPosition.x, sample.position.y - clickPosition.y) > 6
        if sample.isDown, pulled || sinceClick > timing.press { return .drag }
        if sample.time < dizzyUntil { return .dizzy }
        if sample.time - wavedAt < timing.wave { return .wave }
        if sinceClick < timing.press { return .press }
        if sample.time - scrolledAt < timing.scroll { return .scroll }
        if sample.time - lastActivity > timing.sleepAfter { return .sleep }
        return nil
    }
}

/// Spots quick side-to-side shaking: six long strokes within a second.
private struct Shake: Sendable {
    private var stroke = 0.0
    private var turns: [Double] = []

    mutating func add(dx: Double, at time: Double) -> Bool {
        guard dx != 0 else { return false }
        if (dx > 0) == (stroke > 0) || stroke == 0 {
            stroke += dx
            return false
        }
        if abs(stroke) > 50 { turns.append(time) }
        stroke = dx
        turns.removeAll { time - $0 > 1 }
        guard turns.count >= 6 else { return false }
        turns.removeAll()
        return true
    }
}
