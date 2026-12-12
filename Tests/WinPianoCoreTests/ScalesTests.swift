import XCTest
@testable import WinPianoCore

final class ScalesTests: XCTestCase {
    private func scale(_ name: String) -> Scale {
        return Scale.all.first { $0.name == name }!
    }

    // Offsets of the 11 white-key-row keys A S D F G H J K L ; '
    private func row(_ s: Scale) -> [Int] {
        return KeyMap.scaleRow.map { KeyMap.offset(for: $0, scale: s)! }
    }

    func testMinorBluesMapping() {
        // A=C S=Eb D=F F=F# G=G H=Bb J=C K=Eb L=F ;=F# '=G  (offsets from C)
        XCTAssertEqual(row(scale("Minor Blues")), [0, 3, 5, 6, 7, 10, 12, 15, 17, 18, 19])
    }

    func testMajorSevenNoteWrap() {
        XCTAssertEqual(row(scale("Major (Ionian)")), [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17])
    }

    func testPentatonicFiveNoteWrap() {
        XCTAssertEqual(row(scale("Minor Pentatonic")), [0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24])
    }

    func testOffUsesChromaticMap() {
        XCTAssertEqual(KeyMap.offset(for: 0x1E, scale: nil), 0)    // A
        XCTAssertEqual(KeyMap.offset(for: 0x11, scale: nil), 1)   // W
        XCTAssertEqual(KeyMap.offset(for: 0x28, scale: nil), 17)  // '
    }

    func testBlackKeysSilentWithScale() {
        let s = scale("Major (Ionian)")
        for code in KeyMap.blackKeys {
            XCTAssertNil(KeyMap.offset(for: code, scale: s))
            XCTAssertNotNil(KeyMap.notes[code])
        }
    }

    func testScaleRowAndBlackKeysCoverEveryNoteKey() {
        XCTAssertEqual(Set(KeyMap.scaleRow).union(KeyMap.blackKeys), Set(KeyMap.notes.keys))
        XCTAssertEqual(KeyMap.scaleRow.count, 11)
    }

