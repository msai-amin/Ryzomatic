"""Paired smoke and resource measurements of the packaged verifier, not the generator."""
from pathlib import Path
import json
import os
import subprocess
import sys
import time

app = Path(sys.argv[1]).resolve()
root = app/"Contents/Resources/Offline"
worker = [root/"Piper/runtime/bin/python","-IB",root/"Verifier/verify.py"]
policy = "(version 1)(allow default)(deny network*)"
cases = [
    ("Where is the museum?", "The museum is in London.", "London"),
    ("How many visitors came?", "A museum received 35 visitors.", "35"),
    ("Where is the library?", "The library is in Madrid.", "Madrid"),
    ("How many patients were enrolled?", "The trial enrolled 125 patients.", "125"),
    ("What is the mean?", "The median was 21.", ""),
    ("What benefits were observed in humans?", "Benefits in mice only included faster recovery.", ""),
    ("What was the weight in kg?", "No weight measurements were reported.", ""),
]
for mode in ["strict29","strict30"]:
    requests = [dict(query=q,texts=[t],academic=[i>=3], **{mode:True})
                for i,(q,t,_) in enumerate(cases)]
    begin = time.monotonic()
    proc = subprocess.Popen(["sandbox-exec","-p",policy,*worker],
                            stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
    try:
        responses = []
        for request in requests:
            proc.stdin.write(json.dumps(request)+"\n")
            proc.stdin.flush()
            responses.append(json.loads(proc.stdout.readline()))
        proc.stdin.close()
        _,status,stats = os.wait4(proc.pid,0)
        proc.returncode = os.waitstatus_to_exitcode(status)
        if proc.returncode:
            raise RuntimeError("Verifier exited abnormally")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
    print(mode,"correct",sum(x["answer"]==case[2] for x,case in zip(responses,cases,strict=True)),
          "of",len(cases),"seconds",round(time.monotonic()-begin,3),"peak MiB",round(stats.ru_maxrss/2**20))
    print([r["answer"] for r in responses])
