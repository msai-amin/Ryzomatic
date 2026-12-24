"""Local release gate. A missing result never grants approval."""
import csv, json, re, subprocess, sys, time, hashlib
from pathlib import Path

root=Path(".build/926")
editions={"std":"Standard","pro":"Research Pro"}

def run(ed,mode):
    app=root/("native" if mode=="launch" else "work" if mode=="work" else "installed")/("Ryzomatic "+editions[ed]+".app")
    prefix=str(app.resolve())+"/Contents/"
    def processes():
        lines=subprocess.check_output(["ps","-axo","rss=,comm="],text=True).splitlines()
        return [int(rss) for line in lines if len(line.split(None,1))==2
                for rss,cmd in [line.split(None,1)] if cmd.startswith(prefix) or mode=="offline" and cmd==str((root/(ed+"test")/"smoke").resolve())]
    if processes(): raise RuntimeError("Test application already running")
    if mode=="launch":
        cmd=[root/"launch",app,"200","--menu"]
    elif mode=="work":
        cmd=[root/"external",app,"5","--menu","--work"]
    elif mode=="pairs":
        cmd=[root/"external",app,"20","--external","--pairs"]
    elif mode=="external":
        cmd=[root/"external",app,"2","--external"]
    elif mode=="offline":
        cmd=["/usr/bin/sandbox-exec","-p",'(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))',
             root/(ed+"test")/"smoke","--offline","--papers","--corpus"]
        if "--reviewed" in sys.argv:
            subprocess.run([sys.executable,"review925.py"],check=True)
            cmd.append("--reviewed")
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

if len(sys.argv)>1: run(*sys.argv[1:3])
failures=[]
def gate(label,actual,target=1,upper=False):
    if actual is None:
        print("FAIL",label,"incomplete sample, target",target)
        failures.append(label)
        return
    ok=actual<=target if upper else actual>=target
    print("PASS" if ok else "FAIL",label,round(actual,5),"target",target)
    if not ok: failures.append(label)

manifest=Path("questions926.json").read_bytes()
if hashlib.sha256(manifest).hexdigest()!="4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c":
    raise ValueError("Sample changed")
