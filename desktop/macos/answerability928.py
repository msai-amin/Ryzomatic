"""Independent passage answerability model. Never generates or edits an answer."""
import re
from precision926 import norm, predict
from precision927 import evidence_unit

WH = re.compile(r"\b(?:how (?:many|much|long|large|old|often|far)|(?:in )?what year|where|who[m]?|when|what|which|why|how)\b", re.I)


def hypothesis(question, span):
    """Fill the question gap for a separate entailment signal, never for display."""
    q = question.strip().rstrip(" ?.")
    slot = WH.search(q)
    if not slot:
        return q + ": " + span
    prefix, tail = q[:slot.start()], q[slot.end():].strip()
    kind = slot.group().lower()
    if not prefix and kind in ("when", "where", "why", "in what year", "what year"):
        suffix = "because" if kind == "why" else "in"
        body = re.sub(r"^(?:did|does|do) ", "", tail, flags=re.I)
        return f"{body} {suffix} {span}."
    if not prefix and re.match(r"^(?:did|does|do) ", tail, re.I):
        return tail.split(" ", 1)[1] + " " + span + "."
    return f"{prefix}{span} {tail}."


def signals(verifier, q, text, proposal, reader, span, second=None):
    sentence, _ = evidence_unit(q, text, span)
    local = verifier.nli(sentence, hypothesis(q, span))
    quoted = verifier.nli(sentence, f'The answer to "{q}" is {span}.')
    proposed = bool(proposal and proposal in text)
    x = [
        1, max(-12, min(16, reader["margin"])) / 5,
        proposed, proposed and norm(proposal) == norm(span),
        local["contradiction"], quoted["contradiction"]
    ]
    if second is not None:
        x.extend([max(-3, min(3, second["margin"] / 5)), norm(span) == norm(second["span"])])
    return x


def score(verifier, q, text, proposal, reader, span, profile, second=None):
    if profile["secondary"] and second is None:
        second = verifier.secondary(q, text)
    if not profile["secondary"] and second is not None:
        raise ValueError("Unexpected second reader")
    x = signals(verifier, q, text, proposal, reader, span, second)
    corroborated = second is not None and second["margin"] > 0 and norm(second["span"]) == norm(span)
    return predict(profile["weights"], x), corroborated
