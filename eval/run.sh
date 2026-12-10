#!/bin/bash
# AI が実際に save_to_clipboard を呼ぶかを測る。eval/scenarios.json の各依頼を claude -p に流し、
# 保存されたものを数えて precision と recall を出す。API の利用料がかかるので手で実行する。
#   eval/run.sh [A|B|AB]   A: MCP の instructions とツールの説明だけ  B: A ＋ SessionStart フックの要約 (既定 AB)
#   ONLY=id1,id2  一部のシナリオだけ流す   JOBS=4  同時に流す数   MODEL=...  claude に渡すモデル
# ユーザーの設定・履歴・クリップボードには触れない: 作業フォルダと履歴は使い捨て、ユーザー設定は読まず、コピーは止める。
set -e
cd "$(dirname "$0")/.."
CONDITIONS="${1:-AB}"
JOBS="${JOBS:-4}"
swift build --product clipstash >/dev/null
CLIPSTASH="$(swift build --show-bin-path)/clipstash"
OUT="$PWD/eval/results/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"

# 1件流す: run_one <条件> <シナリオの id>
run_one() {
  local cond="$1" id="$2" tmp prompt
  tmp="$(mktemp -d)"
  cp -R eval/fixture "$tmp/work"
  mkdir -p "$tmp/home"
  prompt="$(python3 -c 'import json,sys; print(next(s["prompt"] for s in json.load(open("eval/scenarios.json")) if s["id"]==sys.argv[1]))' "$id")"
  cat > "$tmp/mcp.json" <<EOF
{"mcpServers": {"clipstash": {"command": "$CLIPSTASH", "args": ["mcp"], "env": {"CLIPSTASH_HOME": "$tmp/home", "CLIPSTASH_NO_COPY": "1"}}}}
EOF
  if [ "$cond" = "B" ]; then
    echo "{\"hooks\": {\"SessionStart\": [{\"hooks\": [{\"type\": \"command\", \"command\": \"'$CLIPSTASH' hook session-start\"}]}]}}" > "$tmp/settings.json"
  else
    echo '{}' > "$tmp/settings.json"
  fi
  # Bash は渡さない (勝手にコマンドを実行させない)。ファイルの編集は作業フォルダの中だけ
  (cd "$tmp/work" && CLIPSTASH_HOME="$tmp/home" CLIPSTASH_NO_COPY=1 claude -p "$prompt" \
    --output-format json --no-session-persistence --max-budget-usd 1 \
    --setting-sources project --settings "$tmp/settings.json" \
    --strict-mcp-config --mcp-config "$tmp/mcp.json" \
    --tools "Read,Edit,Write,Glob,Grep" --allowedTools "mcp__clipstash__save_to_clipboard,Edit,Write" \
    --permission-mode acceptEdits ${MODEL:+--model "$MODEL"} \
    > "$OUT/$cond/$id.reply.json" 2> "$OUT/$cond/$id.stderr") || true
  CLIPSTASH_HOME="$tmp/home" python3 - "$tmp/home/history.sqlite" > "$OUT/$cond/$id.saved.json" <<'EOF'
import json, sqlite3, sys, os
rows = []
if os.path.exists(sys.argv[1]):
    rows = sqlite3.connect(sys.argv[1]).execute("SELECT content, description, destination, source FROM items").fetchall()
print(json.dumps([dict(zip(["content", "description", "destination", "source"], r)) for r in rows], ensure_ascii=False))
EOF
  rm -rf "$tmp"
  echo "$cond $id"
}
export -f run_one
export CLIPSTASH OUT

IDS="$(python3 -c 'import json,os; only=os.environ.get("ONLY"); print("\n".join(s["id"] for s in json.load(open("eval/scenarios.json")) if not only or s["id"] in only.split(",")))')"
for cond in $(echo "$CONDITIONS" | grep -o .); do
  mkdir -p "$OUT/$cond"
  echo "$IDS" | xargs -P "$JOBS" -I{} bash -c "run_one $cond {}"
done
python3 eval/score.py "$OUT"
