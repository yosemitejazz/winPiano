import Foundation
import WinPianoCore

// What changed, so each part of the window only redraws what it shows.
enum Change {
    case notes, levels, bend, pedal, octave, presets, sound, status, midi, settings
}

// Audio, computer keyboard, mouse and MIDI. Main thread only.
final class PianoEngine {
    // The built-in sound is GeneralUser GS played by FluidSynth (low latency). The Microsoft GS Wavetable Synth
    // is still offered, and used when FluidSynth or the bank is missing; it lags by 100 ms or more.
    static let builtInID = "builtin"
    static let builtInName = "GeneralUser GS (built in)"
    static let microsoftGSID = "msgs"
    static let microsoftGSName = "Microsoft GS Wavetable"
    static var builtInFontPath: String { AppPaths.exeDirectory + "\\GeneralUser-GS.sf2" }

    let settings = AppSettings()
    private var observers: [(Change) -> Void] = []
    func observe(_ f: @escaping (Change) -> Void) { observers.append(f) }
    private func changed(_ c: Change) { for o in observers { o(c) } }

    // State
    private(set) var octaveShift = 0
    var velocity = 100 { didSet { changed(.levels) } }
    private(set) var velocityLocked = false
    private(set) var volume = 0.8
    private(set) var bendValue = 0.0
    private(set) var pedal = PedalState() {
        didSet {
            guard pedal != oldValue else { return }
            if pedal.isDown != oldValue.isDown { output?.controller(64, pedal.isDown ? 127 : 0) }
            changed(.pedal)
        }
    }
    private(set) var activeNotes = Set<Int>()
    private(set) var presets: [Preset] = GM.presets
    private(set) var presetIndex = 0
    private(set) var soundFontPath: String? = nil      // nil = a built-in sound (GeneralUser GS or Microsoft GS)
    private(set) var usingMicrosoftGS = false
    private(set) var statusMessage = ""
    private(set) var midiSources: [String] = []
    private(set) var midiDevices: [String] = []
    var keysBlocked = false                             // a picker flyout is open (its search box takes the typing)

    private var output: SoundOutput?
    private var sounding: [Int: Int] = [:]
    private var heldKeys: [UInt32: Int] = [:]
    private var downKeys = Set<UInt32>()
    private var mouseNote: Int?
    private var bendTimer: Timer?
    private var bendTarget: Double?
    private var lastRawBend = 8192
    private let midi = MIDIInput()
    private var midiPoll: Timer?

    var baseNote: Int { 60 + 12 * octaveShift }
    var scale: Scale? { Scale.find(settings.scaleID) }
    var sharps: Bool { settings.sharps }
    var isBuiltInBank: Bool { soundFontPath == nil }
    var displayStart: Int { max(0, min(60, baseNote - 24)) }
    func noteName(_ n: Int) -> String { Notes.name(n, middleC: settings.middleC, sharps: sharps) }
    func soundingName(_ n: Int) -> String { noteName(n + settings.transpose) }
    var octaveLabel: String { noteName(baseNote) + " to " + noteName(baseNote + 17) }
    var chordName: String? {
        ChordNamer.name(notes: activeNotes.map { $0 + settings.transpose }, major7Style: settings.major7Style, sharps: sharps)
    }
    var currentPresetTitle: String { presetIndex < presets.count ? presets[presetIndex].title : "Instrument" }
    var currentFontID: String { soundFontPath ?? (usingMicrosoftGS ? PianoEngine.microsoftGSID : PianoEngine.builtInID) }
    var recentEntries: [(id: String, name: String)] {
        settings.recentFonts.filter { FileManager.default.fileExists(atPath: $0) }.map { ($0, Self.fileName($0)) }
    }
    static func fileName(_ path: String) -> String {
        path.split(whereSeparator: { $0 == "\\" || $0 == "/" }).last.map(String.init) ?? path
    }

