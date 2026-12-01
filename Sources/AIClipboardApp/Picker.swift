import AppKit
import ClipCore

// 検索欄の下に概要 (一文の説明) を1行ずつ並べ、選んでいる行だけを広げて中身を見せる。
// ↑↓ でもマウスを乗せても選べる。Enter かクリックで貼り付ける。

final class PickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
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
    static let collapsedHeight: CGFloat = 30

    let store: Store
    let panel: PickerPanel
    let search = NSSearchField()
    let table = HoverTableView()
    let empty = NSTextField(labelWithString: "")
    let footer = NSTextField(labelWithString: "")
    var shown: [ClipItem] = []
    var expanded = -1
    var isEmptyStore = true

    init(store: Store) {
        self.store = store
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
        search.placeholderString = "検索（概要・中身）"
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

        footer.frame = NSRect(x: 14, y: 5, width: size.width - 28, height: 16)
        footer.font = .systemFont(ofSize: 11)
        footer.textColor = .secondaryLabelColor
        root.addSubview(footer)
    }

    // MARK: 表示・非表示

    func show() {
        search.stringValue = ""
        filter()
        footer.stringValue = AXIsProcessTrusted()
            ? "↑↓ 選択   ⏎ 貼り付け   ⌘⏎ コピーのみ   esc 閉じる"
            : "↑↓ 選択   ⏎ コピー（アクセシビリティを許可すると自動で貼り付けます）   esc 閉じる"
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

    /// 文字入力位置の下 (入らなければ上) に出す。わからなければマウスの位置。
    func origin() -> NSPoint {
        let size = Picker.size
        let anchor = caretRect() ?? NSRect(origin: NSEvent.mouseLocation, size: .zero)
        let screen = NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main!
        let area = screen.visibleFrame
        var y = anchor.minY - size.height - 6
        if y < area.minY { y = anchor.maxY + 6 }
        let x = min(max(anchor.minX, area.minX + 8), area.maxX - size.width - 8)
        return NSPoint(x: x, y: min(max(y, area.minY + 8), area.maxY - size.height - 8))
    }

    // MARK: 検索・キー操作

    func filter() {
        shown = (try? store.items(search: search.stringValue)) ?? []
        if search.stringValue.isEmpty { isEmptyStore = shown.isEmpty }
        expanded = -1
        table.reloadData()
        empty.stringValue = isEmptyStore ? "まだ何も保存されていません" : "該当する項目がありません"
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
        row == expanded ? PickerRow.expandedHeight(shown[row], width: tableView.bounds.width) : Picker.collapsedHeight
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("row")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? PickerRow ?? PickerRow(identifier: id)
        cell.configure(shown[row], expanded: row == expanded)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        expand(table.selectedRow)
    }
}

/// 1行分。閉じている時は概要だけ、広げた時はその下に中身を出す。
final class PickerRow: NSTableCellView {
    static let summaryFont = NSFont.systemFont(ofSize: 13)
    static let codeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
    static let proseFont = NSFont.systemFont(ofSize: 12.5)
    static let maxPreviewLines = 12
    static let inset: CGFloat = 8, boxPadding: CGFloat = 8, iconWidth: CGFloat = 16

    let icon = NSImageView()
    let summary = NSTextField(labelWithString: "")
    let badge = NSTextField(labelWithString: "")
    let box = NSBox()
    let meta = NSTextField(labelWithString: "")
    let body = NSTextField(wrappingLabelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        icon.contentTintColor = .secondaryLabelColor
        icon.symbolConfiguration = .init(pointSize: 11, weight: .regular)
        summary.font = PickerRow.summaryFont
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
        body.lineBreakMode = .byCharWrapping
        body.isSelectable = false
        box.contentView?.addSubview(meta)
        box.contentView?.addSubview(body)
        for v in [icon, summary, badge, box] as [NSView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError() }

    static func font(for it: ClipItem) -> NSFont { it.isProse ? proseFont : codeFont }

    static func bodyWidth(rowWidth: CGFloat) -> CGFloat {
        rowWidth - 2 * inset - 2 * boxPadding - 24 // inset スタイルの左右の余白
    }

    static func expandedHeight(_ it: ClipItem, width: CGFloat) -> CGFloat {
        let font = font(for: it)
        let text = it.attributedContent(font: font, maxLines: maxPreviewLines)
        let rect = text.boundingRect(with: NSSize(width: bodyWidth(rowWidth: width), height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading])
        let bodyHeight = min(ceil(rect.height), font.boundingRectForFont.height * CGFloat(maxPreviewLines + 2))
        return Picker.collapsedHeight + 14 + bodyHeight + 2 * boxPadding + 8
    }

    func configure(_ it: ClipItem, expanded: Bool) {
        icon.image = NSImage(systemSymbolName: it.symbolName, accessibilityDescription: nil)
        summary.stringValue = (it.pinned ? "★ " : "") + it.summary
        if it.risk == .destructive {
            badge.stringValue = "⚠︎ 取り消せない操作"
            badge.textColor = .systemRed
        } else {
            badge.stringValue = it.kindLabel
            badge.textColor = .tertiaryLabelColor
        }
        meta.stringValue = it.metaLine
        body.attributedStringValue = it.attributedContent(font: PickerRow.font(for: it), maxLines: PickerRow.maxPreviewLines)
        setExpanded(expanded)
    }

    func setExpanded(_ expanded: Bool) {
        box.isHidden = !expanded
        summary.font = expanded ? .systemFont(ofSize: 13, weight: .semibold) : PickerRow.summaryFont
        needsLayout = true
    }

    /// 行の高さが変わった時 (広げた・閉じた時) に配置し直す。
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height, line = Picker.collapsedHeight, i = PickerRow.inset
        badge.sizeToFit()
        let badgeWidth = min(badge.frame.width, 140)
        icon.frame = NSRect(x: i, y: h - line + 7, width: PickerRow.iconWidth, height: 16)
        badge.frame = NSRect(x: w - i - badgeWidth, y: h - line + 7, width: badgeWidth, height: 16)
        let summaryX = i + PickerRow.iconWidth + 6
        summary.frame = NSRect(x: summaryX, y: h - line + 6, width: w - summaryX - 2 * i - badgeWidth, height: 18)
        guard !box.isHidden else { return }
        box.frame = NSRect(x: i, y: 6, width: w - 2 * i, height: h - line - 6)
        let inner = box.bounds.insetBy(dx: PickerRow.boxPadding, dy: PickerRow.boxPadding)
        meta.frame = NSRect(x: inner.minX, y: inner.maxY - 13, width: inner.width, height: 13)
        body.frame = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height - 17)
    }
}
