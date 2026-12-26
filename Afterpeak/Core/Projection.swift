import Foundation
import CoreGraphics

enum Projection: Int, CaseIterable, Identifiable, Sendable {
    case relief, flat, movie
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .relief: return "Relief"
        case .flat: return "Map"
        case .movie: return "Movie"
        }
    }
}

struct Camera: Equatable, Sendable {
    var yaw: Double = 0.42
    var pitch: Double = 0.94
    var tint: Double = 1
    var raised: Double = 1

    static let home = Camera()
    static let flat = Camera(yaw: 0, pitch: 0, tint: 1, raised: 0)
    static let movie = Camera(yaw: 0, pitch: 0, tint: 0, raised: 0)

    mutating func turn(horizontal: Double, vertical: Double) {
        yaw = (yaw + horizontal).truncatingRemainder(dividingBy: 2 * .pi)
        pitch = min(1.31, max(0.12, pitch + vertical))
    }

    func interpolated(to target: Camera, progress: Double) -> Camera {
        let t = max(0, min(1, progress))
        let angle = atan2(sin(target.yaw - yaw), cos(target.yaw - yaw))
        return Camera(yaw: yaw + angle*t, pitch: pitch + (target.pitch-pitch)*t,
                      tint: tint + (target.tint-tint)*t, raised: raised + (target.raised-raised)*t)
    }
}

/// All screen coordinates use a top-left origin. Kept in lockstep with Surface.txt.
struct Geometry {
    let grid: Grid
    let size: CGSize
    let camera: Camera
    let c, s, cp, sp, sx, sy, height, scale, originY: Double

    init(grid: Grid, size: CGSize, camera: Camera) {
        self.grid = grid
        self.size = size
        self.camera = camera
        c = cos(camera.yaw); s = sin(camera.yaw)
        cp = cos(camera.pitch); sp = sin(camera.pitch)
        sx = min(1, grid.aspect)
        sy = min(1, 1 / grid.aspect)
        height = min(0.295, min(sx, sy) * 0.54) * camera.raised
        let across = abs(c)*sx + abs(s)*sy
        let depth = abs(s)*sx + abs(c)*sy
        let roomX = max(1, size.width * 0.935)
        let roomY = max(1, size.height * 0.87)
        let occupied = cp * depth + height * sp
        scale = min(roomX / across, roomY / occupied)
        originY = size.height * 0.50 + height * sp * scale * 0.44
    }

    func project(_ uv: CGPoint, height z: Double) -> CGPoint {
        let x = (uv.x - 0.5) * sx
        let y = (uv.y - 0.5) * sy
        return CGPoint(x: size.width / 2 + (x*c+y*s)*scale,
                       y: originY + ((y*c-x*s)*cp - z*height*sp)*scale)
    }

    func unproject(_ p: CGPoint, at z: Double) -> CGPoint {
        let u = (p.x - size.width / 2) / scale
        let v = ((p.y - originY) / scale + z*height*sp) / cp
        return CGPoint(x: (u*c-v*s) / sx + 0.5, y: (u*s+v*c) / sy + 0.5)
    }

    /// Cast from the high end toward the plate. Sample at sub-cell intervals
    /// so steep slopes select the visible side instead of an occluded valley.
    func pick(_ p: CGPoint, survey: Survey) -> Int? {
        let span = height * sp / cp * Double(max(grid.width, grid.height))
        let steps = max(1, Int(ceil(span * 2.5)))
        for k in (0...steps).reversed() {
            let z = Double(k) / Double(steps)
            let uv = unproject(p, at: z)
            guard uv.x >= 0, uv.x <= 1, uv.y >= 0, uv.y <= 1 else { continue }
            let i = grid.index(Int(uv.x * Double(grid.width)), Int(uv.y * Double(grid.height)))
            if z <= survey.height(i) { return i }
        }
        return nil
    }
}

struct Flight {
    var from: Camera
    var to: Camera
    let start: Double
    let duration: Double

    mutating func takeOrientation(_ camera: Camera) {
        from.yaw = camera.yaw
        to.yaw = camera.yaw
        from.pitch = camera.pitch
        to.pitch = camera.pitch
    }

    func sample(at now: Double) -> Camera {
        let u = min(1, max(0, (now - start) / duration))
        // Smooth acceleration and a longer deceleration, zero speed at either end.
        let t = 1 - (1 - u) * (1 - u) * (1 - u) * (1 + 3 * u)
        return from.interpolated(to: to, progress: t)
    }
}