    init() {
        velocity = settings.defaultVelocity
        volume = settings.volume
        midi.onMessage = { [weak self] s, d1, d2 in self?.handleMIDI(s, d1, d2) }
        settings.onChange = { [weak self] key in self?.settingChanged(key) }
        let path = settings.soundFontPath
        let preferred: (Int, Int, Int)? = settings.presetProgram >= 0 ? (settings.presetMSB, settings.presetLSB, settings.presetProgram) : nil
        if path == PianoEngine.microsoftGSID {
            openBank(nil, microsoftGS: true, preferred: preferred)
        } else {
            openBank(path.isEmpty || !FileManager.default.fileExists(atPath: path) ? nil : path, preferred: preferred)
        }
        connectMIDI()
        // WinMM has no device-change notification: look for plugged / unplugged keyboards every 2 seconds.
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            if MIDIInput.devices().map({ $0.name }) != self.midiDevices { self.connectMIDI() }
        }
        RunLoop.main.add(t, forMode: .common)
        midiPoll = t
    }

    private func settingChanged(_ key: String) {
        switch key {
        case "s.a4", "s.bendRange": sendSetup()
        case "s.midiDisabled": connectMIDI()
        case "s.maxRecents":
            if settings.recentFonts.count > settings.maxRecents { settings.recentFonts = Array(settings.recentFonts.prefix(settings.maxRecents)) }
        case "s.outputDevice": if !usingMicrosoftGS { openBank(soundFontPath, preferred: currentPresetKey) }
        default: break
        }
        // Saved state that no view shows as a setting.
        let silent: Set<String> = ["s.volume", "s.presetMSB", "s.presetLSB", "s.presetProgram", "s.soundFontPath", "s.recentFonts"]
        if !silent.contains(key) { changed(.settings) }
    }

    // MARK: Sound

    private var currentPresetKey: (Int, Int, Int)? {
        guard presetIndex < presets.count else { return nil }
        let p = presets[presetIndex]
        return (p.msb, p.lsb, p.program)
    }

    // Opens a soundfont (nil = the built-in sound), reads its preset list, loads one preset.
    func openBank(_ path: String?, microsoftGS: Bool = false, preferred: (Int, Int, Int)? = nil) {
        releaseAllSounding()
        var list = GM.presets
        var message = ""
        let newOutput: SoundOutput?
        if let path {
            guard FluidSynth.isAvailable else {
                setStatus("Could not load " + Self.fileName(path) + ": FluidSynth is missing from the winPiano folder")
                return
            }
            let read = BankReader.presets(in: URL(fileURLWithPath: path))
            guard let fs = FluidSynth(soundFont: path, device: settings.outputDevice) else {
                setStatus("Could not load " + Self.fileName(path) + ": FluidSynth could not open it")
                return
            }
            newOutput = fs
            if read.isEmpty {
                message = "Could not read preset names from this file; showing General MIDI numbers"
            } else {
                list = read
            }
        } else {
            // Both built-in sounds use the General MIDI list (bank 0), like macPiano's built-in sound.
            var builtIn: SoundOutput? = nil
            if !microsoftGS {
                output?.close()   // free the old FluidSynth before starting a new one
                output = nil
                let font = PianoEngine.builtInFontPath
                if FluidSynth.isAvailable && FileManager.default.fileExists(atPath: font) {
                    builtIn = FluidSynth(soundFont: font, device: settings.outputDevice)
                }
                if builtIn == nil { message = "Could not load the built-in sound; using the Microsoft GS Wavetable Synth" }
            }
            if let builtIn {
                newOutput = builtIn
                usingMicrosoftGS = false
            } else {
                newOutput = WinMMSynth()
                usingMicrosoftGS = true
                if newOutput == nil { message = "Could not open the Microsoft GS Wavetable Synth" }
            }
        }
        if path != nil { usingMicrosoftGS = false }
        output?.close()
        output = newOutput
        presets = list
        var index = 0
        if let p = preferred, let found = list.firstIndex(where: { $0.msb == p.0 && $0.lsb == p.1 && $0.program == p.2 }) {
            index = found
        }
        soundFontPath = path
        presetIndex = index
        if let path { settings.recentFonts = Recents.remember(path, in: settings.recentFonts, limit: settings.maxRecents) }
        loadPreset(index)
        statusMessage = message.isEmpty ? statusMessage : message
        if !message.isEmpty { changed(.status) }
        changed(.presets)
        changed(.sound)
    }

    private func loadPreset(_ i: Int) {
        guard i >= 0 && i < presets.count, let output else { return }
        if !output.selectPreset(presets[i]) {
            setStatus("Could not load " + presets[i].name)
            return
        }
        presetIndex = i
        output.controller(7, UInt8(volume * 127))
        sendSetup()
        updateVelocityLock()
        saveSelection()
        changed(.presets)
    }

    func selectPreset(_ i: Int) { loadPreset(i) }

    func stepPreset(_ delta: Int) {
        if presets.isEmpty { return }
        selectPreset((presetIndex + delta + presets.count) % presets.count)
    }

    private func selectProgramNumber(_ n: Int) {
        var match: Int? = nil
        if presetIndex < presets.count {
            let cur = presets[presetIndex]
            match = presets.firstIndex { $0.program == n && $0.msb == cur.msb && $0.lsb == cur.lsb }
        }
        if match == nil { match = presets.firstIndex { $0.program == n } }
        if let m = match { selectPreset(m) }
    }

    private func saveSelection() {
        settings.soundFontPath = soundFontPath ?? (usingMicrosoftGS ? PianoEngine.microsoftGSID : "")
        if presetIndex < presets.count {
            let p = presets[presetIndex]
            settings.presetMSB = p.msb
            settings.presetLSB = p.lsb
            settings.presetProgram = p.program
        }
    }

    func useBuiltInSound() { openBank(nil) }

    func openRecent(_ id: String) {
        if id == currentFontID { return }
        if id == PianoEngine.builtInID { useBuiltInSound(); return }
        if id == PianoEngine.microsoftGSID { openBank(nil, microsoftGS: true, preferred: currentPresetKey); return }
        if FileManager.default.fileExists(atPath: id) {
            openBank(id)
        } else {
            setStatus("That file no longer exists: " + Self.fileName(id))
            settings.recentFonts.removeAll { $0 == id }
            changed(.sound)
        }
    }

    func clearRecents() {
        settings.recentFonts = []
        changed(.sound)
    }

    func setStatus(_ s: String) { statusMessage = s; changed(.status) }
    func dismissStatus() { setStatus("") }

    func setVolume(_ v: Double) {
        volume = max(0, min(1, v))
        settings.volume = volume
        output?.controller(7, UInt8(volume * 127))
        changed(.levels)
    }

    private func sendSetup() {
        output?.sendSetup(bendRange: settings.bendRange, a4: settings.a4)
        output?.pitchBend(lastRawBend)
    }

    private func updateVelocityLock() {
        var harpsichord = false
        if presetIndex < presets.count {
            let p = presets[presetIndex]
            harpsichord = VelocityPolicy.isHarpsichord(name: p.name, program: p.program, builtIn: isBuiltInBank)
        }
        if velocityLocked != harpsichord {
            velocityLocked = harpsichord
            changed(.levels)
        }
    }

    // MARK: Notes

    func noteOn(_ note: Int, velocity v: Int? = nil) {
        guard note >= 0 && note <= 127 else { return }
        let vel = VelocityPolicy.effective(requested: v ?? velocity, locked: velocityLocked)
        if let old = sounding[note] { output?.noteOff(old) }
        let s = note + settings.transpose
        if s >= 0 && s <= 127 {
            output?.noteOn(s, vel)
            sounding[note] = s
        }
        activeNotes.insert(note)
        changed(.notes)
    }

    func noteOff(_ note: Int) {
        guard note >= 0 && note <= 127 else { return }
        if let s = sounding.removeValue(forKey: note) { output?.noteOff(s) }
        if activeNotes.remove(note) != nil { changed(.notes) }
    }

    // The mouse moved onto a key (nil = off the keys or released). Velocity comes from the slider.
    func mouseTo(_ note: Int?) {
        if note == mouseNote { return }
        if let old = mouseNote { noteOff(old) }
        mouseNote = note
        if let n = note { noteOn(n) }
    }

    func tap(_ note: Int) {
        noteOn(note)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.noteOff(note) }
    }

    private func releaseAllSounding() {
        for s in sounding.values { output?.noteOff(s) }
        sounding.removeAll()
        activeNotes.removeAll()
        heldKeys.removeAll()
        downKeys.removeAll()
        mouseNote = nil
        changed(.notes)
    }

    // Reset Input: stops every note, releases (and unlocks) the pedal, re-centers the bend, clears held keys.
    func panic(keepLock: Bool = false) {
        releaseAllSounding()
        pedal = PedalState(locked: keepLock && pedal.locked)
        bendTarget = nil
        applyBend(0)
        output?.controller(123, 0)
    }

    func shiftOctave(_ delta: Int) {
        let limit = settings.octaveRange
        let new = max(-limit, min(limit, octaveShift + delta))
        if new != octaveShift { octaveShift = new; changed(.octave) }
    }

    func changeVelocity(_ delta: Int) {
        if velocityLocked { return }
        velocity = max(1, min(127, velocity + delta))
    }

    func setTranspose(_ t: Int) {
        let v = max(-12, min(12, t))
        if v == settings.transpose { return }
        releaseAllSounding()
        settings.transpose = v
    }

    func setScale(_ id: String) {
        releaseAllSounding()
        settings.scaleID = id
    }

    func setPedalLocked(_ on: Bool) { pedal.setLocked(on) }

    // MARK: Pitch bend

    private func applyRawBend(_ raw: Int) {
        let r = max(0, min(16383, raw))
        if r == lastRawBend { return }
        lastRawBend = r
        bendValue = Bend.value(r)
        output?.pitchBend(r)
        changed(.bend)
    }

    private func applyBend(_ v: Double) { applyRawBend(Bend.raw(v)) }

    func setBend(_ v: Double) {
        bendTarget = nil
        applyBend(v)
    }

    func setBendTarget(_ t: Double) {
        bendTarget = t
        if bendTimer == nil {
            let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.stepBend() }
            RunLoop.main.add(timer, forMode: .common)
            bendTimer = timer
        }
    }

    private func stepBend() {
        guard let target = bendTarget else {
            bendTimer?.invalidate(); bendTimer = nil
            return
        }
        let step = target == 0 ? max(0.35, settings.bendSpeed * 3.0) : settings.bendSpeed
        if abs(target - bendValue) <= step {
            bendTarget = nil
            applyBend(target)
            bendTimer?.invalidate(); bendTimer = nil
        } else {
            applyBend(bendValue + (target > bendValue ? step : -step))
        }
    }

    // MARK: Computer keyboard (scan codes; fed by the window's message loop)

    // Returns true when the key belongs to the piano (the message is then swallowed).
    func handleKey(scanCode code: UInt32, down: Bool, isRepeat: Bool) -> Bool {
        guard KeyInputPolicy.isActiveKey(code, sustainKey: settings.sustainKey) else { return false }
        if down {
            if isRepeat || downKeys.contains(code) {
                if code == KeyMap.velocityDown { changeVelocity(-settings.velocityStep) }
                if code == KeyMap.velocityUp { changeVelocity(settings.velocityStep) }
                return true
            }
            keyDown(code)
        } else {
            keyUp(code)
        }
        return true
    }

    private func keyDown(_ code: UInt32) {
        downKeys.insert(code)
        if KeyMap.notes[code] != nil {
            guard let offset = KeyMap.offset(for: code, scale: scale) else { return }
            let note = baseNote + offset
            if note < 0 || note > 127 { return }
            heldKeys[code] = note
            noteOn(note)
            return
        }
        switch code {
        case KeyMap.octaveDown: shiftOctave(-1)
        case KeyMap.octaveUp: shiftOctave(1)
        case KeyMap.velocityDown: changeVelocity(-settings.velocityStep)
        case KeyMap.velocityUp: changeVelocity(settings.velocityStep)
        case KeyMap.bendDown: setBendTarget(-1)
        case KeyMap.bendUp: setBendTarget(1)
        case KeyMap.space, KeyMap.tab: pedal.setSpace(true)
        default: break
        }
    }

    private func keyUp(_ code: UInt32) {
        guard downKeys.remove(code) != nil else { return }
        if let note = heldKeys.removeValue(forKey: code) {
            noteOff(note)
            return
        }
        switch code {
        case KeyMap.space, KeyMap.tab: pedal.setSpace(false)
        case KeyMap.bendDown, KeyMap.bendUp: setBendTarget(0)
        default: break
        }
    }

    // The window lost the keyboard: release every computer key that is down.
    func releaseComputerKeys() {
        for code in Array(downKeys) { keyUp(code) }
        downKeys.removeAll()
    }

    // MARK: MIDI

    func connectMIDI() {
        midiDevices = MIDIInput.devices().map { $0.name }
        midiSources = midi.connect(disabled: settings.midiDisabled)
        changed(.midi)
    }

    private func handleMIDI(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        if settings.midiChannel != 0 && Int(status & 0x0F) != settings.midiChannel - 1 { return }
        if (status & 0xF0) == 0xC0 && settings.ignoreProgramChange { return }
        switch status & 0xF0 {
        case 0x90:
            if d2 > 0 { noteOn(Int(d1), velocity: Int(d2)) } else { noteOff(Int(d1)) }
        case 0x80:
            noteOff(Int(d1))
        case 0xE0:
            bendTarget = nil
            applyRawBend(Int(d1) | (Int(d2) << 7))
        case 0xB0:
            if d1 == 64 {
                pedal.midi = d2 >= 64
            } else if d1 == 123 || d1 == 120 {
                panic()
            } else {
                output?.controller(d1, d2)
            }
        case 0xC0:
            selectProgramNumber(Int(d1))
        default:
            break
        }
    }

    func shutdown() {
        midiPoll?.invalidate()
        midi.closeAll()
        output?.close()
    }
}
