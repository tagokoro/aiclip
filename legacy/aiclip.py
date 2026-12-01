#!/usr/bin/env python3
"""AI Clipboard — AI の回答を説明付きで溜めておき、中身を理解しながらコピペするためのツール。

サブコマンド:
  mcp     Claude Code 用 MCP サーバー (stdio)。AI が save_to_clipboard を呼ぶと
          履歴に保存し、システムのクリップボードにもコピーする
  hook    Claude Code の Stop フック。回答からコードブロックを抜き出し、
          直前の文章を説明として自動保存する
  watch   システムのクリップボードを監視し、コピーされたものを全部履歴に登録する
  serve   ブラウザで履歴を閲覧するビューアー (http://127.0.0.1:8765)。watch も同時に動く
  autostart  ログイン時に serve を自動起動する (macOS launchd)。--off で解除
  list    履歴を一覧表示
  show N  N 番目 (1 が最新) の説明と中身を表示
  copy N  N 番目をクリップボードにコピー

標準ライブラリのみで動作する。履歴は ~/.ai-clipboard/history.jsonl に保存される。
"""

import hashlib
import json
import os
import re
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

STORE_DIR = Path(os.environ.get("AICLIP_HOME", Path.home() / ".ai-clipboard"))
STORE = STORE_DIR / "history.jsonl"
MAX_ITEMS = int(os.environ.get("AICLIP_MAX_ITEMS", "500"))
COMMAND_LANGS = {"bash", "sh", "zsh", "shell", "console", "fish", "powershell", "ps1", "cmd"}


# ---------------------------------------------------------------- store

def load_items():
    if not STORE.exists():
        return []
    items = []
    for line in STORE.read_text(encoding="utf-8").splitlines():
        if line.strip():
            try:
                items.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    return items


def write_items(items):
    STORE_DIR.mkdir(parents=True, exist_ok=True)
    # ピン留めされたものは上限を超えても消さない
    if len(items) > MAX_ITEMS:
        overflow = len(items) - MAX_ITEMS
        kept = []
        for it in items:
            if overflow > 0 and not it.get("pinned"):
                overflow -= 1
                continue
            kept.append(it)
        items = kept
    tmp = STORE.with_suffix(".tmp")
    tmp.write_text("".join(json.dumps(it, ensure_ascii=False) + "\n" for it in items), encoding="utf-8")
    tmp.replace(STORE)


def content_hash(content):
    return hashlib.sha256(content.strip().encode("utf-8")).hexdigest()[:16]


def guess_kind(language, content):
    if language and language.lower() in COMMAND_LANGS:
        return "command"
    if language:
        return "code"
    return "text"


def add_item(content, title="", description="", language="", kind="", source="", prompt=""):
    """履歴に追加する。同じ内容が既にあれば説明を補完して先頭に移動する。"""
    items = load_items()
    h = content_hash(content)
    existing = next((it for it in items if it["hash"] == h), None)
    if existing:
        items.remove(existing)
        # AI が明示的に付けた説明 (mcp) を、フックの自動説明で上書きしない
        if source == "mcp" or not existing.get("description"):
            existing.update({k: v for k, v in
                             {"title": title, "description": description, "language": language}.items() if v})
        existing["created_at"] = time.time()
        items.append(existing)
        write_items(items)
        return existing
    item = {
        "id": f"{int(time.time() * 1000)}-{h[:6]}",
        "created_at": time.time(),
        "title": title or first_line(content),
        "description": description,
        "language": language,
        "kind": kind or guess_kind(language, content),
        "source": source,
        "prompt": prompt,
        "content": content,
        "hash": h,
        "pinned": False,
    }
    items.append(item)
    write_items(items)
    return item


def first_line(text, limit=60):
    for line in text.splitlines():
        line = line.strip()
        if line:
            return line if len(line) <= limit else line[: limit - 1] + "…"
    return "(空)"


def copy_to_system(text):
    env = dict(os.environ, LANG="en_US.UTF-8", LC_ALL="en_US.UTF-8")  # pbcopy の日本語文字化け対策
    data = text.encode("utf-8")
    for cmd in (["pbcopy"], ["wl-copy"], ["xclip", "-selection", "clipboard"], ["clip.exe"]):
        try:
            subprocess.run(cmd, input=data, env=env, check=True)
            return True
        except (FileNotFoundError, subprocess.CalledProcessError):
            continue
    return False


