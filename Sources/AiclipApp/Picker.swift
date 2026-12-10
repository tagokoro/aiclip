import AppKit
import ClipCore

// 検索欄の下に概要 (一文の説明) を1行ずつ並べ、選んでいる行だけを広げて中身を見せる。
// ↑↓ でもマウスを乗せても選べる。Enter かクリックで貼り付ける。

final class PickerPanel: NSPanel {
    var onSettings: (() -> Void)?
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, event.charactersIgnoringModifiers == "," {
            onSettings?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

/// 設定から決まる、行の大きさと出す情報。
struct PickerStyle {
    var density = RowDensity.standard
    var listInfo = ListInfo.kind

    init() {}
    init(_ settings: AppSettings) {
        density = settings.density
        listInfo = settings.listInfo
    }

    var compact: Bool { density == .compact }
    /// 説明の1行の高さ
    var lineHeight: CGFloat { compact ? 24 : 30 }
    /// 閉じた行の高さ。details の時は説明の下に情報の行が入る
    var collapsedHeight: CGFloat { lineHeight + (listInfo == .details ? 14 : 0) }
    var summarySize: CGFloat { compact ? 12 : 13 }
    var maxPreviewLines: Int { compact ? 8 : 12 }
    /// 広げた中身の上に情報の行を出すか (details の時は閉じた行に出ているので出さない)
    var metaInBox: Bool { listInfo != .details }
}

/// マウスを乗せた行を選ぶテーブル。
final class HoverTableView: NSTableView {
    var onHover: ((Int) -> Void)?
    private var tracking: NSTrackingArea?
    /// 行の高さが変わると、マウスを動かしていなくても mouseMoved が届く。実際に動いた時だけ反応するために覚えておく。
    var lastMouse = NSEvent.mouseLocation

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func mouseMoved(with event: NSEvent) {
        let mouse = NSEvent.mouseLocation
        guard mouse != lastMouse else { return }
        lastMouse = mouse
        let row = row(at: convert(event.locationInWindow, from: nil))
        if row >= 0 { onHover?(row) }
    }
}

final class Picker: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate, NSWindowDelegate {
    static let size = NSSize(width: 560, height: 440)

    let store: Store
    let settings: AppSettings
    var style = PickerStyle()
    /// 設定画面を開く (歯車のボタンと ⌘,)
    var onSettings: (() -> Void)?
    let panel: PickerPanel
    let search = NSSearchField()
    let table = HoverTableView()
    let empty = NSTextField(labelWithString: "")
    let footer = NSTextField(labelWithString: "")
    let gear = NSButton()
    var shown: [ClipItem] = []
    var expanded = -1
    var isEmptyStore = true

    init(store: Store, settings: AppSettings) {
        self.store = store
        self.settings = settings
        let size = Picker.size
        panel = PickerPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.becomesKeyOnlyIfNeeded = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.delegate = self
        panel.onSettings = { [weak self] in self?.openSettings() }

        let root = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        root.material = .popover
        root.state = .active
        root.blendingMode = .behindWindow
        root.wantsLayer = true
        root.layer?.cornerRadius = 12
        root.layer?.masksToBounds = true
        panel.contentView = root

        let top: CGFloat = 50, bottom: CGFloat = 26

        search.frame = NSRect(x: 12, y: size.height - 40, width: size.width - 24, height: 28)
        search.placeholderString = String(localized: "検索（概要・中身）")
        search.font = .systemFont(ofSize: 14)
        search.delegate = self
        search.focusRingType = .none
        root.addSubview(search)

        let column = NSTableColumn(identifier: .init("item"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .inset
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.intercellSpacing = NSSize(width: 0, height: 2)
        table.backgroundColor = .clear
        table.refusesFirstResponder = true // フォーカスは常に検索欄に置き、矢印キーで選択を動かす
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.onHover = { [weak self] row in
            guard let self, row != self.table.selectedRow else { return }
            self.select(row, scroll: false)
        }
        let scroll = NSScrollView(frame: NSRect(x: 0, y: bottom, width: size.width, height: size.height - top - bottom))
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        root.addSubview(scroll)
        table.sizeLastColumnToFit()

        empty.frame = NSRect(x: 0, y: size.height / 2 - 10, width: size.width, height: 20)
        empty.alignment = .center
        empty.textColor = .secondaryLabelColor
        root.addSubview(empty)

        footer.frame = NSRect(x: 14, y: 5, width: size.width - 28 - 24, height: 16)
        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .secondaryLabelColor
        footer.lineBreakMode = .byTruncatingTail
        root.addSubview(footer)

        gear.frame = NSRect(x: size.width - 12 - 20, y: 3, width: 20, height: 20)
        gear.isBordered = false
        gear.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: String(localized: "設定…"))
        gear.contentTintColor = .secondaryLabelColor
        gear.toolTip = String(localized: "設定（⌘,）")
        gear.refusesFirstResponder = true
        gear.target = self
        gear.action = #selector(openSettings)
        root.addSubview(gear)
    }

    @objc func openSettings() {
        hide()
        onSettings?()
    }

    // MARK: 表示・非表示

    func show() {
        style = PickerStyle(settings)
        panel.appearance = settings.appearance.nsAppearance
        search.stringValue = ""
        filter()
        footer.stringValue = AXIsProcessTrusted()
            ? String(localized: "↑↓ 選択   ⏎ 貼り付け   ⌘⏎ コピーのみ   esc 閉じる")
            : String(localized: "↑↓ 選択   ⏎ コピー（アクセシビリティを許可すると自動で貼り付けます）   esc 閉じる")
        panel.setFrameOrigin(origin())
        table.lastMouse = NSEvent.mouseLocation // 開いた時にカーソルの下にある行を勝手に選ばない
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(search)
    }

    func hide() {
        panel.orderOut(nil)
    }

    func toggle() {
        panel.isVisible ? hide() : show()
    }

    func windowDidResignKey(_ notification: Notification) {
        hide()
    }

    /// 設定に従って、文字入力位置かマウスの下 (入らなければ上)、または画面の中央に出す。
    func origin() -> NSPoint {
        let size = Picker.size
        let mouse = NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let anchor = settings.pickerPosition == .caret ? caretRect() ?? mouse : mouse
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main!
        let area = screen.visibleFrame
        if settings.pickerPosition == .center {
            return NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
        }
        var y = anchor.minY - size.height - 6
        if y < area.minY { y = anchor.maxY + 6 }
        let x = min(max(anchor.minX, area.minX + 8), area.maxX - size.width - 8)
        return NSPoint(x: x, y: min(max(y, area.minY + 8), area.maxY - size.height - 8))
    }

    // MARK: 検索・キー操作

    func filter() {
        shown = (try? store.items(search: search.stringValue, limit: settings.pickerLimit,
                                   sources: settings.pickerOnlyAI ? [.mcp, .hook] : [])) ?? []
        if search.stringValue.isEmpty { isEmptyStore = shown.isEmpty }
        expanded = -1
        table.reloadData()
        empty.stringValue = isEmptyStore ? String(localized: "まだ何も保存されていません") : String(localized: "該当する項目がありません")
        empty.isHidden = !shown.isEmpty
        select(shown.isEmpty ? -1 : 0)
    }

    func controlTextDidChange(_ obj: Notification) {
        filter()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): select(min(table.selectedRow + 1, shown.count - 1))
        case #selector(NSResponder.moveUp(_:)): select(max(table.selectedRow - 1, 0))
        case #selector(NSResponder.insertNewline(_:)):
            choose(pasting: !(NSApp.currentEvent?.modifierFlags.contains(.command) ?? false))
        case #selector(NSResponder.cancelOperation(_:)): hide()
        default: return false
        }
        return true
    }

    func select(_ row: Int, scroll: Bool = true) {
        if row >= 0 {
            table.selectRowIndexes([row], byExtendingSelection: false)
        } else {
            table.deselectAll(nil)
        }
        expand(row)
        if scroll && row >= 0 { table.scrollRowToVisible(row) }
    }

    /// 選んだ行だけを広げて中身を見せ、前に広げていた行は閉じる。
    func expand(_ row: Int) {
        guard row != expanded else { return }
        let changed = IndexSet([expanded, row].filter { $0 >= 0 && $0 < shown.count })
        expanded = row
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            table.noteHeightOfRows(withIndexesChanged: changed)
        }
        for r in changed {
            (table.view(atColumn: 0, row: r, makeIfNecessary: false) as? PickerRow)?.setExpanded(r == expanded)
        }
    }

