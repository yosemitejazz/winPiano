import Foundation
import UWP
import WinAppSDK
import WinSDK
import WinUI
import WindowsFoundation
import WinPianoCore

// About winPiano: name, version, where it comes from.
final class AboutWindow {
    private var window: Window?

    func open() {
        if let window { try? window.activate(); return }
        let w = Window()
        w.title = "About winPiano"
        w.systemBackdrop = MicaBackdrop()

        let name = label("winPiano", size: 28, weight: Weight.bold)
        name.fontFamily = FontFamily("Segoe UI Variable Display")
        let version = label("Version " + WinPianoCore.version)
        let port = caption("A Windows port of macPiano, which was made by Leaf Company.")
        let claude = caption("Made using Claude")
        let links = stack(true, spacing: 0, [
            link("winPiano on GitHub", "https://github.com/yosemitejazz/winPiano"),
            link("macPiano on GitHub", "https://github.com/yosemitejazz/macPiano"),
            link("Support me on Ko-fi", "https://ko-fi.com/yosemitejazz"),
        ])
        let notice = caption("Sound: GeneralUser GS by S. Christian Collins, played with FluidSynth (LGPL 2.1).")
        let content = stack(true, spacing: 10, [name, version, port, claude, links, notice])
        for e in [name, version, port, claude, links, notice] as [FrameworkElement] { e.horizontalAlignment = .center }
        for t in [port, claude, notice] { t.textWrapping = .wrap; t.textAlignment = .center }
        content.margin = inset(24, 48, 24, 24)
        w.content = content
        Theme.shared.register(root: content)
        w.closed.addHandler { [weak self] _, _ in self?.window = nil }
        window = w
        if let hwnd = HWND(bitPattern: UInt(w.appWindow.id.value)) {
            let scale = Double(GetDpiForWindow(hwnd)) / 96.0
            try? w.appWindow.resize(UWP.SizeInt32(width: Int32(380 * scale), height: Int32(400 * scale)))
            if let p = w.appWindow.presenter as? OverlappedPresenter {
                p.isResizable = false
                p.isMaximizable = false
                p.isMinimizable = false
            }
        }
        AppIcon.apply(w)
        try? w.activate()
    }

    private func link(_ text: String, _ url: String) -> HyperlinkButton {
        let b = HyperlinkButton()
        b.content = text
        b.navigateUri = try? Uri(url)
        b.horizontalAlignment = .center
        return b
    }
}
