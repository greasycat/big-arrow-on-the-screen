@testable import BigArrowCore
import Foundation
import Testing

@Suite("ArrowPath")
struct ArrowPathTests {
    static func near(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        [lhs.minX - rhs.minX, lhs.minY - rhs.minY, lhs.maxX - rhs.maxX, lhs.maxY - rhs.maxY].allSatisfy { abs($0) < 1e-6 }
    }

    static var samples: [ArrowPath] {
        var quad = ArrowPath()
        quad.move(to: CGPoint(x: 0, y: 0))
        quad.addQuadCurve(to: CGPoint(x: 100, y: 0), control: CGPoint(x: 50, y: 80))
        var cubic = ArrowPath()
        cubic.move(to: CGPoint(x: 10, y: 10))
        cubic.addCurve(to: CGPoint(x: 90, y: 10), control1: CGPoint(x: -20, y: 70), control2: CGPoint(x: 120, y: -50))
        var rounded = ArrowPath()
        rounded.addRoundedRect(CGRect(x: 9, y: 9, width: 13, height: 13), radius: 2)
        return [quad, cubic, rounded, FeatherIcon.copy.path, FeatherIcon.check.path]
    }

    @Test("A curve's box reaches its turning point, not its control point")
    func quadBounds() {
        #expect(Self.near(Self.samples[0].bounds, CGRect(x: 0, y: 0, width: 100, height: 40)))
    }

    @Test("A rounded rect's box is the rect")
    func roundedBounds() {
        #expect(Self.near(Self.samples[2].bounds, CGRect(x: 9, y: 9, width: 13, height: 13)))
    }

    @Test("Every corner of a rounded rect stays on its circle")
    func roundedCorners() {
        var path = ArrowPath()
        path.addRoundedRect(CGRect(x: 0, y: 0, width: 40, height: 20), radius: 6)
        var current = CGPoint.zero
        for element in path.elements {
            if case .cubic(let end, let control1, let control2) = element {
                let halfway = (current + control1 * 3 + control2 * 3 + end) * 0.125
                let centre = CGPoint(x: halfway.x < 20 ? 6 : 34, y: halfway.y < 10 ? 6 : 14)
                #expect(abs(halfway.distance(to: centre) - 6) < 0.01)
            }
            if case .line(let point) = element { current = point }
            if case .cubic(let point, _, _) = element { current = point }
            if case .move(let point) = element { current = point }
        }
    }

    @Test("Flattening keeps every point on the curve and ends where the curve ends")
    func flattened() {
        let lines = Self.samples[0].polylines(segments: 8)
        #expect(lines.count == 1)
        #expect(lines[0].count == 9)
        #expect(lines[0].last == CGPoint(x: 100, y: 0))
        #expect(lines[0].allSatisfy { $0.y >= 0 && $0.y <= 40 })
    }

    @Test("An empty path has a null box")
    func emptyBounds() {
        #expect(ArrowPath().bounds.isNull)
    }

    #if canImport(CoreGraphics)
    @Test("The box matches Core Graphics' tight box")
    func matchesCoreGraphics() {
        for path in Self.samples {
            #expect(Self.near(path.bounds, path.cgPath.boundingBoxOfPath))
        }
    }
    #endif
}
