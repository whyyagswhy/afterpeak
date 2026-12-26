import XCTest
import Foundation

final class InteractionTests: XCTestCase {
    func testInverseForLandscapeAndPortrait() {
        for g in [Grid(width: 480, height: 270), Grid(width: 240, height: 480), Grid(width: 40, height: 40)] {
            for cam in [Camera.flat, .movie, .home, Camera(yaw: -2.1, pitch: 1.3)] {
                let view = Geometry(grid: g, size: .init(width: 842, height: 456), camera: cam)
                for i in stride(from: 0, to: g.count, by: 277) {
                    let u = g.center(i)
                    let z = Double(i % 11) * 0.1
                    let p = view.project(u, height: z)
                    let back = view.unproject(p, at: z)
                    XCTAssertEqual(back.x, u.x, accuracy: 0.000001)
                    XCTAssertEqual(back.y, u.y, accuracy: 0.000001)
                }
            }
        }
    }

    func testBoundedTiltAndShortestTurn() {
        var camera = Camera(yaw: 6.1, pitch: 1.0)
        let flight = Flight(from: camera, to: .home, start: 1, duration: 0.5)
        XCTAssertEqual(flight.sample(at: 0), camera)
        XCTAssertGreaterThan(flight.sample(at: 1.1).yaw, camera.yaw)
        let sample = flight.sample(at: 8)
        XCTAssertEqual(sin(sample.yaw), sin(Camera.home.yaw), accuracy: 0.0001)
        camera.turn(horizontal: 400, vertical: 4)
        XCTAssertEqual(camera.pitch, 1.31)
        camera.turn(horizontal: -53, vertical: -9)
        XCTAssertEqual(camera.pitch, 0.12)
    }

    func testUndoRedoAndBoundedHistory() {
        var stack = History<Int>()
        XCTAssertFalse(stack.canUndo)
        for i in 0..<200 { stack.record(i) }
        XCTAssertEqual(stack.back(from: 200), 199)
        XCTAssertEqual(stack.forward(from: 199), 200)
        var current = 200
        while let next = stack.back(from: current) { current = next }
        XCTAssertEqual(current, 72)
        stack.record(current)
        XCTAssertFalse(stack.canRedo)
    }

    func testPlateauAndPick() throws {
        let g = Grid(width: 61, height: 41)
        var frame = [UInt32](repeating: 0, count: g.count)
        for i in 5...25 { for j in 20...48 { frame[g.index(j, i)] = 255 } }
        let movie = Movie(name: "Block", isSample: false, original: g, grid: g,
                          frames: [[UInt32](repeating: 0, count: g.count), frame],
                          times: [0, 0.2], duration: 0.4)
        let s = try Survey.measure(movie, sensitivity: .balanced)
        XCTAssertEqual(s.peak, g.index(34, 15))
        for camera in [Camera.home, .flat, .movie, Camera(yaw: 2.6, pitch: 1.30)] {
            let geom = Geometry(grid: g, size: CGSize(width: 800, height: 600), camera: camera)
            let p = geom.project(g.center(s.peak), height: 1)
            XCTAssertEqual(geom.pick(p, survey: s), s.peak)
            XCTAssertNil(geom.pick(CGPoint(x: -500, y: -500), survey: s))
        }
    }

    func testExclusiveFileCreation() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try PlateFile.create(Data([1,2,3]), beside: folder, title: "Bloom")
        let second = try PlateFile.create(Data([3,4,5]), beside: folder, title: "Bloom")
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try Data(contentsOf: first), Data([1,2,3]))
        XCTAssertEqual(try Data(contentsOf: second), Data([3,4,5]))
        XCTAssertEqual(PlateFile.baseName("..///:"), "Afterpeak")
        XCTAssertLessThan(PlateFile.baseName(String(repeating: "松", count: 200)).utf8.count, 210)
    }

    func testRandomSignalsAgainstScalarReference() throws {
        var seed: UInt64 = 8
        func next() -> UInt32 {
            seed = seed &* 1_103_515_245 &+ 12_345
            return UInt32(truncatingIfNeeded: seed >> 22) % 125
        }
        let g = Grid(width: 35, height: 25)
        let frames = (0..<35).map { _ in (0..<g.count).map { _ in next() } }
        let movie = Movie(name: "Noise", isSample: false, original: g, grid: g, frames: frames,
                          times: frames.indices.map { Double($0) / 30 }, duration: 1.2)
        for sensitivity in Sensitivity.allCases {
            let s = try Survey.measure(movie, sensitivity: sensitivity)
            for i in 0..<g.count {
                let goal = Int(frames[34][i])
                let last = frames.lastIndex { abs(Int($0[i]) - goal) > sensitivity.rawValue }
                XCTAssertEqual(Int(s.arrival[i]), last.map { $0 + 1 } ?? 0)
            }
        }
    }
}
