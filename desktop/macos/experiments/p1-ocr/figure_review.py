"""Export withheld crops for manual review without answers or table context."""

import hashlib
import json

from PIL import Image


def packet(image,cells,path):
    review = []
    for cell in cells:
        if cell["supported"]:
            continue
        box = cell.get("local_box",cell["box"])
        crop = image.crop(box)
        key = hashlib.sha256(crop.tobytes()+str(box).encode()).hexdigest()[:16]
        review.append((key,crop,box,cell))
    if not review:
        return
    path.mkdir(exist_ok=True)
    # Shuffle by content, not by printed position or reference. Separate
    # the transcript form from all engine output to avoid cueing reviewers.
    form = ["# Withheld crops","", "Unreadable: leave empty.","",
            "| Crop | Original pixels | Transcription |","| --- | --- | --- |"]
    audit = []
    for key,crop,box,c in sorted(review,key=lambda item:item[0]):
        scale = max(1,min(6,520//crop.width))
        crop.resize((scale*crop.width,scale*crop.height),Image.Resampling.NEAREST).save(path/(key+".png"))
        form.append(f"| {key} | ![crop]({key}.png) | |")
        audit.append(dict(id=key,box=box,first=c.get("probe"),second=c.get("figure_line"),
                          agreement=c.get("figure_agreement"),optical=c.get("whole_readings"),
                          reason=c.get("reason","No stable point")))
    (path/"transcribe.md").write_text("\n".join(form)+"\n")
    (path/"observations.json").write_text(json.dumps(dict(
        review_only=True,withheld=audit),indent=2,allow_nan=False)+"\n")
