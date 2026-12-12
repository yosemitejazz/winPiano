import Foundation
import UWP
import WinAppSDK
import WinSDK
import WindowsFoundation
import WinUI
import WinPianoCore

@main
public class WinPianoApp: SwiftApplication {
    static var shared: WinPianoApp!
    private var piano: PianoEngine!
    private var mainWindow: MainWindow!
    private var settingsWindow: SettingsWindow!

    public required init() {
        super.init()
        WinPianoApp.shared = self
    }

    override public func onLaunched(_ args: WinUI.LaunchActivatedEventArgs) {
        piano = PianoEngine()
        Theme.shared.appearance = piano.settings.appearance
        settingsWindow = SettingsWindow(piano: piano)
        mainWindow = MainWindow(piano: piano)
        mainWindow.window.activated.addHandler { [weak self] _, args in
            guard let self, let args, args.windowActivationState == .deactivated else { return }
            self.piano.releaseComputerKeys()
            // Switching to another app must not keep notes hanging (the pedal lock stays).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                var pid: DWORD = 0
                GetWindowThreadProcessId(GetForegroundWindow(), &pid)
                if pid != GetCurrentProcessId() { self.piano.panic(keepLock: true) }
            }
        }
        mainWindow.window.closed.addHandler { [weak self] _, _ in
            self?.piano.shutdown()
            try? Application.current?.exit()
        }
        mainWindow.sizeToContent()
        try? mainWindow.window.activate()
        if let hwnd = mainWindow.hwnd { SystemMenu.install(hwnd); AppIcon.apply(hwnd); MIDIInput.target = hwnd }
        KeyRouter.mainWindow = mainWindow.hwnd
        KeyRouter.piano = piano
    }

    func openSettings() { settingsWindow.open() }
    func openAbout() { settingsWindow.open(tab: SettingsWindow.aboutTab) }
    func resetInput() { piano.panic() }

    // The default WinUI run loop, with the piano's computer keys taken out before XAML sees them
    // (like macPiano's local key monitor), so focused buttons and sliders never react to them.
    override public class var runLoop: SwiftApplication.RunLoop { { _ in KeyRouter.run() } }
}

// MARK: - Computer keyboard

enum KeyRouter {
    static var mainWindow: HWND?
    static weak var piano: PianoEngine?

    private typealias PreTranslate = @convention(c) (UnsafePointer<MSG>?) -> Bool
    private static let contentPreTranslateMessage: PreTranslate? = {
        guard let dll = LoadLibraryA("Microsoft.UI.Windowing.Core.dll"), let p = GetProcAddress(dll, "ContentPreTranslateMessage") else { return nil }
        return unsafeBitCast(p, to: PreTranslate.self)
    }()

    static func run() -> Int32 {
        var msg = MSG()
        while true {
            while PeekMessageW(&msg, nil, 0, 0, UINT(PM_REMOVE)) {
                if msg.message == UINT(WM_QUIT) { return Int32(msg.wParam) }
                if filter(&msg) { continue }
                if !(contentPreTranslateMessage?(&msg) ?? false) {
                    TranslateMessage(&msg)
                    DispatchMessageW(&msg)
                }
            }
            var time: Date? = nil
            repeat {
                time = Foundation.RunLoop.main.limitDate(forMode: .default)
            } while time != nil && time!.timeIntervalSinceNow <= 0
            let wait = time.map { DWORD(max(0, min(16, $0.timeIntervalSinceNow * 1000))) } ?? 16   // wake often enough for main-queue work, which posts no window message
            _ = MsgWaitForMultipleObjects(0, nil, false, wait, DWORD(QS_ALLINPUT))
        }
    }

    private static func down(_ vk: Int32) -> Bool { GetKeyState(vk) < 0 }

