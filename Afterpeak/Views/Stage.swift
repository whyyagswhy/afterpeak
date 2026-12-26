import SwiftUI
import MetalKit

struct Stage: NSViewRepresentable {
    let scene: Relief
    let revision: UInt
    let camera: Camera
    let frame: Int
    let dark: Bool
    let level: Double
    let mode: Projection
    let playingSource: Bool
    var onMeasure: () -> Void
    var onPick: (Int) -> Void
    var onFocus: (StudyArea) -> Void
    var onMarquee: (CGRect?) -> Void
    var onTurn: (Double, Double) -> Void
    var onEnd: (Double) -> Void
    var failure: (String) -> Void

    func makeNSView(context: Context) -> SurfaceView {
        let view = SurfaceView(frame: .zero, device: scene.engine.device)
        view.sampleCount = scene.engine.samples
        view.depthStencilPixelFormat = .depth32Float
        view.colorPixelFormat = .bgra8Unorm
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.isPaused = true
        view.presentsWithTransaction = true
        view.enableSetNeedsDisplay = false
        view.autoResizeDrawable = true
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.image)
        return view
    }

    func updateNSView(_ view: SurfaceView, context: Context) {
        let previous = view.stage
        view.stage = self
        if previous?.mode != mode || previous?.scene !== scene {
            view.resetGesture()
            view.window?.invalidateCursorRects(for: view)
        }
        view.requestFrame(changed: needsFrame(after: previous))
    }

    func needsFrame(after previous: Stage?) -> Bool {
        guard let previous, previous.scene === scene, previous.camera == camera, previous.dark == dark,
              previous.playingSource == playingSource else { return true }
        if playingSource { return false }
        if previous.level != level || previous.revision != revision { return true }
        if previous.frame == frame { return false }
        // A sharp still belongs to just one index, even when the grids match.
        if let sharp = scene.detail?.index, sharp == frame || sharp == previous.frame { return true }
        // Reader shares storage for exact holds. Compare live buffers in place
        // so a different picture never incurs a full pixel scan on the UI thread.
        let frames = scene.survey.movie.frames
        return frames[frame].withUnsafeBufferPointer { current in
            frames[previous.frame].withUnsafeBufferPointer { prior in
                current.baseAddress != prior.baseAddress
            }
        }
    }
}

final class SurfaceView: MTKView {
    var stage: Stage?
    private var down: CGPoint?
    private var hasDragged = false
    private var area: StudyArea?
    private var origin: Stage?
    private var last: CGPoint = .zero
    private var speed = 0.0
    private var lastTime = 0.0
    private var canTurn: Bool { stage?.mode == .relief }

    func resetGesture() {
        if window?.firstResponder === self { window?.makeFirstResponder(nil) }
        down = nil
        origin = nil
        area = nil
        hasDragged = false
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(visibleRect, cursor: canTurn ? .arrow : .crosshair)
    }

    override func cancelOperation(_ sender: Any?) {
        stage?.onMarquee(nil)
        resetGesture()
    }

    // SwiftUI has already advanced the pin, preview and transport when it
    // hands us a new Stage. Encode that same frame before it leaves this
    // update, instead of deferring the picture to a later display pass.
    private var dirty = true
    private var displayedSize = CGSize.zero
    private var drawing = false

    func requestFrame(changed: Bool = true) {
        if changed { dirty = true }
        // Retry a missing drawable or a resize even on a held picture.
        drawIfReady()
    }

    private func drawIfReady() {
        guard !drawing, stage != nil, window != nil, !bounds.isEmpty,
              drawableSize.width > 0, drawableSize.height > 0,
              dirty || displayedSize != drawableSize else { return }
        drawing = true
        defer { drawing = false }
        draw()
    }

    override func layout() {
        super.layout()
        drawIfReady()
    }

