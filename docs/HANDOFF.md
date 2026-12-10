# 引き継ぎメモ（2026-12-02、2026-12-10 に ClipStash へ改名）

前のセッションは tag-judge リポジトリの中で始めたため、ここ（`~/ai-clipboard`）に移って続ける。

## 進み具合

| 段階 | 状態 |
|---|---|
| 試作（Python・ブラウザのビューアー・最初の Swift ポップアップ） | 済み。`legacy/` に移した後、2026-12-10 に消した（git の履歴には残っている） |
| M1 土台（ClipCore・MCP・フックの判定・テスト） | 済み |
| M2 アプリ（呼び出すキーの設定・ポップアップ・監視・履歴ウィンドウ・設定・オンボーディング・install・英語対応） | 済み。⌥V で開き Enter で貼れることをユーザーが確認した |
| M3 配布（自己署名・DMG・Sparkle・CI・README） | ほぼ済み。残りは Secrets の登録、CI の初回実行、Sparkle で実際に更新を届ける確認（下記） |
| M4 基準の調整（実際の AI で precision と recall を測る） | 1回目済み。AI 側 precision 0.91 / recall 1.00（下記）。実際の会話で呼ばれるかは未確認 |

- テストは31件すべて成功。フックのシナリオ59件（インライン20件を含む）で precision・recall とも 1.00。ただしシナリオは判定ロジックと同時に作ったもの。

## M4 でやったこと（2026-12-01）

- 登録後の実際の会話で、AI の保存もフックの自動保存も0件だった。原因: フックはコードブロックしか見ないが、実際の回答はインラインコードで渡す。AI もツールを呼ばなかった。
- 基準の正本を `docs/saving-rules.md` にまとめ、`Guidelines.swift` を書き直した（冒頭にいつ呼ぶかの一文、良い例・悪い例、ツールの説明にもきっかけ）。
- フックが依頼文の中のインラインコードも拾うようにした（`HookExtractor.inlineCandidates`）。
- Claude Code には CLAUDE.md を書き換えず、SessionStart フック（`aiclip hook session-start`）で要約を渡す。連携の登録・解除で Stop フックと一緒に入れ外しする。ユーザーの環境にも入っている（改名後の起動で登録し直した時に入った）。
- AI 側の評価: `eval/run.sh`（40件 × 条件 A・B）。結果は `eval/results/`（git に入れない）。新しい文面で A・B とも precision 0.91 / recall 1.00。誤り2件はどちらも境界の例（テストを書いた後に `npm test` を頼んだ: 評価では Bash を渡していないため。EADDRINUSE の意味を聞かれて、調べるコマンドを付けた）。A と B に差はなかった。前の文面との比較はしない（ユーザーと決めた）。
- 評価では `AICLIP_NO_COPY` でクリップボードへのコピーを止め、履歴と作業フォルダは使い捨て、ユーザー設定は読まない。
- git: `main` ブランチ。GitHub の非公開リポジトリ https://github.com/tagokoro/aiclip に push 済み。PR #1（M2〜M4）は 2026-12-09 にマージ済み。2026-12-10 に、公開に備えてコミットの作者のメールアドレスを noreply に書き換え（`git filter-repo --mailmap`、コードは同一）、新しい `tagokoro/aiclip` に push し直した。PR #1〜#3 は前のリポジトリ `tagokoro/aiclip-old`（非公開）に残っている。

## M3 でやったこと

- 自己署名の証明書と Sparkle の鍵は `~/.aiclip-signing` にある（`scripts/make-signing-keys.sh` で作り、改名のたびにフォルダの名前を変えて移した）。ユーザーにバックアップを頼んだ。
- `bundle.sh` は証明書があれば一時的なキーチェーンで署名し、終わったらキーチェーンの検索リストを元に戻す。署名の要件は「`com.aiclip.app` ＋ 証明書」になる。
- **ビルドし直して入れ替えてもアクセシビリティの許可が残ることを確認した**（0.1.0 → 0.1.1、ユーザーが Enter で貼れることを確かめた）。
- ビルドは universal（arm64 と x86_64）。DMG は `hdiutil` で作る（create-dmg は使わない）。
- `scripts/release.sh` が DMG と appcast.xml を `build/release/` に作り、`--publish` で GitHub Release に添付する。appcast は最新のリリースに添付し、アプリは `releases/latest/download/appcast.xml` を見る。
- CI: `.github/workflows/ci.yml`（テストと組み立て）、`release.yml`（タグ v* で署名して公開）。ci.yml は PR #1 で通った（macos-15）。release.yml は Secrets が未登録なのでまだ動かしていない。
- README は英語（`README.md`）と日本語（`README.ja.md`）。画像は `docs/images/`（ポップアップとオンボーディング、日英）。撮り直す時は、サンプルの履歴を入れた一時的な `AICLIP_HOME` で `build/aiclip.app/Contents/MacOS/AiclipApp --show-picker -pickerPosition center -AppleLanguages '(en)'`（または `--onboarding`）を起動し、`screencapture -o -l <ウィンドウ番号>` で撮る。ポップアップは前面から外れると閉じるので、出たらすぐ撮る。