    // Returns true when the message was used and must not reach the window.
    private static func filter(_ msg: inout MSG) -> Bool {
        let m = msg.message
        guard m == UINT(WM_KEYDOWN) || m == UINT(WM_KEYUP) || m == UINT(WM_SYSKEYDOWN) || m == UINT(WM_SYSKEYUP),
              let mainWindow, let piano, let hwnd = msg.hwnd, GetAncestor(hwnd, UINT(GA_ROOT)) == mainWindow else { return false }
        let lp = UInt64(bitPattern: Int64(msg.lParam))
        let scan = UInt32((lp >> 16) & 0xFF)
        let extended = (lp >> 24) & 1 == 1
        let isDown = m == UINT(WM_KEYDOWN) || m == UINT(WM_SYSKEYDOWN)
        let isRepeat = (lp >> 30) & 1 == 1
        let ctrl = down(VK_CONTROL), alt = down(VK_MENU), win = down(VK_LWIN) || down(VK_RWIN)

        // Ctrl+, Settings and Ctrl+. Reset Input (macPiano's Command-, and Command-.).
        if isDown && ctrl && !alt {
            if scan == 0x33 { if !isRepeat { WinPianoApp.shared.openSettings() }; return true }
            if scan == 0x34 { if !isRepeat { WinPianoApp.shared.resetInput() }; return true }
        }
        if extended || piano.keysBlocked { return false }
        // Key releases always go to the piano so nothing sticks; presses only without Ctrl / Alt / Windows.
        if !isDown { return piano.handleKey(scanCode: scan, down: false, isRepeat: false) }
        if ctrl || alt || win { return false }
        if piano.handleKey(scanCode: scan, down: true, isRepeat: isRepeat) { return true }
        // Other typing keys are swallowed so they don't type into whatever control has focus (like macPiano).
        let typing: [ClosedRange<UInt32>] = [0x02...0x0D, 0x10...0x1B, 0x1E...0x29, 0x2B...0x35]
        return typing.contains { $0.contains(scan) }
    }
}

// MARK: - Window menu (right-click the title bar or Alt+Space): About, Settings, Reset Input

enum SystemMenu {
    static let about: UINT_PTR = 0x1010
    static let settings: UINT_PTR = 0x1020
    static let reset: UINT_PTR = 0x1030
    // The main window's fixed outer height (0 = not set yet); only its width can be dragged.
    static var lockedHeight: Int32 = 0

    private static let proc: SUBCLASSPROC = { hwnd, msg, wParam, lParam, _, _ in
        if msg == MIDIInput.message { MIDIInput.deliver(wParam); return 0 }
        if msg == UINT(WM_SYSCOMMAND) {
            switch UINT_PTR(wParam) & 0xFFF0 {
            case about: WinPianoApp.shared.openAbout(); return 0
            case settings: WinPianoApp.shared.openSettings(); return 0
            case reset: WinPianoApp.shared.resetInput(); return 0
            default: break
            }
        }
        if lockedHeight > 0, msg == UINT(WM_NCHITTEST) {
            // Top and bottom edges don't resize; corners resize the width only.
            let hit = DefSubclassProc(hwnd, msg, wParam, lParam)
            switch Int32(hit) {
            case HTTOP, HTBOTTOM: return LRESULT(HTBORDER)
            case HTTOPLEFT, HTBOTTOMLEFT: return LRESULT(HTLEFT)
            case HTTOPRIGHT, HTBOTTOMRIGHT: return LRESULT(HTRIGHT)
            default: return hit
            }
        }
        if lockedHeight > 0, msg == UINT(WM_GETMINMAXINFO), let info = UnsafeMutablePointer<MINMAXINFO>(bitPattern: UInt(bitPattern: Int(lParam))) {
            let result = DefSubclassProc(hwnd, msg, wParam, lParam)
            info.pointee.ptMinTrackSize.y = LONG(lockedHeight)
            info.pointee.ptMaxTrackSize.y = LONG(lockedHeight)
            return result
        }
        return DefSubclassProc(hwnd, msg, wParam, lParam)
    }

    static func install(_ hwnd: HWND) {
        guard let menu = GetSystemMenu(hwnd, false) else { return }
        func add(_ id: UINT_PTR, _ text: String) {
            _ = text.withCString(encodedAs: UTF16.self) { AppendMenuW(menu, UINT(MF_STRING), id, $0) }
        }
        AppendMenuW(menu, UINT(MF_SEPARATOR), 0, nil)
        add(about, "About winPiano")
        add(settings, "Settings...\tCtrl+,")
        add(reset, "Reset Input\tCtrl+.")
        SetWindowSubclass(hwnd, proc, 1, 0)
    }
}

// The icon linked into winPiano.exe (resource 1), for the title bar and taskbar.
enum AppIcon {
    static func apply(_ hwnd: HWND?) {
        guard let hwnd, let module = GetModuleHandleW(nil) else { return }
        let id = UnsafePointer<WCHAR>(bitPattern: 1)
        for (which, size) in [(ICON_BIG, GetSystemMetrics(SM_CXICON)), (ICON_SMALL, GetSystemMetrics(SM_CXSMICON))] {
            if let icon = LoadImageW(module, id, UINT(IMAGE_ICON), size, size, 0) {
                _ = SendMessageW(hwnd, UINT(WM_SETICON), WPARAM(which), LPARAM(Int(bitPattern: UInt(bitPattern: icon))))
            }
        }
    }
    static func apply(_ window: Window) { apply(HWND(bitPattern: UInt(window.appWindow.id.value))) }
}
