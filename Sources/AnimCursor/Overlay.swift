import AnimCursorCore
import AnimCursorToys
import AppKit

/// Shows the scene over everything else, and feeds it the real pointer.
///
/// One click-through window covers the display that holds the pointer, and only
/// layers move inside it. Moving a small window instead makes the character
/// shake, because window moves and layer changes reach the screen separately.
@MainActor
final class Overlay: NSObject {
    struct Style: Equatable {
        var look: Look
        /// Height of a character in points.
        var size: Double
        var replacesPointer: Bool
        var showsDot: Bool
        var leavesPawPrints: Bool
        /// Only while `watchesTyping` is on.
        var hopsOffText: Bool
        var showsInCaptures: Bool
    }

    /// Height of a character in desk units.
    private static let characterHeight = 110.0

    var style: Style { didSet { applyStyle(old: oldValue) } }
    var sleepAfter: Double { didSet { behavior = Self.behavior(sleepAfter) } }
    var watchesTyping: Bool { didSet { resetTyping() } }

    private let renderer: ToyRenderer
    private let pointer: SystemPointer
    private var panel: NSPanel
    private let stage = CALayer()
    private var lead: any Performer
    private var friend: (any Performer)?
    private var doodles = [Doodles(), Doodles()]
    private let yarnLayer: CAMetalLayer
    private let paws = PawPrints()
    private var trails = [PawTrail(), PawTrail()]
    private let threadLine = CAShapeLayer()
    private let threadEdge = CAShapeLayer()
    private let dot = CAShapeLayer()

    private var link: CADisplayLink?
    private var monitors: [Any] = []
    private var clicked = false, rightClicked = false, scrolled = false
    /// Nil unless the user turned it on.
    private var keys: KeyWatch?
    private let caret = Caret()
    private let capture = CaptureWatch()

    private var behavior: Behavior
    private var scene: Scene
    private var lastTick = 0.0
    private var lastDraw = 0.0
    private var dotPop = 0.0

    init(lead: Actor, friend: Actor?, style: Style, sleepAfter: Double, watchesTyping: Bool, renderer: ToyRenderer, pointer: SystemPointer) {
        self.renderer = renderer
        self.pointer = pointer
        self.style = style
        self.sleepAfter = sleepAfter
        self.watchesTyping = watchesTyping
        self.lead = Self.performer(lead, renderer)
        self.friend = friend.map { Self.performer($0, renderer) }
        behavior = Self.behavior(sleepAfter)
        scene = Scene(pointer: .zero)
        yarnLayer = renderer.makeLayer()
        panel = Self.makePanel(isInCaptures: Self.isInCaptures(style, pointer))
        super.init()

        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        view.layer?.addSublayer(stage)
        for line in [threadEdge, threadLine] {
            line.fillColor = nil
            line.lineCap = .round
            line.lineJoin = .round
            line.zPosition = -1
            stage.addSublayer(line)
        }
        paws.layer.zPosition = -2
        stage.addSublayer(paws.layer)
        stage.addSublayer(yarnLayer)
        stage.addSublayer(self.lead.layer)
        if let layer = self.friend?.layer { stage.addSublayer(layer) }
        for doodle in doodles {
            doodle.layer.zPosition = 10
            stage.addSublayer(doodle.layer)
        }
        dot.path = CGPath(ellipseIn: CGRect(x: -3.5, y: -3.5, width: 7, height: 7), transform: nil)
        dot.fillColor = .white
        dot.strokeColor = CGColor(gray: 0.15, alpha: 1)
        dot.lineWidth = 2
        dot.zPosition = 20
        stage.addSublayer(dot)
        applyStyle(old: nil)
    }

    // MARK: Window

    /// A character that replaces the pointer always is, or a recording would show no pointer at all.
    private static func isInCaptures(_ style: Style, _ pointer: SystemPointer) -> Bool {
        style.showsInCaptures || style.replacesPointer && pointer.isSupported
    }

