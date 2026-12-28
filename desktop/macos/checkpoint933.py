"""Pre-integration gate. Never fit, replace the reference, or average away regressions."""
import argparse
import csv
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile

BASE = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE))
ROOT = Path(".build/933")
REFERENCES = {
    "std": "0786ce92faf4048e7a799b4b764bcac78a08425dc30ee9541e6634516952ed12",
    "pro": "48b622a101da46e4821a09169ce092ec42ae7743d2bcdbb7e62725391cfb9a53",
}
CALIBRATION_REFERENCES = {
    "std":"7736939ad404e6c312194e5eb8e94dabca42ab62d3407ca6aa78e5983db9eaeb",
    "pro":"a9c1604cdd21a497dcbf8882b52065fdd37de4e012b59b3457105a2cb6e60f11",
}
REVIEW_REFERENCES = {
    "std":"c1e91af59cf0b655edeaf025451e055972626212078e79f912a58701b6591bdd",
    "pro":"06ed11b115388c0f9406527d4a5c8a044465d01c66ea6c784f62f969d7180f9f",
}
PAIRED_REFERENCES = {
    "std":"8f2f7fc3088579665727aeefb9b7ab8336e15abca973287f1b1a3737e2281c6d",
    "pro":"a257f71d9096a39e12b235e9c0965d2b7a8248fbe0eb4d641d2054a792f6dc38",
}
PRO_REFERENCES = {
    "std":"80b2caf9466f47eba8afd4f97f3f7842ba2c9085516df4dae6613faee74c7b0a",
    "pro":"15464cbe28731739b3c3a0f667b4e1accc840645b6519148df86be4d58f2dcbd",
}
ACCURACY_REFERENCES = {
    "std":"c5fc938ddbe4868289d7a4dfc7015c98309c7d016af014f02166fb0b9b26b1d0",
    "pro":"d5a0c1d4febbae434d66b67bc4ebcaefc71b7b59747bcfa62bcc9d7cbf4e69a3",
}
RECOVERY_REFERENCES = {
    "std":"aba2fe79039d89f10f050a429b3fb99069ec318f0cf5298f8fa14a7c632d0a9e",
    "pro":"677d42b2e598ab075e20133dc3ef1fd1e04eb66dc3e017b5a3fb9561fb0a4bfe",
}
P0_REFERENCES = {
    "std":"bbef110b4c2b95a3b3ff1a41f294b323c2030093c1b30b5f53654903565e48bf",
    "pro":"999cbc01fd6ba487378780d38168221ba7bd5843aa583c802bf5a76adfb41d25",
}
READERS = {
    "std": "204a84036a76ec7dafad3a4613f9425316b0308d77ad88326795fef6eb64b718",
    "pro": "55e46df050523d2c4ebc0038ec62d3a987c63fcf6ae5dec2b62fb07cddc90b1c",
}
NLI = "a1da6815c8da542d16381c7d84892d409b4b6604d655bb3054ecb15dd8714e6e"
RANKER = "e9d8ebf845c413e981c175bfe49a3bfa9b3dcce2a3ba54875ee5df5a58639fbe"
SCIENCE = "597543b3364bf36be61d754e8f8636d61dc82b385725ca07090beb09637074f9"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream,"sha256").hexdigest()


def unchanged(root, ed):
    peer = "std" if ed == "pro" else "pro"
    pinned = {"Verifier/qa/model.onnx":READERS[ed], "Verifier/secondary/model.onnx":READERS[peer],
              "Verifier/nli/model.onnx":NLI, "Ranker/model.onnx":RANKER,
              "Verifier/science927.json":SCIENCE}
    for name, expected in pinned.items():
        if digest(root/name) != expected:
            return False
    for folder in ("Verifier","Ranker"):
        for path in (root/folder).rglob("*"):
            if path.is_file() and (path.suffix.lower() in {".onnx",".gguf",".safetensors",".pt",".bin",".mlmodel"}
                                   or path.match("science*.json")):
                if path.relative_to(root).as_posix() not in pinned:
                    return False
    return True


def compare(ed, prior, current):
    if len(prior) != 3000 or len(current) != len(prior):
        raise ValueError("Incomplete replay")
    for i,(a,b) in enumerate(zip(prior,current)):
        if any(a[k] != b[k] for k in ("id","missing","prior_agreement")):
            raise ValueError("Changed pairing, labels or consensus membership")
        if b["missing"] != str(int(i>=1500)) or any(b[k] not in {"0","1"} for k in ("exact","refused","trace")):
            raise ValueError("Invalid labels")
        if b["trace"] == b["refused"] or (b["exact"]=="1" and (i>=1500 or b["refused"]=="1")):
            raise ValueError("Inconsistent answer or missing literal trace")
    passed = True
    for name,field,value,part,minimum in [
        ("M2 exact","exact","1",slice(1500),1140 if ed=="std" else 1275),
        ("M2 attempts","refused","0",slice(1500),1275 if ed=="std" else 1320),
        ("M3 refusal","refused","1",slice(1500,None),1470)]:
        old,new = [{r["id"] for r in rows[part] if r[field]==value} for rows in (prior,current)]
        ok = len(new)>=minimum and not old-new
        print(ed,name,len(new),"required",minimum,"gained",len(new-old),"lost",len(old-new),"PASS" if ok else "FAIL")
        passed &= ok
    if ed == "pro":
        errors = sum(r["prior_agreement"]=="1" and r["refused"]=="0" for r in current[1500:])
        print("pro M3 consensus errors",errors,"maximum 10")
        passed &= errors <= 10
    return passed


