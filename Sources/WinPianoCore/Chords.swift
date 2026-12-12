import Foundation

// Names the chord formed by a set of MIDI notes, in jazz chord notation
// (maj7 as a triangle or as "maj7", half-diminished as o-slash, diminished as a degree sign,
// alterations with flat and sharp signs, slash chords for inversions).
public enum ChordNamer {
    private static func glyph(_ v: UInt32) -> String {
        return String(Character(UnicodeScalar(v)!))
    }
    public static let delta = glyph(0x394)
    private static let flat = glyph(0x266D)
    private static let sharp = glyph(0x266F)
    private static let dimSign = glyph(0xB0)
    private static let halfDim = glyph(0xF8)

    // major7Style: 0 = triangle (CΔ7), 1 = letters (Cmaj7)
    public static func name(notes: [Int], major7Style: Int, sharps: Bool = false) -> String? {
        let rootNames = NoteNames.pitchClasses(sharps: sharps)
        let pcs = Set(notes.map { (($0 % 12) + 12) % 12 })
        if pcs.count < 3 { return nil }
        guard let lowest = notes.min() else { return nil }
        let bass = ((lowest % 12) + 12) % 12
        var bestText: String? = nil
        var bestCost = 1000.0
        for root in pcs {
            let intervals = Set(pcs.map { ($0 - root + 12) % 12 })
            guard let d = describe(intervals, major7Style) else { continue }
            var cost = d.cost
            var text = rootNames[root] + d.text
            if root != bass {
                cost += 1.5
                text += "/" + rootNames[bass]
            }
            if cost < bestCost || (cost == bestCost && root == bass) {
                bestCost = cost
                bestText = text
            }
        }
        if bestCost >= 6.0 { return nil }
        return bestText
    }

    // Describes the chord as seen from one candidate root. Lower cost = simpler, more likely reading.
    private static func describe(_ iv: Set<Int>, _ style: Int) -> (text: String, cost: Double)? {
        var left = iv
        left.remove(0)
        func take(_ i: Int) -> Bool {
            if left.contains(i) {
                left.remove(i)
                return true
            }
            return false
        }
        var cost = 0.0

        let major3 = iv.contains(4)
        let minor3 = iv.contains(3) && !major3
        let sus4 = !major3 && !iv.contains(3) && iv.contains(5)
        let sus2 = !major3 && !iv.contains(3) && !sus4 && iv.contains(2)
        let susb2 = !major3 && !iv.contains(3) && !sus4 && !sus2 && iv.contains(1) && iv.contains(7)
        if !major3 && !minor3 && !sus4 && !sus2 && !susb2 { return nil }
        if major3 {
            _ = take(4)
        } else if minor3 {
            _ = take(3)
        } else if sus4 {
            _ = take(5)
        } else if susb2 {
            _ = take(1)
        } else {
            _ = take(2)
        }

        let p5 = take(7)
        var flat5 = false
        var sharp5 = false
        if !p5 && (major3 || minor3) {
            if take(6) {
                flat5 = true
            } else if major3 && take(8) {
                sharp5 = true
            }
        }

        let maj7 = take(11)
        let min7 = !maj7 && take(10)
        var dim7 = false
        var six = false
        if !maj7 && !min7 {
            if minor3 && flat5 && iv.contains(9) {
                dim7 = take(9)
            } else if iv.contains(9) {
                six = take(9)
            }
        }
        let seventh = maj7 || min7

        let flat9 = take(1)
        let nat9 = take(2)
        let sharp9 = major3 && take(3)
        let nat11 = take(5)
        let sharp11 = p5 && take(6)
        let flat13 = p5 && take(8)
        let nat13 = seventh && take(9)

        let halfDimChord = min7 && minor3 && flat5
        let special = dim7 || halfDimChord
        var symbol = ""
        var alts: [String] = []

        if dim7 {
            symbol = dimSign + "7"
        } else if halfDimChord {
            symbol = halfDim + "7"
        } else if seventh {
            var number = "7"
            if nat13 {
                number = "13"
                cost += 1.0
            } else if nat11 {
                number = "11"
                cost += 1.0
            } else if nat9 {
                number = "9"
                cost += 0.5
            }
            let plus = sharp5 ? "+" : ""
            if maj7 {
                if minor3 {
                    if style == 0 {
                        symbol = "m" + delta + number
                    } else {
                        symbol = "m(maj" + number + ")"
                    }
                } else {
                    if style == 0 {
                        symbol = plus + delta + number
                    } else {
                        symbol = plus + "maj" + number
                    }
                }
            } else {
                symbol = plus + (minor3 ? "m" : "") + number
            }
        } else {
            if minor3 && flat5 {
                symbol = dimSign
            } else if sharp5 {
                symbol = "+"
            } else if minor3 {
                symbol = "m"
            }
            if six {
                symbol += "6"
                cost += 0.5
                if nat9 {
                    symbol += "/9"
                    cost += 0.7
                }
            } else if nat9 {
                symbol += "add9"
                cost += 0.7
            }
            if nat11 {
                symbol += "add11"
                cost += 0.9
            }
        }

        if special {
            if nat9 { alts.append("9") }
            if nat11 { alts.append("11") }
            if nat13 { alts.append("13") }
        }
        if !p5 && !flat5 && !sharp5 && !seventh && !special && nat11 { cost += 1.0 }
        if six && (sus4 || sus2) { cost += 2.5 }
        if sus4 {
            symbol += "sus4"
            cost += 0.3
        } else if sus2 {
            symbol += "sus2"
            cost += 0.3
        } else if susb2 {
            symbol += "sus(" + flat + "2)"
            cost += 0.8
        }

        if flat9 { alts.append(flat + "9") }
        if sharp9 { alts.append(sharp + "9") }
        if flat5 && !special && !(minor3 && !seventh) { alts.append(flat + "5") }
        if sharp11 { alts.append(sharp + "11") }
        if flat13 { alts.append(flat + "13") }
        if sharp5 && seventh && !maj7 && !min7 { alts.append(sharp + "5") }

        let isDominant = min7 && major3
        var altCount = 0
        if flat9 { altCount += 1 }
        if sharp9 { altCount += 1 }
        if flat5 || sharp11 { altCount += 1 }
        if flat13 || sharp5 { altCount += 1 }

        var altText = ""
        if isDominant && altCount >= 3 {
            symbol = "7alt"
            cost += 1.5
        } else {
            cost += Double(alts.count)
            if alts.count == 1 && (seventh || special) {
                altText = alts[0]
            } else if alts.count >= 1 {
                altText = "(" + alts.joined(separator: ",") + ")"
            }
        }
        cost += Double(left.count) * 3.0
        return (symbol + altText, cost)
    }
}
