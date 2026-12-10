[English](claude-code-hooks.md) | 日本語

# Claude Code のフック

## 目的

Claude Code にだけ使える2つのフックで、MCP を補います。

| フック | コマンド | 役割 |
|---|---|---|
| SessionStart | `clipstash hook session-start` | セッションの最初に、保存の基準の短い要約を AI に渡す |
| Stop | `clipstash hook claude-code` | AI が `save_to_clipboard` を呼び忘れた時に、回答から持ち出すものを拾って保存する |

どちらも [AI ツールへの登録](integrations.ja.md) で MCP と一緒に入れ外しします。

## SessionStart

`Guidelines.sessionReminder` を標準出力に出すだけです。Claude Code はこれをセッションの文脈に入れます。

ユーザーの CLAUDE.md に基準を書き足す方法は取りません。配布するアプリが利用者のルールファイルを書き換えるのは押し付けになるためです。

## Stop

### 動き

1. 標準入力からフックの JSON を読み、`transcript_path` の会話記録を開きます。`stop_hook_active` が true なら何もしません。
2. 最後のユーザー入力から後を1ターンとして読みます。回答の文、Write / Edit などでファイルに書いた中身、Bash で実行したコマンドを集めます。
3. そのターンに AI が MCP で保存していれば、何もしません（AI の判断を優先）。
4. 回答から候補を拾い、`source: hook` で履歴に入れます。クリップボードには触りません。

### 拾うもの

迷ったら保存しません（precision 優先）。

- **コードブロック**
  - 直前の段落に依頼の語（「実行してください」「貼り付け」「paste」「run this」など）があるものを保存します。
  - シェルのブロックは、依頼の語がなくても保存します。ただし例示の語（「例えば」「今の」「for example」など）があり依頼の語がない時は除きます。
- **インラインコード**: 依頼の語があり、AI 自身の動作の語（「こちらで」「確かめます」「I'll」など）がない文の中の、そのまま使えるものだけ。そのまま使えるものとは、コマンド（2語以上で、最初の語がコマンド名らしいもの）、`KEY=VALUE`、URL のことです。先頭の `! ` や `$ ` は外します。

### 除くもの

- 3文字未満のもの
- 秘密情報らしきもの
- 差分、ログ、出力（言語が `diff`・`log` などのもの、差分の形をしたもの）
- このターンにファイルに書いた中身、実行したコマンド

### 説明と貼り付け先

- 説明は、直前の段落のうち依頼の語を含む一文を選びます。なければコード直前の一文です。インラインコードは、それを含む文です。
- 貼り付け先は、言語と前の文から推定します。シェルなら `terminal`、Slack やメールの語があれば `chat`、コンソールやブラウザなら `browser`、ファイル名らしきものがあれば `file`、URL のインラインコードは `browser` です。

## 設計判断

- **AI が保存したターンでは何もしない**: AI の判断の方が文脈を踏まえているため。二重に保存しないためでもあります。
- **回答の全文は保存しない**: 履歴がノイズで埋まるため。
- **インラインコードも見る**: 実際の回答は「パスワードを聞かれるので、`sudo chown -R $(whoami) /opt/homebrew` を実行してください」のように、コードブロックでなく文の中で渡すことが多いため。

## コード

- `Sources/ClipCore/HookExtractor.swift`: 会話記録の読み取りと判定
- `Sources/ClipCore/Guidelines.swift`: `sessionReminder`
- `Sources/clipstash/main.swift`: `clipstash hook` の入口

## テスト

- `Tests/ClipCoreTests/Scenarios/hook.json`: 保存すべきもの・すべきでないもののシナリオ
- `Tests/ClipCoreTests/HookScenarioTests.swift`: シナリオ全体で precision 0.9 以上・recall 0.8 以上を確かめる。除いた理由と貼り付け先の推定も確かめる

判定を変えたら、シナリオを足してから直します。
