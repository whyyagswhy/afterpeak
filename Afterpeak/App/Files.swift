import SwiftUI
import UniformTypeIdentifiers

extension Session {
    // File delivery can arrive while an existing window is minimized or
    // a previous chooser is still open. Retire its completion first.
    func openMovies(_ urls: [URL]) {
        if guide { guide = false }
        if let panel = pendingChooser {
            pendingChooser = nil
            panel.cancel(nil)
        }
        revealStudy()
        guard urls.count == 1, let file = urls.first else {
            fail(FilmError.multiple.localizedDescription)
            return
        }
        open(file)
    }

    func revealStudy() {
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if NSApp.isActive, !window.isKeyWindow, window.attachedSheet == nil {
            window.makeKeyAndOrderFront(nil)
        }
    }

    private func present(_ panel: NSOpenPanel, on window: NSWindow,
                         choose: @escaping (Session, URL) -> Void) {
        pendingChooser = panel
        if let sourceDirectory { panel.directoryURL = sourceDirectory }
        panel.beginSheetModal(for: window) { [weak self, weak panel] response in
            guard let self, let panel, self.pendingChooser === panel else { return }
            self.pendingChooser = nil
            if response == .OK, let url = panel.url { choose(self, url) }
        }
    }

    func choose() {
        guard let window, !guide, window.attachedSheet == nil else { return }
        pause()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.quickTimeMovie, .mpeg4Movie, UTType(filenameExtension: "m4v") ?? .mpeg4Movie]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a local movie up to 30 seconds long. Afterpeak reads its frames on this Mac."
        present(panel, on: window) { session, url in session.open(url) }
    }

    func exportPlate() {
        guard let window, let scene, canExport, window.attachedSheet == nil else { return }
        suspendPlayback()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        let file = PlateFile.baseName(scene.survey.movie.name) + ".png"
        panel.message = "Save “\(file)” with the current view and source detail. Existing files are kept."
        panel.prompt = "Export"
        present(panel, on: window) { session, directory in
            guard session.scene === scene else { return }
            session.printPlate(to: directory, chosen: true)
        }
    }

    func saveBesideMovie() {
        guard let sourceDirectory, canExport, window?.attachedSheet == nil else { return }
        suspendPlayback()
        printPlate(to: sourceDirectory)
    }

    func printPlate(to folder: URL, chosen: Bool = false) {
        guard canExport, let scene else { return }
        let dark = window?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let printScene = Relief(exporting: scene, frame: frame)
        writePlate { [camera, pin, frame, level] in
            let scope = chosen && folder.startAccessingSecurityScopedResource()
            defer { if scope { folder.stopAccessingSecurityScopedResource() } }
            let image = try PrintPlate.png(scene: printScene, camera: camera, pin: pin, frame: frame,
                                           level: level, dark: dark)
            return try PlateFile.create(image, beside: folder, title: printScene.survey.movie.name)
        }
    }
}
