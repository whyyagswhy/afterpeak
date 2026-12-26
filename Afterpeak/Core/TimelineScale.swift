import Foundation

/// Horizontally align the scrubbing target, the measured times and the drawn
/// playhead. Sparse recordings leave empty space instead of stretching a
/// single result across seconds. Dense movies aggregate neighboring events.
struct TimelineScale {
    let duration: Double
    let start: Double
    let span: Double
    let intervals: Int

    init(width: Double, duration: Double, frames: Int) {
        self.duration = max(0.000001, duration)
        start = min(5, max(0, width * 0.25))
        span = max(1, width - 2 * start)
        let capacity = max(1, Int(span / 4.9))
        let minimum = max(1, Int(ceil(span / 11)))
        // Prefer a whole number of ticks per presentation at constant rate.
        let n = max(1, frames)
        if n <= capacity {
            intervals = min(capacity, max(1, (minimum + n - 1) / n) * n)
        } else {
            // Use a whole number of frames per bar when the window narrows.
            // A regular cadence should not acquire a sawtooth pattern.
            let perBar = (n + capacity - 1) / capacity
            intervals = max(1, n / perBar)
        }
    }

    var step: Double { span / Double(intervals) }
    var barWidth: Double { min(5.3, max(1, step * 0.68)) }
    func x(for time: Double) -> Double {
        start + min(1, max(0, time / duration)) * span
    }

    func seconds(at x: Double) -> Double {
        min(1, max(0, (x - start) / span)) * duration
    }

    func hitsPin(_ point: CGPoint, pinTime: Double, height: Double) -> Bool {
        guard pinTime > 0 else { return false }
        // Cover the visible dot and a small halo, leaving the entire upper
        // part of the graph available for unsnapped scrubbing.
        return hypot(point.x - x(for: pinTime), point.y - (height - 4)) <= 8
    }

    func index(at time: Double) -> Int {
        max(0, min(intervals, Int(((x(for: time) - start) / step + 1e-9).rounded())))
    }

    func bars(times: [Double], counts: [Int]) -> [Int] {
        var result = [Int](repeating: 0, count: intervals + 1)
        for (time, count) in zip(times, counts) where count > 0 {
            result[index(at: time)] += count
        }
        return result
    }
}