## 今のユーザーの環境

- `~/Applications/aiclip.app` が入っている（2026-12-10）。履歴・設定は Paste Proxy 版から引き継いだ。Paste Proxy 版はゴミ箱へ移した。
- アクセシビリティは aiclip に許可し直してもらう必要がある（許可がないと Enter でクリップボードに入るだけ）。Paste Proxy 版は許可がオフのまま貼れなかった。
- Claude Code・Cursor・VS Code に `aiclip` の名前で登録済み（SessionStart と Stop のフックも）。
- 実際の会話で AI の保存が動いている（2026-12-08 以降に MCP で十数件）。

## v0.2.0 / v0.2.1（2026-12-10）

- Secrets を登録し、タグ v0.2.0 で最初の Release を作った（DMG と appcast.xml）。DMG から入れて、初回起動・⌥V・貼り付けをユーザーが確かめた。
- 見つかった不具合: オンボーディングでキーの枠をクリックしたまま「次へ」を押すと、⌥V が外れたままになる（ビューが外れても resignFirstResponder が呼ばれない）。`HotkeyRecorderView.viewWillMove(toWindow:)` で戻すように直した。
- 起動中にもう一度開くと設定の窓を出すようにした（メニューバーのアイコンが切り欠きに隠れると、開いていないように見えたため）。

## 改名（2026-12-10）: aiclip → ClipStash

- ユーザーの希望で名前を ClipStash にした。画面に出る名前・`ClipStash.app`・履歴の保存先 `~/Library/Application Support/ClipStash`・DMG `ClipStash-<版>.dmg`・Swift のターゲット `ClipStashApp`。CLI・MCP サーバー名は `clipstash`、バンドル ID `com.clipstash.app`、環境変数 `CLIPSTASH_*`、署名の鍵の置き場 `~/.clipstash-signing`（証明書の既定の名前は「ClipStash Self-Signed」）。
- アプリ本体の実行ファイルは `ClipStashApp`（CLI の `clipstash` と大文字小文字だけの違いにはできないため）。
- `PreviousName` の先頭に aiclip を足した（フォルダ `aiclip`、設定 `com.aiclip.app`、登録名 `aiclip`）。Claude Code のフックは、コマンドに `clipstash` か以前の CLI 名 `aiclip`（`PreviousName.commandNames`）が入っていれば自分のものとして入れ替える。
- コードとスクリプトはリポジトリ `tagokoro/clipstash` を指す（Sparkle の appcast、`release.sh`）。**GitHub のリポジトリの改名はまだ**。改名するまで `release.sh --publish` と新しい版の更新確認は動かない。改名すれば、0.2.x が見ている `tagokoro/aiclip` の URL は GitHub が転送する。
- 手元の `~/.aiclip-signing` はまだ移していない。`~/.clipstash-signing` に移すか、`CLIPSTASH_SIGNING_DIR` で指す。
- バンドル ID が変わるので、新しいアプリを入れるとアクセシビリティの許可を取り直す。古い `aiclip.app` は自分で消す（両方起動すると ⌥V を取り合う）。
- README のオンボーディングの画像（`docs/images/onboarding-*.png`）はタイトルに aiclip が写ったまま。撮り直す前にアプリを起動すると、以前の名前の登録を本物の設定ファイルに登録し直すので、ユーザーに確認してから。
- `Guidelines.swift` は名前だけ変えた。`eval/run.sh`（有料）は流していない。

## 次にやること

1. PR #2（改名と「AI が保存したものだけ出す」）をマージする。
2. Secrets（`SIGN_P12_BASE64`・`SIGN_P12_PASSWORD`・`SPARKLE_ED_KEY`）を登録する。秘密鍵を GitHub に送るので、ユーザーに確認してから。
3. Sparkle の更新を実際に確かめる（公開した後）。
4. 紹介動画（`video/`、git の管理外）の名前を直す。
5. 手元のフォルダ名（`~/ai-clipboard`、Orca の作業フォルダ）は旧名のまま。変えるなら Orca 側で。
6. ClipStash への改名の残り（下の「改名（2026-12-10）」）: GitHub のリポジトリ名、署名の鍵のフォルダ、オンボーディングの画像、ユーザーの環境への入れ替え。

## 改名（2026-12-02）

