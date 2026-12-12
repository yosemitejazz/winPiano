import Foundation

// Harpsichords are not velocity sensitive: every note sounds at 120 and the velocity controls are locked
// (slider, C / V, MIDI note velocity).
public enum VelocityPolicy {
    public static let harpsichordVelocity = 120

    // Built-in bank: General MIDI program 7 (index 6) is the Harpsichord; in any soundfont a preset whose name
    // contains 'harpsichord' counts.
    public static func isHarpsichord(name: String, program: Int, builtIn: Bool) -> Bool {
        if name.range(of: "harpsichord", options: .caseInsensitive) != nil { return true }
        return builtIn && program == 6
    }

    // The velocity a note really gets; `requested` is clamped to 1...127.
    public static func effective(requested: Int, locked: Bool) -> Int {
        locked ? harpsichordVelocity : max(1, min(127, requested))
    }

    public static let tooltip = "Harpsichords aren't velocity sensitive."
}
