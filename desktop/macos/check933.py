"""Run from desktop/macos against one mounted 0.9.3.3 candidate."""
from pathlib import Path
import argparse
import sys
import shutil
import subprocess
import tempfile
import time

parser = argparse.ArgumentParser()
parser.add_argument("edition", choices=["std", "pro"])
parser.add_argument("app", type=Path)
parser.add_argument("mode", choices=["small","corpus","repeat","library","shutdown","migration","large","large-retry","strict","offline","independent"])
args = parser.parse_args()
root = Path(".build/933").resolve()
app = args.app.resolve(strict=True)
mode = args.mode
prefix = str(app / "Contents") + "/"
assert (app / "Contents/Resources/Offline/Qwen3-License.txt").exists() == (args.edition == "pro")
profile = "span932" if mode == "migration" else "span933"
subprocess.run(["cmp", profile+"-"+args.edition+".json", app/f"Contents/Resources/Offline/Verifier/{profile}.json"],check=True)


def active():
    lines = subprocess.check_output(["ps","-axo","comm="], text=True).splitlines()
    return [p for p in lines if p.strip().startswith(prefix)]


if active():
    raise RuntimeError("Quit the mounted app before testing")
with tempfile.TemporaryDirectory(dir=root) as temp:
    home = Path(temp)
    if mode == "independent":
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        from benchmark933 import freeze
        fingerprint = freeze()
        review = root/".build/927/review"
        if not review.exists():
            review.symlink_to(Path(".build/927/review").resolve())
        if review.resolve() != Path(".build/927/review").resolve():
            raise ValueError("Independent review directory mismatch")
    if mode in ("repeat","library","shutdown","large","large-retry"):
        cmd = [Path(".build/930/launch").resolve(), app]
        cmd += ["20","--external","--pairs"] if mode == "repeat" else ["500","--external"] if mode == "shutdown" else ["3","--external","--library"]
        if mode in ("large","large-retry"):
            cmd.append("--large")
    else:
        (home/"Offline").symlink_to(app/"Contents/Resources/Offline")
        shutil.copy2(root/"suite",home/"suite")
        policy = '(version 1)(allow default)(deny network-outbound)(allow network-outbound (remote ip "localhost:*") (remote unix-socket))'
        cmd = ["/usr/bin/sandbox-exec","-p",policy,"/usr/bin/env","-i","PATH=/usr/bin:/bin",
               f"HOME={home}",f"CFFIXED_USER_HOME={home}",f"TMPDIR={home}",home/"suite"]
        if mode == "independent":
            cmd += ["--offline","--papers","--corpus","--reviewed","--independent","-strictAcademic","YES","-strictAcademic30","YES"]
        elif mode == "offline":
            cmd += ["--offline"]
        else:
            cmd += ["--strict928" if mode == "strict" else "--pdf931","-strictAcademic","YES","-strictAcademic30","YES"]
            if mode == "migration":
                cmd[-2] = "-strictAcademic29"
            if mode in ("corpus","migration"):
                cmd.append("--corpus")
    path = root/f"{args.edition}-{mode}.log"
    with path.open("w") as log:
        if mode == "independent":
            print("EVALUATION",fingerprint,file=log,flush=True)
        status = subprocess.run(cmd,stdout=log,stderr=subprocess.STDOUT,cwd=root).returncode
        time.sleep(1)
        remaining = len(active())
        print("EXIT",status,"ORPHANS",remaining,file=log)
    lines = path.read_text(errors="replace").splitlines()
    for line in lines:
        if line.startswith(("METRIC PDF QA","Successful launches","METRIC locations","METRIC Strict","EXIT")):
            print(line)
    if status or remaining:
        raise SystemExit("Check failed: "+str(path))
