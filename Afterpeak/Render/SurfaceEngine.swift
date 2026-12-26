import Foundation
import MetalKit

enum RenderIssue: LocalizedError {
    case gpu, memory, render
    var errorDescription: String? {
        switch self {
        case .gpu: return "Afterpeak couldn't start the 3D view. Check that your Mac supports Metal."
        case .memory: return "There's not enough graphics memory. Make the window smaller or try a smaller movie."
        case .render: return "Afterpeak couldn't draw the relief. Try reopening the movie."
        }
    }
}

struct Drawing {
    let extent: SIMD4<Float>
    let rotation: SIMD4<Float>
    let lens: SIMD4<Float>
    let surface: SIMD4<Float>
    let paper: SIMD4<Float>
    let origin: SIMD4<Float>

    init(_ view: Geometry, area: CGRect, dark: Bool, level: Double) {
        origin = SIMD4(Float(area.minX), Float(area.minY), Float(area.width), Float(area.height))
        extent = SIMD4(Float(view.grid.width), Float(view.grid.height), Float(view.sx), Float(view.sy))
        rotation = SIMD4(Float(view.c), Float(view.s), Float(view.cp), Float(view.sp))
        lens = SIMD4(Float(view.size.width), Float(view.size.height), Float(view.scale), Float(view.originY))
        surface = SIMD4(Float(view.height), Float(view.camera.raised), Float(view.camera.tint), Float(level))
        paper = dark ? SIMD4(26/255, 29/255, 30/255, 1) : SIMD4(247/255, 245/255, 237/255, 0)
    }
}

struct MeshData: Sendable {
    let field: [SIMD4<Float>]
    let indices: [UInt32]

    static func make(_ survey: Survey) throws -> MeshData {
        let grid = survey.grid
        let times = survey.movie.times.map { Float($0 / max(0.000001, survey.latest)) }
        let heights = survey.arrival.map { times[Int($0)] }
        var vertices = [SIMD4<Float>]()
        vertices.reserveCapacity(grid.count)
        let radii = 1...18
        let aspect = Float(max(grid.width, grid.height))
        // A small baked occlusion term anchors the ridges and leaves the actual
        // elevation data untouched. All lighting is independent of playback.
        for y in 0..<grid.height {
            try Task.checkCancellation()
            for x in 0..<grid.width {
                let t = heights[y * grid.width + x]
                var shadow: Float = 0
                for stride in radii {
                    let a = heights[grid.index(x - stride, y - stride)]
                    let b = heights[grid.index(x, y - stride)]
                    let c = heights[grid.index(x - stride, y)]
                    let rise = (max(a, max(b, c)) - t) * Float(grid.width) / Float(stride)
                    shadow += min(1, max(0, rise * 0.14)) / 18
                }
                // Smooth illumination over five samples, never the elevation.
                let dx = (heights[grid.index(x+2, y)] - heights[grid.index(x-2, y)]) * aspect * 0.25
                let dy = (heights[grid.index(x, y+2)] - heights[grid.index(x, y-2)]) * aspect * 0.25
                vertices.append(SIMD4(t, shadow, dx, dy))
            }
        }

        let row = grid.width + 2
        var indices = [UInt32]()
        indices.reserveCapacity((grid.width + 1) * (grid.height + 1) * 6)
        for y in 0...grid.height {
            for x in 0...grid.width {
                let a = UInt32(y * row + x)
                let b = a + UInt32(row)
                indices.append(a); indices.append(a + 1); indices.append(b)
                indices.append(b); indices.append(a + 1); indices.append(b + 1)
            }
        }
        return MeshData(field: vertices, indices: indices)
    }
}

final class SurfaceEngine {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let depth: MTLDepthStencilState
    private let surface: MTLRenderPipelineState
    private let background: MTLRenderPipelineState
    private let noPhoto: MTLTexture
    let samples: Int

