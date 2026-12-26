import AppKit

/// The app listens to the workspace. Tests send the same notifications through
/// a private center so they can exercise sleep and wake without sleeping the Mac.
@MainActor
final class StudioEvents: NSObject {
    private weak var session: Session?
    private let onWake: () -> Void

    init(session: Session, center: NotificationCenter = NSWorkspace.shared.notificationCenter,
         onWake: @escaping () -> Void) {
        self.session = session
        self.onWake = onWake
        super.init()
        center.addObserver(self, selector: #selector(suspend), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(motionChanged),
                           name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    @objc private func suspend() { session?.suspendPlayback() }
    @objc private func wake() { onWake() }
    @objc private func motionChanged() {
        if let session, session.reduceMotion { session.stopMotion() }
    }
}
