// The included film is authored here. No captured or third-party footage.
import Foundation

let width = 960
let height = 600
let frames = 120

struct Pixel {
    var start: Int
    var finish: Int
    var color: SIMD3<Double>
    var paper: SIMD3<Double>
}

func blend(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> {
    a + (b - a) * t
}

func pixel(_ x: Int, _ y: Int) -> Pixel {
    let dx = (Double(x) - 480.5) / 279
    let dy = (Double(y) - 300.5) / 279
    let radius = hypot(dx, dy)
    let angle = atan2(dy, dx)
    let base = SIMD3<Double>(249, 242, 218) - radius * 12
    let petals = 12.0
    let phase = (angle / (2 * .pi) + 1.5 - radius * 0.094) * petals
    let leaf = floor(phase)
    let u = phase - leaf
    let theta = (leaf + 0.5) / petals * 2 * .pi - .pi
    let rule = 0.5 + 0.5 * cos(theta + 0.31)
    let wave = pow(sin(u * .pi), 0.38)
    let edge = (0.23 + 0.75 * wave) * (0.95 + 0.05 * cos(leaf * 3))
    guard radius < edge, radius > 0.045 else {
        return Pixel(start: 0, finish: 0, color: base, paper: base)
    }
    let position = radius / edge
    let crest = sin(pow(position, 1.5) * .pi)
    let fall = 0.50 + 0.50 * crest
    let spiral = pow(wave, 2) * fall
    let portion = 0.08 + (0.38 + rule * 0.54) * spiral
    let finish = 8 + Int(92 * portion)
    let t = 0.35 * rule + 0.55 * position + 0.1 * u
    let cold = SIMD3<Double>(15, 58, 58)
    let mid = SIMD3<Double>(34, 141, 129)
    let warm = SIMD3<Double>(253, 174, 57)
    let hot = SIMD3<Double>(222, 58, 22)
    var color = t < 0.45 ? blend(cold, mid, t / 0.45) :
        t < 0.72 ? blend(mid, warm, (t - 0.45) / 0.27) :
        blend(warm, hot, (t - 0.72) / 0.28)
    color *= u < 0.47 ? 0.78 + u * 0.46 : 1.06 - (u - 0.47) * 0.62
    return Pixel(start: finish - 16, finish: finish, color: color, paper: base)
}

var pixels = [Pixel]()
for y in 0..<height {
    for x in 0..<width { pixels.append(pixel(x, y)) }
}
var bytes = [UInt8](repeating: 0, count: width * height * 3)
for f in 0..<frames {
    for i in pixels.indices {
        let p = pixels[i]
        let t = max(0, min(1, Double(f - p.start) / 16))
        let c = blend(p.paper, p.color, t * t * (3 - 2*t))
        bytes[3*i] = UInt8(clamping: Int(c.x))
        bytes[3*i + 1] = UInt8(clamping: Int(c.y))
        bytes[3*i + 2] = UInt8(clamping: Int(c.z))
    }
    FileHandle.standardOutput.write(Data(bytes))
}
