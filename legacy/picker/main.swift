// AI Clipboard Picker — ショートカットでカーソルのそばに履歴を出し、説明を見ながら選んで貼り付ける。
// 履歴は aiclip.py (MCP / フック / クリップボード監視) が書く ~/.ai-clipboard/history.jsonl を読む。

import AppKit
import Carbon.HIToolbox

let storeDir: URL = {
    if let home = ProcessInfo.processInfo.environment["AICLIP_HOME"] { return URL(fileURLWithPath: home) }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".ai-clipboard")
}()

// MARK: - 履歴

struct Item: Decodable {
    let id: String
    let created_at: Double
    let title: String
    let description: String?
    let language: String?
    let kind: String?
    let source: String?
    let prompt: String?
    let content: String
    let pinned: Bool?

    var kindLabel: String {
        if let lang = language, !lang.isEmpty { return lang }
        return ["code": "コード", "command": "コマンド", "text": "文章", "answer": "回答全文"][kind ?? ""] ?? "文章"
    }
}

func loadItems() -> [Item] {
    guard let text = try? String(contentsOf: storeDir.appendingPathComponent("history.jsonl"), encoding: .utf8) else { return [] }
    let decoder = JSONDecoder()
    let items = text.split(separator: "\n").compactMap { try? decoder.decode(Item.self, from: Data($0.utf8)) }
    return items.sorted {
        let (a, b) = ($0.pinned ?? false, $1.pinned ?? false)
        return a != b ? a : $0.created_at > $1.created_at
    }
}

func truncate(_ s: String, _ limit: Int) -> String {
    s.count <= limit ? s : String(s.prefix(limit - 1)) + "…"
}

func ago(_ t: Double) -> String {
    let s = Date().timeIntervalSince1970 - t
    if s < 60 { return "たった今" }
    if s < 3600 { return "\(Int(s / 60))分前" }
    if s < 86400 { return "\(Int(s / 3600))時間前" }
    let f = DateFormatter()
    f.dateFormat = "M/d HH:mm"
    return f.string(from: Date(timeIntervalSince1970: t))
}

// MARK: - ショートカット設定 (~/.ai-clipboard/config.json の "hotkey"、既定は option+v)

let keyCodes: [String: Int] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
    "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
    "9": 25, "7": 26, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40,
    ";": 41, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "space": 49,
]

struct Hotkey {
    var keyCode: UInt32 = 9
    var modifiers: UInt32 = UInt32(optionKey)
    var label = "⌥V"

    static func load() -> Hotkey {
        let url = storeDir.appendingPathComponent("config.json")
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let spec = obj["hotkey"] as? String else { return Hotkey() }
        var hk = Hotkey(keyCode: 0, modifiers: 0, label: "")
        var found = false
        for part in spec.lowercased().split(separator: "+").map(String.init) {
            switch part {
            case "cmd", "command": hk.modifiers |= UInt32(cmdKey); hk.label += "⌘"
            case "opt", "option", "alt": hk.modifiers |= UInt32(optionKey); hk.label += "⌥"
            case "ctrl", "control": hk.modifiers |= UInt32(controlKey); hk.label += "⌃"
            case "shift": hk.modifiers |= UInt32(shiftKey); hk.label += "⇧"
            default:
                guard let code = keyCodes[part] else { continue }
                hk.keyCode = UInt32(code); hk.label += part.uppercased(); found = true
            }
        }
        return found && hk.modifiers != 0 ? hk : Hotkey()
    }
}

var hotkeyAction: (() -> Void)?

func registerHotkey(_ hk: Hotkey) -> Bool {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
        DispatchQueue.main.async { hotkeyAction?() }
        return noErr
    }, 1, &spec, nil, nil)
    var ref: EventHotKeyRef?
    let id = EventHotKeyID(signature: OSType(0x4149_434C), id: 1) // 'AICL'
    return RegisterEventHotKey(hk.keyCode, hk.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr
}

// MARK: - 文字入力位置 (取れなければマウス位置)

func caretRect() -> NSRect? {
    let system = AXUIElementCreateSystemWide()
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
          let focused else { return nil }
    let element = focused as! AXUIElement
    var range: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
          let range else { return nil }
    var bounds: CFTypeRef?
    guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString,
                                                     range, &bounds) == .success,
          let bounds else { return nil }
    var rect = CGRect.zero
    AXValueGetValue(bounds as! AXValue, .cgRect, &rect)
    if rect.origin == .zero { return nil }
    // AX は左上原点、AppKit は左下原点なので反転する
    let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
    let flipped = NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: max(rect.width, 1), height: max(rect.height, 1))
    return NSScreen.screens.contains { $0.frame.intersects(flipped) } ? flipped : nil
}

