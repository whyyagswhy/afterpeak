import XCTest
import Foundation

final class AreaTests: XCTestCase {
    func testARegionDoesNotResampleOrChangeTime() throws {
        let g = Grid(width: 100, height: 60)
        let first = [UInt32](repeating: 0, count: g.count)
        var middle = first
        middle[g.index(25,24)] = 255
        var end = middle
        end[g.index(65,37)] = 255
        let movie = Movie(name: "Pair", isSample: false, original: g, grid: g, frames: [first,middle,end],
                          times: [0,0.139,0.581], duration: 0.67)
        let whole = try Survey.measure(movie, sensitivity: .balanced)
        XCTAssertEqual(whole.latest, 0.581)
        XCTAssertEqual(whole.completion(at: 0), "0%")
        XCTAssertEqual(whole.completion(at: 1), "50%")
        XCTAssertEqual(whole.completion(at: 2), "100%")
        let selected = try XCTUnwrap(whole.area.enclosing(.init(x:0.1, y:0.25), .init(x:0.5, y:0.75)))
        let local = try whole.examining(selected)
        XCTAssertEqual(local.grid, Grid(width: 40, height: 30))
        XCTAssertEqual(local.peak, local.grid.index(15,9))
        XCTAssertEqual(local.latest, 0.139)
        XCTAssertEqual(local.fullIndex(local.peak), g.index(25,24))
        XCTAssertEqual(local.completion(at: 1), "100%")
        XCTAssertEqual(local.area.values(end, in: g)[local.peak], 255)
        let restored = try local.examining(whole.area)
        XCTAssertEqual(restored.arrival, whole.arrival)
        XCTAssertEqual(restored.histogram, whole.histogram)
        XCTAssertEqual(restored.peak, whole.peak)
    }

    func testReversedAndNestedAreasStayInBounds() throws {
        let g = Grid(width: 376, height: 211)
        let whole = StudyArea(full: g)
        let a = CGPoint(x:0.15, y:0.02)
        let b = CGPoint(x:0.36, y:0.4)
        let first = try XCTUnwrap(whole.enclosing(a,b))
        XCTAssertEqual(first, whole.enclosing(b,a))
        XCTAssertNil(first.enclosing(.init(x:-1,y:0),b))
        XCTAssertNil(first.enclosing(a,.init(x:CGFloat.nan, y:0)))
        let out = try XCTUnwrap(first.enclosing(a,.init(x:8,y:10)))
        XCTAssertTrue(out.contains(in: g))
        XCTAssertEqual(first.x + first.grid.width, out.x + out.grid.width)
        XCTAssertEqual(first.y + first.grid.height, out.y + out.grid.height)
        let values = Array(0..<g.count)
        let pixels = out.values(values, in: g)
        for i in pixels.indices {
            XCTAssertEqual(pixels[i], out.sourceIndex(i, in: g))
        }
        for p in [0,g.width/2,g.count-1] {
            let nearby = whole.around(p)
            let bounds = nearby.unitRect(in: g)
            XCTAssertTrue(bounds.contains(g.center(p)))
        }
    }

    func testSmallOrNarrowSelections() throws {
        let g = Grid(width: 300,height: 180)
        let full = StudyArea(full:g)
        for point in [CGPoint.zero, CGPoint(x:1,y:1), CGPoint(x:0.48,y:0.30)] {
            let tiny = try XCTUnwrap(full.enclosing(point,point))
            XCTAssertEqual(tiny.grid,Grid(width:10,height:10))
            XCTAssertTrue(tiny.contains(in:g))
            XCTAssertEqual(tiny.around(2),tiny)
        }
        let stripe = try XCTUnwrap(full.enclosing(.zero,.init(x:1,y:0.001)))
        XCTAssertLessThanOrEqual(stripe.grid.aspect,10)
        let small = StudyArea(full:Grid(width:3,height:2))
        XCTAssertEqual(small.around(0), small)
    }

    func testInterruptedLiftRetainsHeightAndHeading() {
        var flight = Flight(from: .movie, to: .home, start: 0, duration: 0.5)
        var pose = flight.sample(at: 0.15)
        let height = pose.raised
        pose.turn(horizontal: 0.3, vertical: 0.12)
        flight.takeOrientation(pose)
        XCTAssertEqual(flight.sample(at:0.15).raised, height)
        XCTAssertEqual(flight.sample(at:0.4).yaw, pose.yaw, accuracy:0.0001)
        XCTAssertEqual(flight.sample(at:0.65).pitch, pose.pitch, accuracy:0.0001)
        XCTAssertEqual(flight.sample(at:0.65).raised, 1)
    }
}
