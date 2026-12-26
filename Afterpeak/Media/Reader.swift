import Foundation
import AVFoundation
import Accelerate

struct Orientation {
    let swap: Bool
    let flipX: Bool
    let flipY: Bool

    init(_ t: CGAffineTransform) {
        swap = abs(t.b) > abs(t.a)
        flipX = (swap ? t.c : t.a) < 0
        flipY = (swap ? t.b : t.d) < 0
    }

    func display(_ g: Grid) -> Grid {
        swap ? Grid(width: g.height, height: g.width) : g
    }

    func rotate(_ pixels: [UInt32], from input: Grid) -> [UInt32] {
        if !swap && !flipX && !flipY { return pixels }
        let out = display(input)
        var result = [UInt32](repeating: 0, count: input.count)
        for y in 0..<input.height {
            for x in 0..<input.width {
                let a = swap ? y : x
                let b = swap ? x : y
                let u = flipX ? out.width - 1 - a : a
                let v = flipY ? out.height - 1 - b : b
                result[v * out.width + u] = pixels[y * input.width + x]
            }
        }
        return result
    }
}

enum Reader {
    // Limits apply before allocation, and again to actual samples for VFR or
    // inaccurate metadata. No file cache, network loader or full-size frame history.
    static let byteBudget = 160 * 1024 * 1024
    static let maxFrames = 1_801

    static func dimensions(width: Int, height: Int) throws -> Grid {
        guard width >= 2, height >= 2, width <= 4096, height <= 4096, width * height <= 4096 * 2304,
              max(width, height) <= 16 * min(width, height) else { throw FilmError.tooLarge }
        return Grid(width: width, height: height)
    }

    /// Many screen captures hold the same image for seconds. Swift arrays
    /// share storage on copy so a repeated grid needs only another timestamp.
    /// Equality here is exact. A near match still represents a distinct grid.
    static func append(_ grid: [UInt32], to frames: inout [[UInt32]]) {
        if let last = frames.last, grid == last {
            frames.append(last)
        } else {
            frames.append(grid)
        }
    }

    static func read(_ url: URL, sample: Bool = false,
                     progress: @Sendable (Double) -> Void = { _ in }) async throws -> Movie {
        guard url.isFileURL, ["", "localhost"].contains(url.host?.lowercased() ?? "") else {
            throw FilmError.notLocal
        }
        guard ["mov", "mp4", "m4v"].contains(url.pathExtension.lowercased()) else { throw FilmError.noVideo }
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              values.isRegularFile == true, FileManager.default.isReadableFile(atPath: url.path) else {
            throw FilmError.unreadable
        }
        if values.isUbiquitousItem == true, values.ubiquitousItemDownloadingStatus == .notDownloaded {
            throw FilmError.notLocal
        }
        // Disallow external movie reference tracks, even inside a local container.
        let asset = AVURLAsset(url: url, options: [
            AVURLAssetReferenceRestrictionsKey: AVAssetReferenceRestrictions.forbidAll.rawValue
        ])
        do {
            return try await decode(asset, name: url.deletingPathExtension().lastPathComponent,
                                    sample: sample, progress: progress)
        } catch is CancellationError {
            asset.cancelLoading()
            throw CancellationError()
        } catch let issue as FilmError {
            throw issue
        } catch { throw FilmError.unsupported }
    }

