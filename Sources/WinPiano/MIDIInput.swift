import Foundation
import WinSDK

// MIDI keyboards through WinMM. Messages arrive on a driver thread and are handed to the main queue.
final class MIDIInput {
    struct Device: Equatable { let index: UINT; let name: String }

    var onMessage: ((UInt8, UInt8, UInt8) -> Void)?
    private var open: [(name: String, handle: HMIDIIN)] = []
    private var queue: DispatchQueue = .main

    static func devices() -> [Device] {
        var out: [Device] = []
        for i in 0..<midiInGetNumDevs() {
            var caps = MIDIINCAPSW()
            if midiInGetDevCapsW(UINT_PTR(i), &caps, UINT(MemoryLayout<MIDIINCAPSW>.size)) == MMSYSERR_NOERROR {
                let name = withUnsafeBytes(of: caps.szPname) { String(decodingCString: $0.bindMemory(to: UInt16.self).baseAddress!, as: UTF16.self) }
                out.append(Device(index: i, name: name))
            }
        }
        return out
    }

    private static let callback: @convention(c) (HMIDIIN?, UINT, DWORD_PTR, DWORD_PTR, DWORD_PTR) -> Void = { _, msg, instance, p1, _ in
        guard msg == UINT(MIM_DATA), instance != 0 else { return }
        let me = Unmanaged<MIDIInput>.fromOpaque(UnsafeRawPointer(bitPattern: UInt(instance))!).takeUnretainedValue()
        let status = UInt8(p1 & 0xFF)
        guard status >= 0x80 && status < 0xF0 else { return }
        // Posted to the piano window so it is handled right away, in order, even during a window drag or a menu.
        if let target = MIDIInput.target {
            PostMessageW(target, MIDIInput.message, WPARAM(p1 & 0xFFFFFF), 0)
        } else {
            DispatchQueue.main.async { MIDIInput.deliver(WPARAM(p1 & 0xFFFFFF)) }
        }
    }

    // The window that receives MIDI messages (see SystemMenu's window procedure).
    static var target: HWND?
    static let message = UINT(WM_APP) + 1
    private static weak var current: MIDIInput?

    static func deliver(_ packed: WPARAM) {
        let status = UInt8(packed & 0xFF), d1 = UInt8((packed >> 8) & 0x7F), d2 = UInt8((packed >> 16) & 0x7F)
        current?.onMessage?(status, d1, d2)
    }

    // (Re)opens every device whose name is not in `disabled`. Returns the names of the open devices.
    @discardableResult
    func connect(disabled: [String]) -> [String] {
        closeAll()
        MIDIInput.current = self
        let instance = DWORD_PTR(UInt(bitPattern: Unmanaged.passUnretained(self).toOpaque()))
        let cb = unsafeBitCast(MIDIInput.callback, to: DWORD_PTR.self)
        for d in MIDIInput.devices() where !disabled.contains(d.name) {
            var h: HMIDIIN?
            if midiInOpen(&h, d.index, cb, instance, DWORD(CALLBACK_FUNCTION)) == MMSYSERR_NOERROR, let h {
                midiInStart(h)
                open.append((d.name, h))
            }
        }
        return open.map { $0.name }
    }

    func closeAll() {
        for d in open {
            midiInStop(d.handle)
            midiInReset(d.handle)
            midiInClose(d.handle)
        }
        open.removeAll()
    }

    deinit { closeAll() }
}
