import XCTest
@testable import WinPianoCore

final class VersionTests: XCTestCase {
    func testVersion() { XCTAssertEqual(WinPianoCore.version, "1.0.0") }
}
