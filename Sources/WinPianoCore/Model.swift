import Foundation

// Pedal sources (lock, Space/Tab, MIDI CC64); down if any is down.
public struct PedalState: Equatable {
    public var locked = false   // the Sustain lock (toggle button)
    public var space = false    // Space or Tab, held
    public var midi = false     // MIDI CC64 from a keyboard

    public init(locked: Bool = false) { self.locked = locked }

    public var isDown: Bool { locked || space || midi }
    // While locked, the Space/Tab key is disabled; MIDI CC64 is not.
    public mutating func setLocked(_ on: Bool) {
        locked = on
        if on { space = false }
    }
    public mutating func setSpace(_ on: Bool) { if !locked { space = on } }
    // Held by something other than the pointer: shows the pressed look without locking.
    public var isHeld: Bool { space || midi }
}

public enum GM {
    public static let names: [String] = "Acoustic Grand Piano,Bright Acoustic Piano,Electric Grand Piano,Honky-tonk Piano,Electric Piano 1,Electric Piano 2,Harpsichord,Clavinet,Celesta,Glockenspiel,Music Box,Vibraphone,Marimba,Xylophone,Tubular Bells,Dulcimer,Drawbar Organ,Percussive Organ,Rock Organ,Church Organ,Reed Organ,Accordion,Harmonica,Tango Accordion,Nylon Guitar,Steel Guitar,Jazz Guitar,Clean Guitar,Muted Guitar,Overdriven Guitar,Distortion Guitar,Guitar Harmonics,Acoustic Bass,Fingered Bass,Picked Bass,Fretless Bass,Slap Bass 1,Slap Bass 2,Synth Bass 1,Synth Bass 2,Violin,Viola,Cello,Contrabass,Tremolo Strings,Pizzicato Strings,Orchestral Harp,Timpani,String Ensemble 1,String Ensemble 2,Synth Strings 1,Synth Strings 2,Choir Aahs,Voice Oohs,Synth Voice,Orchestra Hit,Trumpet,Trombone,Tuba,Muted Trumpet,French Horn,Brass Section,Synth Brass 1,Synth Brass 2,Soprano Sax,Alto Sax,Tenor Sax,Baritone Sax,Oboe,English Horn,Bassoon,Clarinet,Piccolo,Flute,Recorder,Pan Flute,Blown Bottle,Shakuhachi,Whistle,Ocarina,Square Lead,Saw Lead,Calliope Lead,Chiff Lead,Charang Lead,Voice Lead,Fifths Lead,Bass and Lead,New Age Pad,Warm Pad,Polysynth Pad,Choir Pad,Bowed Pad,Metallic Pad,Halo Pad,Sweep Pad,Rain FX,Soundtrack FX,Crystal FX,Atmosphere FX,Brightness FX,Goblins FX,Echoes FX,Sci-Fi FX,Sitar,Banjo,Shamisen,Koto,Kalimba,Bagpipe,Fiddle,Shanai,Tinkle Bell,Agogo,Steel Drums,Woodblock,Taiko Drum,Melodic Tom,Synth Drum,Reverse Cymbal,Guitar Fret Noise,Breath Noise,Seashore,Bird Tweet,Telephone Ring,Helicopter,Applause,Gunshot".components(separatedBy: ",")

    // The built-in Microsoft GS Wavetable Synth bank, as presets (bank 0).
    public static let presets: [Preset] = names.enumerated().map { item in
        Preset(id: item.offset, title: String(item.offset + 1) + ". " + item.element, name: item.element, msb: 0, lsb: 0, program: item.offset)
    }

    public static let families = ["Piano", "Chromatic Percussion", "Organ", "Guitar", "Bass", "Strings", "Ensemble", "Brass", "Reed", "Pipe", "Synth Lead", "Synth Pad", "Synth Effects", "Ethnic", "Percussive", "Sound Effects"]

    // Presets grouped by General MIDI family (8 programs each), in family order.
    public static func grouped(_ presets: [Preset]) -> [(family: String, presets: [Preset])] {
        var out: [(String, [Preset])] = []
        for f in 0..<families.count {
            let members = presets.filter { $0.program / 8 == f }
            if !members.isEmpty { out.append((families[f], members)) }
        }
        return out
    }
}

public enum Notes {
    public static let plusMinus = "\u{00B1}"

    // middleC 3 = Logic convention (60 = C3), 4 = scientific (60 = C4)
    public static func name(_ n: Int, middleC: Int = 3, sharps: Bool = false) -> String {
        let octave = Int((Double(n) / 12).rounded(.down))
        return NoteNames.pitchClass(n, sharps: sharps) + String(octave - 5 + middleC)
    }

    public static func isBlack(_ n: Int) -> Bool { [1, 3, 6, 8, 10].contains(((n % 12) + 12) % 12) }
}

// Pitch bend: slider value -1...1 <-> 14-bit MIDI value.
public enum Bend {
    public static func raw(_ v: Double) -> Int {
        let c = max(-1.0, min(1.0, v))
        return c >= 0 ? 8192 + Int((c * 8191).rounded()) : 8192 + Int((c * 8192).rounded())
    }
    public static func value(_ raw: Int) -> Double {
        let r = max(0, min(16383, raw))
        return r >= 8192 ? Double(r - 8192) / 8191.0 : Double(r - 8192) / 8192.0
    }
}

// Master tuning from the A4 reference, split into coarse (semitones) and fine (cents) for MIDI RPN 2 / RPN 1.
public enum Tuning {
    public static func cents(a4: Double) -> Double { 1200.0 * log2(a4 / 440.0) }

    public static func coarseFine(a4: Double) -> (semitones: Int, cents: Double) {
        let c = cents(a4: a4)
        let semis = Int((c / 100).rounded())
        return (semis, c - Double(semis) * 100)
    }

    // RPN 1 data (14 bit, 8192 = 0, +/-100 cents).
    public static func fineRaw(cents: Double) -> Int {
        max(0, min(16383, 8192 + Int((cents / 100.0 * 8192).rounded())))
    }
}

// BankReader stores SoundFont banks the way macPiano's sampler wanted them (0x79 melodic bank 0, 0x78 drums);
// FluidSynth wants the plain SoundFont bank number.
public enum SoundFontBank {
    public static func number(msb: Int) -> Int {
        switch msb {
        case 0x79: return 0
        case 0x78: return 128
        default: return msb
        }
    }
}

// Recent soundfonts list (newest first, unique, limited).
public enum Recents {
    public static func remember(_ path: String, in list: [String], limit: Int) -> [String] {
        var out = list.filter { $0.caseInsensitiveCompare(path) != .orderedSame }
        out.insert(path, at: 0)
        return Array(out.prefix(max(1, limit)))
    }
}
