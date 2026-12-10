# ClipStash を一般配布できる形にし、AI が保存する判断基準を設計する

## Context

今の ClipStash は自分の Mac だけで動く試作です。
- `~/ai-clipboard/aiclip.py`: MCP サーバー、Stop フック、クリップボード監視、ブラウザ用ビューアー
- `~/ai-clipboard/picker/main.swift`: ⌥V で開くポップアップ

一般の人に配るには、次の問題があります。

- **Python が要る**: 今の macOS には Python が標準で入っていません。
- **署名していない**: アプリがアドホック署名なので、配っても Gatekeeper に止められます。ビルドし直すとアクセシビリティの許可も外れます。
- **設定が手作業**: MCP とフックの登録を自分で書く必要があります。
- **履歴ファイルの同時書き込みに弱い**: JSONL を複数のプロセスが書き換えるので、壊れる恐れがあります。
- **localhost の HTTP サーバーを開けている**: 守るべき入口が増えます。
- **保存の基準がない**: AI がいつ保存するかが曖昧です。フックはコードブロックを全部拾い、コードのない回答は全文を保存するので、履歴がノイズで埋まります。

決まった方針は次のとおりです。
- 対応 OS: macOS のみ
- 配布: 無料・オープンソース。まず Apple の署名なしの DMG で出し、利用者が増えたら署名・公証に切り替える
- 連携先: Claude Code、Claude Desktop、Cursor / VS Code

**目指す形**: アプリ1つを入れてオンボーディングに従うだけで、各 AI ツールとつながり、⌥V で説明付きの履歴から貼れる。AI は「ユーザーが手で持ち出すもの」だけを保存する。

---

## Part A. 判断基準の設計（AI がいつ保存するか）

### 原則

**「この会話の外へ、ユーザーが手で持ち出して使うもの」だけを保存する。**

Claude Code や Cursor では、AI がファイルを直接編集したりコマンドを実行したりします。クリップボードが必要になるのは、AI が手を出せない場所へユーザーが受け渡す時だけです。

### 保存するもの

1. **ユーザー自身が実行すべきコマンド**: 本人の認証や sudo、対話式のログインが要るもの。別のマシンや本番環境で実行するもの。AI が実行してはいけないもの。
2. **AI が書き込めない場所に貼るもの**: Web コンソール（AWS、GitHub の設定画面など）、DB の GUI、ブラウザの DevTools、他のアプリ。
3. **ユーザーが送る文章の下書き**: PR の説明、Slack のメッセージ、メール、issue、ユーザーが自分でコミットする時のコミットメッセージ。
4. **ワークスペース外のファイルに入れる設定やコード**、またはユーザーが「自分で入れる」と言ったもの。
5. **ユーザーが入力する値**: 開く URL、生成した ID、正規表現など。優先度は低め。

### 保存しないもの

- AI が編集ツールで既にファイルに書いたコード（ファイルに入っているので不要）
- AI が既に実行したコマンド
- 説明のための例、疑似コード、既存コードの引用、レビュー用の差分、エラーログ
- それだけでは使えない断片
- 秘密情報（API キー、パスワード、秘密鍵）。これは絶対に保存しない。
- ユーザーに頼まれていない、1語程度の値

### 粒度とクリップボードの扱い

- **1項目 = 貼り付け先1つ・操作1つ。** 同じターミナルで続けて実行するコマンドは1つにまとめます。途中で結果を確認する必要があるなら分けます。
- 番号付きの手順は `step: "2/3"` を付けて順番を残します。
- **システムのクリップボードに入れるのは、ユーザーが次にすぐ使う1件だけ**（`copy_now: true`）。他は履歴だけに入れ、ユーザーのクリップボードを勝手に何度も上書きしないようにします。
- 置き換えが必要な箇所は `<YOUR_PROJECT_ID>` のように明示し、`placeholders` にも並べます。

### 説明文の型（ユーザーの言語で、一文だけ）

