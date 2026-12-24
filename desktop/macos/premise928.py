"""Strict 2.7: match the premise to the event, not just the vocabulary of a paragraph."""
import re
import unicodedata
from arbitrate import words
from precision927 import preflight as previous, DIRECT
from science927 import scope

CONTRADICTIONS = DIRECT | {"Opposite comparison", "Explicitly denied cause",
                           "Conflicting event date", "Opposite temporal order"}
MISSING_NAME = "Named entity not confirmed"
NAME = r"[A-Z][a-z]+"
PAIR = re.compile(rf"\b({NAME}) (?:is |was |were |has |had )?(higher|lower|larger|smaller|more|less|fewer|greater|better|worse|earlier|later) than ({NAME})\b")
OPPOSITE = {"higher": "lower", "larger": "smaller", "more": "less", "greater": "less",
            "better": "worse", "earlier": "later", "fewer": "more"}
EVENT = re.compile(rf"\b({NAME}) ([a-z]+ed) ({NAME})\b")
YEAR = re.compile(r"\b(?:in|during) (\d{4})\b")
DATE = re.compile(r"\b(?:1[0-9]{3}|20[0-9]{2})\b")
ACTIVE = re.compile(rf"\b[Dd]id ({NAME}) (hire|employ|replace|appoint|defeat|support|oppose|fund|invite|sue|contact|visit|pay|teach|meet|join) ({NAME})\b")
PASSIVE = re.compile(rf"\b({NAME}) was ([a-z]+ed|paid|taught|met) by ({NAME})\b")
PASSIVE_QUESTION = re.compile(rf"\b[Ww]as ({NAME}) ([a-z]+ed|paid|taught|met) by ({NAME})\b")
IRREGULAR = {"pay": "paid", "teach": "taught", "meet": "met"}
INTERROGATIVE = {"What", "Who", "Which", "When", "Where", "How", "Why", "Whom"}


def fold(text):
    return "".join(c for c in unicodedata.normalize("NFD", text) if not unicodedata.combining(c))


def normalized_names(q, text):
    """Match compound spacing, inflections and accents, never arbitrary similar names."""
    q, text = fold(q), fold(text)
    parts = re.findall(r"\b[A-Z][a-z]+\b", q)
    for left, right in zip(parts, parts[1:]):
        pair = f"{left} {right}"
        if pair in q and re.search(rf"\b{left}{right}\b", text, re.I):
            q = q.replace(pair, left + right)
    tokens = words(text)
    for part in parts:
        key = part.lower()
        if len(part) < 5 or key in tokens:
            continue
        roots = {key.removesuffix("s"), key + "s"}
        if key.endswith("an"):
            roots.add(key[:-1])
        if key.endswith("ese"):
            roots.add(key[:-3])
        variants = sorted(roots & tokens)
        if len(variants) == 1:
            q = re.sub(rf"\b{part}\b", variants[0].capitalize(), q)
    return q, text


def comparisons(q, text):
    for left, relation, right in PAIR.findall(q):
        for a, op, b in PAIR.findall(text):
            reverse = OPPOSITE.get(relation) == op or OPPOSITE.get(op) == relation
            if (a == left and b == right and reverse) or (a == right and b == left and relation == op):
                return "Opposite comparison"
    for a, order, b in re.findall(rf"\b({NAME}) (before|after) ({NAME})\b", q):
        other = "before" if order == "after" else "after"
        if re.search(rf"\b(?:{a} {other} {b}|{b} {order} {a})\b", text):
            return "Opposite temporal order"
    return ""


def event(q, text, *, extended=True):
    # An unrelated date or occurrence of both names elsewhere cannot supply an event.
    relations = EVENT.findall(q)
    if extended:
        relations += [(a, verb, b) for b, verb, a in PASSIVE.findall(q) + PASSIVE_QUESTION.findall(q)]
        relations += [(a, IRREGULAR.get(verb, verb.removesuffix("e") + "ed"), b)
                      for a, verb, b in ACTIVE.findall(q)]
    for a, verb, b in relations:
        if a == b or a in INTERROGATIVE or b in INTERROGATIVE:
            continue
        pattern = rf"\b{a} {verb} {b}\b|\b{b} was {verb} by {a}\b"
        stem = next((key for key, past in IRREGULAR.items() if verb == past), verb[:-2])
        if re.search(rf"\b{a} (?:never|did not) {stem}e? {b}\b|\b{b} was not {verb} by {a}\b", text):
            return "Denied relationship"
        if re.search(rf"\b{b} {verb} {a}\b|\b{a} was {verb} by {b}\b", text):
            return "Reversed relationship"
        matches = [s for s in re.split(r"(?<=[.!?])\s+", text) if re.search(pattern, s)]
        if not matches:
            return "Relationship not established"
        year = YEAR.search(q)
        if year and not any(year[1] in YEAR.findall(s) for s in matches):
            return "Conflicting event date" if any(YEAR.search(s) for s in matches) else "Event date not established"
    return ""


def preflight(q, text, *, extended=True):
    reason = previous(q, text)
    if reason == MISSING_NAME:
        # Normalize only for comparison. The answer must still be copied from the original text.
        reason = previous(*normalized_names(q, text))
    if reason == "Date, quantity or unit not confirmed" and event(q, text, extended=extended) == "Conflicting event date":
        return "Conflicting event date"
    if reason:
        return reason
    if words(q) & {"caused", "causes", "cause", "causal", "prevents", "prevented", "proves"}:
        if re.search(r"\b(?:did not cause|cannot cause|does not cause|no causal (?:effect|link))\b", text, re.I):
            return "Explicitly denied cause"
        if re.search(r"\b(?:correlated with|associated with|cannot establish causality|does not imply causation)\b", text, re.I):
            return "Causation not established"
    return comparisons(q, text) or event(q, text, extended=extended)


def sentence_issue(q, sentence, *, extended=True):
    issue = scope(q, sentence) or comparisons(q, sentence) or event(q, sentence, extended=extended)
    if issue or not extended:
        return issue
    years = set(DATE.findall(q))
    present = set(DATE.findall(sentence))
    if years and present and years.isdisjoint(present) and YEAR.search(q):
        return "Answer refers to a different year"
    if words(q) & {"cause", "causes", "caused", "proved", "proven"} and re.search(
            r"\b(?:theory|hypothesized|speculated|might have|may have|suggested)\b", sentence, re.I):
        return "Tentative explanation, not an established cause"
    return ""
