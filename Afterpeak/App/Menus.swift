import AppKit
import Combine

@MainActor
final class Menus: NSObject, NSMenuItemValidation {
    private let session: Session
    private weak var window: NSWindow?
    private var actions: [Int: () -> Void] = [:]
    private var checks: [Int: (NSMenuItem) -> Bool] = [:]
    private var nextTag = 100
    private var commands = [NSMenuItem]()
    private var changes: AnyCancellable?
    private var lastState: Validation?

    private struct Validation: Equatable {
        let inspect, canOpen, scene, canClear, canExport, canSave, canUndo, canRedo: Bool
        let playing, canStepBack, canStepForward, canJump, reduced: Bool
        let projection: Projection
        let level: Sensitivity
        let appearance: String
        let undoLabel, redoLabel, areaLabel: String
    }

    // An accessibility client can press a menu item without opening the menu.
    // Refresh item states when playback crosses a boundary to avoid work on every frame.
    private func refresh() {
        let m = session
        let state = Validation(
            inspect: m.canInspect, canOpen: !m.guide && m.window?.attachedSheet == nil,
            scene: m.scene != nil, canClear: m.scene != nil || m.loading != nil || m.error != nil,
            canExport: m.canExport, canSave: m.sourceDirectory != nil, canUndo: m.history.canUndo, canRedo: m.history.canRedo,
            playing: m.playing, canStepBack: m.frame > 0, canStepForward: m.frame < (m.movie?.end ?? 0),
            canJump: m.canJumpToPin, reduced: m.reduceMotion, projection: m.mode, level: m.sensitivity, appearance: m.appearanceName,
            undoLabel: m.undoLabel, redoLabel: m.redoLabel, areaLabel: m.areaTitle)
        guard lastState != state else { return }
        lastState = state
        for item in commands { item.isEnabled = validateMenuItem(item) }
    }