- 名前を「AI Clipboard」から「Paste Proxy」に変えた。画面に出る名前はハイフンでつながない。識別子は `pasteproxy`（MCP サーバー名、バンドル ID `com.pasteproxy.app`、Swift のターゲット `PasteProxyApp`、DMG は `PasteProxy-<版>.dmg`）。CLI の `aiclip` と環境変数 `AICLIP_*` は、プロジェクト全体でこの名前のまま使う（2026-12-09 にユーザーと決めた）。
- 引き継ぎ: 初回起動で旧データフォルダを `~/Library/Application Support/Paste Proxy` に移し（`Store.defaultDirectory`）、旧バンドル ID の設定を新しい設定に写し（`PreviousName.copyDefaults`）、旧名で登録された AI ツールを新しい名前で登録し直す（`AppDelegate` の起動時）。旧名は `Sources/ClipCore/PreviousName.swift` にまとめた。
- バンドル ID が変わるので、新しいアプリを入れるとアクセシビリティの許可を取り直すことになる。旧アプリは自分で消す（両方起動すると ⌥V を取り合う）。
- 証明書は作り直していない。署名者の名前は旧名の「AI Clipboard Self-Signed」のまま。`bundle.sh` は名前でなく一時キーチェーンの最初の証明書を使うようにした。公開前に作り直すなら `make-signing-keys.sh`（既定の名前は「Paste Proxy Self-Signed」）。作り直すと GitHub Secrets も入れ直す。
- GitHub のリポジトリも `tagokoro/pasteproxy` に改名し、`origin` を向け直した。旧 URL は GitHub が転送する。
- 試作版のデータの場所 `~/.ai-clipboard`、リポジトリを置いているフォルダ `~/ai-clipboard` は実在の名前なので変えていない。
- `Guidelines.swift`（AI に渡す文）は名前だけ変えた。`eval/run.sh`（有料）は流していない。

## 途中で決まったこと（計画ファイルにも反映済み）

- MCP の公式 Swift SDK は使わない（Swift 6.1 以上が必要なため）。
- 説明は一文。AI への指示は「日本語で40字程度」、保存時に最初の一文だけ残し、80字で切る。フックは依頼を含む一文を選ぶ。
- ポップアップは2段組みをやめ、「概要の一覧＋選んだ行だけ中身」の形にした。マウスを乗せても選べ、クリック1回で貼り付ける。
- 呼び出すキーは設定画面で記録して変える（config.json の手書きはやめた）。
- 英語対応は `Resources/Localizable.xcstrings`（原文は日本語、訳は英語）。画面の文字列を足したら `scripts/sync-strings.sh` で集め、英語の訳を埋める。`bundle.sh` が `.lproj` にしてアプリに入れる。日本語でも英語でもない環境では英語で出す（`CFBundleDevelopmentRegion` が en）。
- 日本語の表（ja.lproj）は `bundle.sh` が原文をそのまま値にして全部の文字列で作る。空や欠けがあると、日本語の環境でも開発言語の英語の表から引かれる（実際に起きた）。
- 設定画面: 一般（キー・ログイン時に起動・監視）/ 表示（ポップアップの件数・AI が保存したものだけ出す・一覧に出す情報・詰め具合・明るさ・出す位置）/ プライバシー / 履歴（保存件数・期間・削除）/ 連携 / アップデート。ポップアップの歯車か ⌘, で開く。
- AppKit の文字列と ClipCore で画面に出る文字列は `String(localized:)` にする。SwiftUI の `Text("…")` はそのままで訳される。

## 改名（2026-12-09）: Paste Proxy → aiclip

- ユーザーの希望で、名前をプロジェクト全体で `aiclip` にそろえた。画面に出る名前、`aiclip.app`、バンドル ID `com.aiclip.app`、MCP サーバー名 `aiclip`、DMG `aiclip-<版>.dmg`、Swift のターゲット `AiclipApp`、署名の鍵の置き場 `~/.aiclip-signing`、リポジトリ `tagokoro/aiclip`。
- アプリ本体の実行ファイルは `AiclipApp`。同じフォルダに CLI の `aiclip` があり、macOS のファイル名は大文字小文字を区別しないので、`Aiclip` にはできない。
- `PreviousName` は以前の名前を新しい順に並べたリストにした。履歴は最も新しい名前のフォルダを移し、設定は新しい名前の値を優先して写し、AI ツールの登録は `pasteproxy` と `ai-clipboard` のどちらも登録し直す。
- 上の「改名（2026-12-02）」の節は、その時点の記録。
- 2026-12-10 に ClipStash へ改名した（上の「改名（2026-12-10）」）。それより前の節の aiclip は、その時点の名前。