# ---------------------------------------------------------------- MCP server

SAVE_TOOL = {
    "name": "save_to_clipboard",
    "description": (
        "ユーザーがコピペしそうなコード・コマンド・文章を回答に含めるときは、毎回このツールを呼んでください。"
        "内容をユーザーのクリップボードにコピーし、説明付きで履歴に残します。"
        "ユーザーは履歴ビューアーで説明を読みながら貼り付け先を判断するので、"
        "description には『これは何か・どこに貼る/どこで実行するものか・注意点』をユーザーの言語で1〜3文で書いてください。"
        "複数のスニペットがある場合は1つずつ呼んでください。"
    ),
    "inputSchema": {
        "type": "object",
        "properties": {
            "content": {"type": "string", "description": "コピーする本文 (コードやコマンドはそのまま貼れる形で)"},
            "title": {"type": "string", "description": "一覧に出す短い題 (例: 'nginx のリバースプロキシ設定')"},
            "description": {"type": "string", "description": "これは何か・どこに貼るか・注意点の説明"},
            "language": {"type": "string", "description": "言語名 (python, bash, sql など)。普通の文章なら空"},
        },
        "required": ["content", "title", "description"],
    },
}

LIST_TOOL = {
    "name": "list_clipboard",
    "description": "AI クリップボード履歴の最新の項目 (題と説明) を確認します。",
    "inputSchema": {"type": "object", "properties": {"limit": {"type": "integer", "default": 10}}},
}


def mcp_handle(req):
    method = req.get("method")
    params = req.get("params") or {}
    if method == "initialize":
        return {
            "protocolVersion": params.get("protocolVersion", "2025-06-18"),
            "capabilities": {"tools": {}},
            "serverInfo": {"name": "ai-clipboard", "version": "1.0.0"},
        }
    if method == "ping":
        return {}
    if method == "tools/list":
        return {"tools": [SAVE_TOOL, LIST_TOOL]}
    if method == "tools/call":
        name = params.get("name")
        args = params.get("arguments") or {}
        if name == "save_to_clipboard":
            item = add_item(args.get("content", ""), args.get("title", ""), args.get("description", ""),
                            args.get("language", ""), source="mcp")
            copied = copy_to_system(item["content"])
            msg = f"保存しました: {item['title']}" + ("（クリップボードにもコピー済み）" if copied else "")
            return {"content": [{"type": "text", "text": msg}]}
        if name == "list_clipboard":
            items = load_items()[::-1][: int(args.get("limit", 10))]
            text = "\n".join(f"{i}. {it['title']} — {it.get('description', '')}" for i, it in enumerate(items, 1))
            return {"content": [{"type": "text", "text": text or "(履歴なし)"}]}
        raise ValueError(f"unknown tool: {name}")
    raise LookupError(method)


def run_mcp():
    for line in sys.stdin:
        if not line.strip():
            continue
        try:
            req = json.loads(line)
        except json.JSONDecodeError:
            continue
        if "id" not in req:  # notification
            continue
        resp = {"jsonrpc": "2.0", "id": req["id"]}
        try:
            resp["result"] = mcp_handle(req)
        except LookupError as e:
            resp["error"] = {"code": -32601, "message": f"method not found: {e}"}
        except Exception as e:  # noqa: BLE001
            resp["error"] = {"code": -32603, "message": str(e)}
        sys.stdout.write(json.dumps(resp, ensure_ascii=False) + "\n")
        sys.stdout.flush()


# ---------------------------------------------------------------- Stop hook

FENCE = re.compile(r"^(?P<fence>`{3,}|~{3,})[ \t]*(?P<lang>[\w+#.-]*)[^\n]*\n(?P<body>.*?)^(?P=fence)[ \t]*$",
                   re.M | re.S)


def message_text(entry):
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    return ""


def is_human_prompt(entry):
    if entry.get("type") != "user" or entry.get("isMeta"):
        return False
    content = (entry.get("message") or {}).get("content")
    if isinstance(content, str):
        return True
    return isinstance(content, list) and any(isinstance(b, dict) and b.get("type") == "text" for b in content)


