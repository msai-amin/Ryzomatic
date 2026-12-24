"""Extract nonidentifying timing evidence from the disposable-home launch logs."""
from pathlib import Path
import csv, re, statistics

def parse(chunk):
    route=re.search(r"Request: (\S+)",chunk)
    window=re.search(r"METRIC first window: ([\d.]+)",chunk)
    shutdown=re.search(r"METRIC shutdown: ([\d.]+)",chunk)
    status=re.search(r"Exit status: (\d+)",chunk)
    return [route[1] if route else "missing", float(window[1]) if window else None,
            float(shutdown[1]) if shutdown else None, int("Saved both files: true" in chunk),
            int("Fallback:" in chunk),int(status[1])]

with open("lifecycle925.csv","w",newline="") as f:
    out=csv.writer(f,lineterminator="\n")
    out.writerow("edition cycle route window_seconds shutdown_seconds saved fallback status".split())
    for ed in ("std","pro"):
        log=Path(".build/925/"+ed+"-launch.log").read_text()
        chunks=re.findall(r".*?Exit status: \d+\n",log,re.S)
        if len(chunks)!=200: raise ValueError("Incomplete launch log")
        results=[parse(c) for c in chunks]
        for i,row in enumerate(results,1): out.writerow([ed,i,*row])
        first=sorted(row[1] for row in results if row[1] is not None)
        stops=[row[2] for row in results if row[2] is not None]
        print(ed,len(first),statistics.median(first),first[int(.95*len(first)+.9999)-1],len(stops),statistics.median(stops))
        for route in sorted(set(row[0] for row in results)):
            subset=[row for row in results if row[0]==route]
            print(route,"saved",sum(row[3] for row in subset),"fallback",sum(row[4] for row in subset))