    func testIntervalSanity() {
        var ids = Set<String>()
        for s in Scale.all {
            XCTAssertEqual(s.intervals.first, 0, s.name)
            XCTAssertEqual(s.intervals, s.intervals.sorted(), s.name)
            XCTAssertEqual(Set(s.intervals).count, s.intervals.count, s.name + " has duplicates")
            XCTAssertTrue(s.intervals.allSatisfy { $0 >= 0 && $0 < 12 }, s.name)
            XCTAssertTrue(ids.insert(s.id).inserted, "duplicate id " + s.id)
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    func testGroupsFollowTheThird() {
        for s in Scale.scales(in: .major) { XCTAssertTrue(s.intervals.contains(4), s.name) }
        for s in Scale.scales(in: .minor) {
            XCTAssertTrue(s.intervals.contains(3), s.name)
            XCTAssertFalse(s.intervals.contains(4), s.name)
        }
        for name in ["Dorian", "Phrygian", "Locrian", "Minor (Aeolian)", "Harmonic Minor", "Melodic Minor", "Minor Pentatonic", "Minor Blues"] {
            XCTAssertEqual(scale(name).group, .minor, name)
        }
        for name in ["Major (Ionian)", "Lydian", "Mixolydian", "Major Pentatonic", "Major Blues"] {
            XCTAssertEqual(scale(name).group, .major, name)
        }
    }

    func testNoTwoScalesShareIntervals() {
        let all = Scale.all.map { $0.intervals.map(String.init).joined(separator: ",") }
        XCTAssertEqual(Set(all).count, all.count)
    }

    func testLookup() {
        XCTAssertNil(Scale.find(""))
        XCTAssertEqual(Scale.find("minor-blues")?.name, "Minor Blues")
        // an id saved before the rename still resolves
        XCTAssertEqual(Scale.find("natural-minor-aeolian")?.name, "Minor (Aeolian)")
    }

    func testPickerOrderAndSearch() {
        XCTAssertEqual(Scale.scales(in: .major).map { $0.name },
                       ["Major (Ionian)", "Mixolydian", "Lydian", "Major Pentatonic", "Major Blues"])
        XCTAssertEqual(Scale.scales(in: .minor).map { $0.name },
                       ["Minor (Aeolian)", "Dorian", "Phrygian", "Locrian", "Melodic Minor", "Harmonic Minor", "Minor Pentatonic", "Minor Blues"])
        XCTAssertEqual(Scale.all.filter { $0.matches("natural") }.map { $0.name }, ["Minor (Aeolian)", "Bebop Harmonic Minor"])   // the latter through its alias "bebop natural minor"
        XCTAssertTrue(Scale.all.contains { $0.matches("aeolian") })
    }

    // MARK: on-screen keyboard in scale mode (displayStart 36 = C1, base 60)
    func testKeyboardKeyCountsAndRoots() {
        for (name, n) in [("Major (Ionian)", 7), ("Major Pentatonic", 5), ("Minor Blues", 6)] {
            let s = scale(name)
            let keys = s.keyboardNotes(displayStart: 36)
            XCTAssertEqual(keys.count, 5 * n + 1, name)
            XCTAssertEqual(keys, keys.sorted())
            XCTAssertTrue(keys.allSatisfy { $0 >= 36 && $0 <= 96 })
            let roots = keys.indices.filter { keys[$0] % 12 == 0 }
            XCTAssertEqual(roots, Array(stride(from: 0, through: 5 * n, by: n)), name)
        }
    }

    func testMajorKeyPositions() {
        let keys = scale("Major (Ionian)").keyboardNotes(displayStart: 36)
        XCTAssertEqual(Array(keys.prefix(9)), [36, 38, 40, 41, 43, 45, 47, 48, 50])
        XCTAssertEqual(keys.last, 96)
    }

    func testPentatonicKeyPositions() {
        let keys = scale("Major Pentatonic").keyboardNotes(displayStart: 36)
        XCTAssertEqual(keys[0], 36); XCTAssertEqual(keys[5], 48); XCTAssertEqual(keys[10], 60)
    }

    func testLettersSitOnTheKeysTheyPlay() {
        for name in ["Minor Blues", "Major (Ionian)", "Major Pentatonic"] {
            let s = scale(name)
            let keys = s.keyboardNotes(displayStart: 36)
            let base = 60
            var found: [Int] = []
            for k in keys {
                if let i = s.letterIndex(for: k, base: base) {
                    XCTAssertEqual(k, base + KeyMap.offset(for: KeyMap.scaleRow[i], scale: s)!)
                    found.append(i)
                }
            }
            XCTAssertEqual(found, Array(0..<11), name)
            // first letter (A) sits on the root C3 = key index n*2... i.e. base
            XCTAssertEqual(keys.firstIndex(of: base), 2 * s.intervals.count, name)
        }
    }

    func testOctaveShiftMovesByOneScaleOctave() {
        let s = scale("Minor Blues")
        let n = s.intervals.count
        let a = s.keyboardNotes(displayStart: 36)
        let b = s.keyboardNotes(displayStart: 48)   // octave up (displayStart +12)
        XCTAssertEqual(Array(a.dropFirst(n)).prefix(b.count - n).map { $0 }, Array(b.prefix(a.count - n)))
        // Letter A follows the base note: after octave up it sits n keys further right in the same key list shifted left by n.
        let idxA = a.firstIndex(of: 60)!
        let idxB = b.firstIndex(of: 72)!
        XCTAssertEqual(idxA, idxB)
    }

    // MARK: bebop / jazz scales (Rounds 54-55): the six bebop scales sit in Advanced between Diminished and Lydian Dominant; Altered is back after Lydian Dominant
    private let bebop = ["Bebop Major", "Bebop Dominant", "Seventh Flat Five Diminished",
                         "Bebop Dorian", "Bebop Melodic Minor", "Bebop Harmonic Minor"]
    private var jazz: [String] { bebop + ["Altered"] }

    func testBebopIntervals() {
        XCTAssertEqual(scale("Bebop Dominant").intervals, [0, 2, 4, 5, 7, 9, 10, 11])
        XCTAssertEqual(scale("Bebop Major").intervals, [0, 2, 4, 5, 7, 8, 9, 11])
        XCTAssertEqual(scale("Bebop Melodic Minor").intervals, [0, 2, 3, 5, 7, 8, 9, 11])
        XCTAssertEqual(scale("Bebop Harmonic Minor").intervals, [0, 2, 3, 5, 7, 8, 10, 11])
        XCTAssertEqual(scale("Bebop Dorian").intervals, [0, 2, 3, 4, 5, 7, 9, 10])   // 1 2 b3 3 4 5 6 b7
        XCTAssertEqual(scale("Seventh Flat Five Diminished").intervals, [0, 2, 4, 5, 6, 8, 10, 11])
        XCTAssertEqual(scale("Altered").intervals, [0, 1, 3, 4, 6, 8, 10])
    }

    func testBebopBlockSitsBetweenDiminishedAndLydianDominant() {
        let names = Scale.scales(in: .advanced).map { $0.name }
        let i = names.firstIndex(of: "Diminished (half-whole)")!
        XCTAssertEqual(Array(names[(i + 1)...(i + 6)]), bebop)
        XCTAssertEqual(names[i + 7], "Lydian Dominant")
        XCTAssertEqual(names[i + 8], "Altered")
        XCTAssertEqual(names[i + 9], "Phrygian Dominant (Freygish, Hijaz)")
        XCTAssertEqual(names.last, "Kumoi")
        // Major and Minor are exactly as before Round 54
        XCTAssertEqual(Scale.scales(in: .major).count, 5)
        XCTAssertEqual(Scale.scales(in: .minor).count, 8)
        for n in jazz { XCTAssertEqual(scale(n).group, .advanced, n) }
        // ids of scales that already existed keep working
        XCTAssertEqual(Scale.find("bebop-dominant")?.name, "Bebop Dominant")
        XCTAssertEqual(Scale.find("bebop-major")?.name, "Bebop Major")
        XCTAssertEqual(Scale.find("altered")?.name, "Altered")
    }

    func testJazzSearchFindsExactlyTheSeven() {
        for q in ["jazz", "JAZZ", "Jazz"] {
            XCTAssertEqual(Set(Scale.all.filter { $0.matches(q) }.map { $0.name }), Set(jazz), q)
        }
        XCTAssertEqual(Scale.all.filter { $0.matches("bebop") }.map { $0.name }, bebop)
        XCTAssertEqual(Scale.all.filter { $0.matches("super locrian") }.map { $0.name }, ["Altered"])
        XCTAssertEqual(Scale.all.filter { $0.matches("bebop minor") }.map { $0.name }, ["Bebop Dorian"])
        XCTAssertEqual(Scale.all.filter { $0.matches("bebop natural minor") }.map { $0.name }, ["Bebop Harmonic Minor"])
    }

    func testEightNoteScalesMapToTheWhiteRow() {
        for n in jazz where scale(n).intervals.count >= 7 {
            let s = scale(n)
            XCTAssertEqual(row(s), (0..<11).map { s.offset(step: $0) }, n)
            let keys = s.keyboardNotes(displayStart: 36)
            XCTAssertEqual(keys.count, 5 * s.intervals.count + 1, n)
            XCTAssertEqual(keys.filter { $0 % 12 == 0 }.count, 6, n)
            XCTAssertEqual(keys.compactMap { s.letterIndex(for: $0, base: 60) }, Array(0..<11), n)
        }
        XCTAssertEqual(row(scale("Bebop Dominant")), [0, 2, 4, 5, 7, 9, 10, 11, 12, 14, 16])
    }
}
