import AppKit
import SwiftUI

/// クリックしてからキーを押すと、その組み合わせを記録する入力欄。
final class HotkeyRecorderView: NSView {
    var combo: KeyCombo = .default { didSet { refresh() } }
    /// 記録したキーを受け入れたら nil、断るなら理由を返す。
    var onRecord: ((KeyCombo) -> String?)?

    private let label = NSTextField(labelWithString: "")
    private let message = NSTextField(labelWithString: "")
    private var recording = false { didSet { refresh() } }
    /// クリックされた時だけ記録を始める。ウィンドウを開いた時に最初のフォーカスが来ても記録しない。
    private var clicked = false
    private var held: NSEvent.ModifierFlags = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        label.alignment = .center
        label.font = .systemFont(ofSize: 13, weight: .medium)
        message.font = .systemFont(ofSize: 11)
        message.textColor = .systemRed
        message.lineBreakMode = .byWordWrapping
        message.maximumNumberOfLines = 2
        for v in [label, message] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            label.heightAnchor.constraint(equalToConstant: 18),
            message.leadingAnchor.constraint(equalTo: leadingAnchor),
            message.trailingAnchor.constraint(equalTo: trailingAnchor),
            message.topAnchor.constraint(equalTo: topAnchor, constant: 34),
        ])
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: 220, height: 60) }
    override var acceptsFirstResponder: Bool { clicked }
    override var canBecomeKeyView: Bool { false }

    override func mouseDown(with event: NSEvent) {
        if recording {
            window?.makeFirstResponder(nil)
        } else {
            clicked = true
            window?.makeFirstResponder(self)
        }
    }

    override func becomeFirstResponder() -> Bool {
        recording = true
        message.stringValue = ""
        HotkeyManager.shared.suspend()
        return true
    }

    override func resignFirstResponder() -> Bool {
        recording = false
        clicked = false
        held = []
        HotkeyManager.shared.resume()
        return true
    }

    /// 記録中のまま画面から外れた時 (オンボーディングで「次へ」を押した時など) は、
    /// resignFirstResponder が呼ばれないので、ここで呼び出すキーを戻す。
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil, recording {
            recording = false
            clicked = false
            held = []
            HotkeyManager.shared.resume()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func flagsChanged(with event: NSEvent) {
        guard recording else { return super.flagsChanged(with: event) }
        held = event.modifierFlags.intersection(KeyCombo.relevantFlags)
        refresh()
    }

    override func keyDown(with event: NSEvent) {
        guard recording else { return super.keyDown(with: event) }
        record(event)
    }

    /// ⌘ 付きのキーは keyDown より先にこちらに来る。
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    private func record(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection(KeyCombo.relevantFlags)
        if Int(event.keyCode) == 53, flags.isEmpty { // esc で取り消し
            window?.makeFirstResponder(nil)
            return
        }
        let candidate = KeyCombo(event: event)
        if let error = onRecord?(candidate) {
            message.stringValue = error
            NSSound.beep()
            return
        }
        combo = candidate
        window?.makeFirstResponder(nil)
    }

    private func refresh() {
        if recording {
            label.stringValue = held.isEmpty ? String(localized: "キーを押してください…") : KeyCombo.modifierLabel(held) + "…"
            label.textColor = .controlAccentColor
        } else {
            label.stringValue = combo.label
            label.textColor = .labelColor
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSRect(x: 0.5, y: bounds.height - 30.5, width: bounds.width - 1, height: 30)
        let path = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
        NSColor.controlBackgroundColor.setFill()
        path.fill()
        (recording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = recording ? 2 : 1
        path.stroke()
    }

    override var isFlipped: Bool { false }
}

/// SwiftUI から使うための包み。
struct HotkeyRecorder: NSViewRepresentable {
    @Binding var combo: KeyCombo

    func makeNSView(context: Context) -> HotkeyRecorderView {
        let view = HotkeyRecorderView()
        view.combo = combo
        view.onRecord = { candidate in
            if let error = HotkeyManager.shared.apply(candidate) { return error }
            DispatchQueue.main.async { combo = candidate }
            return nil
        }
        return view
    }

    func updateNSView(_ view: HotkeyRecorderView, context: Context) {
        if view.combo != combo { view.combo = combo }
    }
}
