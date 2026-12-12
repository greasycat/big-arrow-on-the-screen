import BigArrowCore
import Foundation

/// What both platforms' runners share: where other arrows are, and how a result is printed.
extension PointRunner {
    /// Sign frames of the other live arrows on this display, so several arrows do not overlap.
    static func otherSigns(on display: Display) -> [CGRect] {
        PidRegistry().live().filter { $0.pid != getpid() && $0.display == display.index + 1 }.compactMap { record in
            guard record.signFrame.count == 4 else { return nil }
            let frame = record.signFrame
            return display.local(CGRect(x: frame[0], y: frame[1], width: frame[2], height: frame[3]))
        }
    }

    func report(_ result: PointResult) {
        if config.json {
            Output.json(result)
            return
        }
        let target = "\(Output.number(result.target.x)),\(Output.number(result.target.y)) on display \(result.target.display)"
        if result.dryRun {
            Output.print("bigarrow: would point at \(target), sign on the \(result.direction)")
        } else if result.detached {
            Output.print("bigarrow: pointing at \(target) in the background, pid \(result.pid); 'bigarrow clear' removes it")
        } else {
            let after = result.dismissedAfter.map { Output.number(($0 * 10).rounded() / 10) } ?? "?"
            let reason = result.dismissedReason?.rawValue ?? "?"
            let copied = result.copied.map { ", value copied \($0)x" } ?? ""
            Output.print("bigarrow: pointed at \(target) for \(after) s, dismissed by \(reason)\(copied)")
        }
    }
}

extension PointResult {
    /// The detached child placed the sign itself; its copy chips move with it.
    mutating func moveSign(to frame: [Double]) {
        let (dx, dy) = (frame[0] - sign[0], frame[1] - sign[1])
        copyButtons = copyButtons?.map { [$0[0] + dx, $0[1] + dy, $0[2], $0[3]] }
        sign = frame
    }
}
