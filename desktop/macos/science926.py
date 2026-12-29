"""Evidence-local scientific signals. No ungrounded numeric computation."""
import math
import re
from arbitrate import words

SKIP=set("is was a an of in to the by and or for from on are that has have with it as at this be".split())
NEG={"no","not","never","without","neither","cannot","lack","failed","fails","unrelated","absent"}
UP=("increas","higher","greater","promot","enhanc","more","positiv","improv","elevat")
DOWN=("decreas","lower","less","inhibit","reduc","negativ","declin","suppress")
def direction(w):
    return int(any(x.startswith(UP) for x in w))-int(any(x.startswith(DOWN) for x in w))

def signals(v,claim,proof):
    # Select related evidence before comparing directional words and polarity.
    q=words(claim)-SKIP
    lines=re.split(r"(?<=[.!?])\s+",proof)
    relevant=max(lines,key=lambda s:len(q&words(s)))
    w=words(relevant)-SKIP
    full=words(proof)-SKIP
    a=direction(q)
    b=direction(w)
    overlap=len(q&full)/max(1,len(q))
    scores=v.nli(proof,claim)
    return [1,math.log(scores["entailment"]+1e-7),math.log(scores["contradiction"]+1e-7),
            scores["neutral"],overlap,len(q&w)/max(1,len(q)),bool(q&NEG),bool(w&NEG),
            bool(q&NEG)!=bool(w&NEG),a,b,a*b,len(q-w)/max(1,len(w)),
            bool({x for x in q if x.isdecimal()}-full)]

def classify(v,claim,proof,model):
    x=signals(v,claim,proof)
    if x[4]<.22: return dict(entailment=0,contradiction=0,neutral=1)
    def probability(weights):
        logit=sum(a*b for a,b in zip(weights,x,strict=True))
        return 1/(1+math.exp(-max(-40,min(40,logit))))
    related=probability(model["related"])
    support=probability(model["support"])
    return dict(entailment=support*related,neutral=1-related,contradiction=(1-support)*related)

NUMBER=r"[−+-]?(?:\d+(?:[.,]\d+)?|\.\d+)(?:[eE][−+-]?\d+)?"
STATS=[
    (r"\bp[- ]?value\b",rf"\bp(?:[- ]?value)?\s*(?:was|of|=|:)\s*({NUMBER})"),
    (r"sample size|how many (?:subjects|patients|participants)",r"\b(?:n\s*[=:]\s*|enrolled\s+)(\d[\d,]*)\s*(?:participants|patients|subjects)?\b"),
    (r"odds ratio",rf"\b(?:OR|odds ratio)\s*(?:was|of|=|:)\s*({NUMBER})"),
    (r"hazard ratio",rf"\b(?:HR|hazard ratio)\s*(?:was|of|=|:)\s*({NUMBER})"),
    (r"confidence interval",rf"\b(?:CI|confidence interval)\s*[:=]?\s*[\[(]?({NUMBER}\s*(?:,|to|–)\s*{NUMBER})")
]

def statistic(q,text):
    for cue,pattern in STATS:
        if not re.search(cue,q,re.I): continue
        hits={m[1] for m in re.finditer(pattern,text,re.I)}
        if len(hits)==1: return hits.pop()
    return ""

def question_type(q):
    for tag,pattern in (("method",r"dataset|model|method|metric|baseline|experiment|approach|algorithm"),
                        ("result",r"results?|performance|accuracy|BLEU|GLUE|F1|score|reported|findings?"),
                        ("design",r"study|trial|population|groups?|participants?|effect|sample")):
        if re.search(r"\b(?:"+pattern+r")\b",q,re.I): return tag
    return ""