def last_turn(transcript_path):
    entries = []
    for line in Path(transcript_path).read_text(encoding="utf-8").splitlines():
        try:
            entries.append(json.loads(line))
        except json.JSONDecodeError:
            pass
    start = max((i for i, e in enumerate(entries) if is_human_prompt(e)), default=-1)
    prompt = message_text(entries[start]) if start >= 0 else ""
    answer = "\n\n".join(t for e in entries[start + 1:] if e.get("type") == "assistant" and (t := message_text(e)))
    return prompt, answer


def plain(md):
    md = re.sub(r"`([^`]*)`", r"\1", md)
    md = re.sub(r"\*\*([^*]*)\*\*", r"\1", md)
    md = re.sub(r"^\s*(#+|[-*+]|\d+\.)\s+", "", md, flags=re.M)
    return re.sub(r"\s+", " ", md).strip()


def describe_from_context(before):
    """コードブロック直前の段落を説明として使う。"""
    paragraphs = [p for p in re.split(r"\n\s*\n", before) if p.strip()]
    if not paragraphs:
        return ""
    desc = plain(paragraphs[-1])
    return desc if len(desc) <= 240 else desc[:239] + "…"


def title_from(desc, body, lang):
    if desc:
        sentence = re.split(r"[。:：.!?！？]", desc)[0].strip()
        if 4 <= len(sentence) <= 50:
            return sentence
    return first_line(body)


def run_hook():
    data = json.load(sys.stdin)
    if data.get("stop_hook_active"):
        return
    path = data.get("transcript_path")
    if not path or not Path(path).exists():
        return
    prompt, answer = last_turn(path)
    if not answer.strip():
        return
    prompt_short = plain(prompt)[:200]
    blocks = list(FENCE.finditer(answer))
    pos = 0
    saved = []
    for m in blocks:
        body = m.group("body").rstrip("\n")
        if not body.strip():
            continue
        desc = describe_from_context(answer[pos:m.start()]) or describe_from_context(answer[:m.start()])
        lang = m.group("lang")
        saved.append(add_item(body, title_from(desc, body, lang), desc, lang, source="hook", prompt=prompt_short))
        pos = m.end()
    if not blocks and len(answer.strip()) >= 80:
        desc = plain(answer.strip().split("\n\n")[0])[:240]
        saved.append(add_item(answer.strip(), title_from(desc, answer, ""), desc, kind="answer",
                              source="hook", prompt=prompt_short))
    if saved and os.environ.get("AICLIP_HOOK_COPY") == "1":
        copy_to_system(saved[-1]["content"])


# ---------------------------------------------------------------- clipboard watcher

# changeCount が変わるたびに {"text", "app"} を1行の JSON で出力し続ける。
# パスワード管理アプリなどが付ける Concealed/Transient 型のコピーは無視する。
WATCH_JXA = r"""
ObjC.import("AppKit");
ObjC.import("unistd");
const parent = $.getppid();
const pb = $.NSPasteboard.generalPasteboard;
const out = $.NSFileHandle.fileHandleWithStandardOutput;
const SKIP = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType",
              "org.nspasteboard.AutoGeneratedType", "com.agilebits.onepassword"];
let last = pb.changeCount;
while ($.getppid() === parent) {  // 親 (aiclip.py) が終了したら一緒に終わる
  delay(0.4);
  const cc = pb.changeCount;
  if (cc === last) continue;
  last = cc;
  const types = ObjC.unwrap(pb.types).map(t => ObjC.unwrap(t));
  if (types.some(t => SKIP.includes(t))) continue;
  const s = pb.stringForType($.NSPasteboardTypeString);
  if (s.isNil()) continue;
  const front = $.NSWorkspace.sharedWorkspace.frontmostApplication;
  const app = front.isNil() ? "" : ObjC.unwrap(front.localizedName);
  const line = JSON.stringify({ text: ObjC.unwrap(s), app: app }) + "\n";
  out.writeData($(line).dataUsingEncoding($.NSUTF8StringEncoding));
}
"""

