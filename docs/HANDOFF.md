# 引き継ぎメモ（2026-12-01）

前のセッションは tag-judge リポジトリの中で始めたため、ここ（`~/ai-clipboard`）に移って続ける。

## 進み具合

| 段階 | 状態 |
|---|---|
| 試作（Python・ブラウザのビューアー・最初の Swift ポップアップ） | 済み。`legacy/` に移した |
| M1 土台（ClipCore・MCP・フックの判定・テスト） | 済み |
| M2 アプリ（呼び出すキーの設定・ポップアップ・監視・履歴ウィンドウ・設定・オンボーディング・install・英語対応） | 済み。⌥V で開き Enter で貼れることをユーザーが確認した |
| M3 配布（自己署名・DMG・Sparkle・CI・README） | ほぼ済み。残りは Secrets の登録、CI の初回実行、Sparkle で実際に更新を届ける確認（下記） |
| M4 基準の調整（実際の AI で precision と recall を測る） | 1回目済み。AI 側 precision 0.91 / recall 1.00（下記）。実際の会話で呼ばれるかは未確認 |

- テストは31件すべて成功。フックのシナリオ59件（インライン20件を含む）で precision・recall とも 1.00。ただしシナリオは判定ロジックと同時に作ったもの。

## M4 でやったこと（2026-12-01）

- 登録後の実際の会話で、AI の保存もフックの自動保存も0件だった。原因: フックはコードブロックしか見ないが、実際の回答はインラインコードで渡す。AI もツールを呼ばなかった。
- 基準の正本を `docs/saving-rules.md` にまとめ、`Guidelines.swift` を書き直した（冒頭にいつ呼ぶかの一文、良い例・悪い例、ツールの説明にもきっかけ）。
- フックが依頼文の中のインラインコードも拾うようにした（`HookExtractor.inlineCandidates`）。
- Claude Code には CLAUDE.md を書き換えず、SessionStart フック（`aiclip hook session-start`）で要約を渡す。連携の登録・解除で Stop フックと一緒に入れ外しする。**ユーザーの環境には、まだ入っていない**（連携から接続し直してもらう必要がある）。
- AI 側の評価: `eval/run.sh`（40件 × 条件 A・B）。結果は `eval/results/`（git に入れない）。新しい文面で A・B とも precision 0.91 / recall 1.00。誤り2件はどちらも境界の例（テストを書いた後に `npm test` を頼んだ: 評価では Bash を渡していないため。EADDRINUSE の意味を聞かれて、調べるコマンドを付けた）。A と B に差はなかった。前の文面との比較はしていない。
- 評価では `AICLIP_NO_COPY` でクリップボードへのコピーを止め、履歴と作業フォルダは使い捨て、ユーザー設定は読まない。
- git: `main` ブランチ。GitHub の非公開リポジトリ https://github.com/tagokoro/ai-clipboard に push 済み。

## M3 でやったこと

- 自己署名の証明書と Sparkle の鍵は `~/.ai-clipboard-signing` にある（`scripts/make-signing-keys.sh` で作った）。ユーザーにバックアップを頼んだ。
- `bundle.sh` は証明書があれば一時的なキーチェーンで署名し、終わったらキーチェーンの検索リストを元に戻す。署名の要件は「`com.aiclipboard.app` ＋ 証明書」になる。
- **ビルドし直して入れ替えてもアクセシビリティの許可が残ることを確認した**（0.1.0 → 0.1.1、ユーザーが Enter で貼れることを確かめた）。
- ビルドは universal（arm64 と x86_64）。DMG は `hdiutil` で作る（create-dmg は使わない）。
- `scripts/release.sh` が DMG と appcast.xml を `build/release/` に作り、`--publish` で GitHub Release に添付する。appcast は最新のリリースに添付し、アプリは `releases/latest/download/appcast.xml` を見る。
- CI: `.github/workflows/ci.yml`（テストと組み立て）、`release.yml`（タグ v* で署名して公開）。どちらもまだ GitHub で動かしていない。
- README は英語（`README.md`）と日本語（`README.ja.md`）。初回起動の案内の画像はまだない。

## 今のユーザーの環境

- `~/Applications/AI Clipboard.app`（バンドル ID `com.aiclipboard.app`、自己署名の証明書で署名）を入れて起動済み。アクセシビリティは許可済み。
- AI ツールへの登録はまだ（`aiclip status` で4つとも未登録）。ユーザーがオンボーディングか設定画面の「連携」から接続する予定。

## 次にやること

1. ここまでの変更をコミットする（ユーザーに確認してから）。
2. Secrets（`SIGN_P12_BASE64`・`SIGN_P12_PASSWORD`・`SPARKLE_ED_KEY`）を登録する。秘密鍵を GitHub に送るので、ユーザーに確認してから。
3. push して CI を動かす。macOS ランナーで `swift test` と `bundle.sh` が通るか見る。
4. Sparkle の更新を実際に確かめる。リポジトリが非公開だとアプリから appcast を取りに行けないので、公開した後か、別の場所に置いて試す。
5. README の初回起動の案内に画像を足す。アプリ名を決める（「Claude」は入れない）。
6. M4 の続き: ユーザーに Claude Code を接続し直してもらい、実際の会話で保存されるか見る。必要なら前の文面と比べる。

## 途中で決まったこと（計画ファイルにも反映済み）

- MCP の公式 Swift SDK は使わない（Swift 6.1 以上が必要なため）。
- 説明は一文。AI への指示は「日本語で40字程度」、保存時に最初の一文だけ残し、80字で切る。フックは依頼を含む一文を選ぶ。
- ポップアップは2段組みをやめ、「概要の一覧＋選んだ行だけ中身」の形にした。マウスを乗せても選べ、クリック1回で貼り付ける。
- 呼び出すキーは設定画面で記録して変える（config.json の手書きはやめた）。
- 英語対応は `Resources/Localizable.xcstrings`（原文は日本語、訳は英語）。画面の文字列を足したら `scripts/sync-strings.sh` で集め、英語の訳を埋める。`bundle.sh` が `.lproj` にしてアプリに入れる。日本語でも英語でもない環境では英語で出す（`CFBundleDevelopmentRegion` が en）。
- 日本語の表（ja.lproj）は `bundle.sh` が原文をそのまま値にして全部の文字列で作る。空や欠けがあると、日本語の環境でも開発言語の英語の表から引かれる（実際に起きた）。
- 設定画面: 一般（キー・ログイン時に起動・監視）/ 表示（ポップアップの件数・一覧に出す情報・詰め具合・明るさ・出す位置）/ プライバシー / 履歴（保存件数・期間・削除）/ 連携 / アップデート。ポップアップの歯車か ⌘, で開く。
- AppKit の文字列と ClipCore で画面に出る文字列は `String(localized:)` にする。SwiftUI の `Text("…")` はそのままで訳される。
