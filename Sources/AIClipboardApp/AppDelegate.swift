import AppKit
import ClipCore
import Combine
import notify
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let settings = AppSettings.shared
    var store: Store!
    var picker: Picker!
    var watcher: ClipboardWatcher!
    var history: HistoryModel!
    var integrations: Integrations!
    var statusItem: NSStatusItem!
    var hotkeyMenuItem: NSMenuItem!
    var windows: [String: NSWindow] = [:]
    var subscriptions: Set<AnyCancellable> = []
    var notifyToken: Int32 = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try Store()
        } catch {
            let alert = NSAlert()
            alert.messageText = "履歴を開けませんでした"
            alert.informativeText = "\(error)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        settings.migrateLegacy(into: store)
        integrations = Integrations(aiclipPath: AppDelegate.aiclipPath)
        picker = Picker(store: store)
        history = HistoryModel(store: store)
        watcher = ClipboardWatcher(store: store, settings: settings)

        setUpMenu()
        HotkeyManager.shared.action = { [weak self] in self?.picker.toggle() }
        if !HotkeyManager.shared.register(settings.hotkey) {
            HotkeyManager.shared.register(.default)
        }
        settings.$hotkey.sink { [weak self] combo in self?.hotkeyMenuItem?.title = "履歴を開く（\(combo.label)）" }
            .store(in: &subscriptions)
        settings.$watchEnabled.sink { [weak self] on in on ? self?.watcher.start() : self?.watcher.stop() }
            .store(in: &subscriptions)

        // CLI (MCP・フック) が書き込んだら履歴ウィンドウを更新する
        notify_register_dispatch(Store.changedNotification, &notifyToken, .main) { [weak self] _ in
            self?.history.reload()
        }

        let args = CommandLine.arguments
        if !settings.onboarded || args.contains("--onboarding") { openOnboarding() }
        if args.contains("--show-picker") { picker.show() }
        if args.contains("--history") { openHistory() }
        if args.contains("--settings") { openSettings() }
    }

    /// アプリに同梱した aiclip。開発中 (swift run) は同じビルドフォルダのものを使う。
    static var aiclipPath: String {
        let bundled = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/aiclip")
        if FileManager.default.isExecutableFile(atPath: bundled.path) { return bundled.path }
        let sibling = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("aiclip")
        return sibling.path
    }

    // MARK: - メニューバー

    func setUpMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "AI Clipboard")
        let menu = NSMenu()
        hotkeyMenuItem = menu.addItem(withTitle: "履歴を開く", action: #selector(openPicker), keyEquivalent: "")
        menu.addItem(withTitle: "履歴ウィンドウ…", action: #selector(openHistory), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "設定…", action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "はじめの設定をやり直す…", action: #selector(openOnboarding), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "AI Clipboard を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        statusItem.menu = menu
    }

    @objc func openPicker() {
        // メニューを閉じきってから出さないと、すぐ非アクティブ扱いで閉じてしまう
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.picker.show() }
    }

    @objc func openHistory() {
        history.reload()
        showWindow("history", title: "AI Clipboard の履歴", content: HistoryView(model: history), resizable: true)
    }

    @objc func openSettings() {
        showWindow("settings", title: "AI Clipboard の設定",
                   content: SettingsView(settings: settings, store: store, integrations: integrations))
    }

    @objc func openOnboarding() {
        showWindow("onboarding", title: "AI Clipboard へようこそ",
                   content: OnboardingView(settings: settings, integrations: integrations) { [weak self] in
                       self?.windows["onboarding"]?.close()
                   })
    }

    /// SwiftUI の画面を普通のウィンドウで開く。メニューバー常駐アプリなので、開く時に前面に出す。
    func showWindow<V: View>(_ key: String, title: String, content: V, resizable: Bool = false) {
        if let window = windows[key] {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: content))
        window.title = title
        window.styleMask = resizable ? [.titled, .closable, .miniaturizable, .resizable] : [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        windows[key] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
