import Foundation

// Saved settings (UserDefaults, keys start with s. like macPiano). Every change calls onChange.
public final class AppSettings {
    private let d: UserDefaults
    public var onChange: ((String) -> Void)?

    private func set(_ value: Any, _ key: String) {
        d.set(value, forKey: key)
        onChange?(key)
    }

    public var defaultVelocity = 100 { didSet { set(defaultVelocity, "s.defaultVelocity") } }
    public var velocityStep = 10 { didSet { set(velocityStep, "s.velocityStep") } }
    public var bendSpeed = 0.12 { didSet { set(bendSpeed, "s.bendSpeed") } }
    public var bendRange = 2 { didSet { set(bendRange, "s.bendRange") } }
    public var sustainKey = 0 { didSet { set(sustainKey, "s.sustainKey") } }           // 0 Space or Tab, 1 Space only, 2 Tab only
    public var octaveRange = 4 { didSet { set(octaveRange, "s.octaveRange") } }
    public var transpose = 0 { didSet { set(transpose, "s.transpose") } }
    public var accidentals = 0 { didSet { set(accidentals, "s.accidentals") } }         // 0 flats, 1 sharps
    public var a4 = 440.0 { didSet { set(a4, "s.a4") } }
    public var keyLetters = true { didSet { set(keyLetters, "s.keyLetters") } }
    public var middleC = 3 { didSet { set(middleC, "s.middleC") } }
    public var showChord = true { didSet { set(showChord, "s.showChord") } }
    public var major7Style = 0 { didSet { set(major7Style, "s.major7Style") } }         // 0 triangle, 1 letters
    public var appearance = 0 { didSet { set(appearance, "s.appearance") } }           // 0 system, 1 light, 2 dark
    public var midiChannel = 0 { didSet { set(midiChannel, "s.midiChannel") } }         // 0 = all
    public var ignoreProgramChange = false { didSet { set(ignoreProgramChange, "s.ignoreProgramChange") } }
    public var maxRecents = 10 { didSet { set(maxRecents, "s.maxRecents") } }
    public var outputDevice = "" { didSet { set(outputDevice, "s.outputDevice") } }      // "" = system default
    public var midiDisabled: [String] = [] { didSet { set(midiDisabled, "s.midiDisabled") } }   // MIDI input device names turned off
    public var scaleID = "" { didSet { set(scaleID, "s.scale") } }                       // "" = Off
    public var soundFontPath = "" { didSet { set(soundFontPath, "s.soundFontPath") } }    // "" = built-in GS synth
    public var recentFonts: [String] = [] { didSet { set(recentFonts, "s.recentFonts") } }
    public var presetMSB = 0 { didSet { set(presetMSB, "s.presetMSB") } }
    public var presetLSB = 0 { didSet { set(presetLSB, "s.presetLSB") } }
    public var presetProgram = -1 { didSet { set(presetProgram, "s.presetProgram") } }   // -1 = none saved
    public var volume = 0.8 { didSet { set(volume, "s.volume") } }

    public var sharps: Bool { accidentals == 1 }

    public init(defaults: UserDefaults = .standard) {
        d = defaults
        let u = defaults
        if let v = u.object(forKey: "s.defaultVelocity") as? Int { defaultVelocity = v }
        if let v = u.object(forKey: "s.velocityStep") as? Int { velocityStep = v }
        if let v = u.object(forKey: "s.bendSpeed") as? Double { bendSpeed = v }
        if let v = u.object(forKey: "s.bendRange") as? Int { bendRange = v == 1 ? 1 : 2 }
        if let v = u.object(forKey: "s.sustainKey") as? Int { sustainKey = v }
        if let v = u.object(forKey: "s.octaveRange") as? Int { octaveRange = max(1, min(4, v)) }
        if let v = u.object(forKey: "s.transpose") as? Int { transpose = max(-12, min(12, v)) }
        if let v = u.object(forKey: "s.accidentals") as? Int { accidentals = v == 1 ? 1 : 0 }
        if let v = u.object(forKey: "s.a4") as? Double { a4 = max(400, min(480, v)) }
        if u.object(forKey: "s.keyLetters") != nil { keyLetters = u.bool(forKey: "s.keyLetters") }
        if let v = u.object(forKey: "s.middleC") as? Int { middleC = v == 4 ? 4 : 3 }
        if u.object(forKey: "s.showChord") != nil { showChord = u.bool(forKey: "s.showChord") }
        if let v = u.object(forKey: "s.major7Style") as? Int { major7Style = v }
        if let v = u.object(forKey: "s.appearance") as? Int { appearance = v }
        if let v = u.object(forKey: "s.midiChannel") as? Int { midiChannel = v }
        if u.object(forKey: "s.ignoreProgramChange") != nil { ignoreProgramChange = u.bool(forKey: "s.ignoreProgramChange") }
        if let v = u.object(forKey: "s.maxRecents") as? Int { maxRecents = max(3, min(20, v)) }
        if let v = u.string(forKey: "s.outputDevice") { outputDevice = v }
        if let v = u.stringArray(forKey: "s.midiDisabled") { midiDisabled = v }
        if let v = u.string(forKey: "s.scale"), Scale.find(v) != nil { scaleID = v }
        if let v = u.string(forKey: "s.soundFontPath") { soundFontPath = v }
        if let v = u.stringArray(forKey: "s.recentFonts") { recentFonts = v }
        if let v = u.object(forKey: "s.presetMSB") as? Int { presetMSB = v }
        if let v = u.object(forKey: "s.presetLSB") as? Int { presetLSB = v }
        if let v = u.object(forKey: "s.presetProgram") as? Int { presetProgram = v }
        if let v = u.object(forKey: "s.volume") as? Double { volume = max(0, min(1, v)) }
        onChange = nil
    }
}

// Which computer keys do anything.
public enum KeyInputPolicy {
    // sustainKey: 0 = Space and Tab, 1 = Space only, 2 = Tab only.
    public static func isActiveKey(_ code: UInt32, sustainKey: Int) -> Bool {
        if code == KeyMap.space { return sustainKey != 2 }
        if code == KeyMap.tab { return sustainKey != 1 }
        return KeyMap.isMapped(code)
    }
}
