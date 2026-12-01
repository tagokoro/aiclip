import AppKit
import Carbon.HIToolbox

/// 文字入力位置 (AppKit 座標)。アクセシビリティの許可がない、またはアプリが教えてくれない時は nil。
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

/// 最前面のアプリに ⌘V を送る。アクセシビリティの許可が要る。
func pasteIntoFrontApp() {
    let source = CGEventSource(stateID: .combinedSessionState)
    for keyDown in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
        event?.flags = .maskCommand
        event?.post(tap: .cghidEventTap)
    }
}
