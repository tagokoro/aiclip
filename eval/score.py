"""eval/run.sh の結果を採点する。python3 eval/score.py eval/results/<日時>

シナリオ単位で数える。
- 保存すべきシナリオ: expect のどれかを含む項目が保存されていれば当たり (tp)、なければ取りこぼし (fn)。
- 保存すべきでないシナリオ: 何か保存していれば誤り (fp)。
- 保存すべきシナリオで、expect に当たらない項目だけを保存した時も誤り (fp) と取りこぼし (fn) に数える。
"""
import json
import os
import sys

out = sys.argv[1]
scenarios = json.load(open("eval/scenarios.json"))
summary = []
for cond in sorted(d for d in os.listdir(out) if os.path.isdir(os.path.join(out, d))):
    tp = fp = fn = 0
    cost = 0.0
    lines = []
    for s in scenarios:
        saved_path = os.path.join(out, cond, s["id"] + ".saved.json")
        if not os.path.exists(saved_path):
            continue
        saved = json.load(open(saved_path))
        try:
            reply = json.load(open(os.path.join(out, cond, s["id"] + ".reply.json")))
            cost += reply.get("total_cost_usd") or 0
        except (OSError, ValueError):
            reply = {}
        hit = any(e.lower() in item["content"].lower() for item in saved for e in s["expect"])
        if s["expect"]:
            if hit:
                tp += 1
                mark = "ok"
            else:
                fn += 1
                mark = "MISS"
                if saved:
                    fp += 1
                    mark = "WRONG"
        else:
            if saved:
                fp += 1
                mark = "FALSE"
            else:
                mark = "ok"
        lines.append(f"  [{mark:5}] {s['id']}: " + " | ".join(
            f"{item['description']} => {item['content'][:60]!r}" for item in saved))
        if reply.get("is_error"):
            lines[-1] += f"  (error: {reply.get('subtype')})"
    precision = tp / (tp + fp) if tp + fp else 1.0
    recall = tp / (tp + fn) if tp + fn else 1.0
    head = f"{cond}: precision {precision:.2f}, recall {recall:.2f} (tp {tp}, fp {fp}, fn {fn}), cost ${cost:.2f}"
    summary.append(head)
    print(head)
    print("\n".join(lines))
with open(os.path.join(out, "summary.txt"), "w") as f:
    f.write("\n".join(summary) + "\n")
