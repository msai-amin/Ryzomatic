"""Held-out confidence diagrams. No library data or network resources."""
import csv
from pathlib import Path

def plot(title, xname, yname, points, diagonal=False):
    svg = [f'<figure><figcaption>{title}</figcaption><svg viewBox="0 0 360 270" role="img" aria-label="{title}">']
    for step in range(6):
        x,y = 60+54*step,220-40*step
        svg.append(f'<path d="M{x} 20V220 M60 {y}H330" stroke="#dce3e5"/>')
        svg.append(f'<text x="{x}" y="238">{20*step}%</text><text x="40" y="{y+4}">{20*step}%</text>')
    svg.append(f'<text x="195" y="261">{xname}</text><text transform="translate(12 120) rotate(-90)">{yname}</text>')
    if diagonal:
        svg.append('<path d="M60 220L330 20" stroke="#707b80" stroke-dasharray="4 4"/>')
    coords = [(60+x*270,220-y*200,n) for x,y,n in points]
    line = " ".join(f"{x:.1f},{y:.1f}" for x,y,_ in coords)
    svg.append(f'<polyline points="{line}" stroke="#007569" stroke-width="2" fill="none"/>')
    for x,y,n in coords:
        svg.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4" fill="#b54425"><title>{n} responses</title></circle>')
    return "".join(svg)+'</svg></figure>'

html = """<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Ryzomatic 0.9.2.7 | Confidence</title>
<style>body{font:16px system-ui;margin:3rem auto;color:#172e32;max-width:900px;padding:0 16px}
section{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,330px),1fr))}
figure{margin:12px 0}figcaption{font-weight:600;text-align:center}
svg{width:100%;font:11px system-ui;text-anchor:middle;fill:#405458}</style>
<h1>Ryzomatic 0.9.2.7</h1>3,000 reused regression questions per edition. Left: returned answers in ten confidence bins.
Right: error rate as the minimum confidence falls from 100% to 0% in five-point steps.
Coverage includes all questions. Empty groups omitted."""
for ed,name in [('std','Standard'),('pro','Research Pro')]:
    with open(f'results927-{ed}.csv') as f:
        rows = list(csv.DictReader(f))
    if len(rows)!=3000: raise ValueError('Incomplete test set')
    pairs = [(float(r['confidence']),int(r['exact'])) for r in rows if not int(r['refused'])]
    bins, risk = [], []
    for i in range(10):
        group = [(x,y) for x,y in pairs if min(9,int(x*10))==i]
        if group:
            n=len(group)
            bins.append((sum(x for x,y in group)/n,sum(y for x,y in group)/n,n))
    for i in reversed(range(21)):
        group = [y for x,y in pairs if x>=i/20]
        if group: risk.append((len(group)/len(rows),1-sum(group)/len(group),len(group)))
    ece=sum(abs(x-y)*n for x,y,n in bins)/len(pairs)
    html+=f'<h2>{name}</h2>{len(pairs):,} returned · Expected calibration error {ece:.2%}<section>'
    html+=plot('Reliability','Mean confidence','Exact answers',bins,True)
    html+=plot('Risk and coverage','Coverage','Error rate',risk)+'</section>'
Path('reliability927.html').write_text(html)
