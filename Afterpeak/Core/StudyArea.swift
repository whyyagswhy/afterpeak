import Foundation

/// An integral, half-open rectangle of *samples*, never source pixels.
/// All areas keep the same coordinates on the original decoded frame.
struct StudyArea: Equatable, Sendable {
    let x: Int
    let y: Int
    let grid: Grid

    init(full grid: Grid) {
        self.init(x: 0, y: 0, grid: grid)
    }

    private init(x: Int, y: Int, grid: Grid) {
        self.x = x
        self.y = y
        self.grid = grid
    }

    func contains(in full: Grid) -> Bool {
        x >= 0 && y >= 0 && grid.width > 0 && grid.height > 0 &&
        x + grid.width <= full.width && y + grid.height <= full.height
    }

    func sourceIndex(_ index: Int, in full: Grid) -> Int {
        full.index(x + index % grid.width, y + index / grid.width)
    }

    func unitRect(in full: Grid) -> CGRect {
        CGRect(x: Double(x) / Double(full.width), y: Double(y) / Double(full.height),
               width: Double(grid.width) / Double(full.width), height: Double(grid.height) / Double(full.height))
    }

    func values<T>(_ data: [T], in full: Grid) -> [T] {
        guard grid != full else { return data }
        var result: [T] = []
        result.reserveCapacity(grid.count)
        for row in y..<(y + grid.height) {
            let offset = row * full.width + x
            result.append(contentsOf: data[offset..<(offset + grid.width)])
        }
        return result
    }

    /// Expand a very narrow drag symmetrically, then shift it inside the frame.
    /// Tiny high-aspect regions do not make useful projected meshes.
    func enclosing(_ start: CGPoint, _ end: CGPoint) -> StudyArea? {
        guard start.x.isFinite, start.y.isFinite, end.x.isFinite, end.y.isFinite,
              (0...1).contains(start.x), (0...1).contains(start.y) else { return nil }
        let a = min(1, max(0, end.x))
        let b = min(1, max(0, end.y))
        let x0 = Int(floor(min(start.x, a) * Double(grid.width)))
        let y0 = Int(floor(min(start.y, b) * Double(grid.height)))
        let x1 = Int(ceil(max(start.x, a) * Double(grid.width)))
        let y1 = Int(ceil(max(start.y, b) * Double(grid.height)))
        let w = min(grid.width, max(10, x1-x0, (y1-y0+9)/10))
        let h = min(grid.height, max(10, y1-y0, (x1-x0+9)/10))
        let left = max(0, min(grid.width-w, (x0+x1-w)/2))
        let top = max(0, min(grid.height-h, (y0+y1-h)/2))
        return StudyArea(x: x + left, y: y + top, grid: Grid(width: w, height: h))
    }

    func around(_ index: Int) -> StudyArea {
        let w = min(grid.width, max(10, grid.width / 3))
        let h = min(grid.height, max(10, grid.height / 3))
        let left = max(0, min(grid.width-w, index % grid.width - w/2))
        let top = max(0, min(grid.height-h, index / grid.width - h/2))
        return StudyArea(x: x + left, y: y + top, grid: Grid(width: w, height: h))
    }
}