    private static func makePanel(isInCaptures: Bool) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.setAccessibilityElement(false)
        if !isInCaptures { panel.sharingType = .none }
        return panel
    }

    /// Changing `sharingType` is not enough. On macOS 27.3 a window that was shown to captures again never leaves them.
    private func replacePanel(isInCaptures: Bool) {
        let old = panel, view = old.contentView
        panel = Self.makePanel(isInCaptures: isInCaptures)
        panel.setFrame(old.frame, display: false)
        old.contentView = nil
        panel.contentView = view
        if old.isVisible { panel.orderFrontRegardless() }
        old.orderOut(nil)
    }

    // MARK: Cast

    func setLead(_ actor: Actor) {
        lead.layer.removeFromSuperlayer()
        lead = Self.performer(actor, renderer)
        stage.addSublayer(lead.layer)
    }

    func setFriend(_ actor: Actor?) {
        friend?.layer.removeFromSuperlayer()
        friend = actor.map { Self.performer($0, renderer) }
        if let layer = friend?.layer { stage.addSublayer(layer) }
        scene.hasFriend = friend != nil
    }

    var hasYarn: Bool { scene.yarn != nil }

    func toggleYarn() {
        if hasYarn { scene.putYarnAway() } else { scene.throwYarn(in: bounds) }
        setRate(.fast)
    }

    private static func performer(_ actor: Actor, _ renderer: ToyRenderer) -> any Performer {
        switch actor {
        case .toy(let toy): ToyPerformer(toy, renderer: renderer)
        case .sprite(let character): SpritePerformer(character)
        }
    }

    private static func behavior(_ sleepAfter: Double) -> Behavior {
        var timing = Behavior.Timing()
        timing.sleepAfter = sleepAfter
        return Behavior(timing: timing)
    }

    // MARK: Running

    func start() {
        guard link == nil, let view = panel.contentView else { return }
        moveToScreen(containing: NSEvent.mouseLocation)
        scene = Scene(pointer: deskPoint(NSEvent.mouseLocation))
        scene.hasFriend = friend != nil
        panel.orderFrontRegardless()

        watch([.leftMouseDown]) { $0.clicked = true }
        watch([.rightMouseDown]) { $0.rightClicked = true }
        watch([.scrollWheel]) { $0.scrolled = true }
        // Wakes the slow resting clock at once, so the first movement does not lag.
        watch([.mouseMoved, .leftMouseDragged]) { _ in }

        resetTyping()
        lastTick = CACurrentMediaTime()
        let link = view.displayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        setRate(.fast)
    }

    func stop() {
        link?.invalidate()
        link = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        caret.forget()
        paws.clear()
        trails = [PawTrail(), PawTrail()]
        panel.orderOut(nil)
        pointer.show()
    }

    /// Keys pressed while the option was off or the app was paused do not count.
    private func resetTyping() {
        keys = watchesTyping ? KeyWatch() : nil
        behavior.forgetTyping()
        caret.forget()
    }

    /// Mouse events need no permission. A global monitor misses this app's own windows, so add both kinds.
    private func watch(_ mask: NSEvent.EventTypeMask, _ note: @escaping @MainActor (Overlay) -> Void) {
        let tell: @MainActor (Overlay?) -> Void = { overlay in
            guard let overlay else { return }
            note(overlay)
            overlay.setRate(.fast)
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in MainActor.assumeIsolated { tell(self) } }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { tell(self) }
            return event
        }
        monitors += [global, local].compactMap { $0 }
    }

    private enum Rate { case fast, resting, asleep }

    private func setRate(_ rate: Rate) {
        let range = switch rate {
        case .fast: CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        case .resting: CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        case .asleep: CAFrameRateRange(minimum: 10, maximum: 15, preferred: 15)
        }
        if link?.preferredFrameRateRange != range { link?.preferredFrameRateRange = range }
    }

    // MARK: Coordinates

    /// Points per desk unit.
    private var unit: Double { style.size / Self.characterHeight }

    /// The desk measures from the top left of the main display, with y pointing down.
    private var deskTop: Double { NSScreen.screens.first.map { Double($0.frame.maxY) } ?? 0 }

    private func deskPoint(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x / unit, y: (deskTop - point.y) / unit) }

    private func stagePoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * unit - panel.frame.minX, y: deskTop - point.y * unit - panel.frame.minY)
    }

    private var bounds: CGRect {
        let frame = panel.frame
        return CGRect(x: frame.minX / unit, y: (deskTop - frame.maxY) / unit, width: frame.width / unit, height: frame.height / unit)
    }

    private func moveToScreen(containing point: CGPoint) {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }), panel.frame != screen.frame else { return }
        panel.setFrame(screen.frame, display: false)
        paws.clear()
    }

    // MARK: Each frame

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastTick, 0.001), 0.05)
        lastTick = now
        let mouse = NSEvent.mouseLocation, target = deskPoint(mouse)
        moveToScreen(containing: mouse)

        behavior.update(PointerSample(time: now, position: mouse, isDown: NSEvent.pressedMouseButtons & 1 != 0,
                                      clicked: clicked, rightClicked: rightClicked, scrolled: scrolled, typed: keys?.sawKey() ?? false))
        let (gaze, text) = typing(now, pointer: target)
        scene.update(pointer: target, gaze: gaze, text: text, clicked: clicked, gesture: behavior.gesture, bounds: bounds, dt: dt)
        dotPop = clicked ? 1 : max(0, dotPop - dt * 5)
        clicked = false
        rightClicked = false
        scrolled = false
        let isCapturing = capture.isCapturing(at: now)
        if hidesPointer { isCapturing ? pointer.show() : pointer.hide() }
        if (panel.alphaValue == 0) != isCapturing { panel.alphaValue = isCapturing ? 0 : 1 }

        // Layers glide at the full rate. Redrawing the artwork at 60 is smooth enough, and half the work.
        let redraw = now - lastDraw > 1.0 / 70
        if redraw { lastDraw = now }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        draw(mouse: mouse, redraw: redraw)
        CATransaction.commit()

        let walkers = [scene.lead, scene.friend].compactMap { $0 }
        let isBusy = scene.yarn != nil || (behavior.gesture.map { $0 != .sleep } ?? false) || walkers.contains { $0.speed > 4 || abs($0.turnRate) > 0.05 }
        setRate(isBusy ? .fast : behavior.gesture == .sleep ? .asleep : .resting)
    }

    /// While someone types: the point to look at, and the line of text to keep clear.
    private func typing(_ now: Double, pointer: CGPoint) -> (gaze: CGPoint?, text: CGRect?) {
        guard keys != nil, behavior.isTyping else {
            caret.forget()
            return (nil, nil)
        }
        // Accessibility measures like the desk does, but in points.
        let place = caret.locate(at: now), points = CGAffineTransform(scaleX: 1 / unit, y: 1 / unit)
        var text = place?.line.applying(points)
        if text == nil, caret.hasAnswer {
            // People often type where they just clicked, so the best guess is the row the pointer was on at the last key.
            // A row that moved along with the pointer would keep everyone from following it.
            let guess = deskPoint(behavior.typingPosition)
            text = CGRect(x: guess.x - 200, y: guess.y - 12 / unit, width: 400, height: 24 / unit)
        }
        return (place?.caret.applying(points) ?? pointer, style.hopsOffText ? text : nil)
    }

    private func draw(mouse: CGPoint, redraw: Bool) {
        let scale = panel.backingScaleFactor
        var cast: [(Walker, any Performer)] = [(scene.lead, lead)]
        if let walker = scene.friend, let friend { cast.append((walker, friend)) }
        for (i, (walker, performer)) in cast.enumerated() {
            let feet = stagePoint(CGPoint(x: walker.x, y: walker.y))
            performer.perform(walker, mood: mood(of: walker, isLead: i == 0), feet: feet, unit: unit, look: style.look, scale: scale, redraw: redraw)
            performer.layer.zPosition = depth(walker.y)
            doodles[i].update(walker, feet: feet, unit: unit, scale: scale)
            // Follow every frame, so the next print is never measured from an old place.
            if let print = trails[i].follow(walker), style.leavesPawPrints, performer.hasPaws, behavior.gesture != .drag {
                paws.stamp(at: stagePoint(print.position), angle: -print.angle, unit: unit, scale: scale)
            }
        }
        if cast.count < 2 { doodles[1].layer.isHidden = true }
        drawYarn(scale: scale, redraw: redraw)
        dot.position = CGPoint(x: mouse.x - panel.frame.minX, y: mouse.y - panel.frame.minY)
        dot.contentsScale = scale
        dot.setAffineTransform(CGAffineTransform(scaleX: 1 + 0.6 * dotPop, y: 1 + 0.6 * dotPop))
    }

    /// Whoever stands lower on the screen is closer.
    private func depth(_ y: Double) -> CGFloat { min(max((y - bounds.minY) / bounds.height, 0), 1) }

    private func mood(of walker: Walker, isLead: Bool) -> Mood {
        if walker.isPatting { return .press }
        if let gesture = behavior.gesture, gesture != .press, scene.yarn == nil || gesture != .sleep, isLead || gesture != .drag { return gesture }
        return walker.speed > 12 ? .walk : .idle
    }

    private func drawYarn(scale: Double, redraw: Bool) {
        let isHidden = scene.yarn == nil
        for layer in [yarnLayer, threadLine, threadEdge] where layer.isHidden != isHidden { layer.isHidden = isHidden }
        guard let yarn = scene.yarn else { return }
        yarnLayer.fit(side: ToyRenderer.yarnBoxSide * unit, scale: scale)
        yarnLayer.position = stagePoint(yarn.center).snapped(to: scale)
        yarnLayer.zPosition = depth(yarn.y)
        guard redraw else { return }
        renderer.draw(yarn, style.look, on: yarnLayer)

        let points = (yarn.thread + [CGPoint(x: yarn.x, y: yarn.y)]).map(stagePoint), path = CGMutablePath()
        path.move(to: points[0])
        for i in 1..<points.count - 1 {
            path.addQuadCurve(to: CGPoint(x: (points[i].x + points[i + 1].x) / 2, y: (points[i].y + points[i + 1].y) / 2), control: points[i])
        }
        path.addLine(to: points[points.count - 1])
        threadLine.path = path
        threadEdge.path = path
    }

    // MARK: Style

    private var hidesPointer: Bool { style.replacesPointer && pointer.isSupported }

    private func applyStyle(old: Style?) {
        if let old, old.size != style.size {
            scene.rescale(by: old.size / style.size)
            paws.clear()
            trails = [PawTrail(), PawTrail()]
        }
        let isInCaptures = Self.isInCaptures(style, pointer)
        if let old, Self.isInCaptures(old, pointer) != isInCaptures { replacePanel(isInCaptures: isInCaptures) }
        dot.isHidden = !(hidesPointer && style.showsDot)
        if !hidesPointer { pointer.show() }
        let isSoft = style.look == .softToy
        threadLine.strokeColor = isSoft ? CGColor(srgbRed: 0.85, green: 0.31, blue: 0.37, alpha: 1) : CGColor(srgbRed: 0.94, green: 0.46, blue: 0.50, alpha: 1)
        threadLine.lineWidth = (isSoft ? 3.4 : 3.2) * unit
        threadEdge.strokeColor = isSoft ? nil : CGColor(srgbRed: 0.42, green: 0.16, blue: 0.20, alpha: 1)
        threadEdge.lineWidth = 6.5 * unit
    }
}
