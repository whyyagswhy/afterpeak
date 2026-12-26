import XCTest

final class TimelineTests: XCTestCase {
    func testPlaybackAbsorbsRefreshJitterAndCatchesUpAfterLongGap() {
        let grid = Grid(width: 2,height: 2)
        let frames = [[UInt32]](repeating: [0,0,0,0], count: 120)
        let at60 = Movie(name: "60", isSample: false, original: grid, grid: grid, frames: frames,
                         times: (0..<120).map { Double($0)/60 }, duration: 2)
        XCTAssertEqual(at60.playbackFrame(at: 0.034, after: 0), 1)
        XCTAssertEqual(at60.playbackFrame(at: 0.042, after: 1), 2)
        XCTAssertEqual(at60.playbackFrame(at: 0.005, after: 2), 2)
        XCTAssertEqual(at60.playbackFrame(at: 1.01, after: 1), 60)
        XCTAssertEqual(at60.playbackFrame(at: 2.01, after: 117), 119)
        let at120 = Movie(name: "120", isSample: false, original: grid, grid: grid, frames: frames,
                          times: (0..<120).map { Double($0)/120 }, duration: 1)
        XCTAssertEqual(at120.playbackFrame(at: 0.018, after: 0), 2)
    }

    func testPinHitCoversBothEdgesWithoutPullingTheWholeTrack() {
        let scale = TimelineScale(width: 825, duration: 2, frames: 120)
        for time in [0.0001, 1.6, 1.999] {
            let x = scale.x(for: time)
            for offset: Double in [-5,0,5] {
                XCTAssertTrue(scale.hitsPin(CGPoint(x: x+offset, y: 46), pinTime: time, height: 48))
            }
            XCTAssertFalse(scale.hitsPin(CGPoint(x: x, y: 22), pinTime: time, height: 48))
            XCTAssertFalse(scale.hitsPin(CGPoint(x: x+14, y: 44), pinTime: time, height: 48))
        }
        XCTAssertFalse(scale.hitsPin(CGPoint(x: scale.start, y: 44), pinTime: 0, height: 48))
    }

    func testSparsePresentationDoesNotImplySustainedActivity() {
        let scale = TimelineScale(width: 1460, duration: 4, frames: 2)
        let bars = scale.bars(times: [0, 2.5], counts: [0, 120])
        XCTAssertEqual(bars.filter { $0 > 0 }, [120])
        XCTAssertLessThan(scale.barWidth, 6)
        let index = bars.firstIndex(of: 120)!
        XCTAssertEqual(scale.start + Double(index) * scale.step, scale.x(for: 2.5), accuracy: scale.step / 2 + 1e-9)
    }

    func testPackingPreservesEventCountAndEndpoints() {
        for w: Double in [0, 100, 564.25, 1180, 3000] {
            let scale = TimelineScale(width: w, duration: 30, frames: 1801)
            let times = (0...1800).map { Double($0) / 60 }
            let counts = times.indices.map { $0 % 16 }
            let bars = scale.bars(times: times, counts: counts)
            XCTAssertEqual(bars.reduce(0, +), counts.reduce(0, +))
            XCTAssertEqual(scale.index(at: -1), 0)
            XCTAssertEqual(scale.index(at: 30), bars.count - 1)
            XCTAssertEqual(scale.seconds(at: -100), 0)
            XCTAssertEqual(scale.seconds(at: w + 100), 30)
            for time in times {
                XCTAssertEqual(scale.seconds(at: scale.x(for: time)), time, accuracy: 0.0000001)
            }
        }
    }

    func testUniformTimingDoesNotDevelopFalsePeaks() {
        let times = (0..<120).map { Double($0) / 60 }
        let compact = TimelineScale(width: 470, duration: 2, frames: 120)
        let packed = compact.bars(times: times, counts: [Int](repeating: 1, count: 120))
        XCTAssertTrue(packed.dropFirst().dropLast().allSatisfy { $0 == 2 })
        XCTAssertEqual(packed.reduce(0, +), 120)
        for width: Double in [724.6, 851, 1034, 1331] {
            let scale = TimelineScale(width: width, duration: 2, frames: 120)
            let bars = scale.bars(times: times, counts: [Int](repeating: 1, count: 120))
            XCTAssertEqual(bars.max(), 1)
            XCTAssertEqual(bars.reduce(0, +), 120)
        }
    }
}