def read(path):
    with path.open(newline="") as stream:
        return list(csv.DictReader(stream))


def baseline(ed):
    ref = Path(f"results933-{ed}.csv")
    if digest(ref) != REFERENCES[ed]:
        raise ValueError("Changed 0.9.3.3 baseline: "+ed)
    if ed == "pro":
        # The post-build checkpoint recovered three more refusals with no losses.
        ref = Path("checkpoint933-pro.csv")
        if digest(ref) != "9669b501af9d19d4059018683f039c386b51f322e1b02bf443033c6bf9e029e6":
            raise ValueError("Changed post-build Pro baseline")
    p0 = Path(f"checkpoint-p0-{ed}.csv")
    if digest(p0) != P0_REFERENCES[ed]:
        raise ValueError("Changed P0 reference: "+ed)
    calibrated = Path(f"checkpoint-a639d4e-{ed}.csv")
    if digest(calibrated) != CALIBRATION_REFERENCES[ed]:
        raise ValueError("Changed calibration reference: "+ed)
    if ed == "std":
        calibrated = Path("checkpoint-1a3b46b-std.csv")
        if digest(calibrated) != "00da92ddfaee3020092b80c915371b99c98adb91cbe24f1bd7c197e1f2341b32":
            raise ValueError("Changed Standard calibration reference")
    recovery = Path(f"checkpoint-ec93a59-{ed}.csv")
    if digest(recovery) != RECOVERY_REFERENCES[ed]:
        raise ValueError("Changed recovery reference: "+ed)
    accuracy = Path(f"checkpoint-3753a89-{ed}.csv")
    if digest(accuracy) != ACCURACY_REFERENCES[ed]:
        raise ValueError("Changed accuracy reference: "+ed)
    reference = Path(f"checkpoint-daad850-{ed}.csv")
    if digest(reference) != PRO_REFERENCES[ed]:
        raise ValueError("Changed Pro recovery reference: "+ed)
    paired = Path(f"checkpoint-a3feb5b-{ed}.csv")
    if digest(paired) != PAIRED_REFERENCES[ed]:
        raise ValueError("Changed paired recovery reference: "+ed)
    reviewed = Path(f"checkpoint-1808f41-{ed}.csv")
    if digest(reviewed) != REVIEW_REFERENCES[ed]:
        raise ValueError("Changed review reference: "+ed)
    return read(reviewed)


def checkpoint():
    from score928 import replay
    # Run the existing models, never proposed replacements or historical candidate scores.
    for path,expected in [(".build/921/nli/model.onnx",NLI),(".build/922/proModels/nli/model.onnx",NLI),
                          (".build/ranker92/model.onnx",RANKER),("science927.json",SCIENCE),
                          (".build/921/qa/model.onnx",READERS["std"]),(".build/922/proModels/qa/model.onnx",READERS["pro"])]:
        if digest(Path(path)) != expected:
            raise ValueError("Restore baseline evaluation assets: "+path)
    subprocess.run([sys.executable,"-IB","test933.py","--probes"],check=True)
    if (ROOT/"probes.log").read_text().splitlines() != ["Locations 200"]*3:
        raise ValueError("M1 needs three complete PDF passes")
    print("M1 PASS 3 x 200/200",flush=True)
    passed = True
    with tempfile.TemporaryDirectory(dir=ROOT) as temp:
        for ed in REFERENCES:
            prior = baseline(ed)
            target = Path(temp)/(ed+".csv")
            replay(ed,True,True,True,output=target)
            passed &= compare(ed,prior,read(target))
    return passed


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--staged",type=Path)
    parser.add_argument("--edition",choices=REFERENCES)
    args = parser.parse_args()
    if Path.cwd() != BASE or bool(args.staged) != bool(args.edition):
        parser.error("Run in desktop/macos; --staged and --edition must be supplied together")
    if args.staged and unchanged(args.staged,args.edition):
        print("Pinned verifier models unchanged; test packaging only")
    else:
        if args.staged:
            # Don't accept a probe compiled against a different reader.
            subprocess.run(["bash","build-paper-checks.sh"],check=True)
        if not checkpoint():
            sys.exit("BLOCKED: M1-M3 not cleared for scientific model integration")
