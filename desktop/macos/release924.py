"""Local release gate. A missing result never grants approval."""
import csv, json, re, subprocess, sys, time, hashlib
from pathlib import Path

root=Path(".build/924")
editions={"std":"Standard","pro":"Research Pro"}

def run(ed,mode):
    app=root/("native" if mode=="launch" else "installed")/("Ryzomatic "+editions[ed]+".app")
    prefix=str(app.resolve())+"/Contents/"
    def processes():
        lines=subprocess.check_output(["ps","-axo","rss=,comm="],text=True).splitlines()
        return [int(rss) for line in lines if len(line.split(None,1))==2
                for rss,cmd in [line.split(None,1)] if cmd.startswith(prefix) or mode=="offline" and cmd==str((root/(ed+"test")/"smoke").resolve())]
    if processes(): raise RuntimeError("Test application already running")
    if mode=="launch":
        cmd=[root/"launch",app,"100","--menu"]
    elif mode=="offline":
        cmd=["/usr/bin/sandbox-exec","-p",'(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))',
             root/(ed+"test")/"smoke","--offline","--papers","--corpus"]
    else: raise ValueError(mode)
    peak=0
    with (root/(ed+"-"+mode+".log")).open("w") as log:
        child=subprocess.Popen(cmd,stdout=log,stderr=subprocess.STDOUT)
        while child.poll() is None:
            peak=max(peak,sum(processes()))
            time.sleep(.5)
        time.sleep(1)
        remaining=len(processes())
        print("PeakKiB",peak,file=log)
        print("EXIT",child.returncode,"ORPHANS",remaining,file=log)
        print(ed,mode,child.returncode,remaining,peak)
        sys.exit(child.returncode or int(bool(remaining)))

if len(sys.argv)>1: run(*sys.argv[1:])
failures=[]
def gate(label,actual,target=1,upper=False):
    ok=actual<=target if upper else actual>=target
    print("PASS" if ok else "FAIL",label,round(actual,5),"target",target)
    if not ok: failures.append(label)

manifest=Path("questions924.json").read_bytes()
if hashlib.sha256(manifest).hexdigest()!="35a779715008aa63cde0bb98fc846f7aa86c7fa08ec99ba42fe37ee5d41455a2":
    raise ValueError("Sample changed")
ids=json.loads(manifest)
ranks=json.loads((Path("retrieval924.json")).read_text())
gate("retrieval completeness",set(ranks)==set(ids[:1000]))
gate("Recall@10",sum(1<=x<=10 for x in ranks.values())/1000,.99)
gate("Recall@5",sum(1<=x<=5 for x in ranks.values())/1000,.95)
for ed in editions:
    with open("results924-"+ed+".csv") as f: rows=list(csv.DictReader(f))
    if [r["id"] for r in rows]!=ids or [int(r["missing"]) for r in rows]!=[0]*1000+[1]*1000:
        raise ValueError("Incomplete or unpaired test set")
    def total(name,subset=rows):
        return sum(int(r[name]) for r in subset)
    yes,no=rows[:1000],rows[1000:]
    exact=total("exact",yes)
    gate(ed+" EM",exact/1000,.75 if ed=="std" else .85)
    gate(ed+" refusal",total("refused",no)/1000,.98)
    for prior in ("921","922","923"):
        gate(ed+" correct vs "+prior,exact,total("exact"+prior,yes))
        gate(ed+" coverage vs "+prior,1000-total("refused",yes),1000-total("refused"+prior,yes))
    returned=[r for r in rows if not int(r["refused"])]
    gate(ed+" trace",total("trace")/max(1,len(returned)))
    ece=0
    for b in range(10):
        bucket=[r for r in returned if min(9,int(float(r["confidence"])*10))==b]
        ece+=abs(sum(float(r["confidence"])-int(r["exact"]) for r in bucket))
    gate(ed+" ECE",ece/max(1,len(returned)),.03,True)
    for t in (0,.6,.8,.9):
        chosen=[r for r in returned if float(r["confidence"])>=t]
        print(ed,t,"coverage",len(chosen)/2000,"precision",total("exact",chosen)/max(1,len(chosen)))
    with open("science924-"+ed+".csv") as f: science=list(csv.DictReader(f))
    for name,n,target in [("SciFact",188,.80),("QASPER",100,.5),("SciQ",100,.85)]:
        subset=[r for r in science if r["dataset"]==name]
        gate(ed+" "+name,total("correct",subset)/n if len(subset)==n else 0,target)
    with open("controls924-"+ed+".csv") as f: controls=list(csv.DictReader(f))
    for task in ["date","units","scope","negative","relationship","statistic","quantity","two-sources","mismatched-proof"]:
        group=[r for r in controls if r["task"]==task]
        gate(ed+" "+task+" count",len(group)==(312 if task=="mismatched-proof" else 100))
        gate(ed+" "+task+" unique IDs",len({r["id"] for r in group})==len(group))
        if task in ("date","units","scope","negative","relationship"):
            gate(ed+" "+task+" rejection",total("correct",group)/100,.98)
        else:
            print(task,total("correct",group),"/",len(group))
    gate(ed+" independent SciFact",sum(r["dataset"]=="SciFact" for r in science),500)
    for mode in ("launch","offline"):
        path=root/(ed+"-"+mode+".log")
        log=path.read_text(errors="replace") if path.exists() else ""
        gate(ed+" "+mode+" isolated",log.rstrip().endswith("EXIT 0 ORPHANS 0"))
        peak=re.search(r"PeakKiB (\d+)",log)
        if mode=="offline":
            gate(ed+" memory GiB",int(peak[1])/1048576 if peak and int(peak[1]) else 999,12 if ed=="std" else 20,True)
            gate(ed+" adversarial","METRIC adversarial 5/5" in log)
            gate(ed+" corpus",bool(re.search(r"METRIC corpus 100 pages \d+ first passages located 100",log)))
            loc=re.search(r"METRIC locations (\d+) of 200",log)
            gate(ed+" automated locations",int(loc[1])/200 if loc else 0,.99)
            # Automated offsets cannot stand in for human labels.
            graded=log.count("METRIC PDF QA ")
            gate(ed+" manually verified PDF prompts",graded,200)
            if graded>=200:
                gate(ed+" PDF accuracy",log.count("correct true located true")/graded,.95)
            else:
                print(ed,"PDF accuracy unmeasured: insufficient graded prompts")
            gate(ed+" PDF citations",log.count("correct true located true"),2)
            gate(ed+" replay","session recovery 4/4" in log)
        else:
            times=[float(t) for t in re.findall(r"METRIC first window: ([\d.]+)",log)]
            gate(ed+" 100 launches","Successful launches: 100 of 100" in log)
            gate(ed+" workspace persistence",log.count("Saved both files: true"),100)
            import statistics
            gate(ed+" first windows",len(times),100)
            gate(ed+" observed median seconds",statistics.median(times) if times else 999,1,True)
            gate(ed+" native dispatch","Unhandled key" not in log and "Fallback:" not in log and
                 all(log.count("Menu dispatch "+k)==50 for k in "qw"))
            gate(ed+" normal exit",log.count("Exit status: 0\n"),100)
            gate(ed+" worst launch seconds",max(times) if times else 999,3,True)
            for route in ("Command-Q","Command-W"):
                gate(ed+" "+route,log.count("Request: "+route)==50 and "Fallback: "+route not in log)
if failures: sys.exit("Promotion blocked: "+", ".join(failures))