LANG_PATTERNS = [
    ("json", r"^\s*[\[{][\s\S]*[\]}]\s*$"),
    ("html", r"^\s*<(!doctype|html|div|span|p|a|body|head|script|style)\b"),
    ("sql", r"^\s*(select|insert|update|delete|create|alter|drop|with)\s", re.I),
    ("python", r"^\s*(def |class |import |from \S+ import |print\(|if __name__)"),
    ("javascript", r"^\s*(const |let |function |import .* from |export |=>|console\.log)"),
    ("bash", r"^\s*(\$ |sudo |cd |ls |git |npm |pnpm |yarn |pip |brew |docker |curl |make |python3? |claude )"),
]


def guess_language(text):
    for lang, pattern, *flags in LANG_PATTERNS:
        if re.search(pattern, text, re.M | (flags[0] if flags else 0)):
            if lang == "json":
                try:
                    json.loads(text)
                except ValueError:
                    continue
            return lang
    return ""


def describe_copied(text, app):
    if re.fullmatch(r"https?://\S+", text.strip()):
        return f"{app} でコピーした URL" if app else "コピーした URL"
    lang = guess_language(text)
    what = {"bash": "コマンド", "": "テキスト"}.get(lang, f"{lang} のコード")
    lines = text.count("\n") + 1
    return f"{app} でコピーした{what}（{lines}行）" if app else f"手動でコピーした{what}（{lines}行）"


def ai_describe(item):
    """claude CLI で説明を生成して差し替える (AICLIP_DESCRIBE=1 のときだけ)。"""
    prompt = ("次のクリップボードの内容が何かを、日本語で1〜2文で説明してください。"
              "どこに貼る/どこで実行するものかも分かれば書いてください。説明文だけを出力してください。\n\n"
              + item["content"][:4000])
    try:
        r = subprocess.run(["claude", "-p", "--model", "haiku", prompt],
                           capture_output=True, text=True, timeout=60)
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return
    desc = r.stdout.strip()
    if r.returncode != 0 or not desc:
        return
    items = load_items()
    for it in items:
        if it["id"] == item["id"]:
            it["description"] = desc[:300]
            it["title"] = title_from(desc, it["content"], it.get("language", ""))
    write_items(items)


def looks_secret(text):
    return bool(re.search(r"(sk-[\w-]{20,}|ghp_\w{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY|password\s*[:=])",
                          text, re.I))


def on_copied(text, app):
    if not text.strip() or len(text) > 200_000:
        return
    known = any(it["hash"] == content_hash(text) for it in load_items())
    lang = guess_language(text)
    item = add_item(text, description=describe_copied(text, app), language=lang,
                    kind="text" if not lang else "", source="watch")
    if not known and os.environ.get("AICLIP_DESCRIBE") == "1" and not looks_secret(text):
        threading.Thread(target=ai_describe, args=(item,), daemon=True).start()


def paste_lines_fallback():
    """macOS 以外: 定期的に読み出して変化を検知する。"""
    cmds = (["wl-paste", "--no-newline"], ["xclip", "-selection", "clipboard", "-o"])
    last = None
    while True:
        for cmd in cmds:
            try:
                text = subprocess.run(cmd, capture_output=True, text=True, check=True).stdout
                break
            except (FileNotFoundError, subprocess.CalledProcessError):
                continue
        else:
            sys.exit("クリップボードを読み出すコマンドが見つかりません")
        if last is not None and text != last:
            yield {"text": text, "app": ""}
        last = text
        time.sleep(0.5)


def run_watch():
    if sys.platform != "darwin":
        for ev in paste_lines_fallback():
            on_copied(ev["text"], ev["app"])
        return
    while True:
        proc = subprocess.Popen(["osascript", "-l", "JavaScript", "-e", WATCH_JXA],
                                stdout=subprocess.PIPE, text=True, encoding="utf-8")
        for line in proc.stdout:
            try:
                ev = json.loads(line)
            except json.JSONDecodeError:
                continue
            on_copied(ev["text"], ev.get("app", ""))
        proc.wait()
        time.sleep(1)  # osascript が落ちたら再起動


# ---------------------------------------------------------------- viewer