func pasteIntoFrontApp() {
    let source = CGEventSource(stateID: .combinedSessionState)
    for keyDown in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
    }
}

// MARK: - ポップアップ
//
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
    let panel: PickerPanel
    let search = NSSearchField()
    let table = HoverTableView()
    let empty = NSTextField(labelWithString: "")
    let footer = NSTextField(labelWithString: "")
    var all: [Item] = []
    var shown: [Item] = []
    var expanded = -1

    override init() {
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
        all = loadItems()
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
        let q = search.stringValue.lowercased().trimmingCharacters(in: .whitespaces)
        shown = q.isEmpty ? all : all.filter {
            [$0.title, $0.description ?? "", $0.content, $0.prompt ?? ""].contains { $0.lowercased().contains(q) }
        }
        expanded = -1
        table.reloadData()
        empty.stringValue = all.isEmpty ? "まだ何も保存されていません" : "該当する項目がありません"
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
            (table.view(atColumn: 0, row: r, makeIfNecessary: false) as? RowView)?.setExpanded(r == expanded)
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
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.content, forType: .string)
        hide()
        if pasting && AXIsProcessTrusted() {
            // ポップアップが閉じて元のアプリにキー入力が戻ってから ⌘V を送る
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { pasteIntoFrontApp() }
        }
    }

    // MARK: 一覧

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        row == expanded ? RowView.expandedHeight(shown[row], width: tableView.bounds.width) : Picker.collapsedHeight
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("row")
        let cell = tableView.makeView(withIdentifier: id, owner: nil) as? RowView ?? RowView(identifier: id)
        cell.configure(shown[row], expanded: row == expanded)
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        expand(table.selectedRow)
    }
}

/// 1行分。閉じている時は概要だけ、広げた時はその下に中身を出す。
final class RowView: NSTableCellView {
    static let summaryFont = NSFont.systemFont(ofSize: 13)
    static let metaFont = NSFont.systemFont(ofSize: 10.5)
    static let codeFont = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
    static let proseFont = NSFont.systemFont(ofSize: 12.5)
    static let maxPreviewLines = 12
    static let inset: CGFloat = 8, boxPadding: CGFloat = 8

    let summary = NSTextField(labelWithString: "")
    let badge = NSTextField(labelWithString: "")
    let box = NSBox()
    let meta = NSTextField(labelWithString: "")
    let body = NSTextField(wrappingLabelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        summary.font = RowView.summaryFont
        summary.lineBreakMode = .byTruncatingTail
        badge.font = .systemFont(ofSize: 10, weight: .medium)
        badge.textColor = .tertiaryLabelColor
        badge.alignment = .right
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = 6
        box.fillColor = NSColor.textBackgroundColor.withAlphaComponent(0.55)
        box.contentViewMargins = .zero
        meta.font = RowView.metaFont
        meta.textColor = .secondaryLabelColor
        body.lineBreakMode = .byCharWrapping
        body.isSelectable = false
        box.contentView?.addSubview(meta)
        box.contentView?.addSubview(body)
        for v in [summary, badge, box] as [NSView] { addSubview(v) }
    }

    required init?(coder: NSCoder) { fatalError() }

    static func summaryText(_ it: Item) -> String {
        let d = it.description ?? ""
        return (it.pinned == true ? "★ " : "") + (d.isEmpty ? it.title : d)
    }

    static func isProse(_ it: Item) -> Bool { it.kind == "text" || it.kind == "answer" }

    /// 長い中身は先頭の数行だけ見せる。
    static func previewText(_ it: Item) -> String {
        let lines = it.content.split(separator: "\n", omittingEmptySubsequences: false)
        let head = lines.prefix(maxPreviewLines).map { truncate(String($0), 300) }.joined(separator: "\n")
        return lines.count > maxPreviewLines ? head + "\n… 他 \(lines.count - maxPreviewLines) 行" : head
    }

