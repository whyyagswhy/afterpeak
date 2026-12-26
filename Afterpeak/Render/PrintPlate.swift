import AppKit
import MetalKit

extension SurfaceEngine {
    func printImage(scene: Relief, geometry: Geometry, frame: Int, level: Double, dark: Bool) throws -> CGImage {
        let w = Int(geometry.size.width) * 2, h = Int(geometry.size.height) * 2
        func texture(_ format: MTLPixelFormat, msaa: Bool) throws -> MTLTexture {
            let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            t.textureType = msaa && samples > 1 ? .type2DMultisample : .type2D
            t.storageMode = msaa ? .private : .shared
            t.sampleCount = msaa ? samples : 1
            t.usage = .renderTarget
            guard let result = device.makeTexture(descriptor: t) else { throw RenderIssue.memory }
            return result
        }
        let target = try texture(.bgra8Unorm, msaa: false)
        let descriptor = MTLRenderPassDescriptor()
        let color = descriptor.colorAttachments[0]!
        if samples > 1 {
            color.texture = try texture(.bgra8Unorm, msaa: true)
            color.resolveTexture = target
            color.storeAction = .multisampleResolve
        } else {
            color.texture = target
            color.storeAction = .store
        }
        color.loadAction = .clear
        descriptor.depthAttachment.texture = try texture(.depth32Float, msaa: true)
        descriptor.depthAttachment.clearDepth = 1
        descriptor.depthAttachment.loadAction = .clear
        let buffer = try encode(scene, view: geometry, dark: dark, frame: frame, level: level, descriptor: descriptor)
        buffer.commit()
        buffer.waitUntilCompleted()
        guard buffer.status == .completed else { throw RenderIssue.render }
        var data = Data(count: w * h * 4)
        data.withUnsafeMutableBytes { p in
            target.getBytes(p.baseAddress!, bytesPerRow: w*4, from: MTLRegionMake2D(0,0,w,h), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: data as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: w*4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)],
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw RenderIssue.render }
        return image
    }
}

enum PrintPlate {
    /// Keep the printed comparison within the selected sample rectangle.
    /// A recording may have unrelated material outside it.
    static func reference(_ survey: Survey, frame: Int) -> CGImage? {
        guard let source = survey.movie.image(at: frame) else { return nil }
        return survey.imageInArea(source)
    }