    @objc func clicked() {
        if table.clickedRow >= 0 {
            select(table.clickedRow, scroll: false)
            choose(pasting: true)
        }
    }

    func choose(pasting: Bool) {
        guard table.selectedRow >= 0 else { return }
        let item = shown[table.selectedRow]
        copyToPasteboard(item.content)
        try? store.touch(id: item.id)
        hide()
        if pasting && AXIsProcessTrusted() {
            // ポップアップが閉じて元のアプリにキー入力が戻ってから ⌘V を送る
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { pasteIntoFrontApp() }
        }
    }

    // MARK: 一覧

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        row == expanded ? PickerRow.expandedHeight(shown[row], width: tableView.bounds.width, style: style) : style.collapsedHeight
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("row")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? PickerRow ?? PickerRow(identifier: id)
        cell.configure(shown[row], expanded: row == expanded, style: style)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        expand(table.selectedRow)
    }
}

/// 1行分。閉じている時は概要だけ、広げた時はその下に中身を出す。
final class PickerRow: NSTableCellView {
    static let codeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
    static let proseFont = NSFont.systemFont(ofSize: 12.5)
    static let inset: CGFloat = 8, boxPadding: CGFloat = 8, iconWidth: CGFloat = 16

    let icon = NSImageView()
    let summary = NSTextField(labelWithString: "")
    let badge = NSTextField(labelWithString: "")
    let box = NSBox()
    let meta = NSTextField(labelWithString: "")
    let body = NSTextField(wrappingLabelWithString: "")
    /// 閉じた行の説明の下に出す情報 (ListInfo.details の時)
    let info = NSTextField(labelWithString: "")
    var style = PickerStyle()

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        icon.contentTintColor = .secondaryLabelColor
        icon.symbolConfiguration = .init(pointSize: 11, weight: .regular)
        summary.lineBreakMode = .byTruncatingTail
        badge.font = .systemFont(ofSize: 10, weight: .medium)
        badge.alignment = .right
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = 6
        box.fillColor = NSColor.textBackgroundColor.withAlphaComponent(0.55)
        box.contentViewMargins = .zero
        meta.font = .systemFont(ofSize: 10.5)
        meta.textColor = .secondaryLabelColor
        meta.lineBreakMode = .byTruncatingTail
        info.font = .systemFont(ofSize: 10.5)
        info.textColor = .secondaryLabelColor
        info.lineBreakMode = .byTruncatingTail
        body.lineBreakMode = .byCharWrapping
        body.isSelectable = false
        box.contentView?.addSubview(meta)
        box.contentView?.addSubview(body)
        for v in [icon, summary, badge, info, box] as [NSView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError() }

