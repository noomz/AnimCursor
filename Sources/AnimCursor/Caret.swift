import AppKit
import ApplicationServices
import Combine

/// Finds the text caret of the app in front, through Accessibility. Reads its place and never the text.
///
/// Each question goes to another process, which can be slow to answer. So questions wait on
/// their own queue, one at a time, and nothing on the main thread waits for them.
@MainActor
final class Caret {
    private static let interval = 0.1
    /// Seconds one question may take.
    private nonisolated static let patience: Float = 0.2

    private let queue = DispatchQueue(label: "caret", qos: .userInitiated)
    private var place: CGPoint?
    private var isAsking = false
    private var askedAt = -Double.infinity
    /// The process in front when the place was found. A caret means nothing after a switch to another app.
    private var app: pid_t?
    /// Goes up when the place is forgotten, so an answer that arrives later is dropped.
    private var round = 0

    /// The last known place, in points from the top left of the main display, with y pointing down.
    /// Call it every frame while someone types. It asks again when the answer gets old.
    func locate(at now: Double) -> CGPoint? {
        // Asking this app about itself would run AppKit code off the main thread.
        guard !NSApp.isActive else {
            forget()
            return nil
        }
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        if front != app {
            app = front
            forget()
        }
        if !isAsking, now - askedAt >= Self.interval {
            isAsking = true
            askedAt = now
            queue.async { [self, round] in
                let found = Self.find()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.answer(found, round) }
                }
            }
        }
        return place
    }

    func forget() {
        guard place != nil || isAsking else { return }
        place = nil
        round += 1
    }

    private func answer(_ found: CGPoint?, _ round: Int) {
        isAsking = false
        if round == self.round { place = found }
    }

    // MARK: Permission

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Shows the system's own prompt, which leads to System Settings.
    static func requestAccess() {
        // The value of kAXTrustedCheckOptionPrompt, a global variable that Swift 6 does not let through.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Fires when `isAllowed` may have changed. The system announces a change a moment before it takes effect.
    static var accessChanges: AnyPublisher<Void, Never> {
        let announced = DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.accessibility.api"))
            .delay(for: 0.5, scheduler: RunLoop.main)
        return NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .merge(with: announced)
            .map { _ in }
            .eraseToAnyPublisher()
    }

    // MARK: Asking

    private nonisolated static func find() -> CGPoint? {
        guard AXIsProcessTrusted() else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, patience) // On this element it covers every question this app asks.
        guard let focused = value(of: kAXFocusedUIElementAttribute, in: system), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        var selection = CFRange()
        guard let range = value(of: kAXSelectedTextRangeAttribute, in: element), CFGetTypeID(range) == AXValueGetTypeID(),
              AXValueGetValue(range as! AXValue, .cfRange, &selection) else { return nil }

        // Another app chose these numbers, so they can be anything.
        let (end, isTooBig) = selection.location.addingReportingOverflow(selection.length)
        guard selection.location >= 0, selection.length >= 0, !isTooBig, end < .max else { return nil }
        if let rect = bounds(of: CFRange(location: end, length: 0), in: element) { return CGPoint(x: rect.minX, y: rect.midY) }
        // Some apps only know where characters are, so use the edge of the one before or after.
        if end > 0, let rect = bounds(of: CFRange(location: end - 1, length: 1), in: element) { return CGPoint(x: rect.maxX, y: rect.midY) }
        return bounds(of: CFRange(location: end, length: 1), in: element).map { CGPoint(x: $0.minX, y: $0.midY) }
    }

    private nonisolated static func value(of attribute: String, in element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    /// Nil for the empty or far-off rectangles that apps return when they do not know.
    private nonisolated static func bounds(of range: CFRange, in element: AXUIElement) -> CGRect? {
        var range = range, answer: CFTypeRef?, rect = CGRect.zero
        guard let question = AXValueCreate(.cfRange, &range),
              AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, question, &answer) == .success,
              let answer, CFGetTypeID(answer) == AXValueGetTypeID(), AXValueGetValue(answer as! AXValue, .cgRect, &rect),
              [rect.minX, rect.minY, rect.width, rect.height].allSatisfy(\.isFinite), rect.height > 0 else { return nil }
        var displays = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &displays, &count)
        return displays.prefix(Int(count)).contains { CGDisplayBounds($0).insetBy(dx: -1, dy: -1).contains(CGPoint(x: rect.midX, y: rect.midY)) } ? rect : nil
    }
}
