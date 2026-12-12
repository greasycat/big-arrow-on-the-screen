import BigArrowCore
import Foundation
import Testing

@Suite("Vector helpers")
struct VectorTests {
    @Test("A rect inside another counts as inside, even where rounding shows in its sums")
    func encloses() {
        // Values from a real sign: on Linux, Foundation's contains(_:) says no to this band.
        let sign = CGRect(x: 864.5, y: 699.464226793039, width: 471, height: 93.00000000000003)
        let band = CGRect(x: 864.5, y: 729.464226793039, width: 471, height: 33.00000000000003)
        #expect(sign.encloses(band))
        #expect(sign.encloses(sign))
        #expect(!band.encloses(sign))
        #expect(!sign.encloses(sign.offsetBy(dx: 0.01, dy: 0)))
    }
}
