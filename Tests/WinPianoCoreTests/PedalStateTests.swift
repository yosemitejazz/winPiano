import XCTest
@testable import WinPianoCore

final class PedalStateTests: XCTestCase {
    func testStartsUp() {
        XCTAssertFalse(PedalState().isDown)
    }

    func testAnySourceHoldsThePedal() {
        var p = PedalState()
        p.setSpace(true)
        XCTAssertTrue(p.isDown)
        p.setSpace(false)
        p.midi = true
        XCTAssertTrue(p.isDown)
        XCTAssertTrue(p.isHeld)
    }

    func testLockDisablesSpaceButNotMIDI() {
        var p = PedalState()
        p.setSpace(true)
        p.setLocked(true)
        XCTAssertFalse(p.space)
        p.setSpace(true)
        XCTAssertFalse(p.space)
        p.midi = true
        XCTAssertTrue(p.midi)
        p.setLocked(false)
        p.midi = false
        XCTAssertFalse(p.isDown)
    }

    func testLockAloneIsNotHeld() {
        var p = PedalState()
        p.setLocked(true)
        XCTAssertTrue(p.isDown)
        XCTAssertFalse(p.isHeld)
    }
}
