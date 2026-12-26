struct Inspection: Equatable, Sendable {
    let area: StudyArea
    let pin: Int
    let frame: Int
    let mode: Projection
    let camera: Camera
}

/// Keep lightweight locations in history. Rebuild the selected mesh on demand.
/// A sequence of undos never retains other movies or old GPU buffers.
struct History<Element: Sendable>: Sendable {
    private var earlier = [Element]()
    private var later = [Element]()
    var previous: Element? { earlier.last }
    var next: Element? { later.last }
    var canUndo: Bool { !earlier.isEmpty }
    var canRedo: Bool { !later.isEmpty }

    mutating func record(_ old: Element) {
        earlier.append(old)
        if earlier.count > 128 { earlier.removeFirst() }
        later.removeAll()
    }

    mutating func back(from old: Element) -> Element? {
        guard let prior = earlier.popLast() else { return nil }
        later.append(old)
        return prior
    }

    mutating func forward(from old: Element) -> Element? {
        guard let next = later.popLast() else { return nil }
        earlier.append(old)
        return next
    }
}

struct Reframe: Sendable {
    let area: StudyArea
    let restore: Inspection?
    let history: History<Inspection>
}
