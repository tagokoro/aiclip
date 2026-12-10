import AppKit
import ClipCore
import Combine
import notify
import Sparkle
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
    /// 保存期間を過ぎたものを消す。削除は追加の時にも走るが、何もコピーしない間も手でコピーしたものを残さないように
    var pruneTimer: Timer?
    /// 自動更新。Info.plist に SUFeedURL がある時 (bundle.sh で組み立てたアプリ) だけ動かす
    let updater = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
    var canUpdate: Bool { Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            store = try Store()
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "履歴を開けませんでした")
            alert.informativeText = "\(error)"
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        settings.migrateLegacy(into: store)
        integrations = Integrations(clipstashPath: AppDelegate.clipstashPath)
        // 改名前の名前で登録した AI ツールは、新しい名前とこのアプリの clipstash で登録し直す
        for client in Integrations.Client.allCases where integrations.hasPreviousRegistration(client) {
            try? integrations.install(client)
        }
        picker = Picker(store: store, settings: settings)
        picker.onSettings = { [weak self] in self?.openSettings() }
        history = HistoryModel(store: store)
        watcher = ClipboardWatcher(store: store, settings: settings)
        try? store.prune()
        pruneTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            try? self?.store.prune()
            Store.postChanged()
        }

        if canUpdate { updater.startUpdater() }
        setUpMenu()
        HotkeyManager.shared.action = { [weak self] in self?.picker.toggle() }
        if !HotkeyManager.shared.register(settings.hotkey) {
            HotkeyManager.shared.register(.default)
        }
        settings.$hotkey.sink { [weak self] combo in self?.hotkeyMenuItem?.title = String(localized: "履歴を開く（\(combo.label)）") }
            .store(in: &subscriptions)
        settings.$appearance.sink { NSApp.appearance = $0.nsAppearance }
            .store(in: &subscriptions)
        settings.$watchEnabled.sink { [weak self] on in
            if on {
                self?.watcher.start()
            } else {
                self?.watcher.stop()
                // 記録しない設定なら、残っている手でコピーしたもの (ピン留め以外) も消す。起動時にも消す
                try? self?.store.delete(source: .watch)
            }
        }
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

    /// 起動中にもう一度開かれたら設定を出す。メニューバーのアイコンが隠れていても、開いたことがわかるように。
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { openSettings() }
        return true
    }

    /// アプリに同梱した clipstash。開発中 (swift run) は同じビルドフォルダのものを使う。
    static var clipstashPath: String {
        let bundled = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/clipstash")
        if FileManager.default.isExecutableFile(atPath: bundled.path) { return bundled.path }
        let sibling = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("clipstash")
        return sibling.path
    }

    // MARK: - メニューバー

    /// メニューバーのアイコン。bundle.sh がアプリに入れた MenuBarIcon.png (テンプレート画像、@2x も) を使い、
    /// なければ (swift run の時など) システムの記号にする。
    static var menuBarIcon: NSImage? {
        if let image = Bundle.main.image(forResource: "MenuBarIcon") {
            image.size = NSSize(width: 18, height: 18)
            image.isTemplate = true
            image.accessibilityDescription = "ClipStash"
            return image
        }
        return NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "ClipStash")
    }

    func setUpMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = AppDelegate.menuBarIcon
        let menu = NSMenu()
        hotkeyMenuItem = menu.addItem(withTitle: String(localized: "履歴を開く"), action: #selector(openPicker), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "履歴ウィンドウ…"), action: #selector(openHistory), keyEquivalent: "")
        menu.addItem(.separator())
        let settingsItem = menu.addItem(withTitle: String(localized: "設定…"), action: #selector(openSettings), keyEquivalent: ",")
        menu.addItem(withTitle: String(localized: "はじめの設定をやり直す…"), action: #selector(openOnboarding), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "ClipStash を終了"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        for item in menu.items where item.action != #selector(NSApplication.terminate(_:)) { item.target = self }
        if canUpdate {
            let check = NSMenuItem(title: String(localized: "アップデートを確認…"),
                                   action: #selector(SPUStandardUpdaterController.checkForUpdates(_:)), keyEquivalent: "")
            check.target = updater
            menu.insertItem(check, at: menu.index(of: settingsItem) + 1)
        }
        statusItem.menu = menu
    }

    @objc func openPicker() {
        // メニューを閉じきってから出さないと、すぐ非アクティブ扱いで閉じてしまう
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.picker.show() }
    }

    @objc func openHistory() {
        history.reload()
        showWindow("history", title: String(localized: "ClipStash の履歴"), content: HistoryView(model: history), resizable: true)
    }

    @objc func openSettings() {
        showWindow("settings", title: String(localized: "ClipStash の設定"),
                   content: SettingsView(settings: settings, store: store, integrations: integrations,
                                         updater: canUpdate ? updater.updater : nil))
    }

    @objc func openOnboarding() {
        showWindow("onboarding", title: String(localized: "ClipStash へようこそ"),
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
