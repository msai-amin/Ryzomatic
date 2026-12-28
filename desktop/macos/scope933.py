"""Pro-only P0 experiment; never used by the default desktop profile."""
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import candidate933 as prior
from candidate933 import report,refine


def relation_issue(q,line,span,text):
    reason = prior.relation_issue(q,line,span,text)
    if reason:
        return reason
    q,line,span,text = (s.lower().strip() for s in (q,line,span,text))
    condition = re.match(r"(?:while|when|if) .+? (?:are|is|were|was) (\w+ed) (\w+ly)\b",q)
    if condition and not all(w in text for w in condition.groups()):
        return "The stated condition is not established"
    population = re.match(r"how many (\w+) were (?:slain|killed|injured|displaced)\b",q)
    if population and population[1] not in line:
        group = re.search(rf"{re.escape(span)} (\w+) were (?:killed|slaughtered|injured|displaced)\b",line)
        if group and group[1]!=population[1]:
            return "The reported count refers to a different population"
    if (q.startswith(("what kind of education ","what type of education "))
            and span in ("public","private") and "education" not in line
            and re.search(rf"\b{span} (?:schools|universities|colleges)\b",line)):
        return "The presence of institutions does not characterize the whole system"
    return ""


def title_context(q,title):
    # Allow a place name without its disambiguator, but not a conflicting one.
    place = re.fullmatch(r"([A-Z][a-z]+)(?:, [A-Z][a-z]+| \([A-Z][a-z]+\))",title)
    if place:
        return bool(re.search(rf"\b{place[1]}\b(?![, (]*[A-Z])",q))
    if not re.fullmatch(r"[A-Z][a-z]+(?: [A-Z][a-z]+)*",title):
        return False
    if re.search(rf"\b{title}\b",q):
        return True
    institution = re.fullmatch(r"([A-Z][a-z]+) University",title)
    return bool(institution and re.search(
        rf"\b(?:{institution[1]} (?:student|graduate|alumnus)|(?:attended|went to) {institution[1]}[?.])",q))


COUNTS = ((94,181,42,121),(136,245,30,75))


def strong(reader):
    return reader["margin"]>=5 and 0<len(reader["span"].split())<=3


def counts():
    from academic933 import records,general
    tables = [[0]*4 for _ in COUNTS]
    for r,(_,k,_,_,_,_,a,_) in zip(records("pro","925"),general("pro","925"),strict=True):
        if k!=r["id"]:
            raise ValueError("Unpaired development records")
        if r["x"] and r["p"]<.9:
            table = tables[int(r["x"][0])]
            offset = 0 if r["y"] else 2
            table[offset]+=strong(a)
            table[offset+1]+=1
    return tuple(map(tuple,tables))


def compact(p,agrees,reader):
    if p>=.9 or not strong(reader):
        return p
    hits,_,errors,_ = COUNTS[int(agrees)]
    # Pool low forecasts with the smoothed development success rate instead
    # of multiplying odds by a signal already correlated with the forecast.
    rate = (hits+1)/(hits+errors+2)
    return max(p,(p+rate)/2)


if __name__=="__main__":
    from release933 import compare
    from score928 import replay
    if counts()!=COUNTS or prior.counts("pro")!=prior.COUNTS["pro"]:
        raise ValueError("Development counts changed")
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/scope-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,scope=True) else 1)
