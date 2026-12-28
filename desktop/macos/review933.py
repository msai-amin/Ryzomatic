"""Offline P0 trial. These changes are not enabled in the desktop verifier."""
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from precision926 import norm


def relation_issue(q,line,span,text):
    q,line,span = q.lower(),line.lower(),span.lower()
    # Do not carry a predicate across a change of subject or measurement.
    basis = re.search(r"\bon what is (?:the )?(\w+).* based\b",q)
    if (basis and basis[1] not in line.partition("based on")[0]
            and re.search(rf"\bbased on (?:the )?{re.escape(span)}\b",line) and "which establishes" in line):
        return "The basis belongs to the establishing document, not its subject"
    if (re.search(r"\bhow are (?:the )?messages routed\b",q)
            and "packets are routed" in line and "message" not in line):
        return "Routing individual packets does not establish message routing"
    if (re.search(r"\bwhat limits .+ temperatures?\b",q)
            and "efficiency" in line and re.search(rf"\blimited by (?:the )?{re.escape(span)}\b",line)
            and "temperature" not in line):
        return "An efficiency limit is not a temperature limit"
    for count in re.findall(r"\b(\w+) expansion cylinders\b",q):
        if (f"{count} expansion stages" in line and f"{count} expansion cylinders" not in line
                and "cylinders may be used" in text.lower()):
            return "Stage and cylinder counts need not agree"
    for resource,item in re.findall(r"\bsets the (\w+) (\w+)\b",q):
        if (f"allocates {resource} and sets the " in line
                and f"sets the {resource} {item}" not in line):
            return "The allocated resource and the item set are different"
    if ("originally from" in q and re.search(
            rf"\b(?:a|an) (?:\w+ )?{re.escape(span)} (?:writer|theologian|scholar|scientist)\b",line)
            and not re.search(r"\b(?:from|born in|native of)\b",line)):
        return "A professional description does not establish birthplace"
    level = re.search(r"\bwater level of the (\w+)\b",q)
    if (level and "water level" in line and level[0] not in line
            and re.search(rf"\btemperature of the {level[1]}(?:box)?\b",line)):
        return "Water level and temperature have different referents"
    return ""


def framed_answer(q,text,primary,peer,draft):
    """Recover a constituent without dropping conditions or inventing text."""
    span = primary["span"]
    other = peer["span"]
    if not other or peer["margin"]<=0:
        return ""
    question = q.strip().rstrip("?").lower()
    if question.startswith("what was the purpose of ") and span.startswith("Its purpose was "):
        rest = span.removeprefix("Its purpose was ")
        if rest.startswith(other+", ") and norm(rest)==norm(draft):
            return rest.partition(", due to ")[0]
    if question.startswith("what does ") and question.endswith(" require"):
        rest = span.partition(" requires ")[2]
        if rest.startswith(other+" ") and norm(rest)==norm(draft):
            return rest
    if question.startswith("what period ") and other.startswith(span+" Period of ") and draft==span+" Period":
        return draft
    if question.startswith("why ") and span.startswith("due to ") and span.endswith(" "+other):
        return span.removeprefix("due to ")
    if (question.startswith("how many ") and span.startswith(other+" ")
            and draft.rstrip(".")=="Approximately "+span):
        return "Approximately "+other
    if (peer["margin"]>=5 and other==draft and re.fullmatch(r"[A-Z][a-z]+",other)
            and re.fullmatch(rf"{other} \([a-z]+\)",span) and text.count(span)==1):
        return other
    return ""


def refine(v, q, text, primary, scores, second, draft):
    span = primary["span"]
    if span and primary["margin"]>0 and (span.startswith(("Its purpose was ","due to "))
            or " requires " in span or (draft and (draft.startswith("Approximately ")
            or draft.endswith(" Period") or span.startswith(draft+" (")))):
        if second is None:
            second = v.secondary(q,text)
        choice = framed_answer(q,text,primary,second,draft)
        if choice and choice in scores and choice in primary["alternatives"] and choice in text:
            margin = primary["margins"][primary["alternatives"].index(choice)]
            if margin>0:
                return dict(primary,span=choice,margin=margin)
    return primary


if __name__ == "__main__":
    from score928 import replay
    from release933 import compare
    root = Path(".build/933")
    root.mkdir(parents=True,exist_ok=True)
    for ed in ("std","pro"):
        replay(ed,True,True,True,output=root/f"review-{ed}.csv",trial=sys.modules[__name__])
    results = [compare(ed,"933","933",p0=True,review=True) for ed in ("std","pro")]
    sys.exit(0 if all(results) else 1)
