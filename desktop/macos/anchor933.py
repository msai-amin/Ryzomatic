"""Offline Pro reference replay only. Require generator and both readers."""
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from document933 import event_variant,title_context,relation_issue,refine,report,pool


def anchor(q,text,primary,peer,draft):
    if not peer or min(primary["margin"],peer["margin"])<=0:
        return None
    span = primary["span"]
    if not span or span!=peer["span"] or span not in text:
        return None
    # A many/much question about spatial extent can have a qualitative answer.
    extent = re.fullmatch(r"How much (?:is|was) (.+?) distributed over (.+?)\?",q)
    if (extent and draft=="over "+span
            and re.fullmatch(r"(?:large|small|vast|limited) (?:areas|regions)",span)):
        pattern = (rf"\b{re.escape(extent[1])}(?: \([^()]*\))?(?:, which)? (?:is|was) "
                   rf"distributed over {span} in {re.escape(extent[2])}\b")
        for line in re.split(r"(?<=[.!?])\s+",text):
            if re.search(pattern,line,re.I):
                return line,"Qualitative spatial extent"
    event = re.fullmatch(r"Which (\w+) was rebuilt in (\d{4})\?",q)
    if (not event or draft!=span or not span.lower().startswith(event[1].lower()+" ")
            or text.count(span)<2):
        return None
    noun,year = event.groups()
    matches = [line for line in re.split(r"(?<!\bSt\.)(?<=[.!?])\s+",text)
               if span in line and re.search(rf"\b{year}\b",line)]
    if len(matches)==1 and re.search(
            rf"\b{re.escape(span)}\b[^.!?;]*\ba reconstruction of the {noun} was established (?:St\.|[^.!?;])*\bin {year}\b",
            matches[0]):
        return matches[0],"Source describes a reconstruction, not necessarily the original site"


if __name__=="__main__":
    from release933 import compare
    from score928 import replay
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/anchor-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,
                          scope=True,document=True,anchor=True) else 1)
