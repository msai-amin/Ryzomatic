"""Strict 2.8: independent span ranking and checks tied to the answer sentence."""
import re

from answerability928 import hypothesis
from arbitrate import words
from precision926 import STOP, candidates, norm, predict
from precision927 import evidence_unit
from science927 import classify as previous, scope


def vectors(q, text, draft, reader):
    terms = words(q) - STOP
    for row in candidates(q, text, draft, reader):
        span = row["span"]
        if span not in reader["alternatives"]:
            continue
        sentence, _ = evidence_unit(q, text, span)
        full = re.search(r"(?<!\w)" + re.escape(span) + r"(?!\w)", text)
        x = row["features"] + [
            bool(full), len(terms & words(sentence)) / max(1, len(terms)),
            min(10, reader["margin"] - row["margin"]) / 5,
            bool(re.fullmatch(r"[\d.,%+-]+", span)), text.count(span) > 1,
            len(words(span) & terms) / max(1, len(words(span))),
            span in reader["span"], reader["span"] in span,
            span.count("(") != span.count(")"), span.endswith((",", ":", ";")),
        ]
        yield span, x


def choose(q, text, draft, reader, profile):
    scores = {s: predict(profile["rank"], x) for s, x in vectors(q, text, draft, reader)}
    primary = reader["span"]
    if primary not in scores:
        return reader, scores
    best = max(scores, key=scores.get)
    if (best == primary or scores[best] < scores[primary] + .12
            or not re.search(r"(?<!\w)" + re.escape(best) + r"(?!\w)", text)):
        return reader, scores
    i = reader["alternatives"].index(best)
    if reader["margins"][i] <= 0:
        return reader, scores
    return dict(reader, span=best, margin=reader["margins"][i]), scores


def mismatch(q, text, span):
    line, nearby = evidence_unit(q, text, span)
    # The named group and measurement must belong to the same clause.
    groups = r"\b(treatment|control|placebo|intervention|experimental)\s+(?:arm|group|cohort)\b"
    requested = set(re.findall(groups, q.lower()))
    for clause in re.split(r";|\bwhereas\b|\bwhile\b", line, flags=re.I):
        groups_here = set(re.findall(groups, clause.lower()))
        if span in clause and requested and groups_here and not requested & groups_here and line.count(span) == 1:
            return "Wrong study arm"
    if re.search(r"\b(?:cause[ds]?|causal|prove[ds]?|prevented)\b", q, re.I):
        if re.search(r"\b(?:associated with|correlated with|correlation|observational)\b", line, re.I):
            return "Correlation does not establish causation"
    if re.search(r"\b(?:most|least|highest|lowest)\b", q, re.I) and not re.search(
            r"\b(?:most|least|highest|lowest|maximum|minimum|largest|smallest|more than|less than)\b",
            nearby, re.I):
        if re.search(r"\b(?:equal(?:ly)?|same amount|identical|tied)\b", line, re.I):
            return "No unique extremum"
    # Opposed spatial prepositions are not interchangeable for a named landmark.
    for side, place in re.findall(r"\b(above|below|upstream of|downstream of) (?:the )?(\w+)", q.lower()):
        opposite = {"above":"below", "below":"above", "upstream of":"downstream of", "downstream of":"upstream of"}[side]
        if re.search(rf"\b{opposite} (?:the )?{place}\b", line, re.I) and not re.search(
                rf"\b{side} (?:the )?{place}\b", nearby, re.I):
            return "Opposite spatial relation"
    years = set(re.findall(r"\b(?:1[5-9]|20)\d\d\b", q))
    if years and (years - set(re.findall(r"\b\d{4}\b", text))) and re.search(r"\b\d{4}\b", line):
        return "Requested year absent from local evidence"
    for value, unit in re.findall(r"\b(\d+)[ -](cylinder|year|month|day|week|hour|mg|kg|ml|km)s?\b", q, re.I):
        values = set(re.findall(rf"\b(\d+)[ -]{unit}s?\b", nearby, re.I))
        if values and value not in values:
            return "Mismatched quantity qualifier"
    return ""


def challenge(v, q, text, pred, span, score, pro, second):
    reason = mismatch(q, text, span)
    if reason:
        return reason
    line, _ = evidence_unit(q, text, span)
    claim = hypothesis(q, span)
    local = v.nli(line, claim)
    if pro and score < .55 and pred["margin"] < 3:
        peer = second if second is not None else v.secondary(q, text)
        if peer["margin"] < -4 and local["contradiction"] > .65:
            return "Second reader rejects a conflicting premise"
    return ""


def classify(v, claim, proof, model):
    base = previous(v, claim, proof, model)
    if not proof.strip() or not claim.strip():
        return base
    if scope(claim, proof) or mismatch(claim, proof, proof):
        return dict(entailment=0., neutral=1., contradiction=0.)
    sentences = re.split(r"(?<=[.!?])\s+", proof)
    terms = words(claim) - STOP
    ranked = sorted(sentences, key=lambda s: len(terms & words(s)), reverse=True)
    votes = [v.nli(p, claim) for p in dict.fromkeys([proof, *ranked[:3]])]
    verdicts = {max(x, key=x.get) for x in votes if max(x.values()) > .85}
    if {"entailment", "contradiction"} <= verdicts:
        return dict(entailment=0., neutral=1., contradiction=0.)
    if base["neutral"] == max(base.values()) and len(terms & words(proof)) >= 2:
        for label in ("entailment", "contradiction"):
            if votes[0][label] > .78 and max(x[label] for x in votes) > .9:
                return votes[0]
    # Preserve the directional odds when a second view confirms relevance.
    if base["neutral"] == max(base.values()) and len(terms & words(proof)) >= 2:
        weight = 1 - base["neutral"]
        if weight > .18 and v.relevance(claim, proof) > 1.5:
            return dict(entailment=.9*base["entailment"]/weight,
                        contradiction=.9*base["contradiction"]/weight, neutral=.1)
    return base
