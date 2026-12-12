import Foundation
import UWP
import WinAppSDK
import WinSDK
import WinUI
import WindowsFoundation
import WinPianoCore

// Settings: Audio and MIDI, Keyboard, Tuning, Appearance, About (tabs along the top, like macPiano's Settings window).
final class SettingsWindow {
    private(set) var window: Window?
    private let piano: PianoEngine
    private var settings: AppSettings { piano.settings }
    private let nav = NavigationView()
    private let scroller = ScrollViewer()
    private var tab = 0
    private var items: [NavigationViewItem] = []

    init(piano: PianoEngine) {
        self.piano = piano
        piano.observe { [weak self] c in
            if c == .midi, self?.tab == 0 { self?.show(tab: 0) }
        }
        // Rebuild the open tab when the theme changes (card fills, the Ko-fi badge).
        Theme.shared.onChange { [weak self] in
            guard let self, self.window != nil else { return }
            self.show(tab: self.tab)
        }
    }

    static let aboutTab = 4

    func open(tab requested: Int? = nil) {
        if let requested { tab = requested }
        if let window { show(tab: tab); try? window.activate(); return }
        let w = Window()
        w.title = "winPiano Settings"
        w.systemBackdrop = MicaBackdrop()
        nav.paneDisplayMode = .top
        nav.isSettingsVisible = false
        nav.isBackButtonVisible = .collapsed
        nav.isPaneToggleButtonVisible = false
        if items.isEmpty {
            for (i, t) in [("Audio and MIDI", 0xE8D6), ("Keyboard", 0xE765), ("Tuning", 0xE8EF), ("Appearance", 0xE790), ("About", 0xE946)].enumerated() {
                let item = NavigationViewItem()
                item.content = t.0
                item.icon = glyph(UInt32(t.1), size: 16)
                item.tapped.addHandler { [weak self] _, _ in self?.show(tab: i) }
                nav.menuItems.append(item)
                items.append(item)
            }
        }
        scroller.padding = inset(24, 8, 24, 24)
        nav.content = scroller
        w.content = nav
        Theme.shared.register(root: nav)
        w.closed.addHandler { [weak self] _, _ in self?.window = nil }
        window = w
        show(tab: tab)
        if let hwnd = HWND(bitPattern: UInt(w.appWindow.id.value)) {
            let scale = Double(GetDpiForWindow(hwnd)) / 96.0
            try? w.appWindow.resize(UWP.SizeInt32(width: Int32(760 * scale), height: Int32(640 * scale)))
        }
        AppIcon.apply(w)
        try? w.activate()
    }

    private func show(tab i: Int) {
        tab = i
        nav.selectedItem = items[i]
        let page: StackPanel
        switch i {
        case 0: page = audioTab()
        case 1: page = keyboardTab()
        case 2: page = tuningTab()
        case 3: page = appearanceTab()
        default: page = aboutTab()
        }
        page.maxWidth = 640
        scroller.content = page
    }

    // MARK: Building blocks

    private func section(_ title: String, _ rows: [FrameworkElement]) -> StackPanel {
        let header = label(title, size: 14, weight: Weight.semibold)
        header.margin = inset(2, 18, 0, 6)
        let card = Border()
        card.cornerRadius = corners(8, 8, 8, 8)
        card.padding = inset(16, 12, 16, 12)
        card.background = brush(Theme.shared.subtleFill)
        card.child = stack(true, spacing: 12, rows)
        return stack(true, spacing: 0, [header, card])
    }

    private func row(_ text: String, _ control: FrameworkElement) -> FrameworkElement {
        let g = grid(columns: [-1, nil], spacing: 16)
        let t = label(text)
        t.textWrapping = .wrap
        place(t, in: g, column: 0)
        control.verticalAlignment = .center
        place(control, in: g, column: 1)
        return g
    }

    private func note(_ text: String) -> TextBlock {
        let t = caption(text)
        t.textWrapping = .wrap
        return t
    }

