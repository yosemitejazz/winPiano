import Foundation
import UWP
import WinUI
import WindowsFoundation
import WinPianoCore

// Small helpers for building WinUI in code.

func rgb(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) -> UWP.Color { UWP.Color(a: a, r: r, g: g, b: b) }
func brush(_ c: UWP.Color) -> SolidColorBrush { SolidColorBrush(c) }
func gray(_ v: UInt8, _ a: UInt8 = 255) -> UWP.Color { rgb(v, v, v, a) }
func inset(_ l: Double, _ t: Double, _ r: Double, _ b: Double) -> Thickness { Thickness(left: l, top: t, right: r, bottom: b) }
func inset(_ all: Double) -> Thickness { Thickness(left: all, top: all, right: all, bottom: all) }
func corners(_ tl: Double, _ tr: Double, _ br: Double, _ bl: Double) -> CornerRadius {
    CornerRadius(topLeft: tl, topRight: tr, bottomRight: br, bottomLeft: bl)
}

enum Weight {
    static let regular = UWP.FontWeight(weight: 400)
    static let medium = UWP.FontWeight(weight: 500)
    static let semibold = UWP.FontWeight(weight: 600)
    static let bold = UWP.FontWeight(weight: 700)
}

func label(_ s: String, size: Double = 14, weight: UWP.FontWeight = Weight.regular) -> TextBlock {
    let t = TextBlock()
    t.text = s
    t.fontSize = size
    t.fontWeight = weight
    t.verticalAlignment = .center
    return t
}

func stack(_ vertical: Bool, spacing: Double, _ items: [UIElement]) -> StackPanel {
    let s = StackPanel()
    s.orientation = vertical ? .vertical : .horizontal
    s.spacing = spacing
    for i in items { s.children.append(i) }
    return s
}

func button(_ content: Any, _ action: @escaping () -> Void) -> Button {
    let b = Button()
    b.content = content
    b.click.addHandler { _, _ in action() }
    return b
}

func glyph(_ code: UInt32, size: Double = 12) -> FontIcon {
    let f = FontIcon()
    f.glyph = String(Character(UnicodeScalar(code)!))
    f.fontSize = size
    return f
}

func setName(_ e: DependencyObject, _ name: String) { try? AutomationProperties.setName(e, name) }
func setTip(_ e: DependencyObject, _ tip: String?) { try? ToolTipService.setToolTip(e, tip ?? nil) }

// Grid with fixed columns. Each width: nil = Auto, > 0 = pixels, < 0 = star weight (-1 = 1*).
func grid(columns: [Double?], spacing: Double = 0) -> Grid {
    let g = Grid()
    g.columnSpacing = spacing
    for w in columns {
        let c = ColumnDefinition()
        if let w {
            c.width = w > 0 ? GridLength(value: w, gridUnitType: .pixel) : GridLength(value: -w, gridUnitType: .star)
        } else {
            c.width = GridLength(value: 1, gridUnitType: .auto)
        }
        g.columnDefinitions.append(c)
    }
    return g
}

func place(_ e: FrameworkElement, in g: Grid, column: Int) {
    try? Grid.setColumn(e, Int32(column))
    g.children.append(e)
}

// MARK: - Theme

// Light / dark comes from Settings > Appearance (follow system, light, dark). Parts of the window that draw their own
// colors (keys, captions, the chord box) register here and recolor when it changes.
final class Theme {
    static let shared = Theme()
    private let ui = UISettings()
    private var listeners: [() -> Void] = []
    var appearance = 0 { didSet { apply() } }
    private(set) var isDark = false
    private var roots: [FrameworkElement] = []

    private init() {
        ui.colorValuesChanged.addHandler { [weak self] _, _ in
            DispatchQueue.main.async { self?.apply() }
        }
        isDark = computeDark()
    }

    private var systemDark: Bool {
        // The system background is black in dark mode, white in light mode.
        guard let bg = try? ui.getColorValue(.background) else { return false }
        return Int(bg.r) + Int(bg.g) + Int(bg.b) < 3 * 128
    }

    private func computeDark() -> Bool { appearance == 0 ? systemDark : appearance == 2 }

    var accent: UWP.Color { (try? ui.getColorValue(.accent)) ?? rgb(0x00, 0x67, 0xC0) }

    func register(root: FrameworkElement) {
        roots.append(root)
        root.requestedTheme = appearance == 0 ? .default : (appearance == 1 ? .light : .dark)
    }

    func onChange(_ f: @escaping () -> Void) { listeners.append(f) }

    func apply() {
        isDark = computeDark()
        for r in roots { r.requestedTheme = appearance == 0 ? .default : (appearance == 1 ? .light : .dark) }
        for l in listeners { l() }
    }

    // Fluent text colors.
    var primaryText: UWP.Color { isDark ? rgb(255, 255, 255) : rgb(0, 0, 0, 0xE4) }
    var secondaryText: UWP.Color { isDark ? rgb(255, 255, 255, 0xC5) : rgb(0, 0, 0, 0x9E) }
    var subtleFill: UWP.Color { isDark ? rgb(255, 255, 255, 0x1A) : rgb(0, 0, 0, 0x14) }
    var logo: UWP.Color { isDark ? primaryText : gray(0x80) }   // gray in light mode only, like macPiano
    var warningFill: UWP.Color { isDark ? rgb(0x43, 0x35, 0x19) : rgb(0xFF, 0xF4, 0xCE) }
}

// A caption (12 px, secondary color) that follows the theme.
func caption(_ s: String) -> TextBlock {
    let t = label(s, size: 12)
    t.foreground = brush(Theme.shared.secondaryText)
    Theme.shared.onChange { [weak t] in t?.foreground = brush(Theme.shared.secondaryText) }
    return t
}

// A labelled box: caption above, control below (macPiano's VStack(alignment: .leading, spacing: 6)).
func captioned(_ title: TextBlock, _ control: FrameworkElement) -> StackPanel {
    let s = stack(true, spacing: 6, [title, control])
    s.verticalAlignment = .center
    return s
}