VIEWER_HTML = Path(__file__).with_name("viewer.html")


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def send(self, code, body, ctype="application/json; charset=utf-8"):
        data = body.encode("utf-8") if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path in ("/", "/index.html"):
            self.send(200, VIEWER_HTML.read_bytes(), "text/html; charset=utf-8")
        elif self.path == "/api/items":
            self.send(200, json.dumps(load_items()[::-1], ensure_ascii=False))
        else:
            self.send(404, '{"error":"not found"}')

    def do_POST(self):
        # 他サイトからの書き換えを防ぐため、同一オリジン以外は拒否
        origin = self.headers.get("Origin")
        if origin and origin != f"http://{self.headers.get('Host')}":
            return self.send(403, '{"error":"forbidden"}')
        m = re.fullmatch(r"/api/(copy|delete|pin)/([\w-]+)", self.path)
        if not m:
            return self.send(404, '{"error":"not found"}')
        action, item_id = m.groups()
        items = load_items()
        item = next((it for it in items if it["id"] == item_id), None)
        if not item:
            return self.send(404, '{"error":"no such item"}')
        if action == "copy":
            ok = copy_to_system(item["content"])
            return self.send(200, json.dumps({"copied": ok}))
        if action == "delete":
            items.remove(item)
        else:
            item["pinned"] = not item.get("pinned")
        write_items(items)
        self.send(200, '{"ok":true}')


def run_serve(port):
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"AI Clipboard viewer: http://127.0.0.1:{port}")
    if os.environ.get("AICLIP_WATCH", "1") != "0":
        threading.Thread(target=run_watch, daemon=True).start()
        print("クリップボードを監視中（コピーしたものは全部履歴に入ります）")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


# ---------------------------------------------------------------- autostart

PLIST = Path.home() / "Library/LaunchAgents/com.ai-clipboard.plist"


def run_autostart(off):
    uid = os.getuid()
    subprocess.run(["launchctl", "bootout", f"gui/{uid}", str(PLIST)], capture_output=True)
    if off:
        PLIST.unlink(missing_ok=True)
        print("自動起動を解除しました")
        return
    env = "".join(f"<key>{k}</key><string>{v}</string>" for k, v in os.environ.items() if k.startswith("AICLIP_"))
    PLIST.parent.mkdir(parents=True, exist_ok=True)
    PLIST.write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>com.ai-clipboard</string>
<key>ProgramArguments</key><array><string>{sys.executable}</string><string>{Path(__file__).resolve()}</string><string>serve</string></array>
<key>EnvironmentVariables</key><dict><key>PATH</key><string>{os.environ.get("PATH", "")}</string>{env}</dict>
<key>RunAtLoad</key><true/><key>KeepAlive</key><true/>
<key>StandardErrorPath</key><string>{STORE_DIR / "serve.log"}</string>
</dict></plist>
""", encoding="utf-8")
    subprocess.run(["launchctl", "bootstrap", f"gui/{uid}", str(PLIST)], check=True)
    print(f"ログイン時に自動起動するよう登録しました → http://127.0.0.1:{os.environ.get('AICLIP_PORT', '8765')}")


# ---------------------------------------------------------------- CLI

def pick(n):
    items = load_items()[::-1]
    if not 1 <= n <= len(items):
        sys.exit(f"番号は 1〜{len(items)} で指定してください")
    return items[n - 1]


def main():
    args = sys.argv[1:]
    cmd = args[0] if args else "list"
    if cmd == "mcp":
        run_mcp()
    elif cmd == "hook":
        run_hook()
    elif cmd == "watch":
        print("クリップボードを監視中… (Ctrl+C で終了)")
        try:
            run_watch()
        except KeyboardInterrupt:
            pass
    elif cmd == "autostart":
        run_autostart("--off" in args)
    elif cmd == "serve":
        run_serve(int(args[1]) if len(args) > 1 else int(os.environ.get("AICLIP_PORT", "8765")))
    elif cmd == "list":
        for i, it in enumerate(load_items()[::-1][:30], 1):
            pin = "★" if it.get("pinned") else " "
            print(f"{i:>3} {pin} [{it.get('language') or it['kind']}] {it['title']}")
            if it.get("description"):
                print(f"       {it['description'][:100]}")
    elif cmd == "show" and len(args) > 1:
        it = pick(int(args[1]))
        print(f"# {it['title']}\n{it.get('description', '')}\n{'-' * 60}\n{it['content']}")
    elif cmd == "copy" and len(args) > 1:
        it = pick(int(args[1]))
        print("コピーしました: " + it["title"] if copy_to_system(it["content"]) else "コピーに失敗しました")
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