    private func combo(_ options: [String], selected: Int, width: Double = 220, _ action: @escaping (Int) -> Void) -> ComboBox {
        let c = ComboBox()
        for o in options { c.items.append(o) }
        c.selectedIndex = Int32(selected)
        c.minWidth = width
        c.selectionChanged.addHandler { _, _ in if c.selectedIndex >= 0 { action(Int(c.selectedIndex)) } }
        return c
    }

    private func toggle(_ on: Bool, _ action: @escaping (Bool) -> Void) -> ToggleSwitch {
        let t = ToggleSwitch()
        t.isOn = on
        t.onContent = ""
        t.offContent = ""
        t.minWidth = 0
        t.toggled.addHandler { _, _ in action(t.isOn) }
        return t
    }

    private func segments(_ options: [String], selected: Int, _ action: @escaping (Int) -> Void) -> RadioButtons {
        let r = RadioButtons()
        for o in options { r.items.append(o) }
        r.maxColumns = Int32(options.count)
        r.selectedIndex = Int32(selected)
        r.selectionChanged.addHandler { _, _ in if r.selectedIndex >= 0 { action(Int(r.selectedIndex)) } }
        return r
    }

    private func number(_ value: Double, _ range: ClosedRange<Double>, step: Double = 1, _ action: @escaping (Double) -> Void) -> NumberBox {
        let n = NumberBox()
        n.minimum = range.lowerBound
        n.maximum = range.upperBound
        n.smallChange = step
        n.value = value
        n.spinButtonPlacementMode = .inline
        n.valueChanged.addHandler { _, args in
            guard let args, !args.newValue.isNaN else { return }
            action(max(range.lowerBound, min(range.upperBound, args.newValue)))
        }
        return n
    }

    private func slider(_ value: Double, _ range: ClosedRange<Double>, step: Double, width: Double = 220, _ action: @escaping (Double) -> Void) -> Slider {
        let s = Slider()
        s.minimum = range.lowerBound
        s.maximum = range.upperBound
        s.stepFrequency = step
        s.value = value
        s.width = width
        s.valueChanged.addHandler { _, args in if let args { action(args.newValue) } }
        return s
    }

    private func page(_ sections: [StackPanel]) -> StackPanel { stack(true, spacing: 0, sections) }

    // MARK: Tabs

    private func audioTab() -> StackPanel {
        let devices = FluidSynth.isAvailable ? FluidSynth.outputDevices() : []
        let outputNames = ["System default"] + devices
        let outputIndex = settings.outputDevice.isEmpty ? 0 : (devices.firstIndex(of: settings.outputDevice).map { $0 + 1 } ?? 0)
        let output = combo(outputNames, selected: outputIndex, width: 260) { [unowned self] i in
            self.settings.outputDevice = i == 0 ? "" : devices[i - 1]
        }

        var midiRows: [FrameworkElement] = []
        if piano.midiDevices.isEmpty {
            midiRows.append(note("No MIDI devices found. Plug in a keyboard and it will appear here."))
        }
        for name in piano.midiDevices {
            midiRows.append(row(name, toggle(!settings.midiDisabled.contains(name)) { [unowned self] on in
                var list = self.settings.midiDisabled.filter { $0 != name }
                if !on { list.append(name) }
                self.settings.midiDisabled = list
            }))
        }
        midiRows.append(row("Channel", combo(["All channels"] + (1...16).map { "Channel " + String($0) }, selected: settings.midiChannel) { [unowned self] i in
            self.settings.midiChannel = i
        }))
        midiRows.append(row("Ignore program change messages", toggle(settings.ignoreProgramChange) { [unowned self] on in
            self.settings.ignoreProgramChange = on
        }))

        let recentsLabel = label("Remember the last " + String(settings.maxRecents) + " soundfonts")
        let recents = grid(columns: [-1, nil], spacing: 16)
        place(recentsLabel, in: recents, column: 0)
        place(number(Double(settings.maxRecents), 3...20) { [unowned self] v in
            self.settings.maxRecents = Int(v)
            recentsLabel.text = "Remember the last " + String(Int(v)) + " soundfonts"
        }, in: recents, column: 1)
        let clear = button("Clear recent soundfonts") { [unowned self] in self.piano.clearRecents() }

        return page([
            section("Output", [row("Output device", output),
                               note("Used for the built-in sound and soundfonts.")]),
            section("MIDI input", midiRows),
            section("Soundfonts", [recents, clear]),
        ])
    }

