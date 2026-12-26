import XCTest
import Foundation

final class SurveyTests: XCTestCase {
    private func film(_ levels: [UInt32], times: [Double]? = nil) -> Movie {
        let grid = Grid(width: 2, height: 2)
        return Movie(name: "Unit", isSample: false, original: grid, grid: grid,
                     frames: levels.map { [$0, 84, 84, 84] },
                     times: times ?? levels.indices.map { Double($0) / 30 },
                     duration: times?.last ?? Double(levels.count) / 30)
    }

    func testSlowFadeAndStrictBoundary() throws {
        let s = try Survey.measure(film([0, 8, 16, 24, 32, 40]), sensitivity: .balanced)
        XCTAssertEqual(s.arrival, [2,0,0,0])
        XCTAssertEqual(s.histogram, [0,0,1,0,0,0])
        XCTAssertEqual(s.changed, 1)
        XCTAssertEqual(s.peak, 0)
    }

    func testFinalReturnAndVariableTime() throws {
        let s = try Survey.measure(film([20, 200, 20, 20], times: [0,0.025,0.157,0.17]), sensitivity: .balanced)
        XCTAssertEqual(s.latest, 0.157, accuracy: 0.0001)
        XCTAssertEqual(s.movie.frame(at: 0.155), 1)
        XCTAssertEqual(s.movie.frame(at: 0.157), 2)
        XCTAssertEqual(s.movie.frame(at: 20), 3)
        XCTAssertEqual(s.movie.frame(at: -2), 0)
        XCTAssertEqual(s.height(0), 1)
    }

    func testAllChannelsAndAlpha() throws {
        for shift in [0, 8, 16] {
            let s = try Survey.measure(film([25 << shift, 0]), sensitivity: .balanced)
            XCTAssertEqual(s.peakFrame, 1)
        }
        XCTAssertEqual(try Survey.measure(film([255 << 24,0]), sensitivity: .high).changed, 0)
    }

    func testSharingExactHoldsPreservesTimingsAndSmallChanges() throws {
        let g = Grid(width: 40, height: 30)
        var buffer: [[UInt32]] = []
        for level: UInt32 in [0, 0, 0, 0, 1, 255, 255] {
            Reader.append([UInt32](repeating: level, count: g.count), to: &buffer)
        }
        XCTAssertEqual(buffer.count, 7)
        buffer[0].withUnsafeBufferPointer { a in
            buffer[3].withUnsafeBufferPointer { b in XCTAssertEqual(a.baseAddress, b.baseAddress) }
            buffer[4].withUnsafeBufferPointer { c in XCTAssertNotEqual(a.baseAddress, c.baseAddress) }
        }
        let movie = Movie(name: "Holds", isSample: false, original: g, grid: g, frames: buffer,
                          times: [0, 0.1, 1.1, 2.7, 2.9, 3.4, 3.7], duration: 4)
        let survey = try Survey.measure(movie, sensitivity: .balanced)
        XCTAssertEqual(survey.changed, g.count)
        XCTAssertEqual(survey.peakFrame, 5)
        XCTAssertEqual(survey.latest, 3.4)
        XCTAssertEqual(survey.histogram, [0, 0, 0, 0, 0, g.count, 0])
    }

    func testAnIsolatedOutlierCanStartOrEndAGroup() throws {
        let grid = Grid(width: 33, height: 2)
        let terminal = [UInt32](repeating: 0x808080, count: grid.count)
        for sensitivity in Sensitivity.allCases {
            let delta = UInt32(sensitivity.rawValue)
            let boundary = [UInt32](repeating: 0x808080 + 0x010101 * delta, count: grid.count)
            for i in terminal.indices {
                var frame = boundary
                frame[i] += UInt32(1) << (8 * (i % 3))
                let input = Movie(name: "Outlier", isSample: false, original: grid, grid: grid,
                                  frames: [frame, boundary, terminal], times: [0, 0.2, 0.3], duration: 0.4)
                let result = try Survey.measure(input, sensitivity: sensitivity)
                XCTAssertEqual(result.changed, 1)
                XCTAssertEqual(result.peak, i)
                XCTAssertEqual(result.peakFrame, 1)
            }
        }
    }

