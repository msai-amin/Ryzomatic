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
PASSIVE_AUX = r"(?:was|were|is|are|has been|had been|have been)"

# Single-word English region names from Foundation Locale.Region.isoRegions,
# plus common short forms. Suffix matching alone would conflate Maria and Marian.
REGIONS = frozenset("""
Afghanistan Africa Albania Algeria America Americas Andorra Angola Anguilla Antarctica Argentina
Armenia Aruba Asia Australasia Australia Austria Azerbaijan Bahamas Bahrain Bangladesh Barbados
Belarus Belgium Belize Benin Bermuda Bhutan Bolivia Botswana Brazil Britain Brunei Bulgaria
Burundi Cambodia Cameroon Canada Caribbean Chad Chile China Colombia Comoros Croatia Cuba Cyprus
Czechia Denmark Djibouti Dominica Ecuador Egypt Eritrea Estonia Eswatini Ethiopia Europe Eurozone
Fiji Finland France Gabon Gambia Georgia Germany Ghana Gibraltar Greece Greenland Grenada
Guadeloupe Guam Guatemala Guernsey Guinea Guyana Haiti Honduras Hungary Iceland India Indonesia
Iran Iraq Ireland Israel Italy Jamaica Japan Jersey Jordan Kazakhstan Kenya Kiribati Korea Kosovo
Kuwait Kyrgyzstan Laos Latvia Lebanon Lesotho Liberia Libya Liechtenstein Lithuania Luxembourg
Macao Madagascar Malawi Malaysia Maldives Mali Malta Martinique Mauritania Mauritius Mayotte
Melanesia Mexico Micronesia Moldova Monaco Mongolia Montenegro Montserrat Morocco Mozambique
Namibia Nauru Nepal Netherlands Nicaragua Niger Nigeria Niue Norway Oceania Oman Pakistan Palau
Panama Paraguay Peru Philippines Poland Polynesia Portugal Qatar Romania Russia Rwanda Samoa Sark
Senegal Serbia Seychelles Singapore Slovakia Slovenia Somalia Spain Sudan Suriname Sweden
Switzerland Syria Taiwan Tajikistan Tanzania Thailand Togo Tokelau Tonga Tunisia Turkmenistan
Tuvalu Uganda Ukraine Uruguay Uzbekistan Vanuatu Venezuela Vietnam Yemen Zambia Zimbabwe
""".split())
DEMONYMS = {"China": "Chinese", "Germany": "German", "Canada": "Canadian",
            "Brazil": "Brazilian", "Italy": "Italian", "Spain": "Spanish", "France": "French",
            "Mexico": "Mexican", "Greece": "Greek", "Poland": "Polish", "Sweden": "Swedish",
            "Niger": "Nigerien", "Nigeria": "Nigerian"}


def fold(text):
    return "".join(c for c in unicodedata.normalize("NFD", text) if not unicodedata.combining(c))


def geographic(q, name):
    return re.search(rf"\b{name}(?:'s)? (?:forest|region|land|coast|territory|population)\b", q) is not None


def regional_adjective(q, text, part, root):
    if root in REGIONS or geographic(q, part):
        return True
    # Historical and natural regions need not have an ISO code. Require both
    # a modifier in the question and a place-like phrase in the evidence.
    modifier = re.search(rf"\b{part} ([a-z]+)\b", q)
    if not modifier or modifier[1] in {
            "born", "is", "was", "has", "had", "does", "did", "will", "in", "on", "of", "to", "from", "and"}:
        return False
    return bool(re.search(rf"\b(?:[Tt]he|[Ii]n|of|across|through|from) {root}\b", text))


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
        if key.endswith("an") and regional_adjective(q, text, part, part[:-1]):
            roots.add(key[:-1])
        if key.endswith("ese") and regional_adjective(q, text, part, part[:-3]):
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
        if a == b or a in INTERROGATIVE or b in INTERROGATIVE or (extended and a in {"The", "An"}):
            continue
        aux = PASSIVE_AUX if extended else "was"
        pattern = rf"\b{a} {verb} {b}\b|\b{b} {aux} {verb} by {a}\b"
        stem = next((key for key, past in IRREGULAR.items() if verb == past), verb[:-2])
        if re.search(rf"\b{a} (?:never|did not) {stem}e? {b}\b|\b{b} {aux} not {verb} by {a}\b", text):
            return "Denied relationship"
        if re.search(rf"\b{b} {verb} {a}\b|\b{a} {aux} {verb} by {b}\b", text):
            return "Reversed relationship"
        clauses = r"(?<=[.!?;])\s+|,\s+(?=[A-Z][a-z]+ )" if extended else r"(?<=[.!?])\s+"
        matches = [s for s in re.split(clauses, text) if re.search(pattern, s)]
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
    if extended and reason == "Negated premise not supported":
        reason = previous(q, negation_forms(text))
    if extended and reason == "Scope exceeds the evidence":
        reason = previous(q, re.sub(r"\beach\b", "every", text, flags=re.I))
    if reason:
        return reason
    if words(q) & {"caused", "causes", "cause", "causal", "prevents", "prevented", "proves"}:
        if re.search(r"\b(?:did not cause|cannot cause|does not cause|no causal (?:effect|link))\b", text, re.I):
            return "Explicitly denied cause"
        if re.search(r"\b(?:correlated with|associated with|(?:cannot|did not|does not) establish causality|does not imply causation)\b", text, re.I):
            return "Causation not established"
    if extended:
        # Bind a passive question's date to that verb, not to an unrelated
        # sentence (or a heading) that happens to mention the requested year.
        passive = re.search(r"\b[Ww]ho (?:was|were) ([a-z]+ed) in (\d{4})\b", q)
        if passive:
            dates = re.findall(rf"\b(?:was|were) {passive[1]} in (\d{{4}})\b", text)
            if dates and passive[2] not in dates:
                return "Conflicting event date"
        for left, op, right in PAIR.findall(q):
            if re.search(rf"\b{left} (?:is|was) not {op} than {right}\b", text):
                return "Opposite comparison"
    return comparisons(q, text) or event(q, text, extended=extended)