    private func keyboardTab() -> StackPanel {
        let velocityLabel = label("Default velocity: " + String(settings.defaultVelocity))
        let velocity = grid(columns: [-1, nil], spacing: 16)
        place(velocityLabel, in: velocity, column: 0)
        place(slider(Double(settings.defaultVelocity), 1...127, step: 1) { [unowned self] v in
            self.settings.defaultVelocity = Int(v.rounded())
            velocityLabel.text = "Default velocity: " + String(Int(v.rounded()))
        }, in: velocity, column: 1)

        let stepLabel = label("C / V change velocity by " + String(settings.velocityStep))
        let step = grid(columns: [-1, nil], spacing: 16)
        place(stepLabel, in: step, column: 0)
        place(number(Double(settings.velocityStep), 1...30) { [unowned self] v in
            self.settings.velocityStep = Int(v)
            stepLabel.text = "C / V change velocity by " + String(Int(v))
        }, in: step, column: 1)

        let pm = Notes.plusMinus
        let range = segments([pm + "1 semitone", pm + "2 semitones"], selected: settings.bendRange == 1 ? 0 : 1) { [unowned self] i in
            self.settings.bendRange = i == 0 ? 1 : 2
        }
        let speed = stack(false, spacing: 8, [caption("Slow"), slider(settings.bendSpeed, 0.04...0.3, step: 0.01, width: 180) { [unowned self] v in
            self.settings.bendSpeed = v
        }, caption("Fast")])

        let sustain = combo(["Space or Tab", "Space only", "Tab only"], selected: settings.sustainKey) { [unowned self] i in
            self.settings.sustainKey = i
        }
        let octaves = combo((1...4).map { pm + String($0) + ($0 == 1 ? " octave" : " octaves") }, selected: settings.octaveRange - 1) { [unowned self] i in
            self.settings.octaveRange = i + 1
            self.piano.shiftOctave(0)
        }
        let reset = button("Reset Input") { [unowned self] in self.piano.panic() }
        reset.horizontalAlignment = .left

        return page([
            section("Velocity", [velocity, step]),
            section("Pitch bend", [row("Bend range", range),
                                   note("Applies to the slider, the 1 / 2 keys and a MIDI pitch wheel."),
                                   row("Bend speed (1 / 2)", speed)]),
            section("Sustain pedal", [row("Sustain key", sustain)]),
            section("Octaves", [row("Octave shift limit", octaves)]),
            section("Troubleshooting", [reset,
                                        note("Stops every sounding note, releases the sustain pedal, re-centers pitch bend and clears any held keys. Use it if a note gets stuck. Also Ctrl+period in the piano window.")]),
        ])
    }

    private func tuningTab() -> StackPanel {
        let accidentals = segments(["Flats (E" + NoteNames.flat + ")", "Sharps (D" + NoteNames.sharp + ")"], selected: settings.accidentals) { [unowned self] i in
            self.settings.accidentals = i
        }
        let a4Label = label(a4Text(settings.a4))
        let a4Box = number(settings.a4, 400...480, step: 0.5) { [unowned self] v in
            self.settings.a4 = (v * 2).rounded() / 2
            a4Label.text = self.a4Text(self.settings.a4)
        }
        let a4 = grid(columns: [-1, nil], spacing: 16)
        place(a4Label, in: a4, column: 0)
        place(a4Box, in: a4, column: 1)
        let presets = stack(false, spacing: 8, [("415 Baroque", 415.0), ("432", 432), ("440 Standard", 440), ("442 Orchestral", 442)].map { p in
            button(p.0) { a4Box.value = p.1 }
        })

        return page([
            section("Note names", [row("Accidentals", accidentals),
                                   note("Used for the Key list, the root labels on the scale keyboard and the chord display. Transpose and Key are in the main window.")]),
            section("Reference pitch", [a4, presets]),
        ])
    }

    private func a4Text(_ v: Double) -> String { "A4 = " + String(format: "%.1f", v) + " Hz" }

