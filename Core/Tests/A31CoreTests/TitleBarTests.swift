import A31Core
import XCTest

final class TitleBarTests: XCTestCase {
    /// „Abbrechen“ ist rund 85 Punkte breit, „Schicht ändern“ rund 114.
    func testLabelOnlyWhenTitleStaysCentered() {
        XCTAssertFalse(TitleBar.fitsLabel(width: 375, title: 114, label: 85))
        XCTAssertFalse(TitleBar.fitsLabel(width: 402, title: 114, label: 85))
        XCTAssertTrue(TitleBar.fitsLabel(width: 440, title: 114, label: 85))
        XCTAssertTrue(TitleBar.fitsLabel(width: 375, title: 60, label: 50))
    }

    func testUnknownWidth() {
        XCTAssertFalse(TitleBar.fitsLabel(width: 0, title: 114, label: 85))
    }
}
