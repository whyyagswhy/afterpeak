import AppKit

/// Use the workspace's power notifications in the app. Tests use an isolated
/// center so exercising the same callbacks never puts the computer to sleep.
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