    func testPackedSamplesMatchLastExcursionForEveryTailAndChannel() throws {
        // With an odd height, varying the width exercises every possible SIMD tail.
        // Vary alpha separately and check values on either side of the threshold.
        var seed: UInt32 = 112
        func random() -> UInt32 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return seed
        }
        for width in 2...67 {
            let grid = Grid(width: width, height: 3)
            let final = (0..<grid.count).map { _ in random() }
            let times = (0...8).map { Double($0 * $0) / 120 }
            for sensitivity in Sensitivity.allCases {
                let threshold = sensitivity.rawValue
                var frames = [[UInt32]]()
                for k in 0..<8 {
                    var frame = final
                    for i in frame.indices {
                        let shift = 8 * ((i + k) % 3)
                        let value = Int((final[i] >> shift) & 255)
                        let distance = threshold + Int(random() % 3) - 1
                        let channel = value >= 128 ? value - distance : value + distance
                        if i % 11 != 0 {
                            frame[i] &= ~(UInt32(255) << shift)
                            frame[i] |= UInt32(channel) << shift
                        }
                        frame[i] ^= random() & 0xff00_0000
                    }
                    frames.append(k == 5 ? frames[4] : frame)
                }
                frames.append(final)
                let movie = Movie(name: "Boundary", isSample: false, original: grid, grid: grid,
                                  frames: frames, times: times, duration: 0.6)
                var expected = [UInt16](repeating: 0, count: grid.count)
                for k in 0..<movie.end {
                    for i in expected.indices {
                        for shift in [0, 8, 16] {
                            let sample = Int((frames[k][i] >> shift) & 255)
                            let terminal = Int((final[i] >> shift) & 255)
                            if abs(sample - terminal) > threshold { expected[i] = UInt16(k + 1) }
                        }
                    }
                }
                let survey = try Survey.measure(movie, sensitivity: sensitivity)
                XCTAssertEqual(survey.arrival, expected, "Width \(width), sensitivity \(sensitivity)")
                XCTAssertEqual(survey.changed, expected.filter { $0 != 0 }.count)
            }
        }
    }

    func testUnchangedAndTolerance() throws {
        let flat = try Survey.measure(film([255,255]), sensitivity: .high)
        XCTAssertEqual(flat.latest, 0)
        XCTAssertEqual(flat.height(1), 0)
        XCTAssertEqual(flat.changed, 0)
        XCTAssertEqual(try Survey.measure(film([0,12]), sensitivity: .high).changed, 1)
        XCTAssertEqual(try Survey.measure(film([0,12]), sensitivity: .balanced).changed, 0)
        XCTAssertEqual(try Survey.measure(film([0,44]), sensitivity: .low).changed, 0)
    }

    func testSpokenReadingDistinguishesStaticPointAndStaticMovie() throws {
        let still = try Survey.measure(film([40, 40]), sensitivity: .balanced)
        XCTAssertEqual(still.spokenReading(at: 1), "No change at this sensitivity.")
        let partial = try Survey.measure(film([0, 200], times: [0, 0.4]), sensitivity: .balanced)
        XCTAssertEqual(partial.spokenReading(at: 1), "No change at the pin. Last change at 400 milliseconds.")
        XCTAssertEqual(partial.spokenReading(at: 0), "The pin marks the last change at 400 milliseconds.")

        let twoChanges = Movie(name: "Steps", isSample: false, original: partial.grid, grid: partial.grid,
                               frames: [[0, 0, 0, 0], [200, 0, 0, 0], [200, 200, 0, 0]],
                               times: [0, 0.2, 0.4], duration: 0.5)
        let earlier = try Survey.measure(twoChanges, sensitivity: .balanced)
        XCTAssertEqual(earlier.spokenReading(at: 0), "This point settled at 200 milliseconds. Last change at 400 milliseconds.")
    }

    func testSingleFrameRejected() {
        XCTAssertThrowsError(try Survey.measure(film([0]), sensitivity: .high))
    }

    func testTransforms() {
        let source = Grid(width: 3, height: 2)
        let turn = Orientation(CGAffineTransform(rotationAngle: .pi / 2))
        XCTAssertEqual(turn.display(source), Grid(width: 2, height: 3))
        XCTAssertEqual(turn.rotate([1,2,3,4,5,6], from: source), [4,1,5,2,6,3])
        let flip = Orientation(CGAffineTransform(scaleX: -1, y: 1))
        XCTAssertEqual(flip.rotate([1,2,3,4,5,6], from: source), [3,2,1,6,5,4])
    }

    func testBounds() throws {
        XCTAssertThrowsError(try Reader.dimensions(width: Int.max, height: 3))
        XCTAssertThrowsError(try Reader.dimensions(width: 4096, height: 4096))
        let g = try Reader.dimensions(width: 3840, height: 2160)
        XCTAssertLessThanOrEqual(g.scaled(toPixelCount: Reader.byteBudget/4/1801).count * 4 * 1801, Reader.byteBudget)
        XCTAssertThrowsError(try Reader.dimensions(width: 0, height: 3))
    }

    func testNoNetworkOrMissingURL() async {
        for (url, expected) in [(URL(string: "https://example.invalid/a.mp4")!, FilmError.notLocal),
                                (URL(fileURLWithPath: "/not-a-real-afterpeak-file.mp4"), FilmError.unreadable)] {
            do { _ = try await Reader.read(url); XCTFail("The reader opened a movie it couldn't access.") }
            catch { XCTAssertEqual(error as? FilmError, expected) }
        }
    }

    func testCancelledRealDecodeCanBeOpenedAgain() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Bloom", withExtension: "mp4"))
        let attempt = Task.detached {
            try await Reader.read(url) { fraction in
                if fraction > 0.20 {
                    withUnsafeCurrentTask { task in
                        guard let task else { return }
                        task.cancel()
                    }
                }
            }
        }
        do {
            _ = try await attempt.value
            XCTFail("The reader returned a movie after cancellation.")
        } catch is CancellationError {
            XCTAssertTrue(attempt.isCancelled)
        }
        let movie = try await Reader.read(url)
        XCTAssertEqual(movie.frames.count, 120)
        XCTAssertEqual(movie.times.count, movie.frames.count)
        XCTAssertEqual(movie.times.first, 0)
    }

    func testRealSample() async throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Bloom", withExtension: "mp4"))
        let m = try await Reader.read(url, sample: true)
        XCTAssertEqual(m.frames.count, 120)
        XCTAssertEqual(m.original, Grid(width: 960, height: 600))
        let s = try Survey.measure(m, sensitivity: .balanced)
        XCTAssertTrue((85...103).contains(s.peakFrame))
        XCTAssertGreaterThan(s.changed, 20_000)
        XCTAssertEqual(s.changed, s.histogram.reduce(0,+))
        XCTAssertEqual(s.time(s.peak), s.latest)
        XCTAssertEqual(m.image(at: m.end)?.width, m.grid.width)
    }

    func testRelayExampleDistinguishesTextFromLateControl() async throws {
        let example = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/examples/Relay.mov")
        let movie = try await Reader.read(example)
        let full = try Survey.measure(movie, sensitivity: .balanced)
        XCTAssertEqual(movie.frames.count, 60)
        XCTAssertEqual(full.latest, 1.4, accuracy: 0.0001)
        let rows = try XCTUnwrap(full.area.enclosing(.init(x: 0.05, y: 0.42),
                                                    .init(x: 0.95, y: 0.69)))
        let detail = try full.examining(rows)
        XCTAssertEqual(detail.latest, 0.7, accuracy: 0.0001)
        XCTAssertEqual(detail.wholeLatest, full.latest)
    }
}
