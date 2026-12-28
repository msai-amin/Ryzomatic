"""Offline P0 candidate. Never change the frozen review replay in place."""
import math
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import review933
from evidence933 import tier_probability
from fit923 import norm


def relation_issue(q,line,span,text):
    reason = review933.relation_issue(q,line,span,text)
    if reason:
        return reason
    q,line,span = q.lower().strip(),line.lower(),span.lower()
    if (q.startswith("what category ") and re.search(
            rf"\b(?:they|these) include {re.escape(span)}\b",line)
            and not re.search(r"\b(?:classified|category|categorized)\b",line)):
        return "An example does not identify the category"
    alias = re.search(r"\b(?:another way of referring to|another name for) (.+?)\??$",q)
    if (alias and span.endswith(" "+alias[1]) and not re.search(
            r"\b(?:also|called|known|referred to|sometimes|synonym|means)\b",line)):
        return "A qualified subtype does not establish a synonym"
    if (q.startswith("how ") and span.startswith("based on ")
            and re.search(rf"{re.escape(span)}, but .+ (?:described|explained) as\b",line)):
        return "Basis for choosing a description is not the explanation"
    return ""


def alternatives(reader):
    return {s for s,m in zip(reader["alternatives"],reader["margins"],strict=True) if s and m>0}


def constituent(question,text,span,option,draft):
    q = question.lower().strip().rstrip("?")
    if (q.startswith("what ") and " committee " in q and option=="Committee on "+span
            and draft.endswith(option) and draft in text):
        return True
    if q.startswith("who "):
        if re.fullmatch(r"(?:[A-Z]\w+ ){1,3}[IVX]+",option) and span.startswith(option+" of "):
            return span==draft and q.endswith(span[len(option):].lower())
        if re.fullmatch(re.escape(option)+r", \d+(?:st|nd|rd|th) [A-Z]\w+ .+",span):
            return span==draft and (" to "+span) in text
    if q.startswith("what did ") and option=="the concept of "+draft:
        actor = re.match(r"what did (\w+) develop\b",q)
        if not actor:
            return False
        phrase = actor[1]+" developed "+option.lower()
        return phrase in text.lower() and (span==draft or span.lower()==phrase)
    if q.startswith("what is a chemical ") and span==draft and "-" in span:
        return bool(re.fullmatch(r"(?:cytokine|hormone|enzyme|protein) "+re.escape(span),option))
    return False


def refine(v,q,text,primary,scores,second,draft):
    original = review933.refine(v,q,text,primary,scores,second,draft)
    if original is not primary or not draft or primary["margin"]<=0:
        return original
    span = primary["span"]
    choices = [o for o in alternatives(primary) if o!=span and o in scores and o in text
               and constituent(q,text,span,o,draft)]
    if len(choices)!=1:
        return primary
    peer = second if second is not None else v.secondary(q,text)
    choice = choices[0]
    if choice not in alternatives(peer):
        return primary
    return dict(primary,span=choice,margin=primary["margins"][primary["alternatives"].index(choice)])


def support(ed,q,span,peer,draft):
    target = norm(span)
    if not target:
        return 0
    alternate = any(norm(o)==target for o in alternatives(peer))
    if ed=="std":
        return int(alternate and len(span.split())<=3 and span not in q)
    return int(alternate)+2*int(target==norm(draft))


# Rows indexed by support bitmask, columns exact / incorrect on development.
COUNTS = {"std":((41,115),(68,40)), "pro":((36,56),(57,35),(41,16),(47,14))}


def report(p,ed,q,span,peer,draft,agrees):
    if p>=.9 or agrees:
        return p
    group = support(ed,q,span,peer,draft)
    if not group:
        return p
    table = COUNTS[ed]
    hits,errors = table[group]
    total,misses = map(sum,zip(*table))
    # One pseudocount per support pattern. Only boost corroborated answers.
    ratio = max(1.,(hits+1)*(misses+len(table))/((total+len(table))*(errors+1)))
    if ed=="std":
        adjusted = tier_probability(p,math.log(ratio))
    else:
        # Same cumulative evidence link as the Pro sentence verifier.
        adjusted = -.9*math.expm1(ratio*math.log1p(-p/.9))
    return min(adjusted,math.nextafter(.9,0.))


def counts(ed):
    from academic933 import general,records
    table = [[0,0] for _ in COUNTS[ed]]
    for r,(_,key,q,_,_,draft,primary,peer) in zip(records(ed,"925"),general(ed,"925"),strict=True):
        if key!=r["id"]:
            raise ValueError("Mismatched development forecast")
        if not r["x"] or r["x"][0] or r["p"]>=.9 or not primary["span"]:
            continue
        group = support(ed,q,primary["span"],peer,draft)
        table[group][1-int(r["y"])] += 1
    return tuple(map(tuple,table))


if __name__=="__main__":
    from score928 import replay
    from release933 import compare
    ed = sys.argv[1]
    observed = counts(ed)
    print(ed,"support counts",observed)
    if observed!=COUNTS[ed]:
        raise ValueError("Unexpected development counts")
    if "--check" not in sys.argv:
        replay(ed,True,True,True,output=Path(f".build/933/recovery-{ed}.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare(ed,"933","933",p0=True,review=True,recovery=True) else 1)
