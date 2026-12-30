"""Compare SCAN_TRACE output across builds and prevent offsetting losses."""

import argparse
import subprocess


# A single previous 22-edit run, not best-of-N per page.
BASE = dict(a006=2,b013=5,c015=0,d011=2,e009=0,f012=0,g006=3,h011=6,i012=3,j006=1)


def check(output):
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
        elif line.startswith("SCAN "):
            _,page,_,n,_,count,_,length = line.split()
            trace[page].append(line)
            errors[page] = int(n)
            words += int(count)
    if (trace.keys()!=BASE.keys() or errors.keys()!=BASE.keys() or words!=1483
            or any(len(lines)!=3 for lines in trace.values())):
        raise ValueError("Incomplete scan trace")
    return trace,{k:n-BASE[k] for k,n in errors.items() if n>BASE[k]}


def main():
    cli = argparse.ArgumentParser()
    cli.add_argument("executables",nargs="+")
    cli.add_argument("--candidate",action="store_true")
    args = cli.parse_args()
    flags = ["--source-grid","--sparse"] if args.candidate else ["--inward"]
    first = None
    failed = False
    for name in args.executables:
        for _ in range(2):
            data = subprocess.check_output([name,"--fresh-scans",*flags],text=True)
            trace,worse = check(data)
            if first is None:
                first = trace
            changed = [k for k in trace if trace[k]!=first[k]]
            print(name,"changed",changed,"regressions",worse,flush=True)
            failed |= bool(changed or worse)
    if failed:
        raise SystemExit("Scan stability or page accuracy failed")


if __name__=="__main__":
    main()
