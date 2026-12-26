import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Problem: Equatable {
    case movie(String)
    case export

    var heading: String {
        self == .export ? "Couldn't save the PNG" : "Couldn't show this movie"
    }

    var message: String {
        switch self {
        case let .movie(reason): return reason
        case .export: return "Try another folder. Check that you can save files there and have enough free space."
        }
    }
}

@MainActor
final class Session: ObservableObject {
    struct StillKey: Equatable {
        let relief: ObjectIdentifier
        let frame: Int
    }

    @Published private(set) var displayRevision: UInt = 0
    var stillKey: StillKey? {
        guard mode == .movie, let scene, !playing, canInspect else { return nil }
        return StillKey(relief: ObjectIdentifier(scene), frame: frame)
    }

    func sharpen(_ key: StillKey?) async {
        guard let key, let scene, key == stillKey, scene.detail?.index != key.frame else { return }
        // Coalesce key repetition and scrubbing. Playback already has a fast,
        // complete set of samples and never seeks into the source file.
        try? await Task.sleep(for: .milliseconds(90))
        guard !Task.isCancelled, key == stillKey else { return }
        let detail = await FrameTexture.make(key.frame, movie: scene.survey.movie, device: scene.engine.device)
        guard !Task.isCancelled, key == stillKey, self.scene === scene, let detail else { return }
        scene.detail = detail
        displayRevision &+= 1
    }

    @Published private(set) var scene: Relief?
    @Published private(set) var frame = 0
    @Published private(set) var pin = 0
    @Published private(set) var camera = Camera.movie
    @Published private(set) var mode = Projection.relief
    @Published private(set) var loading: Double?
    private(set) var loadingName: String?
    @Published private(set) var error: Problem?
    @Published private(set) var sensitivity: Sensitivity = .balanced
    @Published private(set) var playing = false
    @Published var guide = false
    private(set) var sourceDirectory: URL?
    @Published private(set) var history = History<Inspection>()
    @Published private(set) var reframing = false
    weak var window: NSWindow?
    var pendingChooser: NSOpenPanel?

    private var engine: SurfaceEngine?
    static let areaBufferBudget = 13 * 512 * 1024 // 6.5 MiB across inactive areas
    private var previousAreas: [Relief.AreaSnapshot] = []
    private var flight: Flight?
    private var clock: MotionClock?
    private var momentum = 0.0
    private var lastTick = 0.0
    private var playStart = 0.0
    private var operation: Task<Void, Never>?
    private var providerRequest: Progress?
    @Published private(set) var exporting = false
    var canExport: Bool { canInspect && !exporting }
    @Published var unsavedSource: String?
    var onExportFinished: ((Bool) -> Void)?