    init() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let q = gpu.makeCommandQueue(),
              let file = Bundle(for: SurfaceEngine.self).url(forResource: "Surface", withExtension: "txt") else {
            throw RenderIssue.gpu
        }
        let lib = try gpu.makeLibrary(source: String(contentsOf: file, encoding: .utf8), options: nil)
        let count = gpu.supportsTextureSampleCount(4) ? 4 : 1
        func state(vertex: String, fragment: String) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = lib.makeFunction(name: vertex)
            descriptor.fragmentFunction = lib.makeFunction(name: fragment)
            descriptor.rasterSampleCount = count
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.depthAttachmentPixelFormat = .depth32Float
            return try gpu.makeRenderPipelineState(descriptor: descriptor)
        }
        let config = MTLDepthStencilDescriptor()
        config.depthCompareFunction = .lessEqual
        config.isDepthWriteEnabled = true
        guard let ds = gpu.makeDepthStencilState(descriptor: config) else { throw RenderIssue.gpu }
        let placeholder = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                                     width: 1, height: 1, mipmapped: false)
        placeholder.usage = .shaderRead
        guard let empty = gpu.makeTexture(descriptor: placeholder) else { throw RenderIssue.memory }
        noPhoto = empty
        device = gpu
        queue = q
        samples = count
        depth = ds
        surface = try state(vertex: "lift", fragment: "printPlate")
        background = try state(vertex: "backdrop", fragment: "paperShadow")
    }

    func encode(_ scene: Relief, view: Geometry, dark: Bool, frame: Int, level: Double,
                descriptor: MTLRenderPassDescriptor) throws -> MTLCommandBuffer {
        let colors = try scene.colors(at: frame, device: device)
        guard let command = queue.makeCommandBuffer(),
              let encoder = command.makeRenderCommandEncoder(descriptor: descriptor) else {
            throw RenderIssue.memory
        }
        command.label = "Afterpeak relief"
        let rect = scene.survey.area.unitRect(in: scene.survey.movie.grid)
        var values = Drawing(view, area: rect, dark: dark, level: level)
        let size = MemoryLayout<Drawing>.stride
        encoder.setVertexBytes(&values, length: size, index: 0)
        encoder.setFragmentBytes(&values, length: size, index: 0)
        encoder.setDepthStencilState(depth)
        encoder.setRenderPipelineState(background)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.setRenderPipelineState(surface)
        let sharp = scene.detail?.index == frame ? scene.detail?.texture : nil
        encoder.setFragmentTexture(sharp ?? noPhoto, index: 0)
        encoder.setVertexBuffer(scene.field, offset: 0, index: 1)
        encoder.setVertexBuffer(colors, offset: 0, index: 2)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: scene.indexCount,
                                      indexType: .uint32, indexBuffer: scene.indices, indexBufferOffset: 0)
        encoder.endEncoding()
        return command
    }
}

struct FrameTexture {
    let index: Int
    let image: CGImage
    let texture: MTLTexture

    static func make(_ frame: Int, movie: Movie, device: MTLDevice) async -> FrameTexture? {
        // Reader, SwiftUI's sampled image and the Metal surface interpret
        // the video RGB bytes as sRGB. A generator can attach a video transfer
        // profile to the same bytes, changing a still's tone on pause.
        guard let source = await movie.reference?.still(at: frame), !Task.isCancelled,
              source.width == movie.original.width, source.height == movie.original.height,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = source.copy(colorSpace: space) else { return nil }
        let loader = MTKTextureLoader(device: device)
        guard let texture = try? await loader.newTexture(cgImage: image, options: [
            .SRGB: false, .origin: MTKTextureLoader.Origin.topLeft,
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)
        ]) else { return nil }
        return FrameTexture(index: frame, image: image, texture: texture)
    }
}

final class Relief {
    let survey: Survey
    let engine: SurfaceEngine
    let field: MTLBuffer
    let indices: MTLBuffer
    let indexCount: Int
    private var photo: (index: Int, data: MTLBuffer)?

    // Read-only data for one area of the current movie. Leave frame-specific
    // buffers and high-resolution stills on their original Relief.
    struct AreaSnapshot {
        let survey: Survey
        let field: MTLBuffer
        let indices: MTLBuffer
        let indexCount: Int

        var bufferBytes: Int {
            max(field.allocatedSize, field.length) + max(indices.allocatedSize, indices.length)
        }
    }

    var areaSnapshot: AreaSnapshot {
        AreaSnapshot(survey: survey, field: field, indices: indices, indexCount: indexCount)
    }

    init(restoring snapshot: AreaSnapshot, engine: SurfaceEngine) {
        survey = snapshot.survey
        field = snapshot.field
        indices = snapshot.indices
        indexCount = snapshot.indexCount
        self.engine = engine
    }

    // Replaced on the main actor between draw calls. One pause, one still.
    var detail: FrameTexture?

    init(survey: Survey, mesh: MeshData, engine: SurfaceEngine) throws {
        let gpu = engine.device
        guard let samples = gpu.makeBuffer(bytes: mesh.field, length: mesh.field.count * 16, options: .storageModeShared),
              let order = gpu.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4, options: .storageModeShared)
        else { throw RenderIssue.memory }
        field = samples
        indices = order
        indexCount = mesh.indices.count
        self.engine = engine
        self.survey = survey
    }

    /// A print owns its mutable color cache and snapshots the current detail.
    /// Mesh buffers and loaded textures are read-only after construction.
    init(exporting scene: Relief, frame: Int) {
        survey = scene.survey
        engine = scene.engine
        field = scene.field
        indices = scene.indices
        indexCount = scene.indexCount
        photo = scene.photo?.index == frame ? scene.photo : nil
        detail = scene.detail?.index == frame ? scene.detail : nil
    }

    func colors(at frame: Int, device: MTLDevice) throws -> MTLBuffer {
        if let photo, photo.index == frame { return photo.data }
        let framePixels = survey.area.values(survey.movie.frames[frame], in: survey.movie.grid)
        guard let data = device.makeBuffer(bytes: framePixels, length: framePixels.count * 4, options: .storageModeShared)
        else { throw RenderIssue.memory }
        photo = (frame, data)
        return data
    }
}