- 一覧やプレビューで読みやすいよう、**短い一文**（日本語で40字程度）にします。中身は「これは何か」と、分かりにくければ「どこに貼るか」だけです。
- それ以外は専用の項目に入れます。貼り付け先は `destination_detail`、置き換える箇所は `placeholders`、影響は `risk` です。
- 長く書かれても、保存時に最初の一文だけを残し、80字を超える分は切り詰めます（`Text.oneSentence`）。
- フックは直前の段落から、依頼（「実行してください」など）を含む一文を選びます。依頼を含む文がなければ、コード直前の一文を使います。

### ツールの入力項目（`save_to_clipboard` の新しい形）

| 項目 | 内容 |
|---|---|
| `content` | 貼る本文（必須） |
| `title` | 一覧に出す短い題（必須） |
| `description` | 上の型に沿った説明（必須） |
| `destination` | `terminal` / `file` / `browser` / `app` / `chat` / `other`（必須） |
| `destination_detail` | 具体的な貼り付け先（例: 「本番サーバーの SSH」「GitHub → Settings → Secrets」） |
| `risk` | `safe` / `modifies` / `destructive` |
| `placeholders` | 置き換えが必要な文字列の一覧 |
| `step` | 手順の何番目か（例: "2/3"） |
| `copy_now` | 今すぐクリップボードにも入れるか（既定 false） |
| `language` | コードの言語 |

ポップアップでは、`destination` をアイコンで、`risk: destructive` を赤いバッジで表示します。`placeholders` は中身のプレビューで強調し、置き換えが必要な項目を貼る時は案内を出します。

### 基準をどこに書くか

1. **MCP の `initialize` 応答の `instructions`**: 基準の全文をここに書きます。MCP に対応したどのツールでも読まれるので、主な置き場所にします。
2. **ツールの説明と各項目の説明**: 要約版を書きます。
3. **Claude Code の SessionStart フック**: セッションの最初に短い要約を渡します（`clipstash hook session-start`）。ユーザーの CLAUDE.md は書き換えません（配布の形として押し付けになるため。2026-12-01 に方針変更）。基準の正本は `docs/saving-rules.md`。
4. **Claude Code の Stop フック**: AI が保存を忘れた時の補助として残し、同じ基準を機械的に当てはめます。
   - そのターンに AI が MCP で保存していれば、何もしない（AI の判断を優先）。
   - 会話記録の tool_use を読み、Write / Edit で書いた中身や Bash で実行したコマンドと一致するコードブロックは除外。
   - 実行されていない shell のブロックや、直前の文に「貼り付け / 追加して / 実行してください / paste / run」があるブロックは保存。
   - 「例えば / 今のコードは / for example」の後のブロックや、差分は除外。
   - 秘密情報を含むものは除外。回答全文の保存はやめる。
   - 保存先は履歴だけ（クリップボードは触らない）。`source: hook` として「自動抽出」と表示する。

### 評価

- **シナリオ集**: `eval/scenarios/*.json` に約40件。保存すべきもの・すべきでないものを、上の各分類から用意します。
- **フック側**: 各シナリオの会話記録に判定ロジックをかけて、単体テストにします。目標は precision 0.9 以上。
- **AI 側**: `eval/run.sh` が MCP を設定した `claude -p` に各シナリオを送り、ツール呼び出しを記録して precision と recall を出します。費用がかかるので手動で実行し、結果を見て `instructions` の文面を直します。

---

## Part B. 一般配布できる形にする

### 構成

`~/ai-clipboard` を新しい git リポジトリにし、Swift Package 1つにまとめます。Python 版は廃止します。

```
Package.swift
Sources/
  ClipCore/        モデル、SQLite ストア、重複排除、言語推定、秘密情報の検出、フックの判定ロジック
  clipstash/          CLI: mcp / hook claude-code / list / show / copy / install <client>
  ClipStashApp/  メニューバー、ポップアップ、履歴ウィンドウ、クリップボード監視、設定、オンボーディング
Tests/ClipCoreTests/
eval/
scripts/           release.sh（署名、公証、DMG、appcast）
```