    /// A new study suppresses stale receipts. Surface an unsuccessful write
    /// separately so it cannot interrupt a newer import or replace its error.
    func writePlate(_ write: @escaping @Sendable () throws -> URL) {
        guard canExport, let source = movie?.name else { return }
        let id = generation
        unsavedSource = nil
        receiptTask?.cancel()
        receipt = nil
        exporting = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let url = try? autoreleasepool(invoking: write)
            // AppKit can enter a modal run loop while waiting for the
            // termination reply, including after the last window closes.
            RunLoop.main.perform(inModes: [.common, .modalPanel]) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.exporting = false
                    if let url {
                        if id == self.generation { self.saved(url.lastPathComponent) }
                    } else if id == self.generation {
                        self.reportExportFailure()
                    } else {
                        self.unsavedSource = source.components(separatedBy: .newlines).joined(separator: " ")
                    }
                    let reply = self.onExportFinished
                    self.onExportFinished = nil
                    reply?(url != nil)
                }
            }
        }
    }

    @Published private(set) var receipt: String?
    private var receiptTask: Task<Void, Never>?
    func saved(_ name: String) {
        receiptTask?.cancel()
        receipt = name
        receiptTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { self?.receipt = nil }
        }
    }

    private var timeout: Task<Void, Never>?
    private var generation = 0
    @Published private(set) var appearanceName = "System"
    @Published var preferReducedMotion = false
    var reduceMotion: Bool { preferReducedMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    func changeAppearance(_ name: String) {
        appearanceName = name
        switch name {
        case "Light": window?.appearance = NSAppearance(named: .aqua)
        case "Dark": window?.appearance = NSAppearance(named: .darkAqua)
        default: window?.appearance = nil
        }
    }

    func suspendPlayback() {
        pause()
        stopMotion()
    }
    var canInspect: Bool { scene != nil && loading == nil && error == nil && !guide && !reframing }
    var movie: Movie? { scene?.survey.movie }
    var currentTime: Double { movie?.times[frame] ?? 0 }
    var level: Double {
        guard let survey = scene?.survey, survey.latest > 0 else { return 1 }
        return min(1, currentTime / survey.latest)
    }

    func sample() {
        guard let url = Bundle(for: Session.self).url(forResource: "Bloom", withExtension: "mp4") else {
            fail("Afterpeak can't find Bloom. Open a movie of your own or reinstall the app to get the sample back.")
            return
        }
        open(url, sample: true)
    }

    func drop(_ items: [NSItemProvider]) -> Bool {
        guard !guide, window?.attachedSheet == nil else { return false }
        guard items.count == 1, let provider = items.first else {
            fail(FilmError.multiple.localizedDescription)
            return true
        }
        cancel()
        loading = 0
        let id = generation
        scheduleTimeout(id: id, seconds: 12)
        providerRequest = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) {
            [weak self] data, _ in
            let url = data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                self.providerRequest = nil
                guard let url else {
                    self.fail(FilmError.unreadable.localizedDescription)
                    return
                }
                self.open(url)
            }
        }
        return true
    }

    func open(_ url: URL, sample: Bool = false) {
        analyze(source: url, isSample: sample, sensitivity: .balanced)
    }

    func changeSensitivity(_ value: Sensitivity) {
        guard canInspect, value != sensitivity else { return }
        analyze(source: nil, isSample: false, sensitivity: value)
    }

    private func analyze(source: URL?, isSample: Bool, sensitivity value: Sensitivity,
                         reframe: Reframe? = nil) {
        cancel()
        error = nil
        let id = generation
        let reuse = source == nil ? scene?.survey : nil
        if let source {
            loadingName = isSample ? "Bloom  ·  Sample movie" : source.lastPathComponent
            loading = 0
        } else {
            loadingName = reuse?.movie.name
            reframing = true
            if let reframe, let engine,
               let previousArea = previousAreas.first(where: {
                   $0.survey.movie.id == reuse?.movie.id && $0.survey.sensitivity == value &&
                   $0.survey.area == reframe.area
               }) {
                // Preserve the normal cancellation point and publication order.
                operation = Task { [weak self] in
                    guard !Task.isCancelled else { return }
                    let restored = Relief(restoring: previousArea, engine: engine)
                    self?.install(restored, id: id, source: nil, reframe: reframe)
                }
                return
            }
            // Cached sensitivity and area changes usually need only a few
            // milliseconds. Keep the last study visible unless the work is slow.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(220))
                guard let self, self.generation == id, self.reframing else { return }
                self.loading = 0.88
            }
        }
        let previousEngine = engine
        let update: @Sendable (Double) -> Void = { [weak self] amount in
            Task { @MainActor in
                guard let self, self.generation == id, self.loading != nil else { return }
                self.loading = max(amount, self.loading ?? 0)
            }
        }
        operation = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let survey: Survey
                if let input = source {
                    let granted = input.startAccessingSecurityScopedResource()
                    defer { if granted { input.stopAccessingSecurityScopedResource() } }
                    let movie = try await Reader.read(input, sample: isSample) { progress in update(progress * 0.8) }
                    try Task.checkCancellation()
                    survey = try Survey.measure(movie, sensitivity: value)
                } else if let reuse, let reframe {
                    survey = try reuse.examining(reframe.area)
                } else if let reuse {
                    survey = try reuse.changingSensitivity(to: value)
                } else { throw FilmError.unreadable }
                update(0.88)
                let mesh = try MeshData.make(survey)
                let gpu = try previousEngine ?? SurfaceEngine()
                try Task.checkCancellation()
                let scene = try Relief(survey: survey, mesh: mesh, engine: gpu)
                await self?.install(scene, id: id, source: source, reframe: reframe)
            } catch is CancellationError {
                return
            } catch {
                await self?.failedImport(error.localizedDescription, id: id)
            }
        }
        scheduleTimeout(id: id, seconds: 40)
    }

    private func scheduleTimeout(id: Int, seconds: Double) {
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.failedImport(FilmError.timedOut.localizedDescription, id: id)
        }
    }

    private func install(_ incoming: Relief, id: Int, source: URL?, reframe: Reframe?) {
        guard id == generation else { return }
        timeout?.cancel()
        operation = nil
        engine = incoming.engine
        // Two recent areas cover a nested focus and its parent. Keep the
        // active area outside the budget and evict the oldest entry first.
        if reframe != nil, let scene {
            previousAreas.removeAll { $0.survey.area == incoming.survey.area }
            previousAreas.append(scene.areaSnapshot)
            while previousAreas.count > 2 ||
                  previousAreas.reduce(0, { $0 + $1.bufferBytes }) > Self.areaBufferBudget {
                previousAreas.removeFirst()
            }
        } else {
            previousAreas.removeAll()
        }
        history = reframe?.history ?? History<Inspection>()
        reframing = false
        scene = incoming
        sensitivity = incoming.survey.sensitivity
        pin = incoming.survey.peak
        frame = incoming.survey.movie.end
        loadingName = nil
        loading = nil
        if let source {
            sourceDirectory = incoming.survey.movie.isSample ? nil : source.deletingLastPathComponent()
            mode = .relief
            camera = .movie
            animate(to: .home, duration: 0.94)
        } else if let reframe {
            if let state = reframe.restore {
                frame = state.frame
                pin = state.pin
                mode = state.mode
                camera = state.camera
            } else {
                camera = mode == .flat ? .flat : .movie
                mode = .relief
                animate(to: .home, duration: 0.68)
            }
        }
    }

    private func failedImport(_ message: String, id: Int) {
        if generation == id { fail(message) }
    }

    func fail(_ message: String) {
        cancel()
        error = .movie(message)
    }

    func reportExportFailure() {
        cancel()
        error = .export
    }

    func cancel() {
        receipt = nil
        receiptTask?.cancel()
        generation += 1
        providerRequest?.cancel()
        providerRequest = nil
        operation?.cancel()
        timeout?.cancel()
        operation = nil
        timeout = nil
        reframing = false
        loadingName = nil
        loading = nil
        error = nil
        pause()
        stopMotion()
    }

    func clear() {
        cancel()
        history = History<Inspection>()
        sourceDirectory = nil
        previousAreas.removeAll()
        scene = nil
        frame = 0
        pin = 0
        mode = .relief
        camera = .home
        sensitivity = .balanced
    }

    func select(_ index: Int) {
        guard canInspect, let s = scene?.survey, s.arrival.indices.contains(index) else { return }
        pause()
        if pin != index, let inspection { history.record(inspection) }
        pin = index
        if s.arrival[index] > 0 { frame = Int(s.arrival[index]) }
    }

    private var inspection: Inspection? {
        guard let survey = scene?.survey else { return nil }
        return Inspection(area: survey.area, pin: pin, frame: frame, mode: mode, camera: flight?.to ?? camera)
    }

    func undoInspection() { navigate(backwards: true) }
    func redoInspection() { navigate(backwards: false) }

    private func navigate(backwards: Bool) {
        guard canInspect, let inspection else { return }
        var changed = history
        let destination = backwards ? changed.back(from: inspection) : changed.forward(from: inspection)
        guard let destination else { return }
        pause()
        if inspection.area == destination.area {
            history = changed
            pin = destination.pin
            frame = destination.frame
        } else {
            let step = Reframe(area: destination.area, restore: destination, history: changed)
            analyze(source: nil, isSample: false, sensitivity: sensitivity, reframe: step)
        }
    }

    var undoLabel: String {
        guard let last = history.previous else { return "Undo Pin" }
        return last.area == scene?.survey.area ? "Undo Pin" : "Undo Area"
    }

    var redoLabel: String {
        guard let next = history.next else { return "Redo Pin" }
        return next.area == scene?.survey.area ? "Redo Pin" : "Redo Area"
    }

    var areaTitle: String { scene?.survey.focused == true ? "Show Full Frame" : "Focus Around Pin" }
    var canFocus: Bool {
        guard canInspect, let survey = scene?.survey else { return false }
        return survey.focused || survey.area.around(pin) != survey.area
    }

    func toggleArea() {
        guard canFocus, let survey = scene?.survey else { return }
        focus(survey.focused ? StudyArea(full: survey.movie.grid) : survey.area.around(pin))
    }

    func focus(_ area: StudyArea) {
        guard canInspect, let inspection, area != inspection.area else { return }
        var changed = history
        changed.record(inspection)
        let step = Reframe(area: area, restore: nil, history: changed)
        analyze(source: nil, isSample: false, sensitivity: sensitivity, reframe: step)
    }

    func nudge(_ x: Int, _ y: Int) {
        guard let g = scene?.survey.grid else { return }
        select(g.index(pin % g.width + x, pin / g.width + y))
    }

    var canJumpToPin: Bool {
        guard canInspect, let survey = scene?.survey, survey.arrival.indices.contains(pin) else { return false }
        return survey.arrival[pin] != 0
    }

    func jumpToPin() {
        guard canJumpToPin, window?.attachedSheet == nil else { return }
        select(pin)
    }

    func peak() {
        if let survey = scene?.survey { select(survey.peak) }
    }

    func setMode(_ newMode: Projection, reset: Bool = false) {
        guard canInspect, mode != newMode || reset else { return }
        mode = newMode
        animate(to: newMode == .relief ? .home : newMode == .flat ? .flat : .movie, duration: 0.5)
    }

    func turn(_ x: Double, _ y: Double) {
        guard canInspect, mode == .relief else { return }
        momentum = 0
        guard x != 0 || y != 0 else { return }
        camera.turn(horizontal: x, vertical: y)
        // Take control of the pose without skipping the rest of the lift.
        flight?.takeOrientation(camera)
    }

    func coast(_ speed: Double) {
        guard canInspect, mode == .relief, !reduceMotion, abs(speed) > 0.15 else { return }
        momentum = min(4, max(-4, speed))
        startClock()
    }

    func seek(_ index: Int) {
        guard canInspect, let movie else { return }
        pause()
        frame = max(0, min(movie.end, index))
    }

    func togglePlay() {
        guard canInspect, let movie else { return }
        if playing { pause(); return }
        if frame == movie.end { frame = 0 }
        playStart = CACurrentMediaTime() - movie.times[frame]
        playing = true
        startClock()
    }

    func pause() { playing = false }

    func stopMotion() {
        if let flight { camera = flight.to }
        flight = nil
        momentum = 0
        if !playing { clock?.invalidate(); clock = nil }
    }

    private func animate(to target: Camera, duration: Double) {
        momentum = 0
        if reduceMotion { camera = target; flight = nil; return }
        flight = Flight(from: camera, to: target, start: CACurrentMediaTime(), duration: duration)
        startClock()
    }

    private func startClock() {
        guard clock == nil else { return }
        lastTick = CACurrentMediaTime()
        clock = MotionClock(window: window) { [weak self] now in self?.tick(at: now) }
    }

    private func tick(at now: Double) {
        let dt = min(0.06, max(0, now - lastTick))
        lastTick = now
        if let flight {
            if now >= flight.start + flight.duration {
                camera = flight.to
                self.flight = nil
            } else { camera = flight.sample(at: now) }
        }
        if abs(momentum) > 0.012 {
            camera.turn(horizontal: momentum * dt, vertical: 0)
            flight?.takeOrientation(camera)
            momentum *= exp(-6.6 * dt)
        } else { momentum = 0 }
        if playing, let movie {
            let elapsed = now - playStart
            let index = movie.playbackFrame(at: elapsed, after: frame)
            if frame != index { frame = index }
            if elapsed >= movie.duration { pause() }
        }
        if flight == nil && momentum == 0 && !playing {
            clock?.invalidate()
            clock = nil
        }
    }
}