    private func appearanceTab() -> StackPanel {
        let theme = segments(["Follow system", "Light", "Dark"], selected: settings.appearance) { [unowned self] i in
            self.settings.appearance = i
        }
        let letters = toggle(settings.keyLetters) { [unowned self] on in self.settings.keyLetters = on }
        let chord = toggle(settings.showChord) { [unowned self] on in self.settings.showChord = on }
        let major7 = combo(["Triangle: C" + ChordNamer.delta + "7", "Letters: Cmaj7"], selected: settings.major7Style) { [unowned self] i in
            self.settings.major7Style = i
        }
        let middleC = segments(["C3 (Logic, Yamaha)", "C4 (scientific pitch)"], selected: settings.middleC == 4 ? 1 : 0) { [unowned self] i in
            self.settings.middleC = i == 0 ? 3 : 4
        }
        return page([
            section("Theme", [row("Appearance", theme)]),
            section("Keyboard display", [row("Computer-key letters on the keys", letters),
                                         row("Show the chord you are playing", chord),
                                         row("Major 7th symbol", major7),
                                         row("Middle C is called", middleC)]),
        ])
    }
}

// MARK: - About

extension SettingsWindow {
    // An image shipped next to winPiano.exe (Assets/*.png, copied by Scripts/package.ps1).
    fileprivate func bundledImage(_ fileName: String, width: Double) -> Image {
        let image = Image()
        image.width = width
        let path = AppPaths.exeDirectory + "\\" + fileName
        if FileManager.default.fileExists(atPath: path) {
            image.source = BitmapImage(Uri("file:///" + path.replacingOccurrences(of: "\\", with: "/")))
        }
        return image
    }

    fileprivate func spinOffText() -> FrameworkElement {
        let xaml = "<TextBlock xmlns=\"http://schemas.microsoft.com/winfx/2006/xaml/presentation\" FontSize=\"12\">"
            + "A spin-off of <Hyperlink NavigateUri=\"https://github.com/yosemitejazz/macPiano\">macPiano</Hyperlink></TextBlock>"
        guard let text = (try? XamlReader.load(xaml)) as? TextBlock else { return caption("A spin-off of macPiano") }
        text.foreground = brush(Theme.shared.secondaryText)
        return text
    }

    fileprivate func aboutTab() -> StackPanel {
        let icon = bundledImage("winPiano.png", width: 96)
        icon.height = 96
        setName(icon, "winPiano icon")
        let name = label("winPiano", size: 28, weight: Weight.bold)
        name.fontFamily = FontFamily("Segoe UI Variable Display")

        // The Ko-fi badge from macPiano's About window, in the theme's version.
        let kofi = HyperlinkButton()
        kofi.content = bundledImage(Theme.shared.isDark ? "kofi-dark.png" : "kofi-light.png", width: 220)
        kofi.navigateUri = Uri("https://ko-fi.com/yosemitejazz")
        kofi.padding = inset(0, 0, 0, 0)
        setName(kofi, "Support me on Ko-fi")
        setTip(kofi, "ko-fi.com/yosemitejazz")
        let kofiNote = caption("Donations support the original project, macPiano.")
        let support = stack(true, spacing: 2, [kofi, kofiNote])
        for e in [kofi, kofiNote] as [FrameworkElement] { e.horizontalAlignment = .center }
        support.margin = inset(0, 4, 0, 4)

        // "A spin-off of macPiano", with macPiano linking to its repo.
        let spinOff = spinOffText()

        let disclaimer = caption("winPiano is a for-fun project, so some things might not work as expected or might have bugs.")
        disclaimer.textWrapping = .wrap
        disclaimer.textAlignment = .center
        disclaimer.maxWidth = 360

        let lines: [FrameworkElement] = [
            icon, name,
            label("Version " + WinPianoCore.version),
            caption("Made using Claude"),
            support,
            spinOff,
            caption("winPiano won't be updated."),
            disclaimer,
        ]
        for e in lines { e.horizontalAlignment = .center }
        let page = stack(true, spacing: 8, lines)
        page.margin = inset(0, 32, 0, 0)
        page.horizontalAlignment = .center
        return page
    }
}
