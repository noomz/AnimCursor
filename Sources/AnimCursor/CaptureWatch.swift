import CoreGraphics
import Foundation

/// Notices when the screenshot tool of macOS waits for someone to choose a window or an area. Needs no permission.
///
/// The tool offers the top window with something drawn under the pointer, even one that lets clicks through.
/// A character always stands there, so the window below can only be chosen while the characters hide.
@MainActor
final class CaptureWatch {
    /// Listing the windows takes a few milliseconds, so it happens on a queue and seldom.
    private static let interval = 1.0
    /// While the tool shows, and for a second after a key press, because the tool mostly starts with a shortcut.
    /// A longer wait loses to someone who presses Space right after it.
    private static let quickInterval = 0.05

    private let queue = DispatchQueue(label: "capture", qos: .userInitiated)
    private var isCapturing = false
    private var isAsking = false
    private var askedAt = -Double.infinity
    private var keys = KeyWatch()
    private var keyAt = -Double.infinity

    /// The last known answer. Call it every frame. It asks again when the answer gets old.
    func isCapturing(at now: Double) -> Bool {
        if keys.sawKey() { keyAt = now }
        let interval = isCapturing || now - keyAt < 1 ? Self.quickInterval : Self.interval
        if !isAsking, now - askedAt >= interval {
            isAsking = true
            askedAt = now
            queue.async { [self] in
                let found = Self.find()
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self.isCapturing = found
                        self.isAsking = false
                    }
                }
            }
        }
        return isCapturing
    }

    /// Every way to choose goes through this process: the shortcuts, the toolbar and the command. It has no window while it records.
    private nonisolated static func find() -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { $0[kCGWindowOwnerName as String] as? String == "screencapture" }
    }
}
