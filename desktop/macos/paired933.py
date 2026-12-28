"""Descriptive paired diagnostics, not an independent certification."""
import csv
import math
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from release933 import rows


def paired(a,b):
    gains = sum(not x and y for x,y in zip(a,b,strict=True))
    losses = sum(x and not y for x,y in zip(a,b,strict=True))
    d = gains + losses
    p = min(1., 2*sum(math.comb(d,k) for k in range(min(gains,losses)+1)) / (2**d))
    n = len(b)
    if n == 0:
        raise ValueError("Empty evaluation")
    proportion = sum(b)/n
    z = 1.959964
    centre = (proportion + z*z/(2*n))/(1+z*z/n)
    delta = z * math.sqrt(proportion*(1-proportion)/n + z*z/(4*n*n))/(1+z*z/n)
    return [n,sum(a),sum(b),gains,losses,round(p,6),round(centre-delta,6),round(centre+delta,6)]


def aligned(files,keys):
    a,b = map(rows,files)
    ids = lambda data:[tuple(x[k] for k in keys) for x in data]
    if ids(a) != ids(b) or len(set(ids(a))) != len(a):
        raise ValueError("Unpaired inputs")
    return a,b


def report(out):
    writer = csv.writer(out,lineterminator="\n")
    writer.writerow("edition baseline metric n previous current gained lost exact_mcnemar_p wilson_low wilson_high".split())
    for ed in ["std","pro"]:
        for qa,science in [("932","932"),("931","931"),("928d","927")]:
            data = aligned([f"results{v}-{ed}.csv" for v in (qa,"933")],("id","missing"))
            for name,k,missing,target in [("exact","exact","0","1"),("attempt","refused","0","0"),
                                          ("refusal","refused","1","1")]:
                scores = [[r[k] == target for r in items if r["missing"]==missing] for items in data]
                writer.writerow([ed,qa,name,*paired(*scores)])
            data = aligned([f"science{v}-{ed}.csv" for v in (science,"933")],("dataset","id","target"))
            for name in ["SciFact","SciQ","QASPER"]:
                scores = [[r["correct"]=="1" for r in items if r["dataset"]==name] for items in data]
                writer.writerow([ed,science,name,*paired(*scores)])


if __name__ == "__main__":
    with open("intervals933.csv","w",newline="") as out:
        report(out)
