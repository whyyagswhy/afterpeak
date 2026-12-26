import Foundation
import CoreGraphics
import simd

struct Survey: Sendable {
    let movie: Movie
    let sensitivity: Sensitivity
    // One immutable full grid per visited sensitivity, shared across crops.
    // Keeping these on the value ties their lifetime to this movie alone.
    private let arrivals: [Sensitivity: [UInt16]]
    let area: StudyArea
    let arrival: [UInt16]
    let histogram: [Int]
    let peak: Int
    let peakFrame: Int
    let wholeFramePeak: Int
    let changed: Int

    var grid: Grid { area.grid }
    var focused: Bool { area.grid != movie.grid }
    func fullIndex(_ index: Int) -> Int { area.sourceIndex(index, in: movie.grid) }

    var wholeLatest: Double { movie.times[wholeFramePeak] }
    var latest: Double { movie.times[peakFrame] }

    static func measure(_ movie: Movie, sensitivity: Sensitivity, area: StudyArea? = nil) throws -> Survey {
        let all = try scan(movie, sensitivity: sensitivity)
        return try summarize(movie, sensitivity, [sensitivity: all], area ?? StudyArea(full: movie.grid))
    }

    func changingSensitivity(to value: Sensitivity) throws -> Survey {
        var known = arrivals
        if known[value] == nil {
            known[value] = try Self.scan(movie, sensitivity: value)
        }
        return try Self.summarize(movie, value, known, area)
    }

    /// A sample settles one presentation after its LAST excursion from the
    /// final color's tolerance band. A return to the starting color counts.
    /// Consecutive-frame subtraction would miss slow, sub-threshold fades.
    private static func scan(_ movie: Movie, sensitivity: Sensitivity) throws -> [UInt16] {
        let grid = movie.grid
        let n = grid.count
        guard movie.end >= 1 else { throw FilmError.tooShort }
        guard movie.end <= Int(UInt16.max), movie.times.count == movie.frames.count,
              movie.frames.allSatisfy({ $0.count == n }), n > 0 else { throw FilmError.unsupported }
        var arrival = [UInt16](repeating: 0, count: n)
        let terminal = movie.frames[movie.end]
        let limit = sensitivity.rawValue
        var changed = 0
        try terminal.withUnsafeBufferPointer { reference in
            try arrival.withUnsafeMutableBufferPointer { result in
                let group = SIMD16<UInt16>.scalarCount
                let finalBytes = UnsafeRawBufferPointer(reference)
                let stampBytes = UnsafeRawBufferPointer(result)
                for k in (0..<movie.end).reversed() {
                    try Task.checkCancellation()
                    let frame = movie.frames[k]
                    // The later identical presentation already had the last
                    // chance to be out of tolerance at any of these samples.
                    if frame == movie.frames[k + 1] { continue }
                    frame.withUnsafeBufferPointer { pixels in
                        let bytes = UnsafeRawBufferPointer(pixels)
                        // Reject complete groups only when every stamp is already set
                        // or all channel deltas fit. Alpha can only send a group to
                        // the RGB test below. A partial group always takes that path.
                        for start in stride(from: 0, to: n, by: group) {
                            let stop = min(n, start + group)
                            if stop - start == group {
                                let marked = stampBytes.loadUnaligned(fromByteOffset: start * 2, as: SIMD16<UInt16>.self)
                                if simd_reduce_min(marked) > 0 { continue }
                                let current = bytes.loadUnaligned(fromByteOffset: start * 4, as: SIMD64<UInt8>.self)
                                let last = finalBytes.loadUnaligned(fromByteOffset: start * 4, as: SIMD64<UInt8>.self)
                                let difference = simd_max(current, last) &- simd_min(current, last)
                                if simd_reduce_max(difference) <= limit { continue }
                            }
                            for i in start..<stop where result[i] == 0 {
                                let a = pixels[i], b = reference[i]
                                if a == b { continue }
                                if abs(Int(a & 255) - Int(b & 255)) > limit ||
                                    abs(Int((a >> 8) & 255) - Int((b >> 8) & 255)) > limit ||
                                    abs(Int((a >> 16) & 255) - Int((b >> 16) & 255)) > limit {
                                    result[i] = UInt16(k + 1)
                                    changed += 1
                                }
                            }
                        }
                    }
                    if changed == n { break }
                }
            }
        }
        return arrival
    }

    func examining(_ area: StudyArea) throws -> Survey {
        try Self.summarize(movie, sensitivity, arrivals, area)
    }

