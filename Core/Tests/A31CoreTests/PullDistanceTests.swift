@testable import A31Core
import XCTest

final class PullDistanceTests: XCTestCase {
    /// So weit steht der Inhalt bei iOS über, wenn der Finger diesen Weg gezogen hat.
    private func rubberBand(_ finger: Double, _ height: Double) -> Double { (1 - 1 / (finger * 0.55 / height + 1)) * height }

    func testFindsFingerDistance() {
        for finger in [1.0, 50, 200, 240, 600] {
            XCTAssertEqual(PullDistance.finger(overscroll: rubberBand(finger, 800), height: 800), finger, accuracy: 0.001)
        }
    }

    func testNothingInsideTheContent() {
        XCTAssertEqual(PullDistance.finger(overscroll: 0, height: 800), 0)
        XCTAssertEqual(PullDistance.finger(overscroll: -40, height: 800), 0)
        XCTAssertEqual(PullDistance.finger(overscroll: 40, height: 0), 0)
    }

    func testProgressIsFullOnlyAtTheNeededDistance() {
        XCTAssertEqual(PullDistance.progress(overscroll: rubberBand(100, 700), height: 700, needed: 200), 0.5, accuracy: 0.001)
        XCTAssertLessThan(PullDistance.progress(overscroll: rubberBand(199, 700), height: 700, needed: 200), 1)
        XCTAssertEqual(PullDistance.progress(overscroll: rubberBand(260, 700), height: 700, needed: 200), 1)
        XCTAssertEqual(PullDistance.progress(overscroll: 900, height: 700, needed: 200), 1)
    }
}
