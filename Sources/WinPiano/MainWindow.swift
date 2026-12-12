import Foundation
import UWP
import WinAppSDK
import WinSDK
import WinUI
import WindowsFoundation
import WinPianoCore

// The piano window, laid out like macPiano: header row, controls row, error banner, keyboard, MIDI footer.
final class MainWindow {
    let window = Window()
    private let piano: PianoEngine
    private let root = Grid()
    private let keyboard: KeyboardView
    private let instruments: InstrumentPicker
    private let scales: ScalePicker

    // Controls that change
    private let fontBox = ComboBox()
    private var fontIDs: [String] = []
    private var updatingFonts = false
    private let stepperText = TextBlock()
    private let octaveText = TextBlock()
    private let pedalButton = ToggleButton()
    private let velocityCaption = caption("")
    private let velocitySlider = Slider()
    private let volumeSlider = Slider()
    private let bendSlider = Slider()
    private var settingSliders = false
    private var bendWatch: Timer?
    private let chordText = TextBlock()
    private let chordBox = Border()
    private let banner = InfoBar()
    private let chooseAnother = Button()
    private let footer = caption("")
    private let logoPath = Logo.make(height: 20)
    private let logoText = TextBlock()
    private var logo: FrameworkElement { logoPath ?? logoText }

    var hwnd: HWND? { HWND(bitPattern: UInt(window.appWindow.id.value)) }

    init(piano: PianoEngine) {
        self.piano = piano
        keyboard = KeyboardView(piano: piano)
        instruments = InstrumentPicker(piano: piano)
        scales = ScalePicker(piano: piano)

        window.title = "winPiano"
        window.extendsContentIntoTitleBar = true
        window.systemBackdrop = MicaBackdrop()

        // Row 0: the title bar (drag area; the caption buttons sit on the right). Row 1: the piano.
        let r0 = RowDefinition(); r0.height = GridLength(value: 32, gridUnitType: .pixel)
        let r1 = RowDefinition(); r1.height = GridLength(value: 1, gridUnitType: .star)
        root.rowDefinitions.append(r0); root.rowDefinitions.append(r1)
        let titleBar = Grid()
        titleBar.background = brush(rgb(0, 0, 0, 0))
        try? Grid.setRow(titleBar, 0)
        root.children.append(titleBar)

        // The keyboard keeps its height; the window is only resizable horizontally, and its height follows the
        // content (it grows when the error banner or the MIDI footer shows). Same 18 px gap left, right and bottom.
        let content = stack(true, spacing: 14, [header(), controlsRow(), bannerView(), keyboard.view, footer])
        content.margin = inset(18, 2, 18, 18)
        content.verticalAlignment = .top
        content.sizeChanged.addHandler { [weak self] _, _ in self?.fitHeight() }
        self.content = content
        try? Grid.setRow(content, 1)
        root.children.append(content)

        window.content = root
        try? window.setTitleBar(titleBar)
        Theme.shared.register(root: root)
        Theme.shared.onChange { [weak self] in self?.recolor() }
        recolor()

        piano.observe { [weak self] c in self?.update(c) }
        for c in [Change.sound, .octave, .levels, .bend, .pedal, .notes, .status, .midi, .settings] { update(c) }
    }

    // MARK: Layout

