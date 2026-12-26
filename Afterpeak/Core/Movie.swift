import Foundation
import CoreGraphics

struct Grid: Equatable, Sendable {
    let width: Int
    let height: Int
    var count: Int { width * height }
    var aspect: Double { Double(width) / Double(height) }

    func index(_ x: Int, _ y: Int) -> Int {
        max(0, min(height - 1, y)) * width + max(0, min(width - 1, x))
    }

    func center(_ i: Int) -> CGPoint {
        CGPoint(x: (Double(i % width) + 0.5) / Double(width),
                y: (Double(i / width) + 0.5) / Double(height))
    }

    func scaled(toPixelCount count: Int) -> Grid {
        let scale = min(1, sqrt(Double(count) / Double(self.count)), 640 / Double(max(width, height)))
        return Grid(width: max(2, Int(Double(width) * scale)), height: max(2, Int(Double(height) * scale)))
    }
}

struct Movie: Sendable {
    let id = UUID()
    let name: String
    let isSample: Bool
    let original: Grid
    let grid: Grid
    // Each word stores a single opaque little-endian BGRA sample.
    let frames: [[UInt32]]
    let times: [Double]
    let duration: Double
    var reference: FrameSource? = nil
    var end: Int { frames.count - 1 }

    func frame(at seconds: Double) -> Int {
        // Last presentation at or before the playhead, including variable-rate movies.
        var lo = 0, hi = times.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if times[mid] <= seconds { lo = mid + 1 } else { hi = mid }
        }
        return max(0, lo - 1)
    }

    /// A changing refresh interval can put the predicted time just over two
    /// source frames ahead. Give the intervening frame one tick when the
    /// discrepancy is small. Longer gaps catch up directly to presentation time.
    func playbackFrame(at seconds: Double, after old: Int) -> Int {
        let due = max(old, frame(at: seconds))
        if due == old + 2, seconds < duration,
           times[due] - times[due - 1] >= 0.012,
           seconds - times[due - 1] <= 0.025 {
            return old + 1
        }
        return due
    }

    func image(at frame: Int) -> CGImage? {
        let data = frames[frame].withUnsafeBytes { Data($0) }
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: grid.width, height: grid.height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: grid.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)],
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

enum Sensitivity: Int, CaseIterable, Sendable {
    case low = 48, balanced = 24, high = 10

    var name: String {
        switch self {
        case .low: return "Low"
        case .balanced: return "Medium"
        case .high: return "High"
        }
    }
}

enum FilmError: Error, Equatable, LocalizedError {
    case notLocal, unreadable, noVideo, unsupported, tooLong, tooLarge, tooManyFrames, tooMany, tooShort, timing, timedOut, multiple

    var errorDescription: String? {
        switch self {
        case .notLocal: return "Choose a movie stored on this Mac."
        case .unreadable: return "The movie couldn’t be read. Check access or choose another file."
        case .noVideo: return "This file has no readable video track. Try a MOV, MP4 or M4V recording."
        case .unsupported: return "This movie couldn’t be decoded. Try a local H.264 or HEVC export."
        case .tooLong: return "Choose a shorter take. Afterpeak reads up to 30 seconds at a time."
        case .tooLarge: return "Choose a movie up to 4K. This frame size is outside the supported range."
        case .tooManyFrames: return "This clip exceeds 1,801 frames. Trim it or choose a lower frame rate."
        case .tooMany: return "This take needs too much memory. Try a shorter or lower frame-rate clip."
        case .tooShort: return "A single frame can’t show movement. Choose a movie with at least two frames."
        case .timing: return "The frames don’t have a usable timeline. Try exporting the clip again."
        case .timedOut: return "Reading took too long. Try a shorter clip stored directly on this Mac."
        case .multiple: return "Drop one movie at a time to make a relief."
        }
    }
}

func milliseconds(_ seconds: Double) -> String {
    Int((seconds * 1000).rounded()).formatted(.number.locale(Locale(identifier: "en_US")))
}
