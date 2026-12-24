"""Local release gate. A missing result never grants approval."""
import csv, json, re, subprocess, sys, time, hashlib
from pathlib import Path

root=Path(".build/927")
editions={"std":"Standard","pro":"Research Pro"}

def run(ed,mode):
    app=root/("native" if mode in ("launch","pilot") else "work" if mode=="work" else "installed")/("Ryzomatic "+editions[ed]+".app")
    prefix=str(app.resolve())+"/Contents/"
    def processes():
        lines=subprocess.check_output(["ps","-axo","rss=,comm="],text=True).splitlines()
        return [int(rss) for line in lines if len(line.split(None,1))==2
                for rss,cmd in [line.split(None,1)] if cmd.startswith(prefix) or mode=="offline" and cmd==str((root/(ed+"test")/"smoke").resolve())]
    if processes(): raise RuntimeError("Test application already running")
    if mode in ("launch","pilot"):
        cmd=["/usr/bin/caffeinate","-i",root/"launch",app,"500" if mode=="launch" else "16","--menu"]
    elif mode=="work":
        cmd=[root/"populated",app,"5","--menu","--work"]
    elif mode=="pairs":
        cmd=[root/"launch",app,"20","--external","--pairs"]
    elif mode=="external":
        cmd=[root/"launch",app,"2","--external"]
    elif mode=="library":
        cmd=[root/"populated",app,"3","--external","--library"]
    elif mode=="offline":
        cmd=["/usr/bin/sandbox-exec","-p",'(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))',
             root/(ed+"test")/"smoke","--offline","--papers","--corpus"]
        if "--independent" in sys.argv:
            from benchmark927 import freeze
            fingerprint=freeze()
            cmd.extend(["--reviewed","--independent"])
        elif "--reviewed" in sys.argv:
            subprocess.run([sys.executable,"benchmark927.py","--pdf"],check=True)
            cmd.append("--reviewed")
    else: raise ValueError(mode)
    peak=0
    with (root/(ed+"-"+mode+".log")).open("w") as log:
        if mode=="offline" and "--independent" in cmd:
            print("EVALUATION",fingerprint,file=log,flush=True)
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

if __name__=="__main__" and len(sys.argv)>1: run(*sys.argv[1:3])

def read(path):
    with open(path) as f: return list(csv.DictReader(f))

def log(ed,kind):
    path=root/f"{ed}-{kind}.log"
    return path.read_text(errors="replace") if path.exists() else ""

def clean(data,n):
    return (data.rstrip().endswith("EXIT 0 ORPHANS 0") and f"Successful launches: {n} of {n}" in data
            and data.count("Saved both files: true")==n and "Fallback:" not in data)