    private func header() -> FrameworkElement {
        // The wordmark; plain text only if the path data could not be parsed.
        logoText.text = "winPiano"
        logoText.fontSize = 22
        logoText.fontWeight = Weight.bold
        logoText.fontFamily = FontFamily("Segoe UI Variable Display")
        logo.verticalAlignment = .center
        setName(logo, "winPiano")

        let down = button(glyph(0xE70D, size: 11)) { [unowned self] in self.piano.setTranspose(self.piano.settings.transpose - 1) }
        setName(down, "Down one semitone")
        let up = button(glyph(0xE70E, size: 11)) { [unowned self] in self.piano.setTranspose(self.piano.settings.transpose + 1) }
        setName(up, "Up one semitone")
        stepperText.width = 72
        stepperText.textAlignment = .center
        stepperText.verticalAlignment = .center
        let stepper = stack(false, spacing: 6, [down, stepperText, up])

        fontBox.width = 270
        fontBox.selectionChanged.addHandler { [weak self] _, _ in
            guard let self, !self.updatingFonts else { return }
            let i = Int(self.fontBox.selectedIndex)
            if i >= 0 && i < self.fontIDs.count { self.piano.openRecent(self.fontIDs[i]) }
        }
        setName(fontBox, "Soundfont")
        let load = button("Load...") { [unowned self] in self.chooseSoundFont() }

        let gear = button(glyph(0xE713, size: 16)) { WinPianoApp.shared.openSettings() }
        setName(gear, "Settings")
        setTip(gear, "Settings (Ctrl+,)")

        let g = grid(columns: [nil, -1, nil, nil, nil, nil, nil, nil], spacing: 10)
        g.height = 32
        place(logo, in: g, column: 0)
        place(scales.picker.button, in: g, column: 2)
        place(stepper, in: g, column: 3)
        place(fontBox, in: g, column: 4)
        place(load, in: g, column: 5)
        place(instruments.picker.button, in: g, column: 6)
        place(gear, in: g, column: 7)
        for e in [scales.picker.button, stepper, fontBox, load, instruments.picker.button, gear] as [FrameworkElement] { e.verticalAlignment = .center }
        return g
    }

    private func controlsRow() -> FrameworkElement {
        // Octave (Z / X): - C3 to F4 +
        let minus = button("-") { [unowned self] in self.piano.shiftOctave(-1) }
        setName(minus, "Octave down")
        let plus = button("+") { [unowned self] in self.piano.shiftOctave(1) }
        setName(plus, "Octave up")
        for b in [minus, plus] { b.width = 32 }
        octaveText.minWidth = 80
        octaveText.textAlignment = .center
        octaveText.verticalAlignment = .center
        let octave = captioned(caption("Octave (Z / X)"), stack(false, spacing: 8, [minus, octaveText, plus]))

        // Pedal (Space): the Sustain lock. Space / Tab hold it down while pressed.
        pedalButton.content = "Sustain"
        pedalButton.minWidth = 100
        pedalButton.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.piano.setPedalLocked(self.pedalButton.isChecked ?? false)
        }
        setName(pedalButton, "Sustain pedal lock")
        let pedal = captioned(caption("Pedal (Space)"), pedalButton)

        velocitySlider.minimum = 1; velocitySlider.maximum = 127; velocitySlider.stepFrequency = 1
        velocitySlider.valueChanged.addHandler { [weak self] _, args in
            guard let self, !self.settingSliders, let args else { return }
            self.piano.velocity = Int(args.newValue.rounded())
        }
        setName(velocitySlider, "Velocity")
        let velocity = captioned(velocityCaption, velocitySlider)

        volumeSlider.minimum = 0; volumeSlider.maximum = 100; volumeSlider.stepFrequency = 1
        volumeSlider.valueChanged.addHandler { [weak self] _, args in
            guard let self, !self.settingSliders, let args else { return }
            self.piano.setVolume(args.newValue / 100)
        }
        setName(volumeSlider, "Volume")
        let volume = captioned(caption("Volume"), volumeSlider)

        // Pitch bend springs back to the middle when you let go.
        bendSlider.minimum = -1; bendSlider.maximum = 1; bendSlider.stepFrequency = 0.01
        bendSlider.isThumbToolTipEnabled = false
        bendSlider.valueChanged.addHandler { [weak self] _, args in
            guard let self, !self.settingSliders, let args else { return }
            self.piano.setBend(args.newValue)
            self.watchBendRelease()
        }
        setName(bendSlider, "Pitch bend")
        let bend = captioned(caption("Pitch bend (1 / 2)"), bendSlider)

        // Chord
        chordText.fontSize = 26
        chordText.fontWeight = Weight.semibold
        chordText.fontFamily = FontFamily("Segoe UI Variable Display")
        chordText.textAlignment = .center
        chordText.textTrimming = .characterEllipsis
        let chordCaption = caption("Chord")
        chordCaption.fontSize = 10
        chordCaption.fontWeight = Weight.semibold
        chordCaption.horizontalAlignment = .center
        let chordStack = stack(true, spacing: 2, [chordText, chordCaption])
        chordBox.child = chordStack
        chordBox.cornerRadius = corners(10, 10, 10, 10)
        chordBox.padding = inset(14, 8, 14, 8)
        chordBox.width = 198
        chordBox.verticalAlignment = .center
        setName(chordBox, "Chord")

