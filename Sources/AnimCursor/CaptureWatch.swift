import CoreGraphics
import Foundation

/// Notices when the screenshot tool of macOS waits for someone to choose a window or an area. Needs no permission.
///
/// The tool offers the top window with something drawn under the pointer, even one that lets clicks through.
/// A character always stands there, so the window below can only be chosen while the characters hide.
@MainActor
final class CaptureWatch {
    /// Listing the windows takes a few milliseconds, so it happens on a queue and not in every frame.
    /// A longer wait loses to someone who presses Space right after the shortcut.
    private static let interval = 0.1

    private let queue = DispatchQueue(label: "capture", qos: .userInitiated)
    private var isCapturing = false
    private var isAsking = false
    private var askedAt = -Double.infinity

    /// The last known answer. Call it every frame. It asks again when the answer gets old.
    func isCapturing(at now: Double) -> Bool {
        if !isAsking, now - askedAt >= Self.interval {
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
