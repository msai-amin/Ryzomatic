"""Cold-start controls for the standalone reader, using a real saved passage."""

import argparse
import json
import plistlib
import subprocess
from pathlib import Path

from artifacts import ROOT


def check(pdf, archive):
    data = plistlib.loads(archive.read_bytes())
    row = next(r for r in data["passages"] if r["page"] == 0 and not r["scanned"]
               and r.get("start", -1) >= 0 and r.get("origin", {}).get("method") == "PDFKit"
               and len(r["origin"]["boxes"]) == 1 and r["origin"]["boxes"][0]["width"] > 80
               and r["text"].strip() and "\n" not in r["text"].strip())
    box = row["origin"]["boxes"][0]
    size = [box["width"], box["height"]]
    text = row["text"].rstrip("\n")
    valid = dict(text=text, rect=[[box["x"], box["y"]], size])
    quotes = [valid, dict(valid, rect=[[box["x"]+2000, box["y"]], size]),
              dict(valid, text=text+"!"), dict(valid, text=""), dict(valid, rect=[[1, 1], [0, 0]])]
    request = dict(digest=data["digest"], pages=[dict(index=0, quotes=quotes)])
    for _ in range(10):
        result = subprocess.check_output([ROOT/"raw-reader", pdf], input=json.dumps(request).encode(), timeout=30)
        snapshot, = json.loads(result)
        if snapshot["index"] != 0 or snapshot["offsets"] != [row["start"], None, None, None, None]:
            raise ValueError("Unexpected raw selection or failure to reject invalid quote")
    print("PASS cold starts: 10 valid selections, 40 invalid controls rejected")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("pdf", type=Path)
    parser.add_argument("archive", type=Path)
    args = parser.parse_args()
    check(args.pdf, args.archive)
