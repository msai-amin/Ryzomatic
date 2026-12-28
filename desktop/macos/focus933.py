"""Separate literal boundary experiment on already accepted answers."""
import re
import sys
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
from guard933 import anchor,event_variant,title_context,report,pool,refine,isolated,relation_issue,corroborate


def focus(question,text,span,proposal,peer):
    if not proposal or not peer or peer["margin"]<=0 or not span:
        return span
    q = question.strip().rstrip("?")
    draft = proposal.rstrip(".")
    if not draft or draft not in text or draft==span:
        return span
    other = peer["span"]
    # Name questions ask for the subject, not its entire defining clause.
    subject = re.fullmatch(r"(?:What|Which) (\w+) was (\w+ed|built) by .+",q,re.I)
    if (subject and other==draft and draft.lower().endswith(" "+subject[1].lower())
            and span.startswith("The "+draft+" was ") and " "+subject[2]+" " in span):
        return draft
    decision = re.fullmatch(r"What did (.+?) decide",q,re.I)
    if (decision and decision[1] in text and draft=="that "+other
            and span in ("He decided "+draft,"She decided "+draft,"They decided "+draft)):
        return draft
    # Keep the whole condition after the predicate, not just the first noun.
    if (q.lower().startswith("how is ") and draft.startswith("by ")
            and span.endswith(" characterized "+draft)):
        subject = span.removesuffix(" is characterized "+draft)
        if q.lower().startswith("how is "+subject.lower()+" "):
            return draft
    if (q.lower().startswith("how much ") and other==span and
            re.fullmatch(r"[\d,.]+ (?:m|km|cm|kg)",draft) and
            re.fullmatch(re.escape(draft)+r" \([\d,.]+ (?:ft|mi|in|lb)\)",span)
            and re.search(re.escape(span)+r" (?:lower|higher|longer|shorter|heavier) than\b",text)):
        return draft
    return span


if __name__=="__main__":
    from score928 import replay
    from release933 import compare
    if "--check" not in sys.argv:
        replay("pro",True,True,True,output=Path(".build/933/focus-pro.csv"),trial=sys.modules[__name__])
    sys.exit(0 if compare("pro","933","933",p0=True,review=True,recovery=True,scope=True,
                          document=True,anchor=True,consistency=True,guard=True,focus=True) else 1)
