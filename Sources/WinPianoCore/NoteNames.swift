import Foundation

// Note and key names with a flats/sharps choice (Settings > Tuning > Accidentals; flats by default).
public enum NoteNames {
    public static let flat = "\u{266D}"
    public static let sharp = "\u{266F}"

    private static let flatNames = ["C", "D" + flat, "D", "E" + flat, "E", "F", "G" + flat, "G", "A" + flat, "A", "B" + flat, "B"]
    private static let sharpNames = ["C", "C" + sharp, "D", "D" + sharp, "E", "F", "F" + sharp, "G", "G" + sharp, "A", "A" + sharp, "B"]

    // The twelve pitch-class names, C first.
    public static func pitchClasses(sharps: Bool = false) -> [String] {
        return sharps ? sharpNames : flatNames
    }

    public static func pitchClass(_ n: Int, sharps: Bool = false) -> String {
        return pitchClasses(sharps: sharps)[((n % 12) + 12) % 12]
    }

    // Name of the key a transpose value puts the song in (0 = C).
    public static func keyName(transpose: Int, sharps: Bool = false) -> String {
        return pitchClass(transpose, sharps: sharps)
    }

    // Transpose value (-12...12) for picking a key (pitch class 0...11): the one closest to the current
    // value, so the octave range is kept (+3 then G gives +7; -5 then G stays -5). A tie goes up.
    public static func transpose(forKey pitchClass: Int, current: Int) -> Int {
        let pc = ((pitchClass % 12) + 12) % 12
        var best = pc
        for v in [pc - 12, pc, pc + 12] where abs(v) <= 12 {
            let d = abs(v - current), bd = abs(best - current)
            if d < bd || (d == bd && v > best) { best = v }
        }
        return best
    }

    // VoiceOver wording for a key name: "E\u{266D}" reads as "E flat".
    public static func spoken(keyName: String) -> String {
        return keyName.replacingOccurrences(of: flat, with: " flat").replacingOccurrences(of: sharp, with: " sharp")
    }

    // Text in the middle of the Transpose / Key stepper: the caption as a placeholder at the default (0),
    // otherwise the value ("+3", "-2", or the key name with a scale on).
    public static func stepperText(transpose t: Int, keyMode: Bool, sharps: Bool = false) -> String {
        if t == 0 { return keyMode ? "Key" : "Transpose" }
        return keyMode ? keyName(transpose: t, sharps: sharps) : signed(t)
    }

    // Label for the Transpose button and list: "+3", "-2", "0".
    public static func signed(_ t: Int) -> String {
        return t > 0 ? "+" + String(t) : String(t)
    }
}