def assess():
    import statistics
    from benchmark927 import QUOTAS,freeze
    failures=[]
    def gate(name,x,target=1,upper=False):
        passed=x is not None and (x<=target if upper else x>=target)
        if not passed: failures.append(name)
        print("PASS" if passed else "FAIL",name,round(x,5) if x is not None else "missing",
              "<=" if upper else ">=",target)
    def count(rows,key): return sum(int(r[key]) for r in rows)
    def group(rows,key,value,n):
        found=[r for r in rows if r[key]==value]
        if len(found)!=n or len({r["id"] for r in found})!=n: raise ValueError("Incomplete or duplicate "+value)
        return found
    manifest=Path("questions926.json").read_bytes()
    if hashlib.sha256(manifest).hexdigest()!="4bfb7955876d62216b7697fbf24f8756565166780898e15dcf8bef84f4c6cb6c":
        raise ValueError("Wrong regression IDs")
    ids=json.loads(manifest)
    ranks=json.loads(Path("retrieval927.json").read_text())
    gate("Complete retrieval",set(ranks)==set(ids[:1500]))
    for k,limit in [(1,.92),(5,.985),(10,.995)]:
        gate(f"Recall@{k}",sum(0<r<=k for r in ranks.values())/1500,limit)
    try: fingerprint=freeze()
    except (ValueError,OSError) as error:
        print("Independent set:",error)
        fingerprint=None
    gate("Independent 10000 frozen",fingerprint is not None)
    for ed in editions:
        prefix=ed+" "
        rows=read(f"results927-{ed}.csv")
        if [r["id"] for r in rows]!=ids or [int(r["missing"]) for r in rows]!=[0]*1500+[1]*1500:
            raise ValueError("Wrong regression set")
        yes,no=rows[:1500],rows[1500:]
        exact=count(yes,"exact")
        minimum=.75 if ed=="std" else .85
        gate(prefix+"exact",exact/1500,minimum)
        gate(prefix+"refused",count(no,"refused")/1500,.98)
        for old in ("923","924","925","926"):
            gate(prefix+"correct vs "+old,exact,count(yes,"exact"+old))
            gate(prefix+"coverage vs "+old,1500-count(yes,"refused"),1500-count(yes,"refused"+old))
        returned=[r for r in rows if r["refused"]=="0"]
        gate(prefix+"traceable",count(returned,"trace"),len(returned))
        high=[r for r in returned if float(r["confidence"])>=.9]
        gate(prefix+"high confidence precision",count(high,"exact")/len(high) if high else None,.97)
        errors=[0.]*10
        for r in returned:
            p=float(r["confidence"])
            if not 0<=p<=1: raise ValueError("Invalid confidence")
            errors[min(9,int(p*10))]+=p-int(r["exact"])
        gate(prefix+"ECE",sum(map(abs,errors))/len(returned) if returned else None,.02,True)
        trials=read(f"trials927-{ed}.csv")
        gate(prefix+"matched model configurations",len(trials)==3 and len({r["generator"] for r in trials})==3 and
             all(r["reader"]==ed and int(r["answerable"])+int(r["missing"])>=1000 for r in trials))
        science=read(f"science927-{ed}.csv")
        for name,n,target in [("SciFact",188,.8),("QASPER",250,.5),("SciQ",250,.88)]:
            gate(prefix+name,count(group(science,"dataset",name,n),"correct")/n,target)
        controls=read(f"controls927-{ed}.csv")
        for task in ("scope","date","negative","units","relationship"):
            gate(prefix+"template "+task,count(group(controls,"task",task,300),"correct")/300,.98)
        for task in ("correction","conflicting-proof"):
            gate(prefix+task,count(group(controls,"task",task,750),"correct"),750)
        extra=read(f"coverage927-{ed}.csv")
        for task,n in (("answerable",1000),("missing",500),("QASPER",50),("SciQ",450)):
            subset=group(extra,"group",task,n)
            if task in ("answerable","missing") and {r["id"] for r in subset}.intersection(ids):
                raise ValueError("Repeated regression ID")
            print(prefix+"supplementary",task,count(subset,"correct"),"/",n)
        for task,n in (("two-sources",750),("quantity",375),("statistic",375),("mismatched-proof",312)):
            print(prefix+task,count(group(controls,"task",task,n),"correct"),"/",n)
        offline=log(ed,"offline")
        gate(prefix+"offline",offline.rstrip().endswith("EXIT 0 ORPHANS 0") and "METRIC adversarial 5/5" in offline and
             "METRIC session recovery 4/4" in offline and "METRIC offline resources verified:" in offline)
        memory=re.search(r"PeakKiB (\d+)",offline)
        gate(prefix+"sampled RSS GiB",int(memory[1])/1048576 if memory else None,12 if ed=="std" else 20,True)
        locations=re.search(r"METRIC locations (\d+) of 200",offline)
        gate(prefix+"automated locations",int(locations[1])/200 if locations else None,.99)
        gate(prefix+"PDF anchors",len(re.findall(r"METRIC PDF QA \S+ correct true located true",offline)),2)
        reviewed=re.findall(r"METRIC PDF reviewed (\S+) correct (\w+) located (\w+)",offline)
        full=len({r[0] for r in reviewed})==len(reviewed)==500
        gate(prefix+"500 reviewed",full)
        gate(prefix+"citation accuracy",sum(a==b=="true" for _,a,b in reviewed)/500 if full else None,.95)
        gate(prefix+"citation location",sum(b=="true" for _,_,b in reviewed)/500 if full else None,.99)
        blind=re.findall(r"METRIC independent (\d+) (\S+) (\w+)",offline)
        complete=bool(fingerprint and "EVALUATION "+fingerprint in offline and full and
                      [int(r[0]) for r in blind]==list(range(9500)))
        gate(prefix+"independent suite complete",complete)
        for name,n in QUOTAS.items():
            if name=="pdf": continue
            outcomes=[v=="true" for _,kind,v in blind if kind==name]
            limit={"false-premise":.98,"unanswerable":.98,"answerable":minimum,"claim":.8}.get(name)
            if limit: gate(prefix+"independent "+name,sum(outcomes)/n if complete and len(outcomes)==n else None,limit)
            elif complete: gate(prefix+"independent "+name+" count",len(outcomes)==n)

        menu=log(ed,"launch")
        gate(prefix+"500 graceful cycles",clean(menu,500) and menu.count("Exit status: 0\n")==500 and
             "Unhandled key" not in menu and all(menu.count("Menu dispatch "+k)==125 for k in ("q","w","close","terminate")))
        times=sorted(float(x) for x in re.findall(r"METRIC first window: ([\d.]+)",menu))
        stops=[float(x) for x in re.findall(r"METRIC shutdown: ([\d.]+)",menu)]
        gate(prefix+"p95 launch seconds",times[474] if len(times)==500 else None,2,True)
        gate(prefix+"median shutdown seconds",statistics.median(stops) if len(stops)==500 else None,1,True)
        work=log(ed,"work")
        gate(prefix+"instrumented active quit",clean(work,5) and "Work finished" not in work and
             work.count("Worker live true")>=3 and all("Work started "+name in work for name in
             ("inference","narration","indexing","export","OCR")))
        for mode,n in (("external",2),("pairs",20),("library",3)):
            series=log(ed,mode)
            gate(prefix+"signed "+mode,clean(series,n) and series.count("External quit delivered: true")==n)
        pairs=log(ed,"pairs")
        for kind,limit in (("first",1.5),("repeat",.8)):
            durations=[float(x) for x in re.findall(r"Home: "+kind+r"\s+METRIC first window: ([\d.]+)",pairs)]
            gate(prefix+kind+" home median",statistics.median(durations) if len(durations)==10 else None,limit,True)
        # Fresh app homes do not evict macOS filesystem caches.
        cold=log(ed,"cold")
        samples=[float(x) for x in re.findall(r"METRIC first window: ([\d.]+)",cold)]
        gate(prefix+"cold median",statistics.median(samples) if len(samples)>=10 and clean(cold,len(samples)) else None,1.5,True)
        for mode in ("dock","wake","inference","narration","export","OCR","indexing"):
            gate(prefix+"signed "+mode,clean(log(ed,mode),1))
    return failures

if __name__=="__main__":
    failed=assess()
    if failed: sys.exit("Promotion blocked: "+", ".join(failed))
