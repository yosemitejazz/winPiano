import Foundation
import WinSDK
import WinPianoCore

// Where the notes go: the built-in Microsoft GS Wavetable Synth (WinMM MIDI out) or FluidSynth with a soundfont.
protocol SoundOutput: AnyObject {
    func send(_ status: UInt8, _ d1: UInt8, _ d2: UInt8)
    func selectPreset(_ p: Preset) -> Bool
    func close()
}

extension SoundOutput {
    func noteOn(_ note: Int, _ velocity: Int) { send(0x90, UInt8(note), UInt8(velocity)) }
    func noteOff(_ note: Int) { send(0x80, UInt8(note), 0) }
    func controller(_ c: UInt8, _ v: UInt8) { send(0xB0, c, v) }
    func pitchBend(_ raw: Int) { send(0xE0, UInt8(raw & 0x7F), UInt8((raw >> 7) & 0x7F)) }

    // RPN 0 bend range, RPN 1 fine tuning and RPN 2 coarse tuning, then RPN null.
    func sendSetup(bendRange: Int, a4: Double) {
        controller(101, 0); controller(100, 0); controller(6, UInt8(bendRange)); controller(38, 0)
        let t = Tuning.coarseFine(a4: a4)
        let fine = Tuning.fineRaw(cents: t.cents)
        controller(101, 0); controller(100, 1); controller(6, UInt8(fine >> 7)); controller(38, UInt8(fine & 0x7F))
        controller(101, 0); controller(100, 2); controller(6, UInt8(64 + t.semitones)); controller(38, 0)
        controller(101, 127); controller(100, 127)
    }
}

// MARK: - Microsoft GS Wavetable Synth

final class WinMMSynth: SoundOutput {
    private var handle: HMIDIOUT?

    static func deviceNames() -> [String] {
        var names: [String] = []
        for i in 0..<midiOutGetNumDevs() {
            var caps = MIDIOUTCAPSW()
            if midiOutGetDevCapsW(UINT_PTR(i), &caps, UINT(MemoryLayout<MIDIOUTCAPSW>.size)) == MMSYSERR_NOERROR {
                names.append(withUnsafeBytes(of: caps.szPname) { String(decodingCString: $0.bindMemory(to: UInt16.self).baseAddress!, as: UTF16.self) })
            }
        }
        return names
    }

    init?() {
        // Prefer the GS Wavetable Synth; fall back to the MIDI mapper.
        let names = WinMMSynth.deviceNames()
        let id = names.firstIndex { $0.localizedCaseInsensitiveContains("GS Wavetable") }.map { UINT(truncatingIfNeeded: $0) } ?? UINT(bitPattern: -1)  // MIDI_MAPPER
        var h: HMIDIOUT?
        guard midiOutOpen(&h, id, 0, 0, DWORD(CALLBACK_NULL)) == MMSYSERR_NOERROR else { return nil }
        handle = h
    }

    func send(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        guard let handle else { return }
        midiOutShortMsg(handle, DWORD(status) | (DWORD(d1) << 8) | (DWORD(d2) << 16))
    }

    func selectPreset(_ p: Preset) -> Bool {
        controller(0, 0); controller(32, 0)
        send(0xC0, UInt8(p.program & 0x7F), 0)
        return true
    }

    func close() {
        if let handle {
            midiOutReset(handle)
            midiOutClose(handle)
        }
        handle = nil
    }
}

// MARK: - FluidSynth (loaded at run time from libfluidsynth-3.dll next to the .exe)

