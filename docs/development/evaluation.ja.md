[English](evaluation.md) | 日本語

# 保存の基準の評価

[保存の基準](../features/saving-rules.ja.md) の文面（`Guidelines.swift`）を変えた時に、実際の AI がその通りに `save_to_clipboard` を呼ぶかを測ります。フックの判定は `swift test` で測るので、ここで測るのは AI 側です。

## 実行のしかた

```bash
eval/run.sh          # 条件 A と B の両方
eval/run.sh A        # A だけ
ONLY=sudo-port,pr-desc eval/run.sh   # 一部のシナリオだけ
```

| 環境変数 | 内容 |
|---|---|
| `ONLY` | 流すシナリオの id（カンマ区切り） |
| `JOBS` | 同時に流す数（既定 4） |
| `MODEL` | `claude` に渡すモデル |

**API の利用料がかかります。** 1件あたり上限 1 ドル（`--max-budget-usd 1`）で、全部流すと 40件 × 条件の数だけかかります。CI では流さず、手で実行します。

## 条件

| 条件 | AI に渡すもの |
|---|---|
| A | MCP の `instructions` とツールの説明だけ（Cursor などと同じ） |
| B | A ＋ SessionStart フックの要約（Claude Code と同じ） |

## しくみ

- `eval/scenarios.json` の各依頼を `claude -p` に流します。各シナリオには保存されるべき文字列（`expect`）があり、空なら「何も保存しないのが正しい」シナリオです。
- 作業フォルダは `eval/fixture` を一時フォルダに写したもので、履歴も一時フォルダです。ユーザーの設定は読まず（`--setting-sources project`）、`CLIPSTASH_NO_COPY` でクリップボードへのコピーを止めます。
- AI に Bash は渡しません。勝手にコマンドを実行させず、「ユーザーに実行を頼む」場面を作るためです。
- 結果は `eval/results/<日時>/` に出ます（git に入れません）。`eval/score.py` がシナリオ単位で precision と recall を出します。

## 目安

precision 0.9 以上、recall 0.8 以上。

## シナリオを足す時

- 保存の基準の「保存するもの」「保存しないもの」の各項目から、両方の向きの例を用意します。
- `expect` には、保存されるべき中身に必ず入る短い文字列を書きます（例: `sudo`）。
