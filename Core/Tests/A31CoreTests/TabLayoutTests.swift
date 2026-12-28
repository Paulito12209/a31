import A31Core
import XCTest

final class TabLayoutTests: XCTestCase {
    func testStandard() {
        XCTAssertEqual(TabLayout.standard.bar, [.home, .plans, .more])
        XCTAssertEqual(TabLayout.standard.unpinned, [.times, .log])
    }

    func testPinUnpinMove() {
        var t = TabLayout.standard
        t.pin(.log)
        t.pin(.log)
        t.pin(.home)
        XCTAssertEqual(t.bar, [.home, .plans, .log, .more])
        t.move(.log, by: -1)
        t.move(.log, by: -1)
        XCTAssertEqual(t.pinned, [.log, .plans])
        XCTAssertFalse(t.canMove(.times, by: 1))
        t.unpin(.log)
        t.unpin(.plans)
        t.unpin(.more)
        XCTAssertEqual(t.bar, [.home, .more])
        XCTAssertEqual(t.unpinned, [.plans, .times, .log])
    }

    func testMoreDisappearsWhenEverythingIsPinned() {
        var t = TabLayout(pinned: [.plans, .times])
        XCTAssertTrue(t.contains(.more))
        t.pin(.log)
        XCTAssertEqual(t.bar, [.home, .plans, .times, .log])
        XCTAssertFalse(t.contains(.more))
        t.pin(.more)
        XCTAssertEqual(t.pinned, [.plans, .times, .log])
        t.unpin(.times)
        XCTAssertEqual(t.bar, [.home, .plans, .log, .more])
    }

    func testSaved() {
        XCTAssertEqual(TabLayout(saved: "log,plans\n").pinned, [.log, .plans])
        XCTAssertEqual(TabLayout(saved: "log,home,quatsch,log").pinned, [.log])
        XCTAssertEqual(TabLayout(saved: "").pinned, [])
        let t = TabLayout(pinned: [.times, .log])
        XCTAssertEqual(TabLayout(saved: t.saved), t)
    }
}
