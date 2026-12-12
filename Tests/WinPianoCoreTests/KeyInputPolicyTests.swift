import XCTest
@testable import WinPianoCore

final class KeyInputPolicyTests: XCTestCase {

    func testEveryMappedKeyIsActive() {
        for code in KeyMap.tracked {
            XCTAssertTrue(KeyInputPolicy.isActiveKey(code, sustainKey: 0), "key \(code)")
        }
        XCTAssertFalse(KeyInputPolicy.isActiveKey(0x29, sustainKey: 0))   // unmapped key
    }

    func testSustainKeySettingPicksSpaceAndTab() {
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.space, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.tab, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.space, sustainKey: 2))
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.tab, sustainKey: 2))
    }
}