        let g = grid(columns: [nil, nil, -1.0, -0.85, -1.45, -0.6, nil], spacing: 24)
        g.columnDefinitions[2]?.minWidth = 90; g.columnDefinitions[2]?.maxWidth = 180
        g.columnDefinitions[3]?.minWidth = 80; g.columnDefinitions[3]?.maxWidth = 150
        g.columnDefinitions[4]?.minWidth = 130; g.columnDefinitions[4]?.maxWidth = 240
        g.columnDefinitions[5]?.minWidth = 0
        place(octave, in: g, column: 0)
        place(pedal, in: g, column: 1)
        place(velocity, in: g, column: 2)
        place(volume, in: g, column: 3)
        place(bend, in: g, column: 4)
        place(chordBox, in: g, column: 6)
        return g
    }

    private func bannerView() -> FrameworkElement {
        banner.severity = .warning
        banner.isOpen = false
        banner.isClosable = true
        chooseAnother.content = "Choose Another..."
        chooseAnother.click.addHandler { [weak self] _, _ in self?.chooseSoundFont() }
        banner.closed.addHandler { [weak self] _, _ in self?.piano.dismissStatus() }
        return banner
    }

    // The bend slider has no "let go" event that reaches us; watch the mouse button while it is being dragged.
    private func watchBendRelease() {
        guard bendWatch == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if GetAsyncKeyState(Int32(VK_LBUTTON)) >= 0 {
                timer.invalidate()
                self.bendWatch = nil
                self.piano.setBendTarget(0)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        bendWatch = t
    }

    // MARK: Updates

    private func update(_ c: Change) {
        settingSliders = true
        defer { settingSliders = false }
        switch c {
        case .sound, .presets:
            updatingFonts = true
            fontBox.items.clear()
            fontIDs = [PianoEngine.builtInID]
            fontBox.items.append(PianoEngine.builtInName)
            for e in piano.recentEntries {
                fontIDs.append(e.id)
                fontBox.items.append(e.name)
            }
            fontBox.selectedIndex = Int32(fontIDs.firstIndex(of: piano.currentFontID) ?? 0)
            updatingFonts = false
        case .octave:
            octaveText.text = piano.octaveLabel
        case .levels:
            let locked = piano.velocityLocked
            velocityCaption.text = "Velocity (C / V): " + String(piano.velocity)
            velocityCaption.opacity = locked ? 0.5 : 1
            velocitySlider.value = Double(piano.velocity)
            velocitySlider.isEnabled = !locked
            for e in [velocityCaption, velocitySlider] as [DependencyObject] { setTip(e, locked ? VelocityPolicy.tooltip : nil) }
            volumeSlider.value = piano.volume * 100
        case .bend:
            if abs(bendSlider.value - piano.bendValue) > 0.001 { bendSlider.value = piano.bendValue }
        case .pedal:
            pedalButton.isChecked = piano.pedal.isDown
        case .notes:
            chordText.text = piano.chordName ?? "-"
        case .status:
            let message = piano.statusMessage
            banner.message = message
            banner.isOpen = !message.isEmpty
            let failed = message.hasPrefix("Could not load") || message.hasPrefix("That file no longer")
            banner.actionButton = failed ? chooseAnother : nil
        case .midi:
            footer.text = piano.midiSources.isEmpty ? "" : "MIDI: " + piano.midiSources.joined(separator: ", ")
            footer.visibility = piano.midiSources.isEmpty ? .collapsed : .visible
        case .settings:
            let t = piano.settings.transpose
            let keyMode = piano.scale != nil
            stepperText.text = NoteNames.stepperText(transpose: t, keyMode: keyMode, sharps: piano.sharps)
            stepperText.opacity = t == 0 ? 0.6 : 1
            setName(stepperText, keyMode ? "Key" : "Transpose")
            octaveText.text = piano.octaveLabel
            chordBox.visibility = piano.settings.showChord ? .visible : .collapsed
            chordText.text = piano.chordName ?? "-"
            if Theme.shared.appearance != piano.settings.appearance { Theme.shared.appearance = piano.settings.appearance }
        }
    }

    private func recolor() {
        logoPath?.fill = brush(Theme.shared.logo)
        logoText.foreground = brush(Theme.shared.logo)
        chordBox.background = brush(Theme.shared.subtleFill)
        applyCaptionColors()
    }

    // The caption buttons follow the theme.
    private func applyCaptionColors() {
        guard let bar = window.appWindow?.titleBar else { return }
        let fg = Theme.shared.isDark ? rgb(255, 255, 255) : rgb(0, 0, 0)
        bar.buttonForegroundColor = fg
        bar.buttonBackgroundColor = rgb(0, 0, 0, 0)
        bar.buttonInactiveBackgroundColor = rgb(0, 0, 0, 0)
        bar.buttonHoverBackgroundColor = Theme.shared.isDark ? rgb(255, 255, 255, 0x15) : rgb(0, 0, 0, 0x0F)
        bar.buttonInactiveForegroundColor = Theme.shared.isDark ? rgb(255, 255, 255, 0x80) : rgb(0, 0, 0, 0x80)
    }

    // MARK: Soundfont file

    func chooseSoundFont() {
        guard let path = FileDialog.openSoundFont(owner: hwnd) else { return }
        piano.openBank(path)
    }

    // MARK: Window size

    private var content: StackPanel?

    func sizeToContent() {
        guard let appWindow = window.appWindow, let hwnd else { return }
        let scale = Double(GetDpiForWindow(hwnd)) / 96.0
        try? appWindow.resize(UWP.SizeInt32(width: Int32(1260 * scale), height: appWindow.size.height))
        if let presenter = appWindow.presenter as? OverlappedPresenter {
            presenter.preferredMinimumWidth = Int32(1200 * scale)
        }
        fitHeight()
    }

    // Height = title bar + content + margins, locked so only the width can be dragged.
    private func fitHeight() {
        guard let appWindow = window.appWindow, let content, let hwnd, content.actualHeight > 0 else { return }
        let scale = Double(GetDpiForWindow(hwnd)) / 96.0
        let client = Int32(((32 + content.actualHeight + 2 + 18) * scale).rounded(.up))
        let frame = appWindow.size.height - appWindow.clientSize.height
        let outer = client + frame
        guard let presenter = appWindow.presenter as? OverlappedPresenter else { return }
        if presenter.state == .maximized { return }
        if appWindow.size.height != outer {
            presenter.preferredMinimumHeight = nil
            presenter.preferredMaximumHeight = nil
            SystemMenu.lockedHeight = 0
            try? appWindow.resize(UWP.SizeInt32(width: appWindow.size.width, height: outer))
        }
        presenter.preferredMinimumHeight = outer
        presenter.preferredMaximumHeight = outer
        SystemMenu.lockedHeight = outer
    }
}

// The standard Windows Open dialog.
enum FileDialog {
    static func openSoundFont(owner: HWND?) -> String? {
        var buffer = [WCHAR](repeating: 0, count: 4096)
        let filter = Array("SoundFonts (*.sf2, *.sf3)\0*.sf2;*.sf3\0All files\0*.*\0\0".utf16)
        let title = Array("Choose a SoundFont (.sf2)\0".utf16)
        return filter.withUnsafeBufferPointer { f in
            title.withUnsafeBufferPointer { t in
                buffer.withUnsafeMutableBufferPointer { b -> String? in
                    var ofn = OPENFILENAMEW()
                    ofn.lStructSize = DWORD(MemoryLayout<OPENFILENAMEW>.size)
                    ofn.hwndOwner = owner
                    ofn.lpstrFilter = f.baseAddress
                    ofn.lpstrFile = b.baseAddress
                    ofn.nMaxFile = DWORD(b.count)
                    ofn.lpstrTitle = t.baseAddress
                    ofn.Flags = DWORD(OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_EXPLORER | OFN_NOCHANGEDIR)
                    guard GetOpenFileNameW(&ofn) else { return nil }
                    return String(decodingCString: b.baseAddress!, as: UTF16.self)
                }
            }
        }
    }
}
