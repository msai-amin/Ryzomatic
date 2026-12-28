"""2.9: verify relations locally, independently of reader consensus."""
import re

from arbitrate import words
from evidence931 import classify as prior
from precision926 import norm, STOP
from precision927 import NEG, evidence_unit


def qualified(q, sentence, span):
    match = re.search(r"\bmay have " + re.escape(span) + r" because of ([^.;!?]+)", sentence, re.I)
    return bool(match and re.search(r"\bcause\b", q, re.I)
                and (words(match[1]) - STOP) & words(q))


def direction(q, line):
    pairs = [(r"increas\w*|rose|higher", r"decreas\w*|fell|lower"),
             ("median", "mean"), ("relative risk", "absolute risk"),
             ("baseline", "follow-up")]
    for left, right in pairs:
        def polarity(s):
            return int(bool(re.search(rf"\b(?:{left})\b", s, re.I))) - int(bool(
                re.search(rf"\b(?:{right})\b", s, re.I)))
        if polarity(q) * polarity(line) == -1:
            return "Opposite direction" if left.startswith("increas") else "Different measurement"
    return ""


def challenge(q, line, span):
    # PDF text can put a molecular subscript on the following line.
    for symbol in re.findall(r"\b([CHNOFPS])\b(?!\s*\d)", q):
        formula = rf"\b{symbol}\s*[2-9]\d*\b"
        if re.search(formula, line) and not re.search(rf"\b{symbol}\b(?!\s*\d)", line):
            return "Different chemical formula"
    for relation, landmark in re.findall(r"\b(above|below|under) (?:the )?(\w+)", q.lower()):
        if (re.search(rf"\bacross (?:the )?(?:\w+ )?{landmark}\b", line, re.I)
                and not re.search(rf"\b{relation}\b", line, re.I)):
            return "Unsupported spatial relation"
    clauses = re.split(r";|\bwhereas\b|\bwhile\b", line, flags=re.I)
    local = next((s for s in clauses if span in s), line) if line.count(span) == 1 else line
    if re.search(r"\b(?:mg|kg|ml|km|cm|mm|hours?|days?|months?|years?)\b", q, re.I):
        units = r"\b(?:mg|kg|ml|km|cm|mm|hours?|days?|months?|years?)\b"
        def units_in(s):
            return {u.rstrip("s") for u in re.findall(units, s.lower())}
        if units_in(span) and not units_in(q) & units_in(span):
            return "Different measurement"
    return direction(q, local)


def resolve(v, q, text, pred, span, probability, second):
    line, _ = evidence_unit(q, text, span)
    if (pred["margin"] < 8 or probability < .75 or words(line) & NEG
            or line.count(span) != 1 or norm(pred["span"]) != norm(span)):
        return False
    local = v.span(q, line)
    if local["margin"] <= 0 or norm(local["span"]) != norm(span):
        return False
    peer = second if second is not None else v.secondary(q, text)
    return (peer["margin"] > 0 and norm(peer["span"]) == norm(span)) or bool(
        re.search(r"\b(?:same function as|equivalent to|replaces?)\b", q, re.I)
        and re.search(r"\b(?:instead of|in place of) " + re.escape(span) + r"\b", line, re.I))


def refine(v, q, text, pred, scores, second, science):
    # Only consider literal, positive-margin alternatives from the passage reader.
    primary = pred["span"]
    if primary not in scores or len(scores) < 2 or pred["margin"] > 6:
        return pred
    peer = second if second is not None else v.secondary(q, text)
    span = peer["span"]
    if (peer["margin"] <= 0 or span == primary or span not in scores
            or scores[span] < scores[primary] or text.count(span) != 1):
        return pred
    # Dropping a locative complement can turn a specific place into a category.
    if (re.match(r"\s*where\b", q, re.I)
            and re.match(re.escape(span) + r"\s+(in|near|at|of|on)\b", primary, re.I)):
        return pred
    line, nearby = evidence_unit(q, text, span)
    margin = pred["margins"][pred["alternatives"].index(span)]
    if margin <= 0 or not (words(line) & (words(q) - STOP)):
        return pred
    for excerpt in dict.fromkeys([line, nearby] if science else [line]):
        if excerpt != text:
            check = v.span(q, excerpt)
            if check["margin"] <= 0 or norm(check["span"]) != norm(span):
                return pred
    if line == text:
        return pred
    return dict(pred, span=span, margin=margin)


def classify(v, claim, proof, model):
    result = prior(v, claim, proof, model)
    issue = direction(claim, proof)
    if issue == "Different measurement":
        return dict(entailment=0., neutral=1., contradiction=0.)
    if issue and not (words(proof) | words(claim)) & NEG:
        terms = words(claim) - STOP
        if len(terms & words(proof)) >= 3 and v.nli(proof, claim)["contradiction"] > .8:
            return dict(entailment=0., neutral=.1, contradiction=.9)
    return result