    static func metaText(_ it: Item) -> String {
        let lines = it.content.split(separator: "\n", omittingEmptySubsequences: false).count
        return "\(it.kindLabel) · \(lines)行 · \(ago(it.created_at))" + (it.source == "mcp" ? " · AI が説明" : "")
    }

    static func bodyHeight(_ it: Item, width: CGFloat) -> CGFloat {
        let font = isProse(it) ? proseFont : codeFont
        let text = previewText(it) as NSString
        let rect = text.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude),
                                     options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font])
        return min(ceil(rect.height), font.boundingRectForFont.height * CGFloat(maxPreviewLines + 2))
    }

    static func bodyWidth(rowWidth: CGFloat) -> CGFloat {
        rowWidth - 2 * inset - 2 * boxPadding - 24 // inset スタイルの左右の余白
    }

    static func expandedHeight(_ it: Item, width: CGFloat) -> CGFloat {
        Picker.collapsedHeight + 14 + bodyHeight(it, width: bodyWidth(rowWidth: width)) + 2 * boxPadding + 8
    }

    func configure(_ it: Item, expanded: Bool) {
        summary.stringValue = RowView.summaryText(it)
        badge.stringValue = it.kindLabel
        meta.stringValue = RowView.metaText(it)
        body.font = RowView.isProse(it) ? RowView.proseFont : RowView.codeFont
        body.stringValue = RowView.previewText(it)
        setExpanded(expanded)
    }

    func setExpanded(_ expanded: Bool) {
        box.isHidden = !expanded
        summary.font = expanded ? .systemFont(ofSize: 13, weight: .semibold) : RowView.summaryFont
        needsLayout = true
    }

    /// 行の高さが変わった時 (広げた・閉じた時) に配置し直す。
    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let w = bounds.width, h = bounds.height, line = Picker.collapsedHeight
        badge.sizeToFit()
        let badgeWidth = min(badge.frame.width, 90)
        badge.frame = NSRect(x: w - RowView.inset - badgeWidth, y: h - line + 7, width: badgeWidth, height: 16)
        summary.frame = NSRect(x: RowView.inset, y: h - line + 6, width: w - 3 * RowView.inset - badgeWidth, height: 18)
        guard !box.isHidden else { return }
        box.frame = NSRect(x: RowView.inset, y: 6, width: w - 2 * RowView.inset, height: h - line - 6)
        let inner = box.bounds.insetBy(dx: RowView.boxPadding, dy: RowView.boxPadding)
        meta.frame = NSRect(x: inner.minX, y: inner.maxY - 13, width: inner.width, height: 13)
        body.frame = NSRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height - 17)
    }
}

// MARK: - アプリ本体 (メニューバー常駐)

final class AppDelegate: NSObject, NSApplicationDelegate {
    let picker = Picker()
    var statusItem: NSStatusItem!
    let hotkey = Hotkey.load()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "AI Clipboard")
        let menu = NSMenu()
        menu.addItem(withTitle: "履歴を開く（\(hotkey.label)）", action: #selector(openPicker), keyEquivalent: "").target = self
        menu.addItem(withTitle: "ブラウザで一覧を開く", action: #selector(openViewer), keyEquivalent: "").target = self
        menu.addItem(withTitle: "アクセシビリティの設定を開く…", action: #selector(openAccessibility), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        hotkeyAction = { [weak self] in self?.togglePicker() }
        if !registerHotkey(hotkey) {
            let alert = NSAlert()
            alert.messageText = "ショートカット \(hotkey.label) を登録できませんでした"
            alert.informativeText = "他のアプリが使っている可能性があります。\(storeDir.path)/config.json の \"hotkey\" で変更できます。"
            alert.runModal()
        }
        // ⌘V を送る・文字入力位置を調べるためにアクセシビリティの許可が要る (初回だけ確認ダイアログが出る)
        if !CommandLine.arguments.contains("--no-prompt") {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }

        if CommandLine.arguments.contains("--show") { picker.show() }
    }

    func togglePicker() {
        picker.panel.isVisible ? picker.hide() : picker.show()
    }

    @objc func openPicker() {
        // メニューを閉じきってから出さないと、すぐ非アクティブ扱いで閉じてしまう
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.picker.show() }
    }

    @objc func openViewer() {
        let port = ProcessInfo.processInfo.environment["AICLIP_PORT"] ?? "8765"
        NSWorkspace.shared.open(URL(string: "http://127.0.0.1:\(port)")!)
    }

    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
