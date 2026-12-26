import SwiftUI
import AppKit

@main
@MainActor
struct AfterpeakApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class StudioWindow: NSWindow {
    static let minimum = NSSize(width: 748, height: 550)

    // Some assistive and scripted frame setters bypass contentMinSize.
    // Retain the top left corner when an external resize is too small.
    override func setFrame(_ frame: NSRect, display flag: Bool) {
        var safe = frame
        if !styleMask.contains(.fullScreen), delegate is AppDelegate {
            safe.size.width = max(frame.width, Self.minimum.width)
            safe.size.height = max(frame.height, Self.minimum.height)
            safe.origin.y = frame.maxY - safe.height
        }
        super.setFrame(safe, display: flag)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let session = Session()
    private var primaryWindow: NSWindow?
    private var menus: Menus?
    private var events: StudioEvents?
    private let toolbar = NSToolbar(identifier: "Afterpeak")
    private var candidates: [URL]?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = StudioWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 740),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Afterpeak"
        window.titleVisibility = .hidden
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.titlebarSeparatorStyle = .none
        window.toolbarStyle = .unified
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        session.window = window
        primaryWindow = window
        menus = Menus(session: session, window: window)
        events = StudioEvents(session: session) { [weak window] in
            window?.contentView?.needsDisplay = true
            window?.displayIfNeeded()
        }
        let content = NSHostingView(rootView: ContentView(session: session).ignoresSafeArea())
        content.sizingOptions = []
        window.contentView = content
        window.contentMinSize = StudioWindow.minimum
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        if let candidates {
            self.candidates = nil
            session.openMovies(candidates)
        } else {
            session.sample()
        }
    }


    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard session.exporting else { return .terminateNow }
        session.onExportFinished = { [weak self] saved in
            sender.reply(toApplicationShouldTerminate: saved)
            if !saved {
                // A close of the only window can also request termination.
                self?.primaryWindow?.makeKeyAndOrderFront(nil)
                sender.activate()
            }
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) { session.cancel() }
    func applicationDidHide(_ notification: Notification) { session.suspendPlayback() }
}

extension AppDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        if primaryWindow == nil { candidates = urls }
        else { session.openMovies(urls) }
    }

    // Our content owns the header. AppKit reserves a separate, floating
    // toolbar window in a full-screen Space, so retire the sizing toolbar there.
    func windowWillEnterFullScreen(_ notification: Notification) { primaryWindow?.toolbar = nil }
    func windowDidExitFullScreen(_ notification: Notification) { primaryWindow?.toolbar = toolbar }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { window.toolbar = toolbar }

    func windowDidMiniaturize(_ notification: Notification) { session.pause(); session.stopMotion() }
}
