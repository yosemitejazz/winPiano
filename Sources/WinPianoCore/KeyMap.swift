// Key map (physical scan codes, set 1, so it matches Logic's Musical Typing on any keyboard layout).
public enum KeyMap {
    // scan code -> semitone offset from the base C
    public static let notes: [UInt32: Int] = [
        0x1E: 0,   // A = C
        0x11: 1,   // W = C#
        0x1F: 2,   // S = D
        0x12: 3,   // E = D#
        0x20: 4,   // D = E
        0x21: 5,   // F = F
        0x14: 6,   // T = F#
        0x22: 7,   // G = G
        0x15: 8,   // Y = G#
        0x23: 9,   // H = A
        0x16: 10,  // U = A#
        0x24: 11,  // J = B
        0x25: 12,  // K = C (octave up)
        0x18: 13,  // O = C#
        0x26: 14,  // L = D
        0x19: 15,  // P = D#
        0x27: 16,  // semicolon = E
        0x28: 17,  // apostrophe = F
    ]
    public static let labels: [Int: String] = [
        0: "A", 1: "W", 2: "S", 3: "E", 4: "D", 5: "F", 6: "T", 7: "G", 8: "Y",
        9: "H", 10: "U", 11: "J", 12: "K", 13: "O", 14: "L", 15: "P", 16: ";", 17: "'",
    ]
    // The white-key row, left to right. With a scale selected these play the scale steps 0...10.
    public static let scaleRow: [UInt32] = [0x1E, 0x1F, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28]
    public static let scaleLabels: [String] = ["A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'"]
    // The black-key letters (W E T Y U O P): silent while a scale is on.
    public static let blackKeys: Set<UInt32> = [0x11, 0x12, 0x14, 0x15, 0x16, 0x18, 0x19]

    // Semitone offset from the base note for a note key, or nil if the key makes no sound (black keys with a scale on).
    public static func offset(for code: UInt32, scale: Scale?) -> Int? {
        guard let scale else { return notes[code] }
        guard let step = scaleRow.firstIndex(of: code) else { return nil }
        return scale.offset(step: step)
    }

    public static let octaveDown: UInt32 = 0x2C    // Z
    public static let octaveUp: UInt32 = 0x2D      // X
    public static let velocityDown: UInt32 = 0x2E  // C
    public static let velocityUp: UInt32 = 0x2F    // V
    public static let bendDown: UInt32 = 0x02      // 1
    public static let bendUp: UInt32 = 0x03        // 2
    public static let space: UInt32 = 0x39         // Space
    public static let tab: UInt32 = 0x0F           // Tab
    public static let tracked: Set<UInt32> = Set(notes.keys).union([octaveDown, octaveUp, velocityDown, velocityUp, bendDown, bendUp, space, tab])
    public static func isMapped(_ code: UInt32) -> Bool { tracked.contains(code) }
}