    private static func stamp(_ image: CGImage, grid: Grid, pin: Int, ink: Ink, in ctx: CGContext) {
        let scale = min(110 / Double(grid.width), 66 / Double(grid.height))
        let w = Double(grid.width) * scale, h = Double(grid.height) * scale
        let rect = CGRect(x: 95-w/2, y: 54-h/2, width: w, height: h)
        let outline = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        ctx.saveGState()
        outline.addClip()
        ctx.translateBy(x: rect.minX,y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
        NSColor(ink.rule).setStroke()
        outline.lineWidth = 0.8
        outline.stroke()
        let location = grid.center(pin)
        let ring = NSBezierPath(ovalIn: CGRect(x: rect.minX + location.x*w-3.25,
                                                y: rect.minY + location.y*h-3.25,
                                                width: 6.5, height: 6.5))
        NSColor.black.withAlphaComponent(0.7).setStroke()
        ring.lineWidth = 3.5
        ring.stroke()
        NSColor.white.setStroke()
        ring.lineWidth = 1.5
        ring.stroke()
    }

    static func png(scene: Relief, camera: Camera, pin: Int, frame: Int, level: Double, dark: Bool) throws -> Data {
        let survey = scene.survey
        let movie = survey.movie
        let geometry = Geometry(grid: survey.grid, size: CGSize(width: 1152, height: 614), camera: camera)
        let photo = try scene.engine.printImage(scene: scene, geometry: geometry, frame: frame, level: level, dark: dark)
        guard let ctx = CGContext(data: nil, width: 2400, height: 1680, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw RenderIssue.memory }
        ctx.scaleBy(x: 2, y: 2)
        let ink = Ink(dark: dark)
        let main = NSColor(ink.primary), secondary = NSColor(ink.secondary)
        ctx.setFillColor(NSColor(ink.stock).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 840))
        ctx.draw(photo, in: CGRect(x: 24, y: 118, width: 1152, height: 614))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        ctx.translateBy(x: 0, y: 840)
        ctx.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

        func label(_ s: String, _ x: Double, _ y: Double, _ w: Double, _ font: NSFont,
                   color: NSColor, align: NSTextAlignment = .left) {
            let style = NSMutableParagraphStyle()
            style.lineBreakMode = .byTruncatingMiddle
            style.alignment = align
            (s as NSString).draw(in: CGRect(x: x, y: y, width: w, height: 52),
                                 withAttributes: [.foregroundColor: color, .font: font, .paragraphStyle: style])
        }
        let small = NSFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        let body = NSFont.systemFont(ofSize: 16, weight: .medium)
        let name = NSFont(name: "Baskerville", size: 36) ?? NSFont.systemFont(ofSize: 34)
        let sourceFrame = camera.tint < 0.5
        let map = camera.raised < 0.5
        let view = sourceFrame ? "FRAME" : map ? "MAP" : "RELIEF"
        let scopeName = (movie.isSample ? "SAMPLE" : "LOCAL") + (survey.focused ? " AREA" : " MOVIE")
        var start = 40.0
        if !sourceFrame, let reference = reference(survey, frame: frame) {
            stamp(reference, grid: survey.grid, pin: pin, ink: ink, in: ctx)
            start = 170
        }
        label("AFTERPEAK    /    \(view)    ·    \(scopeName)", start, 24, 727-start, small,
              color: NSColor(ink.accent))
        let title = movie.name.components(separatedBy: .newlines).joined(separator: " ")
        label(title, start-1, 44, 727-start, name, color: main)
        label("FRAME \(frame+1) OF \(movie.frames.count)    ·    \(milliseconds(movie.times[frame])) ms",
              740, 26, 420, small, color: secondary, align: .right)
        let detail = survey.arrival[pin] == 0 ? "Still" : milliseconds(survey.time(pin)) + " ms"
        let reading = survey.changed > 0 && survey.arrival[pin] == survey.peakFrame ? "Last to settle" :
                      survey.arrival[pin] == 0 ? "At pin" : "Pin settled"
        label(reading + "   " + detail, 732, 53, 428, .monospacedDigitSystemFont(ofSize: 23, weight: .medium),
              color: main, align: .right)
        NSColor(ink.rule).setFill()
        for y in [102,728] { NSRect(x: 40,y: y,width: 1120,height: 1).fill() }
        let p = geometry.project(survey.grid.center(pin), height: survey.height(pin))
        let ring = NSBezierPath(ovalIn: NSRect(x: 24+p.x-7, y: 108+p.y-7, width: 14, height: 14))
        NSColor.black.withAlphaComponent(0.78).setFill()
        ring.fill()
        NSColor.white.setStroke()
        ring.lineWidth = 2.5
        ring.stroke()
        let message: String
        if sourceFrame { message = "Source frame. The ring marks the selected sample." }
        else if survey.changed == 0 { message = "No change crossed the chosen threshold." }
        else if level >= 1 && survey.focused && survey.latest < survey.wholeLatest {
            message = "This area settled \(milliseconds(survey.wholeLatest - survey.latest)) ms before the full frame."
        }
        else if level < 1 { message = "\(survey.completion(at: frame)) of the changing area settled. Pale areas settle later." }
        else if map { message = "Warm colors mark later changes. Gray areas stayed still." }
        else { message = "The areas that settled last rise highest." }
        label(message, 40, 749, 670, body, color: main)
        let origin = survey.fullIndex(pin)
        let scope = survey.focused ? "   ·   Area \(survey.grid.width) × \(survey.grid.height)" : ""
        label("\(movie.grid.width) × \(movie.grid.height) grid\(scope)   ·   RGB tolerance \(survey.sensitivity.rawValue)/255   ·   x \(origin % movie.grid.width+1)  y \(origin / movie.grid.width+1)",
              40, 784, 720, small, color: secondary)
        if survey.changed > 0 && sourceFrame {
            label(survey.focused ? "AREA SETTLED" : "FULL FRAME SETTLED", 839, 750, 321, small,
                  color: secondary, align: .right)
            label(milliseconds(survey.latest) + " ms", 839, 776, 321,
                  .monospacedDigitSystemFont(ofSize: 21, weight: .medium), color: main, align: .right)
        } else if survey.changed > 0 {
            NSGradient(colors: ink.ramp.map { NSColor($0) })?.draw(in: CGRect(x: 839, y: 756, width: 321, height: 8), angle: 0)
            label("0 ms", 839, 783, 110, small, color: secondary)
            label("Last change   \(milliseconds(survey.latest)) ms", 930, 783, 230, small, color: main, align: .right)
        }
        guard let image = ctx.makeImage(),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw RenderIssue.render
        }
        return png
    }
}
