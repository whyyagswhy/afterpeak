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
        case .notLocal: return "Save a copy of the movie on this Mac, then open it here."
        case .unreadable: return "Check that you have permission to read the file. If it's in iCloud, download it first."
        case .noVideo: return "Choose a MOV, MP4 or M4V file with a video track that macOS can read."
        case .unsupported: return "Try exporting the movie as H.264 or HEVC, then open the new file."
        case .tooLong: return "Trim the movie to 30 seconds or less, then try again."
        case .tooLarge: return "This frame size or shape won't fit. Try a standard size such as 1920 × 1080."
        case .tooManyFrames: return "This movie has more than 1,801 frames. Trim it or export it at a lower frame rate."
        case .tooMany: return "The frames won't fit in memory. Trim the movie or export it at a lower frame rate."
        case .tooShort: return "Choose a movie with at least two frames so Afterpeak can compare them."
        case .timing: return "Afterpeak can't tell when the frames should play. Try exporting the movie again."
        case .timedOut: return "The movie took too long to open. Try a shorter clip saved on this Mac."
        case .multiple: return "Open one movie at a time."
        }
    }
}

func milliseconds(_ seconds: Double) -> String {
    Int((seconds * 1000).rounded()).formatted(.number.locale(Locale(identifier: "en_US")))
}
