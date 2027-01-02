"""Compare SCAN_TRACE output across builds and prevent offsetting losses."""

import argparse
import subprocess


# A single previous 22-edit run, not best-of-N per page.
BASE = dict(a006=2,b013=5,c015=0,d011=2,e009=0,f012=0,g006=3,h011=6,i012=3,j006=1)


def check(output,external=False):
    trace = {}
    errors = {}
    words = 0
    for line in output.splitlines():
        if line.startswith("TRACE "):
            page = line.split()[1].removesuffix("-restored.pdf")
            if page in trace:
                raise ValueError("Duplicate page")
            trace[page] = [line]
        elif line.startswith("REOPEN "):
            trace[line.split()[1]].append(line)
        elif external and line.startswith("EXTERNAL "):
            _,page,count = line.split()
            if int(count)<=0:
                raise ValueError("Empty OCR")
            trace[page].append(line)
        elif line.startswith("SCAN "):
            _,page,_,n,_,count,_,length = line.split()
            trace[page].append(line)
            errors[page] = int(n)
            words += int(count)
    if external:
        if (set(trace)!={"nbsreport4274","mp240p9","nbsspecialpublication305supp1"}
                or any(len(v)!=3 or not v[1].startswith("REOPEN ") or not v[2].startswith("EXTERNAL ")
                       for v in trace.values())):
            raise ValueError("Incomplete external trace")
        return trace,{}
    if (trace.keys()!=BASE.keys() or errors.keys()!=BASE.keys() or words!=1483
            or any(len(lines)!=3 for lines in trace.values())):
        raise ValueError("Incomplete scan trace")
    return trace,{k:n-BASE[k] for k,n in errors.items() if n>BASE[k]}


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("executables",nargs="+")
    cli.add_argument("--candidate",action="store_true")
    cli.add_argument("--external",action="store_true")
    args = cli.parse_args()
    flags = ["--source-grid","--sparse"] if args.candidate else ["--inward"]
    first = None
    failed = False
    for name in args.executables:
        for _ in range(2):
            cohort = ["--scans","--external-scans"] if args.external else ["--fresh-scans"]
            data = subprocess.check_output([name,*cohort,*flags],text=True)
            trace,worse = check(data,args.external)
            if first is None:
                first = trace
            changed = [k for k in trace if trace[k]!=first[k]]
            print(name,"changed",changed,"regressions","unscored" if args.external else worse,flush=True)
            failed |= bool(changed or worse)
    if failed:
        raise SystemExit("Scan stability or page accuracy failed")


if __name__=="__main__":
    main()
