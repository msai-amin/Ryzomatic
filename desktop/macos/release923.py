"""Local release gate. A missing result never grants approval."""
import csv, json, re, subprocess, sys, time, hashlib
from pathlib import Path

root=Path(".build/923")
editions={"std":"Standard","pro":"Research Pro"}

def run(ed,mode):
    app=root/"installed"/("Ryzomatic "+editions[ed]+".app")
    prefix=str(app.resolve())+"/Contents/"
    def processes():
        lines=subprocess.check_output(["ps","-axo","rss=,comm="],text=True).splitlines()
        return [int(rss) for line in lines if len(line.split(None,1))==2
                for rss,cmd in [line.split(None,1)] if cmd.startswith(prefix) or cmd==str((root/(ed+"test")/"smoke").resolve())]
    if processes(): raise RuntimeError("Test application already running")
    if mode=="launch":
        cmd=[root/"launch",app,"100"]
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

manifest=Path("questions923.json").read_bytes()
if hashlib.sha256(manifest).hexdigest()!="044d7a80ca3d4127938365addc695941d2475203ab65150ce93a6499c4041840":
    raise ValueError("Sample changed")
ids=json.loads(manifest)
ranks=json.loads((root/"data/frozen/retrieval.json").read_text())
gate("retrieval completeness",set(ranks)==set(ids[:500]))
gate("Recall@10",sum(1<=x<=10 for x in ranks.values())/500,.98)
for ed in editions:
    with open("results923-"+ed+".csv") as f: rows=list(csv.DictReader(f))
    if [r["id"] for r in rows]!=ids or [int(r["missing"]) for r in rows]!=[0]*500+[1]*500:
        raise ValueError("Incomplete or unpaired test set")
    def total(name,subset=rows):
        return sum(int(r[name]) for r in subset)
    yes,no=rows[:500],rows[500:]
    exact=total("exact",yes)
    gate(ed+" EM",exact/500,.70 if ed=="std" else .80)
    gate(ed+" refusal",total("refused",no)/500,.97)
    for prior in ("921","922"):
        gate(ed+" correct vs "+prior,exact,total("exact"+prior,yes))
        gate(ed+" coverage vs "+prior,500-total("refused",yes),500-total("refused"+prior,yes))
    returned=[r for r in rows if not int(r["refused"])]
    gate(ed+" trace",total("trace")/max(1,len(returned)))
    ece=0
    for b in range(10):
        bucket=[r for r in returned if min(9,int(float(r["confidence"])*10))==b]
        ece+=abs(sum(float(r["confidence"])-int(r["exact"]) for r in bucket))
    gate(ed+" ECE",ece/max(1,len(returned)),.05,True)
    for t in (0,.6,.8,.9):
        chosen=[r for r in returned if float(r["confidence"])>=t]
        print(ed,t,"coverage",len(chosen)/1000,"precision",total("exact",chosen)/max(1,len(chosen)))
    with open("science923-"+ed+".csv") as f: science=list(csv.DictReader(f))
    for name,n,target in [("SciFact",188,.75),("QASPER",100,.4),("SciQ",100,.8)]:
        subset=[r for r in science if r["dataset"]==name]
        gate(ed+" "+name,total("correct",subset)/n if len(subset)==n else 0,target)
    for mode in ("launch","offline"):
        path=root/(ed+"-"+mode+".log")
        log=path.read_text(errors="replace") if path.exists() else ""
        gate(ed+" "+mode+" isolated",log.rstrip().endswith("EXIT 0 ORPHANS 0"))
        peak=re.search(r"PeakKiB (\d+)",log)
        if mode=="offline":
            gate(ed+" memory GiB",int(peak[1])/1048576 if peak and int(peak[1]) else 999,12 if ed=="std" else 20,True)
            gate(ed+" adversarial","METRIC adversarial 5/5" in log)
            gate(ed+" corpus","METRIC corpus 50 pages 1440 first passages located 50" in log)
            gate(ed+" PDF citations",log.count("correct true located true"),2)
            gate(ed+" replay","session recovery 4/4" in log)
        else:
            times=[float(t) for t in re.findall(r"METRIC first window: ([\d.]+)",log)]
            gate(ed+" 100 launches","Successful launches: 100 of 100" in log)
            gate(ed+" workspace persistence",log.count("Saved both files: true"),100)
            gate(ed+" application quit without fallback", "Request: application" in log and "Fallback: application" not in log)
            gate(ed+" normal exit",log.count("Exit status: 0\n"),100)
            gate(ed+" worst launch seconds",max(times) if len(times)==100 else 999,3,True)
            for route in ("Command-Q","Command-W"):
                gate(ed+" "+route,"Request: "+route in log and "Fallback: "+route not in log)
if failures: sys.exit("Promotion blocked: "+", ".join(failures))
