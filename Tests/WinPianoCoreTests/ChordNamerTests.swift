import XCTest
@testable import WinPianoCore

final class ChordNamerTests: XCTestCase {
    func testTooFewNotesGivesNoName() {
        XCTAssertNil(ChordNamer.name(notes: [60, 64], major7Style: 1))
        XCTAssertNil(ChordNamer.name(notes: [], major7Style: 1))
    }

    func testMajorTriadIsNamedByRoot() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67], major7Style: 1), "C")
    }

    func testDominantSeventh() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 70], major7Style: 1), "C7")
    }

    func testMajorSeventhStyles() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 71], major7Style: 1), "Cmaj7")
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 71], major7Style: 0), "C" + ChordNamer.delta + "7")
    }

    func testInversionIsShownAsSlashChord() {
        // D F G B: G7 over D, not Dm6add11
        XCTAssertEqual(ChordNamer.name(notes: [62, 65, 67, 71], major7Style: 1), "G7/D")
    }

    func testOctaveDoublingDoesNotChangeTheName() {
        XCTAssertEqual(ChordNamer.name(notes: [48, 60, 64, 67, 76], major7Style: 1),
                       ChordNamer.name(notes: [60, 64, 67], major7Style: 1))
    }
}

final class AccidentalsTests: XCTestCase {
    func testKeyNamesFromTranspose() {
        XCTAssertEqual(NoteNames.spoken(keyName: "E" + NoteNames.flat), "E flat")
        XCTAssertEqual(NoteNames.spoken(keyName: "F" + NoteNames.sharp), "F sharp")
        XCTAssertEqual(NoteNames.spoken(keyName: "C"), "C")
        XCTAssertEqual(NoteNames.keyName(transpose: 0), "C")
        XCTAssertEqual(NoteNames.keyName(transpose: 3), "E" + NoteNames.flat)
        XCTAssertEqual(NoteNames.keyName(transpose: 3, sharps: true), "D" + NoteNames.sharp)
        XCTAssertEqual(NoteNames.keyName(transpose: -2), "B" + NoteNames.flat)
        XCTAssertEqual(NoteNames.keyName(transpose: -2, sharps: true), "A" + NoteNames.sharp)
        XCTAssertEqual(NoteNames.keyName(transpose: 12), "C")
        XCTAssertEqual(NoteNames.keyName(transpose: -12), "C")
        XCTAssertEqual(NoteNames.keyName(transpose: 6), "G" + NoteNames.flat)
        XCTAssertEqual(NoteNames.keyName(transpose: 6, sharps: true), "F" + NoteNames.sharp)
    }

    func testPickingAKeyKeepsTheOctaveRange() {
        XCTAssertEqual(NoteNames.transpose(forKey: 7, current: 3), 7)     // +3 then G
        XCTAssertEqual(NoteNames.transpose(forKey: 7, current: -5), -5)   // -5 is already G
        XCTAssertEqual(NoteNames.transpose(forKey: 7, current: -3), -5)
        XCTAssertEqual(NoteNames.transpose(forKey: 0, current: 12), 12)   // C stays an octave up
        XCTAssertEqual(NoteNames.transpose(forKey: 0, current: -12), -12)
        XCTAssertEqual(NoteNames.transpose(forKey: 0, current: 5), 0)
        XCTAssertEqual(NoteNames.transpose(forKey: 6, current: 0), 6)     // tie goes up
        for current in -12...12 {
            for pc in 0..<12 {
                let v = NoteNames.transpose(forKey: pc, current: current)
                XCTAssertTrue((-12...12).contains(v))
                XCTAssertEqual(((v % 12) + 12) % 12, pc)
            }
        }
    }

    func testSignedLabel() {
        XCTAssertEqual(NoteNames.signed(3), "+3")
        XCTAssertEqual(NoteNames.signed(-2), "-2")
        XCTAssertEqual(NoteNames.signed(0), "0")
    }

    func testNoteNamesWithAccidentalsAndLogicOctaves() {
        XCTAssertEqual(Notes.name(60, middleC: 3, sharps: false), "C3")
        XCTAssertEqual(Notes.name(63, middleC: 3, sharps: false), "E" + NoteNames.flat + "3")
        XCTAssertEqual(Notes.name(63, middleC: 3, sharps: true), "D" + NoteNames.sharp + "3")
        XCTAssertEqual(Notes.name(63, middleC: 4, sharps: false), "E" + NoteNames.flat + "4")
        XCTAssertEqual(Notes.name(-3, middleC: 3, sharps: false), "A-3")   // below note 0 must not crash
    }

    func testChordRootsAndSlashBassFollowAccidentals() {
        let abmaj7 = [56, 60, 63, 67]   // A-flat C E-flat G: A-flat maj7
        XCTAssertEqual(ChordNamer.name(notes: abmaj7, major7Style: 1), "A" + NoteNames.flat + "maj7")
        XCTAssertEqual(ChordNamer.name(notes: abmaj7, major7Style: 1, sharps: true), "G" + NoteNames.sharp + "maj7")
        // slash chord: the bass name follows the setting too (A-flat major over E-flat)
        let slash = [63, 68, 72]
        XCTAssertEqual(ChordNamer.name(notes: slash, major7Style: 1), "A" + NoteNames.flat + "/E" + NoteNames.flat)
        XCTAssertEqual(ChordNamer.name(notes: slash, major7Style: 1, sharps: true), "G" + NoteNames.sharp + "/D" + NoteNames.sharp)
    }
}

final class KeyStepperTextTests: XCTestCase {
    func testPlaceholderAtDefault() {
        XCTAssertEqual(NoteNames.stepperText(transpose: 0, keyMode: false), "Transpose")
        XCTAssertEqual(NoteNames.stepperText(transpose: 0, keyMode: true), "Key")
    }

    func testValueOtherwise() {
        XCTAssertEqual(NoteNames.stepperText(transpose: 3, keyMode: false), "+3")
        XCTAssertEqual(NoteNames.stepperText(transpose: -2, keyMode: false), "-2")
        XCTAssertEqual(NoteNames.stepperText(transpose: 3, keyMode: true), "E" + NoteNames.flat)
        XCTAssertEqual(NoteNames.stepperText(transpose: 3, keyMode: true, sharps: true), "D" + NoteNames.sharp)
        XCTAssertEqual(NoteNames.stepperText(transpose: 12, keyMode: true), "C")
    }
}