    private static func summarize(_ movie: Movie, _ sensitivity: Sensitivity,
                                  _ arrivals: [Sensitivity: [UInt16]], _ area: StudyArea) throws -> Survey {
        guard let all = arrivals[sensitivity], area.contains(in: movie.grid) else { throw FilmError.unsupported }
        try Task.checkCancellation()
        let grid = area.grid
        let n = grid.count
        let arrival = area.values(all, in: movie.grid)
        let latest = Int(arrival.max() ?? 0)
        var histogram = [Int](repeating: 0, count: movie.frames.count)
        var candidates = [Int]()
        var changed = 0
        for i in arrival.indices where arrival[i] > 0 {
            let frame = Int(arrival[i])
            histogram[frame] += 1
            changed += 1
            if frame == latest { candidates.append(i) }
        }
        // Place the default pin inside a plateau rather than at an arbitrary edge.
        // This chooses a representative cell without filtering away any outliers.
        let center = grid.index(grid.width / 2, grid.height / 2)
        var winner = center
        if !candidates.isEmpty {
            // A two-pass city-block distance transform maximizes the amount
            // of peak surrounding the pin. Break ties near the centroid.
            let cx = Double(candidates.reduce(0) { $0 + $1 % grid.width }) / Double(candidates.count)
            let cy = Double(candidates.reduce(0) { $0 + $1 / grid.width }) / Double(candidates.count)
            var distance = [Int](repeating: 0, count: n)
            for i in candidates {
                let left = i % grid.width > 0 ? distance[i - 1] : 0
                let up = i >= grid.width ? distance[i - grid.width] : 0
                distance[i] = min(left, up) + 1
            }
            var best = -Double.infinity
            for i in candidates.reversed() {
                let x = i % grid.width, y = i / grid.width
                let right = x < grid.width - 1 ? distance[i + 1] : 0
                let down = y < grid.height - 1 ? distance[i + grid.width] : 0
                distance[i] = min(distance[i], min(right, down) + 1)
                let d = hypot(Double(x) - cx, Double(y) - cy)
                let score = Double(distance[i]) - d / Double(grid.width + grid.height)
                if score > best { winner = i; best = score }
            }
        }
        return Survey(movie: movie, sensitivity: sensitivity, arrivals: arrivals, area: area,
                      arrival: arrival, histogram: histogram,
                      peak: winner, peakFrame: latest, wholeFramePeak: Int(all.max() ?? 0), changed: changed)
    }

    /// A paused frame can have a different pixel density from the grid.
    /// Convert through the area on the full movie, never the zoomed viewport.
    func imageInArea(_ image: CGImage) -> CGImage? {
        guard focused else { return image }
        let unit = area.unitRect(in: movie.grid)
        let pixels = unit.applying(CGAffineTransform(scaleX: CGFloat(image.width), y: CGFloat(image.height)))
        let rect = CGRect(x: pixels.minX.rounded(), y: pixels.minY.rounded(),
                          width: max(1, pixels.maxX.rounded() - pixels.minX.rounded()),
                          height: max(1, pixels.maxY.rounded() - pixels.minY.rounded()))
        return image.cropping(to: rect)
    }

    /// Fraction of the points that changed at all, excluding static background.
    func completion(at frame: Int) -> String {
        guard changed > 0 else { return "Still" }
        if frame >= peakFrame { return "100%" }
        let count = histogram.prefix(max(0, frame + 1)).reduce(0, +)
        guard count > 0 else { return "0%" }
        let percent = (Double(count) / Double(changed) * 100).rounded()
        if percent < 1 { return "<1%" }
        if percent >= 100 { return ">99%" }
        return String(Int(percent)) + "%"
    }

    /// The sentinel at frame zero denotes a location that was always in
    /// tolerance. Reading it aloud as a timestamp would imply a real event.
    func spokenReading(at cell: Int) -> String {
        guard changed > 0 else { return "No change at this sensitivity." }
        let last = milliseconds(latest)
        if arrival[cell] == peakFrame {
            return "The pin marks the last change at \(last) milliseconds."
        }
        let pin = arrival[cell] == 0 ? "No change at the pin." : "This point settled at \(milliseconds(time(cell))) milliseconds."
        return "\(pin) Last change at \(last) milliseconds."
    }

    func time(_ cell: Int) -> Double { movie.times[Int(arrival[cell])] }

    func height(_ cell: Int) -> Double {
        latest > 0 ? time(cell) / latest : 0
    }
}
