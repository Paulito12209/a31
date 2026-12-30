@testable import A31Core
import XCTest

final class AppThemeTests: XCTestCase {
    private func luminance(_ v: UInt32) -> Double {
        func c(_ s: UInt32) -> Double {
            let x = Double(v >> s & 0xFF) / 255
            return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * c(16) + 0.7152 * c(8) + 0.0722 * c(0)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    func testBlueIsTheOriginal() {
        XCTAssertEqual(AppTheme.allCases.count, 8)
        for c: UInt32 in [0x121B5C, 0xBEE6F7, 0x55C3EE, 0xF4FAFD] { XCTAssertEqual(AppTheme.blue.color(c), c) }
    }

    func testSignalColorsAndWhiteStay() {
        for t in AppTheme.allCases {
            for c: UInt32 in [0xFFFFFF, 0xB3261E, 0xFFB4AB, 0xFFE9A8, 0x4A3B0A, 0xE08A00, 0x8B6BE0, 0xA98BF2] { XCTAssertEqual(t.color(c), c, "\(t)") }
        }
    }

    func testThemesDiffer() {
        XCTAssertEqual(Set(AppTheme.allCases.map { $0.color(0xBEE6F7) }).count, 8)
        XCTAssertEqual(Set(AppTheme.allCases.map { $0.color(0x121B5C) }).count, 8)
    }

    /// Schrift muss in jedem Thema lesbar sein, hell und dunkel.
    func testTextStaysReadable() {
        let pairs: [(text: UInt32, ground: UInt32, needed: Double)] = [
            (0x121B5C, 0xF4FAFD, 7), (0x121B5C, 0xBEE6F7, 7), (0x121B5C, 0x55C3EE, 4.5), (0x545C8A, 0xF4FAFD, 4.5), (0x545C8A, 0xE3F4FC, 4.5),
            (0xFFFFFF, 0x121B5C, 7), (0x2A86C4, 0xF4FAFD, 3), (0xEEF6FB, 0x060A22, 7), (0xEEF6FB, 0x18205A, 7), (0xAEB6DC, 0x11173C, 4.5), (0xAEB6DC, 0x1A2154, 4.5),
        ]
        for t in AppTheme.allCases {
            for p in pairs {
                XCTAssertGreaterThanOrEqual(contrast(t.color(p.text), t.color(p.ground)), p.needed, "\(t) \(String(p.text, radix: 16)) auf \(String(p.ground, radix: 16))")
            }
        }
    }
}
