import AppKit
import Metal
import XCTest

final class RenderTests: XCTestCase {
    @MainActor
    func testStageSkipsOnlyUnchangedMetalInputs() throws {
        let grid = Grid(width: 8, height: 8)
        var frames = [[UInt32]]()
        for value: UInt32 in [0, 0, 1, 255, 255, 255] {
            var pixels = [UInt32](repeating: 0xff_000000, count: grid.count)
            pixels[grid.count - 1] |= value
            Reader.append(pixels, to: &frames)
        }
        let movie = Movie(name: "Holds", isSample: false, original: grid, grid: grid,
                          frames: frames, times: [0, 0.2, 0.4, 0.5, 0.7, 0.8], duration: 1)
        let survey = try Survey.measure(movie, sensitivity: .balanced)
        let engine = try SurfaceEngine()
        let scene = try Relief(survey: survey, mesh: MeshData.make(survey), engine: engine)
        let otherSurvey = try split()
        let other = try Relief(survey: otherSurvey, mesh: MeshData.make(otherSurvey), engine: engine)
        func stage(_ frame: Int, _ source: Relief? = nil, camera: Camera = .home, dark: Bool = false,
                   level: Double = 1, revision: UInt = 0, playing: Bool = false) -> Stage {
            Stage(scene: source ?? scene, revision: revision, camera: camera, frame: frame, dark: dark,
                  level: level, mode: camera == .movie ? .movie : .relief, playingSource: playing,
                  onMeasure: {}, onPick: { _ in }, onFocus: { _ in }, onMarquee: { _ in },
                  onTurn: { _, _ in }, onEnd: { _ in }, failure: { _ in })
        }
        let previous = stage(3)
        XCTAssertTrue(previous.needsFrame(after: nil))
        XCTAssertFalse(previous.needsFrame(after: previous))
        XCTAssertFalse(stage(4).needsFrame(after: previous))
        XCTAssertFalse(previous.needsFrame(after: stage(5)))
        XCTAssertTrue(stage(2).needsFrame(after: stage(1))) // one channel differs
        XCTAssertTrue(stage(1, level: 0.4).needsFrame(after: stage(0, level: 0)))
        XCTAssertTrue(stage(4, dark: true).needsFrame(after: previous))
        XCTAssertTrue(stage(4, camera: Camera(yaw: 0.43)).needsFrame(after: previous))
        XCTAssertTrue(stage(4, revision: 1).needsFrame(after: previous))
        XCTAssertTrue(stage(0, other).needsFrame(after: previous))
        let playing = stage(3, camera: .movie, playing: true)
        XCTAssertFalse(stage(4, camera: .movie).needsFrame(after: stage(3, camera: .movie)))
        XCTAssertTrue(playing.needsFrame(after: stage(3, camera: .movie)))
        XCTAssertFalse(stage(2, camera: .movie, playing: true).needsFrame(after: playing))
        XCTAssertTrue(stage(4, camera: .movie).needsFrame(after: playing))

        // The detail is only used for its own index, even on an identical grid.
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                                                             width: 8, height: 8, mipmapped: false)
        scene.detail = FrameTexture(index: 4, image: try XCTUnwrap(movie.image(at: 4)),
                                    texture: try XCTUnwrap(engine.device.makeTexture(descriptor: spec)))
        XCTAssertTrue(stage(4, camera: .movie).needsFrame(after: stage(3, camera: .movie)))
        XCTAssertTrue(previous.needsFrame(after: stage(4)))
        XCTAssertFalse(stage(5).needsFrame(after: previous))
    }

    /// First change after 1/60s, last after 29s. A blanket percentage
    /// cutoff on height would incorrectly turn the first third into paper.
    private func split() throws -> Survey {
        let grid = Grid(width: 36, height: 18)
        let white = [UInt32](repeating: 0xff_ffffff, count: grid.count)
        var middle = white, initial = white
        for i in 0..<grid.count {
            if i % grid.width < 12 { initial[i] = 0xff_000000 }
            if i % grid.width >= 24 { initial[i] = 0xff_000000; middle[i] = 0xff_000000 }
        }
        let movie = Movie(name: "Early", isSample: false, original: grid, grid: grid,
                          frames: [initial,middle,white], times: [0,1/60,29], duration: 30)
        return try Survey.measure(movie, sensitivity: .balanced)
    }

    func testChangedInFirstPercentIsVisibleOnMap() throws {
        let survey = try split()
        let grid = survey.grid
        let early = grid.index(6, 9), still = grid.index(18, 9), late = grid.index(30, 9)
        XCTAssertEqual(survey.arrival[early], 1)
        XCTAssertEqual(survey.arrival[still], 0)
        XCTAssertEqual(survey.arrival[late], 2)
        let engine = try SurfaceEngine()
        let scene = try Relief(survey: survey, mesh: MeshData.make(survey), engine: engine)
        let g = Geometry(grid: grid, size: CGSize(width: 680, height: 320), camera: .flat)
        for dark in [false,true] {
            let image = try engine.printImage(scene: scene, geometry: g, frame: 2, level: 1, dark: dark)
            let bytes = try XCTUnwrap(image.dataProvider?.data)
            let ptr = try XCTUnwrap(CFDataGetBytePtr(bytes))
            func greenMinusRed(_ cell: Int) -> Int {
                let point = g.project(grid.center(cell), height: survey.height(cell))
                let offset = Int(point.y * 2) * image.bytesPerRow + Int(point.x * 2) * 4
                return Int(ptr[offset + 1]) - Int(ptr[offset + 2])
            }
            XCTAssertGreaterThan(greenMinusRed(early), 25)
            XCTAssertLessThan(abs(greenMinusRed(still)), 18)
            XCTAssertLessThan(greenMinusRed(late), -80)
        }
    }

    func testPrintedReferenceStaysInTheChosenRegion() throws {
        let grid = Grid(width: 60, height: 40)
        var picture = [UInt32](repeating: 0xff_0000ff, count: grid.count)
        for y in 0..<20 {
            for x in 15..<45 { picture[grid.index(x,y)] = 0xff_ff0000 }
        }
        let movie = Movie(name: "Quadrant", isSample: false, original: grid, grid: grid,
                          frames: [picture, picture], times: [0, 0.5], duration: 1)
        let area = try XCTUnwrap(StudyArea(full: grid).enclosing(
            CGPoint(x: 0.25,y: 0), CGPoint(x: 0.75,y: 0.5)))
        let region = try Survey.measure(movie, sensitivity: .balanced, area: area)
        let cut = try XCTUnwrap(PrintPlate.reference(region,frame: 1))
        XCTAssertEqual(cut.width, 30)
        XCTAssertEqual(cut.height, 20)
        let image = NSBitmapImageRep(cgImage: cut)
        for y in 0..<cut.height {
            for x in 0..<cut.width {
                let pixel = try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                XCTAssertGreaterThan(pixel.redComponent, 0.9)
                XCTAssertLessThan(pixel.blueComponent, 0.1)
            }
        }
    }

    func testPauseKeepsTheSampledAreaAtHigherResolution() throws {
        let full = try split()
        let area = try XCTUnwrap(full.area.enclosing(CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1)))
        let scope = try full.examining(area)
        let native = Grid(width: 108, height: 54)
        var picture = [UInt32](repeating: 0xff_0000ff, count: native.count)
        for y in (3 * area.y)..<native.height {
            for x in (3 * area.x)..<native.width { picture[native.index(x, y)] = 0xff_00ff00 }
        }
        let movie = Movie(name: "Retina", isSample: false, original: native, grid: native,
                          frames: [picture, picture], times: [0, 0.3], duration: 0.4)
        let image = try XCTUnwrap(movie.image(at: 0))
        let cut = try XCTUnwrap(scope.imageInArea(image))
        XCTAssertEqual(cut.width, area.grid.width * 3)
        XCTAssertEqual(cut.height, area.grid.height * 3)
        // Compare against the same NSBitmapImageRep conversion on the
        // source. Working-color conversion can move a pure channel slightly.
        let bitmap = NSBitmapImageRep(cgImage: cut)
        let reference = NSBitmapImageRep(cgImage: image)
        let inside = try XCTUnwrap(reference.colorAt(x: 107, y: 53)?.usingColorSpace(.sRGB))
        let outside = try XCTUnwrap(reference.colorAt(x: 0, y: 0)?.usingColorSpace(.sRGB))
        XCTAssertGreaterThan(inside.greenComponent, inside.blueComponent)
        XCTAssertGreaterThan(outside.blueComponent, outside.greenComponent)
        for x in [0, cut.width-1] {
            for y in [0, cut.height-1] {
                let color = try XCTUnwrap(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                XCTAssertEqual(color.greenComponent, inside.greenComponent, accuracy: 0.00001)
                XCTAssertEqual(color.blueComponent, inside.blueComponent, accuracy: 0.00001)
            }
        }
    }

    func testPickFollowsVisibleFrontWallAtSteepAngles() throws {
        let survey = try split()
        let grid = survey.grid
        for angle in [0.7, 1.1, 1.31] {
            let g = Geometry(grid: grid, size: CGSize(width: 720,height: 600),
                             camera: Camera(yaw: -.pi / 2, pitch: angle))
            for h in [0.05,0.3,0.7,0.95] {
                let wall = g.project(CGPoint(x: 0.99,y: 0.5), height: h)
                let index = try XCTUnwrap(g.pick(wall, survey: survey))
                XCTAssertEqual(survey.arrival[index], 2)
            }
        }
    }
}
