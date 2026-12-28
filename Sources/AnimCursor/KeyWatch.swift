import CoreGraphics

/// Notices that someone is typing, from the system's running count of key presses.
///
/// A count is all it reads, so this app never learns which keys. It needs no permission,
/// unlike an event tap or a key monitor.
struct KeyWatch {
    private var count = Self.presses

    private static var presses: UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }

    /// Whether a key went down since the last call, or since the watch began.
    mutating func sawKey() -> Bool {
        let before = count
        count = Self.presses
        return count != before
    }
}
