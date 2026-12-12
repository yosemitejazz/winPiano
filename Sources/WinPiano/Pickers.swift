import Foundation
import UWP
import WinUI
import WindowsFoundation
import WinPianoCore

// A button that opens a searchable list in a flyout (the instrument and scale pickers).
// Return in the search box picks the first match.
final class ListPicker {
    enum Row {
        case header(String)
        case toggle(String, expanded: Bool)        // a header that folds a group (the scale picker's Advanced)
        case item(id: String, title: String, selected: Bool)
    }

    let button = Button()
    private let title = TextBlock()
    private let flyout = Flyout()
    private let search = TextBox()
    private let list = ListView()
    private let empty = TextBlock()
    private var firstMatch: String?
    private var selectedItem: ListViewItem?
    private var selectedRow = 0

    var rows: (String) -> [Row] = { _ in [] }
    var onChoose: (String) -> Void = { _ in }
    var onToggle: () -> Void = {}
    var onOpenChanged: (Bool) -> Void = { _ in }

    init(width: Double, placeholder: String, flyoutSize: (Double, Double), accessibility: String) {
        title.textTrimming = .characterEllipsis
        button.content = title
        button.width = width
        button.horizontalContentAlignment = .center
        setName(button, accessibility)

        search.placeholderText = placeholder
        list.selectionMode = .none
        list.isItemClickEnabled = false
        empty.text = "No matches"
        empty.horizontalAlignment = .center
        empty.visibility = .collapsed

        let content = Grid()
        let r0 = RowDefinition(); r0.height = GridLength(value: 1, gridUnitType: .auto)
        let r1 = RowDefinition(); r1.height = GridLength(value: 1, gridUnitType: .star)
        let r2 = RowDefinition(); r2.height = GridLength(value: 1, gridUnitType: .auto)
        content.rowDefinitions.append(r0); content.rowDefinitions.append(r1); content.rowDefinitions.append(r2)
        content.rowSpacing = 8
        content.width = flyoutSize.0
        content.height = flyoutSize.1
        try? Grid.setRow(search, 0); try? Grid.setRow(list, 1); try? Grid.setRow(empty, 2)
        content.children.append(search); content.children.append(list); content.children.append(empty)
        flyout.content = content
        flyout.placement = .bottom
        if let style = ListPicker.presenterStyle { flyout.flyoutPresenterStyle = style }
        button.flyout = flyout

        search.textChanged.addHandler { [weak self] _, _ in self?.reload() }
        search.keyDown.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            if args.key == .enter, let first = self.firstMatch {
                args.handled = true
                self.choose(first)
            }
        }
        flyout.opened.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.onOpenChanged(true)
            self.search.text = ""
            self.reload()
            _ = try? self.search.focus(.programmatic)
            // Near the top the list stays put so the first group header shows.
            if let s = self.selectedItem, self.selectedRow > 6 { try? self.list.scrollIntoView(s, .leading) }
        }
        flyout.closed.addHandler { [weak self] _, _ in self?.onOpenChanged(false) }
    }

    // The flyout's own scroll viewer is turned off: only the list scrolls.
    private static let presenterStyle: Style? = {
        let xaml = """
        <Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="FlyoutPresenter">
          <Setter Property="ScrollViewer.VerticalScrollMode" Value="Disabled"/>
          <Setter Property="ScrollViewer.VerticalScrollBarVisibility" Value="Disabled"/>
          <Setter Property="ScrollViewer.HorizontalScrollMode" Value="Disabled"/>
          <Setter Property="ScrollViewer.HorizontalScrollBarVisibility" Value="Disabled"/>
          <Setter Property="MaxHeight" Value="10000"/>
        </Style>
        """
        return (try? XamlReader.load(xaml)) as? Style
    }()

    func setTitle(_ s: String, secondary: Bool = false) {
        title.text = s
        title.opacity = secondary ? 0.6 : 1
    }

    private func choose(_ id: String) {
        try? flyout.hide()
        onChoose(id)
    }

    func reload() {
        let query = search.text.trimmingCharacters(in: .whitespaces)
        list.items.clear()
        firstMatch = nil
        selectedItem = nil
        for row in rows(query) {
            let item = ListViewItem()
            switch row {
            case .header(let text):
                let t = caption(text)
                t.fontWeight = Weight.semibold
                t.margin = inset(0, 10, 0, 2)
                item.content = t
                item.isHitTestVisible = false
                item.minHeight = 0
            case .toggle(let text, let expanded):
                let g = grid(columns: [-1, nil])
                let t = caption(text)
                t.fontWeight = Weight.semibold
                place(t, in: g, column: 0)
                let chevron = glyph(expanded ? 0xE70D : 0xE76C, size: 10)
                place(chevron, in: g, column: 1)
                g.margin = inset(0, 10, 0, 2)
                item.content = g
                item.tapped.addHandler { [weak self] _, _ in
                    self?.onToggle()
                    self?.reload()
                }
                setName(item, text + (expanded ? ", expanded" : ", collapsed"))
            case .item(let id, let text, let selected):
                if firstMatch == nil { firstMatch = id }
                let g = grid(columns: [-1, nil], spacing: 8)
                place(label(text), in: g, column: 0)
                if selected {
                    place(glyph(0xE73E, size: 12), in: g, column: 1)
                    selectedItem = item
                    selectedRow = Int(list.items.size)
                }
                item.content = g
                item.tapped.addHandler { [weak self] _, _ in self?.choose(id) }
                setName(item, text)
            }
            list.items.append(item)
        }
        empty.visibility = firstMatch == nil ? .visible : .collapsed
    }
}

