# AI Clipboard

AI の回答（コード・コマンド・文章）を **「これは何か」という説明付き** で履歴に溜めて、説明を読みながらコピペできるツールです。Python 標準ライブラリだけで動きます。

## 保存される経路

| 経路 | タイミング | 説明文の出どころ |
|---|---|---|
| MCP ツール `save_to_clipboard` | AI が自分から呼ぶ | AI が「何か・どこに貼るか・注意点」を書く。システムのクリップボードにもコピーされる |
| Stop フック | 回答が終わるたびに自動で | 回答内のコードブロックを抜き出し、直前の段落を説明として使う。コードがない回答は全文を保存する |
| クリップボード監視（`serve` に内蔵 / `watch`） | 自分で ⌘C したとき | コピー元のアプリ名と種類（URL・コマンド・何のコードか）。`AICLIP_DESCRIBE=1` なら Claude が説明を書く |

OS のクリップボードは 1 件しか持てないので、これらを全部このツールの履歴に溜め、選んだものをクリップボードに戻して貼り付けます。パスワード管理アプリのコピー（Concealed 型）は記録しません。

同じ内容は 1 件にまとめられます。AI が付けた説明は、フックの自動説明で上書きされません。

## セットアップ（Claude Code）

```bash
# MCP サーバーを登録（全プロジェクト共通）
claude mcp add --scope user ai-clipboard -- python3 ~/ai-clipboard/aiclip.py mcp
```

`~/.claude/settings.json` に Stop フックを追加します:

```json
{
  "hooks": {
    "Stop": [
      { "hooks": [{ "type": "command", "command": "python3 ~/ai-clipboard/aiclip.py hook" }] }
    ]
  }
}
```

## ショートカットで呼び出して貼り付ける（macOS アプリ）

```bash
~/ai-clipboard/picker/build.sh          # ~/Applications/AI Clipboard.app を作る
open ~/Applications/"AI Clipboard.app"   # メニューバーに常駐する
```

1. 初回はアクセシビリティの許可を求めるダイアログが出るので、「システム設定 → プライバシーとセキュリティ → アクセシビリティ」で **AI Clipboard** をオンにします。⌘V を代わりに送ることと、文字入力位置を調べることに使います。
2. 貼り付けたい場所で **⌥V** を押すと、文字入力位置のそば（取れないアプリではマウスの位置）に履歴が出ます。
3. `↑` `↓` で選ぶと、右側に「これは何？」「このときの質問」と中身が出ます。文字を打つと絞り込めます（日本語も可）。
4. `Enter` で元のアプリに貼り付けます。`⌘Enter` はコピーだけ、`Esc` かポップアップの外をクリックすると閉じます。

ショートカットは `~/.ai-clipboard/config.json` で変更できます（例: `{"hotkey": "ctrl+cmd+v"}`）。変更後はアプリを再起動してください。

ログイン時に起動するには「システム設定 → 一般 → ログイン項目」に AI Clipboard を追加します。

アクセシビリティの許可はビルドしたアプリに対して与えられます。`build.sh` でビルドし直すと許可が外れることがあるので、そのときは一覧から一度削除して追加し直してください。

## 見る・コピーする（ブラウザ）

```bash
python3 ~/ai-clipboard/aiclip.py serve   # → http://127.0.0.1:8765
```

左が一覧（題・説明・種類）、右が詳細（「これは何？」「このときの質問」と中身のプレビュー）です。

- `↑` `↓` / `j` `k` で移動、`Enter` でコピー、`/` で検索、`P` でピン留め、`Delete` で削除
- コード / コマンド / 文章 / ピン で絞り込み
- 2 秒ごとに自動更新

ログイン時に自動で起動しておくには `python3 ~/ai-clipboard/aiclip.py autostart`（解除は `autostart --off`）。

ターミナルからも使えます: `aiclip.py list` / `aiclip.py show 2` / `aiclip.py copy 2`

## 設定（環境変数）

| 変数 | 既定値 | 内容 |
|---|---|---|
| `AICLIP_HOME` | `~/.ai-clipboard` | 履歴の保存先（`history.jsonl`） |
| `AICLIP_MAX_ITEMS` | `500` | 保存する件数の上限。ピン留めした項目は消えない |
| `AICLIP_PORT` | `8765` | ビューアーのポート |
| `AICLIP_WATCH` | `1` | `0` にすると `serve` でクリップボードを監視しない |
| `AICLIP_DESCRIBE` | 未設定 | `1` にすると、手でコピーしたものの説明を `claude -p`（Haiku）で生成する。内容が API に送られるので既定はオフ。API キーらしき文字列を含むものは送らない |
| `AICLIP_HOOK_COPY` | 未設定 | `1` にすると、フックで最後に抜き出した項目をシステムのクリップボードにもコピーする |
