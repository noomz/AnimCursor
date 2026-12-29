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

    /// In points from the top left of the main display, with y pointing down.
    struct Place: Sendable {
        var caret: CGPoint
        /// The line of text around the caret, or the whole field when the app only knows that.
        var line: CGRect
    }

    private let queue = DispatchQueue(label: "caret", qos: .userInitiated)
    private var place: Place?
    /// The app in front was asked, and `locate` returns what it said. Nil then means that it does not know.
    private(set) var hasAnswer = false
    private var isAsking = false
    private var askedAt = -Double.infinity
    /// The process in front when the place was found. A caret means nothing after a switch to another app.
    private var app: pid_t?
    /// Goes up when the place is forgotten, so an answer that arrives later is dropped.
    private var round = 0

    /// The last known place.
    /// Call it every frame while someone types. It asks again when the answer gets old.
    func locate(at now: Double) -> Place? {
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
        guard hasAnswer || isAsking else { return }
        place = nil
        hasAnswer = false
        round += 1
    }

    private func answer(_ found: Place?, _ round: Int) {
        isAsking = false
        guard round == self.round else { return }
        place = found
        hasAnswer = true
    }

    // MARK: Permission

    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Since macOS 27.3 an app that asks waits in the + menu below the list, and not in the list itself.
    static var isAddedByHand: Bool {
        if #available(macOS 27.3, *) { true } else { false }
    }

    /// Asks the system for access, and opens the list in System Settings where the user gives it.
    static func requestAccess() {
        // The value of kAXTrustedCheckOptionPrompt, a global variable that Swift 6 does not let through.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        // The system can ignore the question without a word, for example after someone said no.
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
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

    private nonisolated static func find() -> Place? {
        guard AXIsProcessTrusted() else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, patience) // On this element it covers every question this app asks.
        guard let focused = value(of: kAXFocusedUIElementAttribute, in: system), CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        let field = frame(of: element)
        guard let (caret, end) = caret(in: element) else {
            // A small text field is as good as a line. A big one could be a whole page.
            guard let field, field.height < 160, let role = value(of: kAXRoleAttribute, in: element) as? String,
                  [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) else { return nil }
            return Place(caret: CGPoint(x: field.midX, y: field.midY), line: field)
        }
        // Leaves some room on the right for the next words.
        var row = (line(at: end, in: element) ?? CGRect(x: caret.minX - 200, y: caret.minY, width: 200, height: caret.height)).union(caret)
        row.size.width += 40
        if let field, field.intersects(row) { row = row.intersection(field) }
        return Place(caret: CGPoint(x: caret.minX, y: caret.midY), line: row)
    }

    /// A thin box where the next letter goes, and its place in the text.
    private nonisolated static func caret(in element: AXUIElement) -> (CGRect, Int)? {
        var selection = CFRange()
        guard let range = value(of: kAXSelectedTextRangeAttribute, in: element), CFGetTypeID(range) == AXValueGetTypeID(),
              AXValueGetValue(range as! AXValue, .cfRange, &selection) else { return nil }

        // Another app chose these numbers, so they can be anything.
        let (end, isTooBig) = selection.location.addingReportingOverflow(selection.length)
        guard selection.location >= 0, selection.length >= 0, !isTooBig, end < .max else { return nil }
        func edge(_ x: Double, _ rect: CGRect) -> (CGRect, Int) { (CGRect(x: x, y: rect.minY, width: 1, height: rect.height), end) }
        if let rect = bounds(of: CFRange(location: end, length: 0), in: element) { return edge(rect.minX, rect) }
        // Some apps only know where characters are, so use the edge of the one before or after.
        if end > 0, let rect = bounds(of: CFRange(location: end - 1, length: 1), in: element) { return edge(rect.maxX, rect) }
        return bounds(of: CFRange(location: end, length: 1), in: element).map { edge($0.minX, $0) }
    }

    /// Where the line that holds this place in the text is drawn.
    private nonisolated static func line(at index: Int, in element: AXUIElement) -> CGRect? {
        var number: CFTypeRef?, answer: CFTypeRef?, range = CFRange()
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXLineForIndexParameterizedAttribute as CFString, index as CFNumber, &number) == .success,
              let number, CFGetTypeID(number) == CFNumberGetTypeID(),
              AXUIElementCopyParameterizedAttributeValue(element, kAXRangeForLineParameterizedAttribute as CFString, number, &answer) == .success,
              let answer, CFGetTypeID(answer) == AXValueGetTypeID(), AXValueGetValue(answer as! AXValue, .cfRange, &range),
              range.location >= 0, range.length > 0 else { return nil }
        return bounds(of: range, in: element)
    }

    private nonisolated static func frame(of element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position = value(of: kAXPositionAttribute, in: element), CFGetTypeID(position) == AXValueGetTypeID(),
              let extent = value(of: kAXSizeAttribute, in: element), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(extent as! AXValue, .cgSize, &size),
              [origin.x, origin.y, size.width, size.height].allSatisfy(\.isFinite), size.width > 0, size.height > 0 else { return nil }
        return CGRect(origin: origin, size: size)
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
