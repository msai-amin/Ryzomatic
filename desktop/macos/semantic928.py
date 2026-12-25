"""Conservative question-to-evidence role checks for Strict 2.7 literal answers."""
import re

from arbitrate import words
from precision926 import STOP

# These are competing roles, not mutually exclusive facts. A mismatch makes
# the candidate insufficient, never evidence that the requested fact is false.
LOCATION = re.compile(r"where did (.+?) (work|teach|study|live|practice|serve)\??", re.I)
LOCATION_CUES = {
    "work": "work worked working works job served employed employment taught practiced practised faculty",
    "teach": "teach teaches taught teaching faculty lecturer professor",
    "study": "study studied studying attended enrolled graduated education",
    "live": "live lived living resident resided settled home",
    "practice": "practice practices practiced practising practised worked",
    "serve": "serve served serving posted stationed",
}
CREATOR = re.compile(r"who (directed|wrote|authored|produced|composed|designed) (.+?)\??", re.I)
CREATOR_CUES = {
    "directed": "directed directs director directing",
    "wrote": "wrote written author writer authored",
    "authored": "wrote written author writer authored",
    "produced": "producer produced produces producing",
    "composed": "composed composer composing wrote written",
    "designed": "designed designer architect",
}
MILESTONES = {
    "authorship": "written wrote authored drafted drafting composition composed",
    "publication": "published publication printed released release",
    "establishment": "established establishment founded founding formed formation instituted",
    "signature": "signed signing signature",
    "ratification": "ratified ratification",
    "adoption": "adopted adoption",
    "opening": "opened opening inaugurated inauguration",
}
EVENTS = {form: event for event, forms in MILESTONES.items() for form in forms.split()}
DATED = re.compile(r"(?:when|in (?:what|which) year) (?:was|were|is) (.+?) ([a-z]+)\??", re.I)
CLAUSE = re.compile(r"[,;]|\s+(?:but|whereas|while)\s+", re.I)
QUANTITY = re.compile(r"\b(?:how many|how much|what (?:percentage|proportion|number|fraction))\b", re.I)


def contains(text, span):
    return re.search(r"(?<!\w)" + re.escape(span) + r"(?!\w)", text) is not None


def mentions(text, span):
    # PDF extraction can run sentences together without a separating space.
    sentences = re.split(r"(?<=[.!?])(?:\s+|(?=[A-Z][a-z]{2,}\b))", text)
    return [s for s in sentences if contains(s, span)]


def anchors(phrase):
    return words(phrase) - STOP - {"over", "under", "about", "into", "through"}


def role_issue(q, sentence, span, text):
    location = LOCATION.fullmatch(q)
    if location:
        subject, action = location.groups()
        origin = rf"\b{re.escape(subject)},? (?:a native of|born in|from|of) {re.escape(span)}(?!\w)"
        if re.search(origin, sentence, re.I):
            cues = set(LOCATION_CUES[action.lower()].split())
            if not any(words(s) & cues for s in mentions(text, span)):
                return "Origin does not establish the requested activity"

    creator = CREATOR.fullmatch(q)
    if creator:
        action, title = creator.groups()
        title_words = anchors(title)
        cues = set(CREATOR_CUES[action.lower()].split())
        # In a list of people the next person's job is not this person's role.
        clauses = [part for s in mentions(text, span) for part in CLAUSE.split(s) if contains(part, span)]
        if title_words and not any(words(c) & cues for c in clauses):
            for clause in clauses:
                if title_words <= words(clause) and re.search(
                        r"\b(?:subject of|inspiration for|portrayed in|featured in|depicted in)\b", clause, re.I):
                    return "Subject of a work is not evidence of authorship"

    # Access has a holder and a resource. Avoid ambiguous grant constructions
    # such as "gave access to the students".
    if re.match(r"who (?:had|has|received) (?:\w+ ){0,3}access\b", q, re.I):
        resource = rf"\baccess to (?:the )?{re.escape(span)}(?!\w)"
        if re.search(resource, sentence, re.I) and not re.search(
                r"\b(?:gave|granted|offered|provided|allowed|given|extended)\b", sentence, re.I):
            if all(re.search(resource, s, re.I) for s in mentions(text, span)):
                return "Access target does not establish the access holder"
    return ""


def dated_issue(q, sentence, span, text):
    if not re.search(r"\d", span):
        return ""
    request = DATED.fullmatch(q)
    if request and request[2].lower() in EVENTS:
        asked = EVENTS[request[2].lower()]
        subject = anchors(request[1])
        if not subject or not subject <= words(sentence):
            return ""
        # A single date can support several events. Only reject a clear
        # alternative when there is no matching event at that date.
        observed = set()
        for s in mentions(text, span):
            for clause in CLAUSE.split(s):
                if not contains(clause, span):
                    continue
                events = {EVENTS[w] for w in words(clause) if w in EVENTS}
                if asked in events:
                    return ""
                if subject <= words(clause):
                    observed |= events
        if len(observed) == 1:
            return f"Date supports {observed.pop()}, not {asked}"

    if re.search(r"\b(?:when|year|century|date)\b", q, re.I) and re.search(r"\b(?:last|final)\b", q, re.I):
        start = rf"\bsince (?:the )?(?:\d+(?:st|nd|rd|th)?\s*[-\u2013]\s*)?{re.escape(span)}(?!\w)"
        if re.search(start, sentence, re.I) and not re.search(
                r"\b(?:last|final|end|ended|until|ceased|stopped)\b", sentence, re.I):
            return "Start of an interval does not establish its end"
    return ""


def scope_issue(q, sentence, span):
    query, evidence = words(q), words(sentence)
    period = query & {"before", "after"}
    if len(period) == 1 and QUANTITY.search(q) and re.search(r"\d", span):
        # Split off breakdowns so a separately reported subgroup can pass.
        for clause in re.split(r";|\b(?:including|of whom|of which|but)\b", sentence, flags=re.I):
            if contains(clause, span) and re.search(r"\b(?:before and after|after and before)\b", clause, re.I):
                return "Combined periods do not establish a single-period total"

    if "not" in query:
        for adjective in re.findall(r"\bnot ([a-z]+)\b", q.lower()):
            if re.search(rf"\bnot (?:always|uniformly|universally|necessarily) {adjective}\b", sentence, re.I):
                if not re.search(rf"\bnot {adjective}\b", sentence, re.I):
                    return "Qualified negation does not establish categorical negation"

    if "most" in query and "most" not in evidence and not query & {"among", "one"}:
        attribute = re.search(r"\bthe most ([a-z]+)\b", q, re.I)
        if attribute and attribute[1].lower() in evidence and re.search(
                r"\b(?:one of|among) the more \w+\b", sentence, re.I):
            return "Comparative evidence does not establish a maximum"
    return ""


def semantic_issue(q, text, span, sentence):
    query = q.strip()
    return (role_issue(query, sentence, span, text)
            or dated_issue(query, sentence, span, text)
            or scope_issue(query, sentence, span))
