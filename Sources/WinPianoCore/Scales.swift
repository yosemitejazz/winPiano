import Foundation

// MARK: - Scales (the computer-keyboard white-key row plays only notes of the selected scale)

public enum ScaleGroup: String, CaseIterable {
    case major = "Major"
    case minor = "Minor"
    case advanced = "Advanced"
}

public struct Scale: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let intervals: [Int]   // semitones above the root, ascending, starting at 0
    public let group: ScaleGroup
    public let aliases: [String]  // extra search terms (the picker also matches these)

    // The id comes from the name unless given; ids are saved in UserDefaults (s.scale), so keep them when a scale is renamed.
    public init(_ name: String, _ intervals: [Int], _ group: ScaleGroup, id: String? = nil, aliases: [String] = []) {
        self.id = id ?? name.lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        self.aliases = aliases
        self.name = name
        self.intervals = intervals
        self.group = group
    }

    // Semitone offset from the root for scale step i (0, 1, 2, ...); steps past the last degree wrap into the next octave.
    public func offset(step i: Int) -> Int {
        return intervals[i % intervals.count] + 12 * (i / intervals.count)
    }

    // On-screen keyboard in scale mode: one white key per scale degree, no black keys.
    // Notes run from displayStart (a C, the scale root) up to displayStart + span, so the keyboard stays in the
    // same register as the chromatic one (about 5 * n + 1 keys for n scale notes).
    public func keyboardNotes(displayStart: Int, span: Int = 60) -> [Int] {
        var result: [Int] = []
        var octave = 0
        while displayStart + 12 * octave <= displayStart + span {
            for interval in intervals {
                let note = displayStart + 12 * octave + interval
                if note <= displayStart + span { result.append(note) }
            }
            octave += 1
        }
        return result
    }

    // Which computer-keyboard letter (0...10, KeyMap.scaleRow order) plays this note when the base note is `base`; nil if none does.
    public func letterIndex(for note: Int, base: Int) -> Int? {
        return (0..<KeyMap.scaleRow.count).first { base + offset(step: $0) == note }
    }

    public func matches(_ query: String) -> Bool {
        return name.localizedCaseInsensitiveContains(query) || aliases.contains { $0.localizedCaseInsensitiveContains(query) }
    }

    public static let all: [Scale] = [
        // Major (third = 4): Ionian, Mixolydian, Lydian, then pentatonic, then blues
        Scale("Major (Ionian)", [0, 2, 4, 5, 7, 9, 11], .major),
        Scale("Mixolydian", [0, 2, 4, 5, 7, 9, 10], .major),
        Scale("Lydian", [0, 2, 4, 6, 7, 9, 11], .major),
        Scale("Major Pentatonic", [0, 2, 4, 7, 9], .major),
        Scale("Major Blues", [0, 2, 3, 4, 7, 9], .major),
        // Minor (third = 3): Aeolian, Dorian, Phrygian, Locrian, then melodic, harmonic, pentatonic, blues
        // (id kept from the old name "Natural Minor (Aeolian)" so a saved choice still resolves)
        Scale("Minor (Aeolian)", [0, 2, 3, 5, 7, 8, 10], .minor, id: "natural-minor-aeolian", aliases: ["Natural Minor"]),
        Scale("Dorian", [0, 2, 3, 5, 7, 9, 10], .minor),
        Scale("Phrygian", [0, 1, 3, 5, 7, 8, 10], .minor),
        Scale("Locrian", [0, 1, 3, 5, 6, 8, 10], .minor),
        Scale("Melodic Minor", [0, 2, 3, 5, 7, 9, 11], .minor),
        Scale("Harmonic Minor", [0, 2, 3, 5, 7, 8, 11], .minor),
        Scale("Minor Pentatonic", [0, 3, 5, 7, 10], .minor),
        Scale("Minor Blues", [0, 3, 5, 6, 7, 10], .minor),
        // Advanced
        Scale("Harmonic Major", [0, 2, 4, 5, 7, 8, 11], .advanced),
        Scale("Whole Tone", [0, 2, 4, 6, 8, 10], .advanced),
        Scale("Diminished (whole-half)", [0, 2, 3, 5, 6, 8, 9, 11], .advanced),
        Scale("Diminished (half-whole)", [0, 1, 3, 4, 6, 7, 9, 10], .advanced),
        // Jazz (Rounds 54-55): bebop block sits between Diminished and Lydian Dominant; every one carries the search tag "jazz"; ids unchanged
        Scale("Bebop Major", [0, 2, 4, 5, 7, 8, 9, 11], .advanced, aliases: ["jazz"]),
        Scale("Bebop Dominant", [0, 2, 4, 5, 7, 9, 10, 11], .advanced, aliases: ["jazz"]),
        Scale("Seventh Flat Five Diminished", [0, 2, 4, 5, 6, 8, 10, 11], .advanced,
              aliases: ["jazz", "bebop", "dominant seventh flat five diminished"]),
        Scale("Bebop Dorian", [0, 2, 3, 4, 5, 7, 9, 10], .advanced, aliases: ["jazz", "bebop minor"]),
        Scale("Bebop Melodic Minor", [0, 2, 3, 5, 7, 8, 9, 11], .advanced, aliases: ["jazz"]),
        Scale("Bebop Harmonic Minor", [0, 2, 3, 5, 7, 8, 10, 11], .advanced, aliases: ["jazz", "bebop natural minor"]),
        Scale("Lydian Dominant", [0, 2, 4, 6, 7, 9, 10], .advanced),
        Scale("Altered", [0, 1, 3, 4, 6, 8, 10], .advanced,
              aliases: ["jazz", "super locrian", "altered dominant", "diminished whole tone"]),
        Scale("Phrygian Dominant (Freygish, Hijaz)", [0, 1, 4, 5, 7, 8, 10], .advanced),
        Scale("Hungarian Minor", [0, 2, 3, 6, 7, 8, 11], .advanced),
        Scale("Hungarian Major", [0, 3, 4, 6, 7, 9, 10], .advanced),
        Scale("Double Harmonic (Byzantine)", [0, 1, 4, 5, 7, 8, 11], .advanced),
        Scale("Neapolitan Minor", [0, 1, 3, 5, 7, 8, 11], .advanced),
        Scale("Neapolitan Major", [0, 1, 3, 5, 7, 9, 11], .advanced),
        Scale("Enigmatic", [0, 1, 4, 6, 8, 10, 11], .advanced),
        Scale("Prometheus", [0, 2, 4, 6, 9, 10], .advanced),
        Scale("Persian", [0, 1, 4, 5, 6, 8, 11], .advanced),
        Scale("Spanish (8-tone)", [0, 1, 3, 4, 5, 6, 8, 10], .advanced),
        Scale("Egyptian", [0, 2, 5, 7, 10], .advanced),
        Scale("Hirajoshi", [0, 2, 3, 7, 8], .advanced),
        Scale("In Sen", [0, 1, 5, 7, 10], .advanced),
        Scale("Iwato", [0, 1, 5, 6, 10], .advanced),
        Scale("Yo", [0, 2, 5, 7, 9], .advanced),
        Scale("Kumoi", [0, 2, 3, 7, 9], .advanced)
    ]

    public static func find(_ id: String) -> Scale? {
        return all.first { $0.id == id }
    }

    public static func scales(in group: ScaleGroup) -> [Scale] {
        return all.filter { $0.group == group }
    }
}
