import Foundation

/// An outline built from lines and Bézier curves, independent of any drawing framework, so the
/// geometry builds on every platform. Each renderer converts it once where it draws: `cgPath`
/// on macOS. Arcs and rounded corners are stored as cubic curves.
public struct ArrowPath: Equatable, Sendable {
    public enum Element: Equatable, Sendable {
        case move(CGPoint)
        case line(CGPoint)
        case quad(CGPoint, control: CGPoint)
        case cubic(CGPoint, control1: CGPoint, control2: CGPoint)
        case close
    }

    public private(set) var elements: [Element] = []
    /// Where the next segment starts, as in a CGPath.
    public private(set) var currentPoint: CGPoint?
    private var subpathStart: CGPoint?

    public init() {}

    public var isEmpty: Bool { elements.isEmpty }

    public mutating func move(to point: CGPoint) {
        elements.append(.move(point))
        (currentPoint, subpathStart) = (point, point)
    }

    public mutating func addLine(to point: CGPoint) {
        elements.append(.line(point))
        currentPoint = point
    }

    public mutating func addQuadCurve(to point: CGPoint, control: CGPoint) {
        elements.append(.quad(point, control: control))
        currentPoint = point
    }

    public mutating func addCurve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        elements.append(.cubic(point, control1: control1, control2: control2))
        currentPoint = point
    }

    public mutating func closeSubpath() {
        elements.append(.close)
        currentPoint = subpathStart
    }

    /// A move to the first point and lines through the rest, like `CGMutablePath.addLines`.
    public mutating func addLines(between points: [CGPoint]) {
        guard let first = points.first else { return }
        move(to: first)
        for point in points.dropFirst() { addLine(to: point) }
    }

    /// A closed rectangle with circular corners, clockwise in a y-down space from the top edge.
    public mutating func addRoundedRect(_ rect: CGRect, radius: CGFloat) {
        let r = max(0, min(radius, rect.width / 2, rect.height / 2))
        move(to: CGPoint(x: rect.minX + r, y: rect.minY))
        let corners = [
            (CGPoint(x: rect.maxX - r, y: rect.minY + r), -CGFloat.pi / 2),
            (CGPoint(x: rect.maxX - r, y: rect.maxY - r), 0),
            (CGPoint(x: rect.minX + r, y: rect.maxY - r), CGFloat.pi / 2),
            (CGPoint(x: rect.minX + r, y: rect.minY + r), CGFloat.pi)
        ]
        for (center, start) in corners {
            addLine(to: center + CGPoint(x: cos(start), y: sin(start)) * r)
            if r > 0 { addUnitArc(from: start, sweep: .pi / 2) { center + $0 * r } }
        }
        closeSubpath()
    }

    /// Cubic curves along the unit circle from angle `start` over `sweep` radians, each point
    /// mapped by `transform`. At most a quarter turn per curve keeps the error below 0.03 %.
    public mutating func addUnitArc(from start: CGFloat, sweep: CGFloat, transform: (CGPoint) -> CGPoint) {
        let count = max(1, Int((abs(sweep) / (.pi / 2)).rounded(.up)))
        let step = sweep / CGFloat(count)
        let handle = 4 / 3 * tan(step / 4)
        for index in 0..<count {
            let (a, b) = (start + step * CGFloat(index), start + step * CGFloat(index + 1))
            let (from, to) = (CGPoint(x: cos(a), y: sin(a)), CGPoint(x: cos(b), y: sin(b)))
            addCurve(
                to: transform(to),
                control1: transform(from + from.perpendicular * handle),
                control2: transform(to - to.perpendicular * handle)
            )
        }
    }

    /// Appends every element of `other`.
    public mutating func addPath(_ other: ArrowPath) {
        elements += other.elements
        currentPoint = other.currentPoint ?? currentPoint
        subpathStart = other.subpathStart ?? subpathStart
    }
}

#if canImport(CoreGraphics)

extension ArrowPath {
    /// The same outline as a Core Graphics path, for Core Animation and CGContext.
    public var cgPath: CGPath {
        let path = CGMutablePath()
        for element in elements {
            switch element {
            case .move(let point): path.move(to: point)
            case .line(let point): path.addLine(to: point)
            case .quad(let point, let control): path.addQuadCurve(to: point, control: control)
            case .cubic(let point, let control1, let control2): path.addCurve(to: point, control1: control1, control2: control2)
            case .close: path.closeSubpath()
            }
        }
        return path
    }
}
#endif