    override var isFlipped: Bool { true }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        requestFrame()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        requestFrame()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let stage, bounds.width > 0, bounds.height > 0,
              let descriptor = currentRenderPassDescriptor, let drawable = currentDrawable else { return }
        let view = Geometry(grid: stage.scene.survey.grid, size: bounds.size, camera: stage.camera)
        do {
            let command = try stage.scene.engine.encode(stage.scene, view: view, dark: stage.dark,
                                                        frame: stage.frame, level: stage.level, descriptor: descriptor)
            // Present with the surrounding Core Animation transaction.
            // Wait for scheduling only. The GPU can finish asynchronously.
            command.commit()
            command.waitUntilScheduled()
            drawable.present()
            dirty = false
            displayedSize = drawableSize
        } catch {
            DispatchQueue.main.async { stage.failure(error.localizedDescription) }
        }
    }

    // Only take AppKit focus during a direct gesture, so Escape reaches
    // cancelOperation without adding a duplicate stop to SwiftUI's Tab loop.
    override var acceptsFirstResponder: Bool { down != nil }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        down = p
        window?.makeFirstResponder(self)
        if !canTurn { stage?.onMeasure() }
        origin = stage
        area = nil
        last = p
        lastTime = event.timestamp
        hasDragged = false
        speed = 0
        if canTurn { stage?.onTurn(0,0) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down else { return }
        let p = convert(event.locationInWindow, from: nil)
        let outsideClick = hypot(p.x - down.x, p.y - down.y) > 3
        if outsideClick { hasDragged = true }
        guard hasDragged else { return }
        if !canTurn {
            // Shrinking the rectangle back to a point withdraws the selection.
            // Retain hasDragged so release cannot accidentally place a pin.
            if outsideClick {
                updateArea(from: down, to: p)
            } else {
                area = nil
                stage?.onMarquee(nil)
            }
            return
        }
        let dx = p.x - last.x
        let dt = max(1/120, event.timestamp - lastTime)
        speed = 0.55 * speed + 0.45 * dx * 0.007 / dt
        stage?.onTurn(dx * 0.007, (p.y - last.y) * 0.005)
        last = p
        lastTime = event.timestamp
    }

    private func updateArea(from a: CGPoint, to b: CGPoint) {
        guard let stage, let origin, stage.scene === origin.scene else { return }
        let survey = stage.scene.survey
        let field = Geometry(grid: survey.grid, size: bounds.size, camera: .flat)
        let start = field.unproject(a, at: 0)
        let end = field.unproject(b, at: 0)
        guard let crop = survey.area.enclosing(start, end) else { return }
        area = crop
        let u = CGPoint(x: Double(crop.x - survey.area.x) / Double(survey.grid.width),
                        y: Double(crop.y - survey.area.y) / Double(survey.grid.height))
        let v = CGPoint(x: u.x + Double(crop.grid.width)/Double(survey.grid.width),
                        y: u.y + Double(crop.grid.height)/Double(survey.grid.height))
        let p = field.project(u, height: 0)
        let q = field.project(v, height: 0)
        stage.onMarquee(CGRect(x: p.x, y: p.y, width: q.x-p.x, height: q.y-p.y))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            if area != nil { stage?.onMarquee(nil) }
            resetGesture()
        }
        guard let stage, let down else { return }
        if hasDragged {
            let end = convert(event.locationInWindow, from: nil)
            if let area, hypot(end.x - down.x, end.y - down.y) > 3 { stage.onFocus(area) }
            else if canTurn { stage.onEnd(event.timestamp - lastTime < 0.08 ? speed : 0) }
        } else {
            let p = convert(event.locationInWindow, from: nil)
            let g = Geometry(grid: stage.scene.survey.grid, size: bounds.size, camera: stage.camera)
            if let i = g.pick(p, survey: stage.scene.survey) { stage.onPick(i) }
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard canTurn else { return }
        let step = event.hasPreciseScrollingDeltas ? 0.004 : 0.045
        stage?.onTurn(event.scrollingDeltaX * step, event.scrollingDeltaY * step)
    }

    override func rotate(with event: NSEvent) {
        guard canTurn else { return }
        stage?.onTurn(Double(event.rotation) * .pi / 180, 0)
    }
}

struct AreaOutline: View {
    let rect: CGRect
    let geometry: Geometry
    let ink: Ink
    var body: some View {
        Canvas { ctx, size in
            let plate = Geometry(grid: geometry.grid, size: size, camera: .flat)
            let start = plate.project(.zero, height: 0)
            let end = plate.project(CGPoint(x: 1, y: 1), height: 0)
            var cutout = Path(CGRect(x: start.x, y: start.y, width: end.x-start.x, height: end.y-start.y))
            cutout.addRect(rect)
            ctx.fill(cutout, with: .color(.black.opacity(0.36)), style: FillStyle(eoFill: true))
            ctx.stroke(Path(rect), with: .color(.black.opacity(0.35)), lineWidth: 3)
            ctx.stroke(Path(rect), with: .color(.white), lineWidth: 1.5)
            for x in [rect.minX, rect.maxX] {
                for y in [rect.minY, rect.maxY] {
                    let corner = Path(CGRect(x: x-3, y: y-3, width: 6, height: 6))
                    ctx.fill(corner, with: .color(ink.marker))
                    ctx.stroke(corner, with: .color(.white), lineWidth: 1.25)
                }
            }
        }
    }
}