// MARK: - Instrument picker

final class InstrumentPicker {
    let picker = ListPicker(width: 250, placeholder: "Search instruments", flyoutSize: (340, 420), accessibility: "Choose instrument")
    private let piano: PianoEngine

    init(piano: PianoEngine) {
        self.piano = piano
        picker.rows = { [unowned piano] query in
            let presets = piano.presets
            let current = piano.presetIndex
            func item(_ p: Preset) -> ListPicker.Row { .item(id: String(p.id), title: p.title, selected: p.id == current) }
            if !query.isEmpty {
                return presets.filter { $0.name.localizedCaseInsensitiveContains(query) }.map(item)
            }
            if piano.isBuiltInBank {
                return GM.grouped(presets).flatMap { [ListPicker.Row.header($0.family)] + $0.presets.map(item) }
            }
            return presets.map(item)
        }
        picker.onChoose = { [unowned piano] id in if let i = Int(id) { piano.selectPreset(i) } }
        picker.onOpenChanged = { [unowned piano] open in piano.keysBlocked = open }
        refresh()
        piano.observe { [weak self] c in if c == .presets { self?.refresh() } }
    }

    private func refresh() { picker.setTitle(piano.currentPresetTitle) }
}

// MARK: - Scale picker

final class ScalePicker {
    let picker = ListPicker(width: 150, placeholder: "Search scales", flyoutSize: (300, 420), accessibility: "Choose scale")
    private let piano: PianoEngine
    private var advancedOpen = false

    init(piano: PianoEngine) {
        self.piano = piano
        advancedOpen = Scale.find(piano.settings.scaleID)?.group == .advanced
        picker.rows = { [unowned self] query in
            let current = self.piano.settings.scaleID
            func item(_ s: Scale) -> ListPicker.Row { .item(id: s.id, title: s.name, selected: s.id == current) }
            let off = ListPicker.Row.item(id: "", title: "OFF", selected: current.isEmpty)
            if !query.isEmpty {
                let q = query.lowercased()
                let offMatches = q.count >= 2 && "off".hasPrefix(q)
                return (offMatches ? [off] : []) + Scale.all.filter { $0.matches(query) }.map(item)
            }
            var rows: [ListPicker.Row] = [off]
            for group in [ScaleGroup.major, .minor] {
                rows.append(.header(group.rawValue))
                rows += Scale.scales(in: group).map(item)
            }
            rows.append(.toggle(ScaleGroup.advanced.rawValue, expanded: self.advancedOpen))
            if self.advancedOpen { rows += Scale.scales(in: .advanced).map(item) }
            return rows
        }
        picker.onToggle = { [unowned self] in self.advancedOpen.toggle() }
        picker.onChoose = { [unowned piano] id in piano.setScale(id) }
        picker.onOpenChanged = { [unowned piano] open in piano.keysBlocked = open }
        refresh()
        piano.observe { [weak self] c in if c == .settings { self?.refresh() } }
    }

    private func refresh() {
        let s = piano.scale
        picker.setTitle(s?.name ?? "Scale", secondary: s == nil)
    }
}