- **CLI は `ClipStash.app/Contents/MacOS/clipstash` に同梱**します。MCP の設定はこの絶対パスを指すので、Python も別のインストールも要りません。設定から `/usr/local/bin/clipstash` にリンクを張ることもできます。
- **ストア**: `~/Library/Application Support/ClipStash/history.sqlite` に置きます。WAL モードで複数プロセスから安全に読み書きし、FTS5 で全文検索します。CLI が書き込んだら `notify_post` でアプリに知らせ、ポップアップと履歴ウィンドウを更新します。
- **以前のデータ**: 初回起動時に `~/.ai-clipboard/history.jsonl` があれば取り込みます。
- **MCP**: 公式の Swift SDK は Swift 6.1 以上が必要で、手元の Swift 5.10 ではビルドできません。そのため、stdio の JSON-RPC を自前で実装します（`aiclip.py` の `run_mcp` / `mcp_handle` を移植）。`instructions` と、Part A の新しい入力項目を実装します。

### アプリ（`picker/main.swift` を分割して流用する）

- **流用する部分**: `Picker`（ポップアップ）、`caretRect()`（文字入力位置の取得）、`pasteIntoFrontApp()`（⌘V を送る）、`registerHotkey()`、`RowView`。行には destination のアイコンと risk のバッジを足します。
- **クリップボード監視をアプリ内に移す**: `NSPasteboard.changeCount` を 0.5 秒ごとに見ます。JXA と Python は使いません。
  - パスワード管理アプリが付ける Concealed / Transient 型は除外します（`aiclip.py` の `WATCH_JXA` にある除外リストを移植）。
  - 除外するアプリを選べるようにし、1Password とキーチェーンアクセスは最初から除外します。
- **履歴ウィンドウ**: SwiftUI で一覧と詳細を出し、ピン留め・削除・検索ができるようにします。これでブラウザ用のビューアーと HTTP サーバーをなくします。
- **設定画面**
  - **呼び出すキーの設定**: 入力欄をクリックして使いたいキーの組み合わせを押すと登録されます。再起動なしで反映し、修飾キー（⌘⌥⌃⇧）を含まない組み合わせは受け付けません。他のアプリと重なって登録できない時はその場で知らせ、元のキーに戻します。初期値は ⌥V、「初期値に戻す」ボタンも付けます。設定は UserDefaults に保存します（config.json の手書きをなくし、既存の config.json は初回だけ取り込む）。`registerHotkey()` は登録し直せるように、古い登録を解除する形に直します。
  - 監視のオン / オフ、除外するアプリ、保存件数と保存期間
  - ログイン時に起動（`SMAppService`）
- **オンボーディング**: ① アクセシビリティの許可 → ② ショートカットの選択 → ③ 連携先にチェックを入れて「接続」。
- **日本語と英語に対応**（String Catalog）。対応 OS は macOS 13 以降。

### 連携先の自動設定（`clipstash install <client>`、オンボーディングからも呼ぶ）

| 連携先 | 書き込む場所 | 内容 |
|---|---|---|
| Claude Code | `claude mcp add --scope user` と `~/.claude/settings.json` | MCP と Stop フック |
| Claude Desktop | `~/Library/Application Support/Claude/claude_desktop_config.json` の `mcpServers` | MCP のみ |
| Cursor | `~/.cursor/mcp.json` の `mcpServers` | MCP のみ |
| VS Code | ユーザー設定フォルダの `mcp.json` の `servers` | MCP のみ |

- 既存の設定は JSON として読んで、自分の項目だけを足し、書き込む前にバックアップを取ります。
- `clipstash uninstall <client>` で元に戻せるようにします。

### 配布（最初は Apple の署名なしの DMG）