ids=json.loads(manifest)
ranks=json.loads((Path("retrieval926.json")).read_text())
gate("retrieval completeness",set(ranks)==set(ids[:1500]))
gate("Recall@10",sum(1<=x<=10 for x in ranks.values())/1500,.995)
gate("Recall@5",sum(1<=x<=5 for x in ranks.values())/1500,.985)
gate("Recall@1",sum(x==1 for x in ranks.values())/1500,.92)
for ed in editions:
    with open("results926-"+ed+".csv") as f: rows=list(csv.DictReader(f))
    if [r["id"] for r in rows]!=ids or [int(r["missing"]) for r in rows]!=[0]*1500+[1]*1500:
        raise ValueError("Incomplete or unpaired test set")
    def total(name,subset=rows):
        return sum(int(r[name]) for r in subset)
    yes,no=rows[:1500],rows[1500:]
    exact=total("exact",yes)
    gate(ed+" EM",exact/1500,.75 if ed=="std" else .85)
    gate(ed+" refusal",total("refused",no)/1500,.98)
    for prior in ("923","924","925"):
        gate(ed+" correct vs "+prior,exact,total("exact"+prior,yes))
        gate(ed+" coverage vs "+prior,1500-total("refused",yes),1500-total("refused"+prior,yes))
    returned=[r for r in rows if not int(r["refused"])]
    gate(ed+" trace",total("trace")/max(1,len(returned)))
    ece=0
    for b in range(10):
        bucket=[r for r in returned if min(9,int(float(r["confidence"])*10))==b]
        ece+=abs(sum(float(r["confidence"])-int(r["exact"]) for r in bucket))
    gate(ed+" ECE",ece/max(1,len(returned)),.02,True)
    high=[r for r in returned if float(r["confidence"])>=.9]
    gate(ed+" precision at 90%",total("exact",high)/max(1,len(high)),.97)
    for t in (0,.6,.8,.9):
        chosen=[r for r in returned if float(r["confidence"])>=t]
        print(ed,t,"coverage",len(chosen)/3000,"precision",total("exact",chosen)/max(1,len(chosen)))
    with open("science926-"+ed+".csv") as f: science=list(csv.DictReader(f))
    for name,n,target in [("SciFact",188,.80),("QASPER",250,.5),("SciQ",250,.85)]:
        subset=[r for r in science if r["dataset"]==name]
        gate(ed+" "+name+" distinct prompts",len({r["id"] for r in subset})==len(subset)==n)
        gate(ed+" "+name,total("correct",subset)/n if len(subset)==n else 0,target)
    with open("trials926-"+ed+".csv") as f: trials=list(csv.DictReader(f))
    models={r["generator"] for r in trials if r["reader"]==ed}
    gate(ed+" paired model shortlist",len(trials)==2 and models=={"llama3.2-1b","qwen3-8b"})
    sizes={(int(r["answerable"]),int(r["missing"])) for r in trials}
    gate(ed+" matched development sample",len(sizes)==1 and sum(next(iter(sizes)))>=500)
    with open("controls926-"+ed+".csv") as f: controls=list(csv.DictReader(f))
    for task in ["date","units","scope","negative","relationship","correction","conflicting-proof","statistic","quantity","two-sources","mismatched-proof"]:
        group=[r for r in controls if r["task"]==task]
        gate(ed+" "+task+" count",len(group)==(312 if task=="mismatched-proof" else 150 if task in ("statistic","quantity") else 200))
        gate(ed+" "+task+" unique IDs",len({r["id"] for r in group})==len(group))
        if task in ("correction","conflicting-proof"):
            gate(ed+" "+task,total("correct",group),200)
        elif task in ("date","units","scope","negative","relationship"):
            gate(ed+" "+task+" rejection",total("correct",group)/200,.98)
        else:
            print(task,total("correct",group),"/",len(group))
    with open("claims926.csv") as f: claims=list(csv.DictReader(f))
    gate(ed+" labeled claims",len({r["id"] for r in claims}),500)
    gate(ed+" independent SciFact",sum(r["group"]=="development" for r in claims),500)
    development={r["id"]:r["correct"] for r in claims if r["group"]=="development"}
    gate(ed+" matched SciFact",development=={r["id"]:r["correct"] for r in science if r["dataset"]=="SciFact"})
    gate(ed+" no incorrect verification",sum(r["category"]=="Verified" and r["exact"]=="0" for r in rows),0,True)
    gate(ed+" paired evidence",all(r["trace"]=="1" for r in returned))
    for mode in ("launch","offline"):
        path=root/(ed+"-"+mode+".log")
        log=path.read_text(errors="replace") if path.exists() else ""
        gate(ed+" "+mode+" isolated",log.rstrip().endswith("EXIT 0 ORPHANS 0"))
        peak=re.search(r"PeakKiB (\d+)",log)
        if mode=="offline":
            gate(ed+" memory GiB",int(peak[1])/1048576 if peak and int(peak[1]) else None,12 if ed=="std" else 20,True)
            gate(ed+" adversarial","METRIC adversarial 5/5" in log)
            gate(ed+" corpus",bool(re.search(r"METRIC corpus 100 pages \d+ first passages located 100",log)))
            loc=re.search(r"METRIC locations (\d+) of 200",log)
            gate(ed+" automated locations",int(loc[1])/200 if loc else 0,.99)
            # Automated offsets cannot stand in for human labels.
            graded=len(set(re.findall(r"METRIC PDF QA (\S+) correct",log)))
            gate(ed+" manually verified PDF prompts",graded,200)
            if graded>=200:
                gate(ed+" reviewed locations",len(re.findall(r"METRIC PDF QA .* located true",log))/graded,.99)
                gate(ed+" PDF accuracy",log.count("correct true located true")/graded,.95)
            else:
                print(ed,"PDF accuracy unmeasured: insufficient graded prompts")
            gate(ed+" PDF citations",log.count("correct true located true"),2)
            gate(ed+" replay","session recovery 4/4" in log)
        else:
            times=[float(t) for t in re.findall(r"METRIC first window: ([\d.]+)",log)]
            gate(ed+" 200 launches","Successful launches: 200 of 200" in log)
            gate(ed+" workspace persistence",log.count("Saved both files: true"),200)
            import statistics
            gate(ed+" first windows",len(times),200)
            gate(ed+" observed median seconds",statistics.median(times) if times else None,.8,True)
            gate(ed+" native dispatch","Unhandled key" not in log and "Fallback:" not in log and
                 all(log.count("Menu dispatch "+k)==50 for k in ("q","w","close","terminate")))
            gate(ed+" normal exit",log.count("Exit status: 0\n"),200)
            gate(ed+" worst launch seconds",max(times) if len(times)==200 else None,3,True)
            gate(ed+" p95 launch",sorted(times)[189] if len(times)==200 else None,2,True)
            stops=[float(t) for t in re.findall(r"METRIC shutdown: ([\d.]+)",log)]
            gate(ed+" median shutdown",statistics.median(stops) if len(stops)==200 else None,1,True)
            for route in ("Command-Q","Command-W","Command-CLOSE","Command-TERMINATE"):
                gate(ed+" "+route,log.count("Request: "+route)==50 and "Fallback: "+route not in log)
    work=root/(ed+"-work.log")
    log=work.read_text(errors="replace") if work.exists() else ""
    gate(ed+" active quit",log.rstrip().endswith("EXIT 0 ORPHANS 0") and
         "Successful launches: 5 of 5" in log and "Work finished" not in log and
         log.count("Worker live true")>=3 and all("Work started "+task in log for task in
         ("inference","narration","export","OCR","indexing")))
    # The instrumented menu matrix cannot certify cold start or the shipping application's active-work paths.
    pairs=root/(ed+"-pairs.log")
    series=pairs.read_text(errors="replace") if pairs.exists() else ""
    gate(ed+" signed paired launches",series.rstrip().endswith("EXIT 0 ORPHANS 0") and
         "Successful launches: 20 of 20" in series and series.count("External quit delivered: true")==20)
    for kind,limit in (("first",1.5),("repeat",.8)):
        observations=[float(t) for t in re.findall(r"Home: "+kind+r"\s+METRIC first window: ([\d.]+)",series)]
        gate(ed+" signed "+kind+" median",statistics.median(observations) if len(observations)==10 else None,limit,True)
    for route in ("cold","dock","external","inference","OCR","narration","export","indexing"):
        path=root/(ed+"-"+route+".log")
        gate(ed+" packaged "+route,path.exists() and path.read_text().rstrip().endswith("EXIT 0 ORPHANS 0"))
if failures: sys.exit("Promotion blocked: "+", ".join(failures))