    private static func decode(_ asset: AVURLAsset, name: String, sample: Bool,
                               progress: @Sendable (Double) -> Void) async throws -> Movie {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw FilmError.noVideo }
        try Task.checkCancellation()
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else { throw FilmError.timing }
        guard duration <= 30.002 else { throw FilmError.tooLong }
        let (size, transform, rate) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              size.width <= 4096, size.height <= 4096 else { throw FilmError.tooLarge }
        let original = try dimensions(width: Int(size.width), height: Int(size.height))
        let fps = rate.isFinite && rate > 0 ? Double(rate) : 60
        let estimate = max(2, Int(min(2_000, ceil(duration * fps))) + 4)
        let grid = original.scaled(toPixelCount: min(140_000, byteBudget / 4 / estimate))
        let orientation = Orientation(transform)

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        var frames = [[UInt32]]()
        var times = [Double]()
        var presentations = [CMTime]()
        var start: Double?
        var lastReport = -1.0
        try await readSamples(reader, output: output) { sampleBuffer in
            try Task.checkCancellation()
            guard let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            guard frames.count < maxFrames else { throw FilmError.tooManyFrames }
            guard frames.count < byteBudget / 4 / grid.count else { throw FilmError.tooMany }
            let presentation = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            let pts = presentation.seconds
            guard pts.isFinite else { throw FilmError.timing }
            if start == nil { start = pts }
            let time = pts - (start ?? pts)
            guard time <= 30.002, time > (times.last ?? -1) else { throw FilmError.timing }
            let scaled = try autoreleasepool { try resize(image, to: grid) }
            append(orientation.rotate(scaled, from: grid), to: &frames)
            times.append(time)
            presentations.append(presentation)
            if time / duration - lastReport >= 0.04 {
                lastReport = time / duration
                progress(min(0.96, lastReport))
            }
        }
        guard reader.status == .completed else { throw FilmError.unsupported }
        guard frames.count >= 2 else { throw FilmError.tooShort }
        return Movie(name: name.isEmpty ? "Untitled" : name, isSample: sample,
                     original: orientation.display(original), grid: orientation.display(grid),
                     frames: frames, times: times, duration: max(times.last ?? 0, duration),
                     reference: FrameSource(url: asset.url, points: presentations))
    }

    /// Reduce each buffer before asking the decoder for the next one. A
    /// borrowed buffer must stay inside the synchronous consume closure.
    private static func readSamples(_ reader: AVAssetReader, output: AVAssetReaderTrackOutput,
                                    consume: (CMSampleBuffer) throws -> Void) async throws {
        guard reader.canAdd(output) else { throw FilmError.unsupported }
        defer { if reader.status == .reading { reader.cancelReading() } }
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            let provider = reader.outputProvider(for: output)
            try reader.start()
            while let sample = try await provider.next() {
                try sample.withUnsafeSampleBuffer { try consume($0) }
            }
        } else {
            try readLegacySamples(reader, output: output, consume: consume)
        }
        #else
        try readLegacySamples(reader, output: output, consume: consume)
        #endif
    }

    #if compiler(>=6.2)
    @available(macOS, deprecated: 27.0, message: "Use the output provider on macOS 26 and later.")
    #endif
    private static func readLegacySamples(_ reader: AVAssetReader, output: AVAssetReaderTrackOutput,
                                          consume: (CMSampleBuffer) throws -> Void) throws {
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw FilmError.unsupported }
        while let sample = output.copyNextSampleBuffer() {
            try consume(sample)
        }
    }

    private static func resize(_ image: CVPixelBuffer, to target: Grid) throws -> [UInt32] {
        let w = CVPixelBufferGetWidth(image), h = CVPixelBufferGetHeight(image)
        _ = try dimensions(width: w, height: h)
        guard CVPixelBufferGetPixelFormatType(image) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { throw FilmError.unsupported }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(image) else { throw FilmError.unsupported }
        var input = vImage_Buffer(data: base, height: UInt(h), width: UInt(w), rowBytes: CVPixelBufferGetBytesPerRow(image))
        var output = [UInt32](repeating: 0, count: target.count)
        let status = output.withUnsafeMutableBytes { bytes in
            var dest = vImage_Buffer(data: bytes.baseAddress, height: UInt(target.height),
                                     width: UInt(target.width), rowBytes: target.width * 4)
            return vImageScale_ARGB8888(&input, &dest, nil, vImage_Flags(kvImageNoFlags))
        }
        guard status == kvImageNoError else { throw FilmError.unsupported }
        return output
    }
}
