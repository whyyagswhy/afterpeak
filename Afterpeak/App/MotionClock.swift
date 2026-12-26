import AppKit
import QuartzCore

/// One clock per window, shared by playback, the camera and inertia.
/// The window automatically changes display links with the screen.
@MainActor
final class MotionClock: NSObject {
    private var link: CADisplayLink?
    private var timer: Timer?
    private let tick: (Double) -> Void

    init(window: NSWindow?, tick: @escaping (Double) -> Void) {
        self.tick = tick
        super.init()
        if let window {
            let link = window.displayLink(target: self, selector: #selector(step(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else {
            // No display is attached to a session in the native test bundle.
            let timer = Timer(timeInterval: 1.0/60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick(CACurrentMediaTime()) }
            }
            self.timer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        tick(link.targetTimestamp)
    }

    func invalidate() {
        link?.invalidate()
        link = nil
        timer?.invalidate()
        timer = nil
    }
}
