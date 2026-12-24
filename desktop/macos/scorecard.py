"""Summarize the fixed question set without redistributing source paragraphs."""
import csv
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
models = ["llama3.2-1b", "qwen3-8b"]
results = [json.loads((root / (name + ".json")).read_text()) for name in models]
ranks = json.loads((root / "retrieval.json").read_text())
ids = [row["id"] for row in results[0]]
assert len(set(ids)) == len(ids) == 500
assert ids == [row["id"] for row in results[1]]
assert set(ranks) == {row["id"] for row in results[0] if not row["impossible"]}
assert len(ranks) == 250
with Path(sys.argv[2]).open("w", newline="", encoding="utf-8") as output:
    writer = csv.writer(output, lineterminator="\n")
    writer.writerow(["question_id", "passage_index", "unanswerable", "rank_at_10"] +
                    [f"{model}_{flag}" for model in models for flag in ("correct", "refused", "traced")])
    for a, b in zip(*results):
        assert a["index"] == b["index"] and a["impossible"] == b["impossible"]
        writer.writerow([a["id"], a["index"], int(a["impossible"]), ranks.get(a["id"], "")] +
                        [int(r[key]) for r in (a,b) for key in ("correct", "refused", "traced")])
print("Retrieved", sum(rank > 0 for rank in ranks.values()), "/", len(ranks))
for model, rows in zip(models, results):
    print(model, "exact", sum(r["correct"] and not r["impossible"] for r in rows),
          "abstentions on impossible", sum(r["impossible"] and r["refused"] for r in rows),
          "traceable", sum(r["traced"] for r in rows), "/", sum(not r["refused"] for r in rows))
