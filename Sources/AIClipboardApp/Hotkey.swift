import AppKit
import Carbon.HIToolbox

/// 呼び出すキーの組み合わせ。
struct KeyCombo: Codable, Equatable {
    static let relevantFlags: NSEvent.ModifierFlags = [.command, .option, .control, .shift]
    static let `default` = KeyCombo(keyCode: UInt32(kVK_ANSI_V), modifiers: NSEvent.ModifierFlags.option.rawValue)

    var keyCode: UInt32
    var modifiers: UInt

    init(keyCode: UInt32, modifiers: UInt) {
        self.keyCode = keyCode
        self.modifiers = modifiers & KeyCombo.relevantFlags.rawValue
    }

    init(event: NSEvent) {
        self.init(keyCode: UInt32(event.keyCode), modifiers: event.modifierFlags.rawValue)
    }

    var flags: NSEvent.ModifierFlags { NSEvent.ModifierFlags(rawValue: modifiers) }

    var carbonModifiers: UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }

    /// ⇧ だけだと普通の文字入力とぶつかるので、⌘・⌥・⌃ のどれかを必須にする。
    var hasRequiredModifier: Bool { !flags.intersection([.command, .option, .control]).isEmpty }

    var label: String { KeyCombo.modifierLabel(flags) + KeyCombo.keyLabel(keyCode) }

    static func modifierLabel(_ flags: NSEvent.ModifierFlags) -> String {
        var s = ""
        if flags.contains(.control) { s += "⌃" }
        if flags.contains(.option) { s += "⌥" }
        if flags.contains(.shift) { s += "⇧" }
        if flags.contains(.command) { s += "⌘" }
        return s
    }

    static let specialKeys: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "Space", kVK_Delete: "⌫", kVK_Escape: "⎋", kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_DownArrow: "↓", kVK_UpArrow: "↑", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
        kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    /// キーボード配列に合わせた表示名。日本語入力中でも英字配列で引く。
    static func keyLabel(_ keyCode: UInt32) -> String {
        if let special = specialKeys[Int(keyCode)] { return special }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "#\(keyCode)" }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        return data.withUnsafeBytes { raw -> String in
            guard let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return "#\(keyCode)" }
            var dead: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var length = 0
            let status = UCKeyTranslate(layout, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                                        OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, chars.count, &length, &chars)
            guard status == noErr, length > 0 else { return "#\(keyCode)" }
            return String(utf16CodeUnits: chars, count: length).uppercased()
        }
    }

    /// よく使われるショートカットとぶつかる組み合わせ。登録はできても普段の操作が壊れるので断る。
    static let reserved: [KeyCombo] = {
        let list: [(Int, NSEvent.ModifierFlags)] = [
            (kVK_ANSI_C, .command), (kVK_ANSI_V, .command), (kVK_ANSI_X, .command), (kVK_ANSI_Z, .command),
            (kVK_ANSI_A, .command), (kVK_ANSI_S, .command), (kVK_ANSI_Q, .command), (kVK_ANSI_W, .command),
            (kVK_ANSI_T, .command), (kVK_ANSI_N, .command), (kVK_ANSI_F, .command), (kVK_Tab, .command),
            (kVK_Space, .command), (kVK_Space, .control), (kVK_ANSI_Z, [.command, .shift]),
        ]
        return list.map { KeyCombo(keyCode: UInt32($0.0), modifiers: $0.1.rawValue) }
    }()
}

/// システム全体で効くショートカットを1つ登録する。登録し直す時は古い登録を解除する。
final class HotkeyManager {
    static let shared = HotkeyManager()

    var action: (() -> Void)?
    private(set) var current: KeyCombo?
    private var ref: EventHotKeyRef?
    private var handlerInstalled = false
    /// キーの記録中は一時的に解除する (今のキーも記録し直せるように)。
    private var suspended: KeyCombo?

    /// 登録できなければ元のキーに戻して false を返す。
    @discardableResult
    func register(_ combo: KeyCombo) -> Bool {
        installHandler()
        let previous = current
        unregister()
        var newRef: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4149_434C), id: 1) // 'AICL'
        if RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, id, GetApplicationEventTarget(), 0, &newRef) == noErr {
            ref = newRef
            current = combo
            suspended = nil
            return true
        }
        if let previous { register(previous) }
        return false
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        current = nil
    }

    func suspend() {
        guard let current else { return }
        suspended = current
        unregister()
    }

    func resume() {
        if current == nil, let suspended { register(suspended) }
        suspended = nil
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotkeyManager.shared.action?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// 設定画面から呼ぶ。登録できたら nil、できなければ理由を返す。
    func apply(_ combo: KeyCombo) -> String? {
        if !combo.hasRequiredModifier { return String(localized: "⌘・⌥・⌃ のどれかと組み合わせてください") }
        if KeyCombo.reserved.contains(combo) { return String(localized: "\(combo.label) はよく使われるショートカットなので使えません") }
        if !register(combo) { return String(localized: "\(combo.label) は他のアプリが使っているため登録できません") }
        return nil
    }
}
