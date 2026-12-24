"""Run installed checks, or fail closed on absent or below-target release data."""
from pathlib import Path
import csv, json, re, subprocess, sys

root = Path(".build/922")
editions = {"std":"Standard","pro":"Research Pro"}

def app(ed):
    return root/"installed"/("Ryzomatic "+editions[ed]+".app")

def orphans(ed):
    output = subprocess.check_output(["ps","-axo","comm="],text=True)
    prefix = str(app(ed).resolve())+"/Contents/"
    return [line for line in output.splitlines() if line.startswith(prefix)]

def exercise(ed,mode):
    if mode == "launch":
        command = [root/"launch", app(ed), "100"]
    else:
        command = ["/usr/bin/sandbox-exec","-p",'(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))',
                   root/(ed+"test")/"smoke","--offline","--papers"]
    with (root/(ed+"-"+mode+".log")).open("w") as log:
        status = subprocess.run(command,stdout=log,stderr=subprocess.STDOUT).returncode
        remaining = orphans(ed)
        print("EXIT",status,"ORPHANS",len(remaining),file=log)
        print(ed,mode,status,remaining)
    sys.exit(status or int(bool(remaining)))

if len(sys.argv)>1:
    exercise(sys.argv[1],sys.argv[2])

failures = []
def check(name,value,target,upper=False):
    ok = value<=target if upper else value>=target
    print("PASS" if ok else "FAIL",name,round(value,5),"<=" if upper else ">=",target)
    if not ok: failures.append(name)

ranks = json.loads((root/"data/final/retrieval.json").read_text())
assert len(ranks)==250
check("Recall@10",sum(1<=i<=10 for i in ranks.values())/250,.98)
for ed in editions:
    rows = json.loads((root/(ed+".json")).read_text())
    yes = [r for r in rows if not r["missing"]]
    no = [r for r in rows if r["missing"]]
    assert len(yes)==len(no)==250 and {r["id"] for r in yes}==set(ranks)
    assert len({r["id"] for r in rows})==500
    check(ed+" EM",sum(r["exact"] for r in yes)/250,.82 if ed=="pro" else .70)
    check(ed+" refusal",sum(r["refused"] for r in no)/250,.97)
    answers = [r for r in rows if not r["refused"]]
    check(ed+" trace",sum(r["trace"] for r in answers)/max(1,len(answers)),1)
    ece = 0
    for b in range(10):
        bucket = [r for r in answers if min(9,int(r["confidence"]*10))==b]
        ece += abs(sum(r["confidence"]-r["exact"] for r in bucket))
    check(ed+" returned-span ECE",ece/max(1,len(answers)),.05,True)
    with (root/("science-"+ed+".csv")).open() as f:
        science = list(csv.DictReader(f))
    for key,target in [("SciFact",.75),("QASPER",.40),("SciQ",.80)]:
        subset = [int(r["correct"]) for r in science if r["dataset"]==key]
        assert len(subset)==(188 if key=="SciFact" else 100)
        check(ed+" "+key,sum(subset)/len(subset),target)
    for mode in ("launch","offline"):
        log = root/(ed+"-"+mode+".log")
        output = log.read_text(errors="replace") if log.exists() else ""
        check(ed+" "+mode+" clean exit",int(output.rstrip().endswith("EXIT 0 ORPHANS 0")),1)
        check(ed+" "+mode+" no orphans",int(output.rstrip().endswith("ORPHANS 0")),1)
        if mode=="launch":
            times = [float(x) for x in re.findall(r"METRIC first window: ([\d.]+)",output)]
            run = re.search(r"Successful launches: (\d+) of 100",output)
            check(ed+" launches",int(run[1]) if run else 0,100)
            check(ed+" graceful shutdown",output.count("Exit status: 0\n"),100)
            check(ed+" maximum startup",max(times,default=999),3,True)
        else:
            check(ed+" adversarial",int("METRIC adversarial 5/5" in output),1)
            check(ed+" papers",output.count("correct true located true"),2)
if failures: sys.exit("Promotion blocked: "+", ".join(failures))