    static func font(for it: ClipItem) -> NSFont { it.isProse ? proseFont : codeFont }

    static func bodyWidth(rowWidth: CGFloat) -> CGFloat {
        rowWidth - 2 * inset - 2 * boxPadding - 24 // inset スタイルの左右の余白
    }

    static func expandedHeight(_ it: ClipItem, width: CGFloat, style: PickerStyle) -> CGFloat {
        let font = font(for: it)
        let text = it.attributedContent(font: font, maxLines: style.maxPreviewLines)
        let rect = text.boundingRect(with: NSSize(width: bodyWidth(rowWidth: width), height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
        let bodyHeight = min(ceil(rect.height), font.boundingRectForFont.height * CGFloat(style.maxPreviewLines + 2))
        return style.collapsedHeight + (style.metaInBox ? 14 : 0) + bodyHeight + 2 * boxPadding + 8
    }

    func configure(_ it: ClipItem, expanded: Bool, style: PickerStyle) {
        self.style = style
        icon.image = NSImage(systemSymbolName: it.symbolName, accessibilityDescription: nil)
        summary.stringValue = (it.pinned ? "★ " : "") + it.summary
        if it.risk == .destructive {
            badge.stringValue = String(localized: "⚠︎ 取り消せない操作")
            badge.textColor = .systemRed
        } else {
            badge.stringValue = style.listInfo == .kind ? it.kindLabel : ""
            badge.textColor = .tertiaryLabelColor
        }
        meta.stringValue = it.metaLine
        info.stringValue = it.metaLine
        info.isHidden = style.listInfo != .details
        meta.isHidden = !style.metaInBox
        body.attributedStringValue = it.attributedContent(font: PickerRow.font(for: it), maxLines: style.maxPreviewLines)
        setExpanded(expanded)
    }

    func setExpanded(_ expanded: Bool) {
        box.isHidden = !expanded
        summary.font = .systemFont(ofSize: style.summarySize, weight: expanded ? .semibold : .regular)
        needsLayout = true
    }

    /// 行の高さが変わった時 (広げた・閉じた時) に配置し直す。
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height, line = style.lineHeight, i = PickerRow.inset
        badge.sizeToFit()
        let badgeWidth = badge.stringValue.isEmpty ? 0 : min(badge.frame.width, 140)
        let top = h - line + (line - 16) / 2
        icon.frame = NSRect(x: i, y: top, width: PickerRow.iconWidth, height: 16)
        badge.frame = NSRect(x: w - i - badgeWidth, y: top, width: badgeWidth, height: 16)
        let summaryX = i + PickerRow.iconWidth + 6
        summary.frame = NSRect(x: summaryX, y: top - 1, width: w - summaryX - 2 * i - badgeWidth, height: 18)
        info.frame = NSRect(x: summaryX, y: h - style.collapsedHeight + 2, width: w - summaryX - 2 * i, height: 13)
        guard !box.isHidden else { return }
        box.frame = NSRect(x: i, y: 6, width: w - 2 * i, height: h - style.collapsedHeight - 6)
        let inner = box.bounds.insetBy(dx: PickerRow.boxPadding, dy: PickerRow.boxPadding)
        meta.frame = NSRect(x: inner.minX, y: inner.maxY - 13, width: inner.width, height: 13)
        body.frame = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height - (style.metaInBox ? 17 : 0))
    }
}