    init(session: Session, window: NSWindow) {
        self.session = session
        self.window = window
        super.init()
        install()
        changes = session.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refresh() }
        refresh()
    }

    @objc private func performCommand(_ sender: NSMenuItem) {
        if window?.isMiniaturized == true { session.revealStudy() }
        actions[sender.tag]?()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        checks[item.tag]?(item) ?? session.canInspect
    }

    private func item(_ menu: NSMenu, _ name: String, _ key: String = "", _ flags: NSEvent.ModifierFlags = .command,
                      check: ((NSMenuItem) -> Bool)? = nil, _ action: @escaping () -> Void) {
        let entry = NSMenuItem(title: name, action: #selector(performCommand(_:)), keyEquivalent: key)
        entry.target = self
        entry.keyEquivalentModifierMask = flags
        entry.tag = nextTag
        actions[nextTag] = action
        checks[nextTag] = check
        nextTag += 1
        commands.append(entry)
        menu.addItem(entry)
    }

    private func submenu(_ parent: NSMenu, _ title: String) -> NSMenu {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let child = NSMenu(title: title)
        item.submenu = child
        parent.addItem(item)
        return child
    }

    private func install() {
        let m = session
        let menu = NSMenu()
        let general = submenu(menu, "Afterpeak")
        let any: (NSMenuItem) -> Bool = { _ in !m.guide && m.window?.attachedSheet == nil }
        general.addItem(withTitle: "About Afterpeak", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        general.addItem(.separator())
        general.addItem(withTitle: "Hide Afterpeak", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        general.addItem(withTitle: "Quit Afterpeak", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu(menu, "File")
        item(file, "Open Movie…", "o", check: any, m.choose)
        item(file, "Open Sample", "o", [.command, .shift], check: any, m.sample)
        item(file, "Clear View", "k", check: { any($0) && (m.scene != nil || m.error != nil || m.loading != nil) }, m.clear)
        file.addItem(.separator())
        item(file, "Export PNG…", "e", .command, check: { _ in m.canExport }, m.exportPlate)
        item(file, "Export Beside Movie", "e", [.command, .shift], check: { _ in
            m.canExport && m.sourceDirectory != nil
        }, m.saveBesideMovie)
        file.addItem(.separator())
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")

        let edit = submenu(menu, "Edit")
        item(edit, m.undoLabel, "z", check: { entry in
            entry.title = m.undoLabel
            return m.canInspect && m.history.canUndo
        }, m.undoInspection)
        item(edit, m.redoLabel, "z", [.command, .shift], check: { entry in
            entry.title = m.redoLabel
            return m.canInspect && m.history.canRedo
        }, m.redoInspection)

        let arrow = [String(UnicodeScalar(NSLeftArrowFunctionKey)!), String(UnicodeScalar(NSRightArrowFunctionKey)!),
                     String(UnicodeScalar(NSUpArrowFunctionKey)!), String(UnicodeScalar(NSDownArrowFunctionKey)!)]
        let direction = ["Left","Right","Up","Down"]
        let delta = [(-1,0),(1,0),(0,-1),(0,1)]
        let view = submenu(menu, "View")
        for projection in Projection.allCases {
            item(view, projection.label, String(projection.rawValue + 1), [], check: { item in
                item.state = m.mode == projection && m.scene != nil ? .on : .off
                return m.canInspect
            }) { m.setMode(projection) }
        }
        view.addItem(.separator())
        item(view, m.areaTitle, "f", [], check: { entry in
            entry.title = m.areaTitle
            return m.canFocus
        }, m.toggleArea)
        item(view, "Reset Relief", "0") { m.setMode(.relief, reset: true) }
        for i in 0..<4 {
            let d = delta[i]
            item(view, (i <= 1 ? "Turn " : "Tilt ") + direction[i], arrow[i], .option,
                 check: { _ in m.canInspect && m.mode == .relief }) {
                m.turn(Double(d.0) * 0.15, Double(d.1) * 0.1)
            }
        }
        view.addItem(.separator())
        let appearance = submenu(view, "Appearance")
        for theme in ["System", "Light", "Dark"] {
            item(appearance, theme, check: { entry in
                entry.state = m.appearanceName == theme ? .on : .off
                return any(entry)
            }) { m.changeAppearance(theme) }
        }
        item(view, "Reduce Motion", check: { entry in
            entry.state = m.reduceMotion ? .on : .off
            return any(entry) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }) {
            m.preferReducedMotion.toggle()
            if m.reduceMotion { m.stopMotion() }
        }
        view.addItem(.separator())
        let fullscreen = view.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullscreen.keyEquivalentModifierMask = [.command, .control]

        let time = submenu(menu, "Inspect")
        item(time, "Play", " ", [], check: { item in
            item.title = m.playing ? "Pause" : "Play"
            return m.canInspect
        }, m.togglePlay)
        item(time, "Previous Frame", arrow[0], [], check: { _ in m.canInspect && m.frame > 0 }) { m.seek(m.frame - 1) }
        item(time, "Next Frame", arrow[1], [], check: { _ in m.canInspect && m.frame < (m.movie?.end ?? 0) }) { m.seek(m.frame + 1) }
        item(time, "First Frame", arrow[0]) { m.seek(0) }
        item(time, "Last Frame", arrow[1]) { m.seek(m.movie?.end ?? 0) }
        time.addItem(.separator())
        item(time, "Jump to Pin", "\r", [], check: { _ in
            m.canJumpToPin && m.window?.attachedSheet == nil
        }, m.jumpToPin)
        item(time, "Jump to Last Change", "p", [], check: { _ in
            m.canInspect && (m.scene?.survey.changed ?? 0) > 0
        }, m.peak)
        for i in 0..<4 {
            let d = delta[i]
            item(time, "Move Pin " + direction[i], arrow[i], .shift) { m.nudge(d.0, d.1) }
        }
        time.addItem(.separator())
        let sensitivity = submenu(time, "Sensitivity")
        for level in Sensitivity.allCases {
            item(sensitivity, level.name, check: { entry in
                entry.state = m.sensitivity == level ? .on : .off
                return m.canInspect
            }) { m.changeSensitivity(level) }
        }
        let windows = submenu(menu, "Window")
        windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        NSApp.windowsMenu = windows
        let help = submenu(menu, "Help")
        item(help, "Reading a Relief", "/", .command, check: any) {
            m.pause()
            m.guide = true
        }
        NSApp.mainMenu = menu
    }
}
