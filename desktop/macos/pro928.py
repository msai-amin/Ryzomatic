"""Research Pro answerability: contrast literal evidence with its masked version."""
import math
import re

from answerability928 import hypothesis, signals
from precision926 import norm, predict
from precision927 import evidence_unit


def probe(v, q, text, draft, reader, span, fields=None):
    sentence, nearby = evidence_unit(q, text, span)
    claim = hypothesis(q, span)
    local = v.nli(sentence, claim)
    quoted = v.nli(sentence, f'The answer to "{q}" is {span}.')
    x = signals(v, q, text, draft, reader, span)
    values = dict(bias=1, margin=x[1], draft=x[2], agreement=x[3], conflict=x[4],
                  quoted_conflict=x[5], supporting=local["entailment"], quoted_support=quoted["entailment"])
    if fields is None or "delta" in fields:
        # Keep the question and all surrounding words fixed; only remove the proposed answer.
        match = re.compile(r"(?<!\w)" + re.escape(span) + r"(?!\w)", re.I)
        masked = match.sub("[MASK]", sentence)
        relevance = v.relevance(q, sentence)
        values.update(relevance=relevance / 5, delta=(relevance - v.relevance(q, masked)) / 5)
    if fields is None or "focused" in fields:
        isolated = reader if sentence == text else v.span(q, sentence)
        values.update(focused=max(-12, min(16, isolated["margin"])) / 5,
                      same=norm(isolated["span"]) == norm(span))
    if fields is None or "nearby_support" in fields:
        context = v.nli(nearby, claim)
        values.update(nearby_support=context["entailment"], nearby_conflict=context["contradiction"])
    return values


def keep_prior(values, prior):
    """Do not veto a passing reader without a second indication of weak evidence."""
    if not values["agreement"] and values["relevance"] <= .5:
        return False
    x = [values[k] for k in ("bias", "margin", "draft", "agreement", "conflict", "quoted_conflict")]
    return predict(prior["weights"], x) >= prior["cutoff"]


def check(v, q, text, draft, reader, span, gate):
    if gate["edition"] != "pro" or gate["secondary"]:
        raise ValueError("Dedicated verification requires the Pro reader")
    if reader["margin"] < -4:
        return 0., False, "below the fitted reader range"
    values = probe(v, q, text, draft, reader, span, gate["fields"])
    vector = [values[name] for name in gate["fields"]]
    if not all(map(math.isfinite, vector)):
        raise ValueError("Invalid Pro evidence scores")
    probability = predict(gate["weights"], vector)
    protected = probability < gate["cutoff"] and keep_prior(values, gate["prior"])
    detail = f"masked relevance change {5*values['delta']:.2f}"
    # Weak relevance and neutral NLI are not contradictions. Surface them
    # for review without overruling a passing literal extraction.
    if (values["margin"] < 1 and not values["agreement"] and values["relevance"] <= 0
            and max(values["supporting"], values["quoted_support"]) < .5):
        detail += "; review: weak relevance and no independent confirmation"
    if protected:
        detail += "; retained by prior check and " + ("literal agreement" if values["agreement"] else "sentence relevance")
    return probability, protected, detail
