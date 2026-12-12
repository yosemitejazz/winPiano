import Foundation
import UWP
import WinAppSDK
import WinUI
import WindowsFoundation
import WinPianoCore

// The on-screen keyboard: flat keys, white keys slightly dimmed, gray outline on white keys only, a pressed key
// filled with the accent color. Keys are rounded at the bottom only (the first and last key also round their
// outer top corner). One pointer gesture over the whole keyboard so you can slide across keys.
final class KeyboardView {
    let view = Grid()
    private let canvas = Canvas()
    private let piano: PianoEngine
    private var keys: [Int: (border: Border, black: Bool, root: Bool, letter: TextBlock?, name: TextBlock?)] = [:]
    private var whites: [Int] = []
    private var blacks: [Int] = []
    private var size = (width: 0.0, height: 0.0)
    private var shown = Set<Int>()
    private var pointerDown = false

    private enum Colors {
        static func white(_ dark: Bool) -> UWP.Color { dark ? gray(0xFE) : gray(0xFA) }
        static func root(_ dark: Bool) -> UWP.Color { dark ? gray(0xBD) : gray(0xCC) }
        static let outline = gray(0xE5)
        static let black = gray(0x12)
        static let labelOnWhite = gray(0x4D)
    }

    init(piano: PianoEngine) {
        self.piano = piano
        view.minHeight = 150
        view.background = brush(rgb(0, 0, 0, 0))   // transparent but hit-testable
        view.children.append(canvas)
        setName(view, "Piano keyboard")
        view.sizeChanged.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            self.size = (Double(args.newSize.width), Double(args.newSize.height))
            self.rebuild()
        }
        view.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            self.pointerDown = true
            _ = try? self.view.capturePointer(args.pointer)
            self.track(args)
            args.handled = true
        }
        view.pointerMoved.addHandler { [weak self] _, args in
            guard let self, let args, self.pointerDown else { return }
            self.track(args)
        }
        view.pointerReleased.addHandler { [weak self] _, args in
            guard let self else { return }
            self.pointerDown = false
            if let args { try? self.view.releasePointerCapture(args.pointer) }
            self.piano.mouseTo(nil)
        }
        view.pointerCaptureLost.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.pointerDown = false
            self.piano.mouseTo(nil)
        }
        Theme.shared.onChange { [weak self] in self?.recolorAll() }
        piano.observe { [weak self] change in
            switch change {
            case .notes: self?.updatePressed()
            case .octave, .settings: self?.rebuild()
            default: break
            }
        }
    }

    private func track(_ args: PointerRoutedEventArgs) {
        guard let point = try? args.getCurrentPoint(view) else { return }
        piano.mouseTo(hit(point.position))
    }

    private var whiteW: Double { whites.isEmpty ? 0 : size.width / Double(whites.count) }
    private var blackW: Double { whiteW * 0.62 }
    private var blackH: Double { size.height * 0.62 }

    private func blackX(_ n: Int) -> Double {
        Double(whites.filter { $0 < n }.count) * whiteW - blackW / 2
    }

    private func hit(_ p: WindowsFoundation.Point) -> Int? {
        let x = Double(p.x), y = Double(p.y)
        if x < 0 || y < 0 || x >= size.width || y >= size.height { return nil }
        if y < blackH {
            for b in blacks {
                let bx = blackX(b)
                if x >= bx && x < bx + blackW { return b }
            }
        }
        let i = Int((x / whiteW).rounded(.down))
        return i >= 0 && i < whites.count ? whites[i] : nil
    }

    private func letter(for n: Int) -> String? {
        guard piano.settings.keyLetters else { return nil }
        let base = piano.baseNote
        guard let scale = piano.scale else { return KeyMap.labels[n - base] }
        guard let i = scale.letterIndex(for: n, base: base) else { return nil }
        return KeyMap.scaleLabels[i]
    }

    func rebuild() {
        canvas.children.clear()
        keys.removeAll()
        guard size.width > 0 else { return }
        let start = piano.displayStart
        let scale = piano.scale
        if let scale {
            whites = scale.keyboardNotes(displayStart: start)
            blacks = []
        } else {
            let all = Array(start...(start + 60))
            whites = all.filter { !Notes.isBlack($0) }
            blacks = all.filter { Notes.isBlack($0) }
        }
        let h = size.height
        for (i, n) in whites.enumerated() {
            let first = i == 0, last = i == whites.count - 1
            let name = n % 12 == 0 ? (scale != nil ? piano.soundingName(n) : piano.noteName(n)) : nil
            let k = makeKey(n, black: false, root: scale != nil && n % 12 == 0, letter: letter(for: n), name: name,
                            radius: corners(first ? 4 : 0, last ? 4 : 0, 4, 4))
            k.width = whiteW
            k.height = h
            try? Canvas.setLeft(k, Double(i) * whiteW)
            canvas.children.append(k)
        }
        for n in blacks {
            let k = makeKey(n, black: true, root: false, letter: letter(for: n), name: nil, radius: corners(0, 0, 4, 4))
            k.width = blackW
            k.height = blackH
            try? Canvas.setLeft(k, blackX(n))
            canvas.children.append(k)
        }
        shown = []
        updatePressed(force: true)
    }

    private func makeKey(_ n: Int, black: Bool, root: Bool, letter: String?, name: String?, radius: CornerRadius) -> Border {
        let b = Border()
        b.cornerRadius = radius
        b.borderThickness = black ? inset(0) : inset(1)
        let labels = StackPanel()
        labels.orientation = .vertical
        labels.spacing = 2
        labels.verticalAlignment = .bottom
        labels.horizontalAlignment = .center
        labels.margin = inset(0, 0, 0, 6)
        var letterText: TextBlock? = nil, nameText: TextBlock? = nil
        if let letter {
            let t = label(letter, size: 13, weight: Weight.semibold)
            t.horizontalAlignment = .center
            labels.children.append(t)
            letterText = t
        }
        if let name {
            let t = label(name, size: 10)
            t.horizontalAlignment = .center
            labels.children.append(t)
            nameText = t
        }
        b.child = labels
        setName(b, piano.noteName(n))
        keys[n] = (b, black, root, letterText, nameText)
        color(n, on: false)
        return b
    }

    private func color(_ n: Int, on: Bool) {
        guard let k = keys[n] else { return }
        let dark = Theme.shared.isDark
        let accent = Theme.shared.accent
        let fill = on ? accent : (k.black ? Colors.black : (k.root ? Colors.root(dark) : Colors.white(dark)))
        k.border.background = brush(fill)
        if !k.black { k.border.borderBrush = brush(on ? accent : Colors.outline) }
        let text = brush((k.black || on) ? gray(0xFF) : Colors.labelOnWhite)
        k.letter?.foreground = text
        k.name?.foreground = text
    }

    private func updatePressed(force: Bool = false) {
        let active = piano.activeNotes
        for n in shown.symmetricDifference(active) where keys[n] != nil { color(n, on: active.contains(n)) }
        if force { for n in active { color(n, on: true) } }
        shown = active
    }

    private func recolorAll() {
        for n in keys.keys { color(n, on: piano.activeNotes.contains(n)) }
    }
}
