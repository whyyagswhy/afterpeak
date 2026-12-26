import Foundation

/// Use one scale for the bars, playhead and pointer. Leave gaps between sparse
/// samples and group nearby events when there isn't room for separate bars.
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
        // For a steady frame rate, fit a whole number of ticks into each frame.
        let n = max(1, frames)
        if n <= capacity {
            intervals = min(capacity, max(1, (minimum + n - 1) / n) * n)
        } else {
            // Group whole frames in narrow windows. Splitting frames across bars
            // can make a steady rhythm look uneven.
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
        // Give the ring a slightly larger hit target. Above it, the user can
        // still drag through the same time without snapping to the pin.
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