def negation_forms(text):
    text = re.sub(r"\b(?:cannot|lack|lacks|lacked|lacking)\b", "not", text, flags=re.I)
    return re.sub(r"\b(\w+)-free\b", r"no \1", text, flags=re.I)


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


# Only compare these variants while screening. Never rewrite the passage used by the reader.
INDEX_WORD = re.compile(r"\b(type|phase|stage|part|chapter|volume|section|world war) (XII|XI|IX|X|VIII|VII|VI|IV|V|III|II|I)\b", re.I)
ROMAN = "I II III IV V VI VII VIII IX X XI XII".split()
CARDINAL = "zero one two three four five six seven eight nine ten eleven twelve".split()
TRANSLITERATE = str.maketrans("ŁłØøĐđ", "LlOoDd")
MONTH = "January February March April May June July August September October November December".split()


def index_numbers(text):
    return INDEX_WORD.sub(lambda m: f"{m[1]} {ROMAN.index(m[2].upper()) + 1}", text)


def numeric_forms(q, text):
    q, text = index_numbers(q), index_numbers(text)
    for value, noun in re.findall(r"\b([2-9]|1[0-2]) ([a-z]+s)\b", q):
        text = re.sub(rf"\b{CARDINAL[int(value)]} {noun}\b", f"{value} {noun}", text, flags=re.I)
    # A date range between years is not a negative value.
    return tuple(re.sub(r"(?<=\d)[-\u2013](?=\d{4}\b)", " to ", s) for s in (q, text))


def name_forms(q, text):
    q, text = normalized_names(q.translate(TRANSLITERATE), text.translate(TRANSLITERATE))
    for month in MONTH:
        q = re.sub(rf"\b{month[:3]}\.?(?=\s+\d)", month, q)
        text = re.sub(rf"\b{month[:3]}\.?(?=\s+\d)", month, text)
    # Restrict adjectival forms to the same complete capitalized root.
    names = set(re.findall(r"\b[A-Z][a-z]{4,}\b", text))
    for part in re.findall(r"\b[A-Z][a-z]{4,}\b", q):
        if part in names:
            continue
        variants = set()
        if part in DEMONYMS:
            variants.add(DEMONYMS[part])
        elif part in REGIONS or geographic(q, part):
            variants.update(part + suffix for suffix in ("n", "ns", "an", "ans", "ian", "ians"))
        variants.update(place for place, adjective in DEMONYMS.items() if part in (adjective, adjective + "s"))
        match = variants & names
        if len(match) == 1:
            q = re.sub(rf"\b{part}\b", match.pop(), q)
    return q, text


def pro_screen(q, text):
    if INDEX_WORD.search(q):
        q, text = index_numbers(q), index_numbers(text)
    for kind, number in re.findall(r"\b(type|phase|stage|part|chapter|volume|section|world war) (\d+)\b", q, re.I):
        candidates = re.findall(rf"\b{kind} (\d+)\b", index_numbers(text), re.I)
        if candidates and number not in candidates:
            return "Different numbered subject"
    reason = preflight(q, text)
    if reason == "Date, quantity or unit not confirmed":
        reason = preflight(*numeric_forms(q, text))
    elif reason == MISSING_NAME:
        reason = preflight(*name_forms(q, text))
    return reason
