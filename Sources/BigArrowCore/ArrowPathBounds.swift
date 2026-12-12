import Foundation

extension ArrowPath {
    /// The tight box around the outline: curves count at their extremes, not their control points,
    /// like `CGPath.boundingBoxOfPath`. `.null` for an empty path.
    public var bounds: CGRect {
        var points: [CGPoint] = []
        var (current, start) = (CGPoint.zero, CGPoint.zero)
        for element in elements {
            switch element {
            case .move(let point):
                points.append(point)
                (current, start) = (point, point)
            case .line(let point):
                points.append(point)
                current = point
            case .quad(let point, let control):
                points += [point] + Self.quadExtremes(current, control, point)
                current = point
            case .cubic(let point, let control1, let control2):
                points += [point] + Self.cubicExtremes(current, control1, control2, point)
                current = point
            case .close:
                current = start
            }
        }
        return Self.box(around: points)
    }

    static func box(around points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .null }
        var (low, high) = (first, first)
        for point in points.dropFirst() {
            (low.x, low.y) = (min(low.x, point.x), min(low.y, point.y))
            (high.x, high.y) = (max(high.x, point.x), max(high.y, point.y))
        }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    /// Points where the quadratic curve turns in x or in y.
    static func quadExtremes(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint) -> [CGPoint] {
        let times = [(p0.x, p1.x, p2.x), (p0.y, p1.y, p2.y)].compactMap { a, b, c -> CGFloat? in
            let denominator = a - 2 * b + c
            return denominator == 0 ? nil : (a - b) / denominator
        }
        return times.filter { $0 > 0 && $0 < 1 }.map { t in
            p0 * ((1 - t) * (1 - t)) + p1 * (2 * (1 - t) * t) + p2 * (t * t)
        }
    }

    /// Points where the cubic curve turns in x or in y: the roots of its derivative.
    static func cubicExtremes(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint) -> [CGPoint] {
        let axes = [(p0.x, p1.x, p2.x, p3.x), (p0.y, p1.y, p2.y, p3.y)]
        let times = axes.flatMap { v0, v1, v2, v3 in
            roots(a: -v0 + 3 * v1 - 3 * v2 + v3, b: 2 * (v0 - 2 * v1 + v2), c: v1 - v0)
        }
        return times.filter { $0 > 0 && $0 < 1 }.map { t in
            let u = 1 - t
            return p0 * (u * u * u) + p1 * (3 * u * u * t) + p2 * (3 * u * t * t) + p3 * (t * t * t)
        }
    }

    /// Real roots of a t² + b t + c, falling back to the linear case.
    static func roots(a: CGFloat, b: CGFloat, c: CGFloat) -> [CGFloat] {
        guard abs(a) > 1e-12 else { return abs(b) > 1e-12 ? [-c / b] : [] }
        let discriminant = b * b - 4 * a * c
        guard discriminant >= 0 else { return [] }
        let root = discriminant.squareRoot()
        return [(-b + root) / (2 * a), (-b - root) / (2 * a)]
    }
}

extension ArrowPath {
    /// Each subpath as points along it, every curve cut into `segments` straight pieces.
    public func polylines(segments: Int = 24) -> [[CGPoint]] {
        var lines: [[CGPoint]] = []
        var current = CGPoint.zero
        for element in elements {
            switch element {
            case .move(let point):
                lines.append([point])
            case .line(let point):
                lines[lines.count - 1].append(point)
            case .quad(let point, let control):
                let start = current
                lines[lines.count - 1] += (1...segments).map { step in
                    let t = CGFloat(step) / CGFloat(segments)
                    return start * ((1 - t) * (1 - t)) + control * (2 * (1 - t) * t) + point * (t * t)
                }
            case .cubic(let point, let control1, let control2):
                let start = current
                lines[lines.count - 1] += (1...segments).map { step in
                    let t = CGFloat(step) / CGFloat(segments)
                    let u = 1 - t
                    return start * (u * u * u) + control1 * (3 * u * u * t) + control2 * (3 * u * t * t) + point * (t * t * t)
                }
            case .close:
                if let first = lines.last?.first { lines[lines.count - 1].append(first) }
            }
            current = lines.last?.last ?? current
        }
        return lines
    }
}