- **自己署名の証明書で毎回同じように署名する**: 署名用の証明書を一度だけ作り、リリースのたびにそれで署名します。今の `build.sh` のアドホック署名だと、ビルドのたびに署名の要件が変わるので、アクセシビリティの許可が外れます。同じ証明書で署名すれば要件が変わらないので、更新しても許可が残ります（M3 で実際に確かめる）。証明書は CI の Secrets に置き、なくさないよう別にバックアップします。
- **配り方**: DMG を GitHub Releases に置きます。DMG を開くとアプリを Applications にドラッグする画面が出るようにします（`hdiutil` で作り、Applications へのリンクを並べる）。
- **自動更新**: Sparkle 2 を使います。更新ファイルは Sparkle 独自の EdDSA 鍵で署名するので、Apple の署名がなくても改ざんを防げます。
- **初回起動の案内**: 公証していないので、初回は「開発元を確認できない」と止められます。README とダウンロードページに次の手順を画像付きで載せます。
  - macOS 15 以降: 開こうとして止められた後、「システム設定 → プライバシーとセキュリティ」の「このまま開く」を押す
  - macOS 14 以前: Control キーを押しながらクリックして「開く」を選ぶ
  - ターミナルを使える人向け: `xattr -dr com.apple.quarantine "/Applications/ClipStash.app"`
- **Homebrew は署名に切り替えた後で対応します。** Homebrew は公証していない cask の扱いを厳しくしているためです。
- **CI**: GitHub Actions の macOS ランナーで、PR ごとにビルドとテストを回します。タグを打つと `scripts/release.sh` で、自己署名の証明書による署名、DMG 作成、appcast の生成、GitHub Release への添付まで行います。
- **後で署名・公証に切り替える時**: Apple Developer Program（年 99 ドル）に登録し、`release.sh` の署名を Developer ID に替え、hardened runtime と公証（notarytool、staple）を足すだけで済むようにしておきます。署名の要件が変わるので、切り替え時に一度だけ許可し直してもらう必要があり、リリースノートで案内します。
- **公開する文書**: MIT ライセンス、README（英語と日本語）、プライバシーの説明（データは手元だけに保存し、利用状況の送信もしない）。
- アプリ名に「Claude」は入れません（商標）。名前は公開前に決めます。

---

## 進め方

1. **M1 土台**: ClipCore（SQLite、取り込み）と CLI の MCP（新しい入力項目と `instructions`）、フックの判定ロジック、シナリオ集と単体テスト。
2. **M2 アプリ**: Swift Package への移行、呼び出すキーの設定（最初に着手）、監視・履歴ウィンドウ・その他の設定・オンボーディング、`install` / `uninstall`。
3. **M3 配布**: 自己署名の証明書の作成、DMG、Sparkle、CI、初回起動の案内付き README。
4. **M4 基準の調整**: `eval/run.sh` で AI 側の precision と recall を測り、文面を直す。

GitHub への公開と push は外に出る操作なので、実行前に確認します。

## 確認方法

- `swift test`: ストア（同時書き込み、FTS 検索、重複排除）、JSONL の取り込み、フックの判定ロジックをシナリオ集で確かめる。
- **MCP**: `clipstash mcp` に JSON-RPC を流し、`instructions` と新しい入力項目が返ること、保存と `copy_now` が効くことを確かめる。Claude Code・Claude Desktop・Cursor で実際に「コマンドを教えて」と頼み、保存されることも見る。
- **install / uninstall**: 一時的な HOME で実行し、既存の設定が保たれ、元に戻せることを確かめる。
- **アプリ**: ⌥V → 選ぶ → Enter で TextEdit・Chrome・VS Code に貼れること。入力位置のそばに出ること。パスワード管理アプリのコピーが記録されないこと。
- **配布**: ブラウザでダウンロードした DMG を別のユーザーアカウントで開き、README の手順どおりに初回起動できることを確かめる。バージョンを上げたビルドを Sparkle で配り、更新後もアクセシビリティの許可が残り、⌥V → Enter で貼れることを確かめる（自己署名で許可が残るかどうかは、ここで確定させる）。
- **評価**: `eval/run.sh` の結果で precision 0.9 以上、recall 0.8 以上を目安にする。