final class FluidSynth: SoundOutput {
    private typealias NewSettings = @convention(c) () -> OpaquePointer?
    private typealias SetStr = @convention(c) (OpaquePointer?, UnsafePointer<CChar>, UnsafePointer<CChar>) -> Int32
    private typealias SetNum = @convention(c) (OpaquePointer?, UnsafePointer<CChar>, Double) -> Int32
    private typealias SetInt = @convention(c) (OpaquePointer?, UnsafePointer<CChar>, Int32) -> Int32
    private typealias NewSynth = @convention(c) (OpaquePointer?) -> OpaquePointer?
    private typealias NewDriver = @convention(c) (OpaquePointer?, OpaquePointer?) -> OpaquePointer?
    private typealias Delete = @convention(c) (OpaquePointer?) -> Void
    private typealias SfLoad = @convention(c) (OpaquePointer?, UnsafePointer<CChar>, Int32) -> Int32
    private typealias Two = @convention(c) (OpaquePointer?, Int32, Int32) -> Int32
    private typealias Three = @convention(c) (OpaquePointer?, Int32, Int32, Int32) -> Int32
    private typealias ProgramSelect = @convention(c) (OpaquePointer?, Int32, Int32, Int32, Int32) -> Int32
    private typealias OptionCallback = @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, UnsafePointer<CChar>?) -> Void
    private typealias ForEachOption = @convention(c) (OpaquePointer?, UnsafePointer<CChar>, UnsafeMutableRawPointer?, OptionCallback) -> Void

    private static let library: HMODULE? = {
        let dir = AppPaths.exeDirectory
        // Make the DLL's own dependencies (SDL3, sndfile, ...) resolve from the same folder.
        _ = dir.withCString(encodedAs: UTF16.self) { SetDllDirectoryW($0) }
        return (dir + "\\libfluidsynth-3.dll").withCString(encodedAs: UTF16.self) { LoadLibraryW($0) }
    }()

    static var isAvailable: Bool { library != nil }

    private static func fn<T>(_ name: String, _ type: T.Type) -> T? {
        guard let library, let p = GetProcAddress(library, name) else { return nil }
        return unsafeBitCast(p, to: type)
    }

    // Audio output devices WASAPI offers, by name ("default" first).
    static func outputDevices() -> [String] {
        guard let newSettings = fn("new_fluid_settings", NewSettings.self),
              let forEach = fn("fluid_settings_foreach_option", ForEachOption.self),
              let delete = fn("delete_fluid_settings", Delete.self),
              let settings = newSettings() else { return [] }
        defer { delete(settings) }
        final class Box { var names: [String] = [] }
        let box = Box()
        let ptr = Unmanaged.passUnretained(box).toOpaque()
        forEach(settings, "audio.wasapi.device", ptr) { data, _, option in
            guard let data, let option else { return }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().names.append(String(cString: option))
        }
        return box.names.filter { $0.lowercased() != "default" }
    }

    private var settings: OpaquePointer?
    private var synth: OpaquePointer?
    private var driver: OpaquePointer?
    private var sfid: Int32 = -1
    private let noteOn: Three, noteOff: Two, cc: Three, bend: Two, programSelect: ProgramSelect

    init?(soundFont path: String, device: String) {
        guard let newSettings = FluidSynth.fn("new_fluid_settings", NewSettings.self),
              let setStr = FluidSynth.fn("fluid_settings_setstr", SetStr.self),
              let setNum = FluidSynth.fn("fluid_settings_setnum", SetNum.self),
              let setInt = FluidSynth.fn("fluid_settings_setint", SetInt.self),
              let newSynth = FluidSynth.fn("new_fluid_synth", NewSynth.self),
              let newDriver = FluidSynth.fn("new_fluid_audio_driver", NewDriver.self),
              let sfload = FluidSynth.fn("fluid_synth_sfload", SfLoad.self),
              let noteOn = FluidSynth.fn("fluid_synth_noteon", Three.self),
              let noteOff = FluidSynth.fn("fluid_synth_noteoff", Two.self),
              let cc = FluidSynth.fn("fluid_synth_cc", Three.self),
              let bend = FluidSynth.fn("fluid_synth_pitch_bend", Two.self),
              let programSelect = FluidSynth.fn("fluid_synth_program_select", ProgramSelect.self)
        else { return nil }
        self.noteOn = noteOn; self.noteOff = noteOff; self.cc = cc; self.bend = bend; self.programSelect = programSelect
        settings = newSettings()
        _ = setStr(settings, "audio.driver", "wasapi")
        if !device.isEmpty { _ = setStr(settings, "audio.wasapi.device", device) }
        _ = setNum(settings, "synth.gain", 0.5)
        // Low latency: 2 periods of 256 frames is about 11 ms at 48 kHz (FluidSynth defaults to many more on Windows).
        _ = setInt(settings, "audio.period-size", 256)
        _ = setInt(settings, "audio.periods", 2)
        synth = newSynth(settings)
        sfid = path.withCString { sfload(synth, $0, 1) }
        if sfid < 0 { close(); return nil }
        driver = newDriver(settings, synth)
        if driver == nil { close(); return nil }
    }

    func send(_ status: UInt8, _ d1: UInt8, _ d2: UInt8) {
        guard synth != nil else { return }
        switch status & 0xF0 {
        case 0x90: _ = noteOn(synth, 0, Int32(d1), Int32(d2))
        case 0x80: _ = noteOff(synth, 0, Int32(d1))
        case 0xB0: _ = cc(synth, 0, Int32(d1), Int32(d2))
        case 0xE0: _ = bend(synth, 0, Int32(d1) | (Int32(d2) << 7))
        default: break
        }
    }

    func selectPreset(_ p: Preset) -> Bool {
        guard synth != nil else { return false }
        return programSelect(synth, 0, sfid, Int32(SoundFontBank.number(msb: p.msb)), Int32(p.program)) == 0
    }

    func close() {
        if let d = driver, let del = FluidSynth.fn("delete_fluid_audio_driver", Delete.self) { del(d) }
        if let s = synth, let del = FluidSynth.fn("delete_fluid_synth", Delete.self) { del(s) }
        if let s = settings, let del = FluidSynth.fn("delete_fluid_settings", Delete.self) { del(s) }
        driver = nil; synth = nil; settings = nil
    }
}

enum AppPaths {
    static let exeDirectory: String = {
        var buffer = [WCHAR](repeating: 0, count: 4096)
        let n = Int(GetModuleFileNameW(nil, &buffer, DWORD(buffer.count)))
        let exe = String(decoding: buffer[0..<n], as: UTF16.self)
        guard let slash = exe.lastIndex(of: "\\") else { return "." }
        return String(exe[..<slash])
    }()
}
