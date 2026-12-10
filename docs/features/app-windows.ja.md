[English](app-windows.md) | 日本語

# アプリの画面

ポップアップ以外の、メニューバー常駐アプリの画面です。ポップアップは [ポップアップ](picker.ja.md) を見てください。

## メニューバー

Dock には出さず（`LSUIElement`）、メニューバーのアイコンから次を開きます: 履歴を開く（ポップアップ）、履歴ウィンドウ、設定、アップデートの確認、はじめの設定をやり直す、終了。

メニューバーのアイコンはテンプレート画像（`MenuBarIcon.png`）で、メニューバーの明るさに合わせて macOS が黒か白で描きます。`swift run` の時のように見つからない時は、システムの記号を使います。

起動中にもう一度アプリを開くと設定を出します。メニューバーのアイコンが切り欠きなどに隠れていても、開いたことがわかるようにするためです。

## 履歴ウィンドウ

左に一覧と検索、右に選んだ項目の詳細を出します。コピー、ピン留め、削除ができます。`risk: destructive` の項目には赤い印と注意書きを、`placeholders` がある項目には置き換えが必要な箇所を出します。CLI が書き込んだ時は、[履歴の保存](history-store.ja.md) の通知を受けて更新します。

## 設定

ポップアップの歯車、⌘,、メニューから開きます。

| タブ | 内容 |
|---|---|
| 一般 | 呼び出すキー、ログイン時に起動（`SMAppService`） |
| 表示 | ポップアップに出す件数、一覧に出す情報、行の詰め具合、明るさ、出す位置 |
| プライバシー | 手でコピーしたものも履歴に入れる（非推奨と表示。オフにすると記録済みのものも消す。[クリップボード監視](clipboard-watcher.ja.md)）、記録しないアプリ（記録している時だけ操作できる） |
| 履歴 | 保存する件数と期間、手でコピーしたものを保存する期間（既定1日）、履歴の削除（ピン留めを残すか選べる） |
| 連携 | AI ツールごとの接続・解除（[AI ツールへの登録](integrations.ja.md)） |
| アップデート | 自動で確認するか、自動でインストールするか、今すぐ確認 |

設定は UserDefaults（ドメイン `com.clipstash.app`）に保存します。CLI も件数と期間を読むので、アプリと CLI で同じドメインを使います。

## オンボーディング

初回起動時に出します。メニューの「はじめの設定をやり直す」でもう一度出せます。

<img src="../images/onboarding-ja.png" width="480" alt="オンボーディングの最初の画面">

1. **アクセシビリティの許可**: システム設定を開くボタンと、許可されたかの表示。「あとで」で飛ばせます。
2. **呼び出すキー**: 設定画面と同じ入力欄。
3. **AI ツールと接続**: 入っていそうなツールに最初からチェックが入っています。接続に失敗したツールがあれば画面に残し、直してもらいます。

## アップデート

Sparkle 2 で自動更新します。`Info.plist` に `SUFeedURL` がある時（`scripts/bundle.sh` で組み立てたアプリ）だけ動き、`swift run` で起動した時は動きません。配信のしくみは [リリース](../development/releasing.ja.md) にあります。

## 画面の言語

日本語と英語に対応しています。日本語でも英語でもない環境では英語で出します。詳しくは [翻訳](../development/localization.ja.md)。

## コード

- `Sources/ClipStashApp/AppDelegate.swift`: 起動、メニュー、ウィンドウ、通知の受け取り、アップデート
- `Sources/ClipStashApp/HistoryView.swift`
- `Sources/ClipStashApp/SettingsView.swift`、`Sources/ClipStashApp/Settings.swift`
- `Sources/ClipStashApp/OnboardingView.swift`

## 起動の引数（開発用）

| 引数 | 内容 |
|---|---|
| `--onboarding` | オンボーディングを出す |
| `--show-picker` | ポップアップを出す |
| `--history` | 履歴ウィンドウを出す |
| `--settings` | 設定を出す |

UserDefaults の値も引数で上書きできます（例: `-pickerPosition center -AppleLanguages '(en)'`）。スクリーンショットを撮る時に使います。
