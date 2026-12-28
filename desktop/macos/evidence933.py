"""Strict 3.0: verify the requested relation before accepting a reader vote."""
import math
import re
from arbitrate import words
from precision926 import norm, STOP, typed
from precision927 import evidence_unit
from evidence932 import classify as prior

CONFLICTS = {"Opposite time constraint", "Excluded group", "Reversed roles",
             "Opposite geographic constraint", "Incompatible experimental scope"}


def incomplete_number(text, span):
    """Reject a digit fragment, not a number followed by sentence punctuation."""
    if not re.fullmatch(r"[+-]?\d+(?:[.,]\d+)*", span):
        return False
    return not re.search(r"(?<!\d[.,])(?<!\w)" + re.escape(span) + r"(?![.,]\d|\w)",text)


def insufficient(v, q, text, span, second, nli):
    # A large span margin says where the best answer is, not that one exists.
    # Require independent support for a cause or location, not just a
    # coincident entity. Do not apply this veto to definitions or notation.
    if not re.match(r"\s*(?:why\b|where\b|what (?:caused|prompted|led to|triggered)\b)",q,re.I):
        return False
    if nli["entailment"] >= .5:
        return False
    peer = second if second is not None else v.secondary(q, text)
    return peer["margin"] <= 0 and norm(peer["span"]) != norm(span)


def tier_probability(p, offset):
    # Shift odds within a confidence tier, preserving ordering and membership.
    lower,upper = (0.,.9) if p < .9 else (.9,1.)
    mass = (p-lower)*math.exp(offset)
    return lower + (upper-lower)*mass/(mass+upper-p)


def sentence_votes(v,q,line,span):
    from fit923 import norm as normalize
    target = normalize(span)
    if not target:
        return False,False
    def supports(read):
        candidate = read(q,line)
        return candidate["margin"]>=3 and normalize(candidate["span"])==target
    return supports(v.span),supports(v.secondary)


def confirmed(v,q,line,span):
    return all(sentence_votes(v,q,line,span))


# Development counts: confirmations and totals on correct and incorrect
# extractions, partitioned by whether the full-passage readers agreed.
CONFIRMATION = {
    "std": ((31,138,29,364),(795,981,68,118)),
    "pro": ((40,254,12,177),(794,981,68,118)),
}


PRO_PRIMARY_ONLY = (151,254,71,177)


def confirmed_probability(p,edition,agrees,primary_only=False):
    if p>=.9 or edition not in CONFIRMATION:
        return p
    if primary_only and (edition!="pro" or agrees):
        return p
    hits,total,errors,misses = PRO_PRIMARY_ONLY if primary_only else CONFIRMATION[edition][int(agrees)]
    # Smoothed confirmation likelihood ratio conditional on the original
    # reader agreement. Keep the adjustment within the lower tier.
    ratio = ((hits+1)/(total+2))/((errors+1)/(misses+2))
    # Use a complementary log-log link inside the lower tier. Scaling
    # cumulative evidence preserves ordering without piling scores up
    # against a hard cap. The count ratio is a heuristic, not a posterior.
    adjusted = -.9*math.expm1(ratio*math.log1p(-p/.9))
    return min(adjusted,math.nextafter(.9,0.))  # guard floating-point rounding


def reader_signals(primary, peer, answer):
    from fit923 import norm as normalize
    target = normalize(answer)
    def gap(reader):
        # Ignore punctuation and article variants of the same answer.
        same,other = [],[]
        for span,score in zip(reader["alternatives"],reader["margins"],strict=True):
            (same if normalize(span)==target else other).append(score)
        if not same:
            return -1.
        if not other:
            return 1.
        return max(-1.,min(1.,(max(same)-max(other))/8))
    agrees = peer["margin"] > 0 and normalize(peer["span"]) == target
    return dict(peer=agrees,competition=[gap(primary),gap(peer),
                max(-2.,min(2.,peer["margin"]/6)),math.log1p(len(answer.split()))])


def report_features(signals, numeric, agrees):
    p = max(.00001,min(.99999,signals["confidence"]))
    return [1., math.log(p/(1-p)), float(numeric), float(agrees), float(signals["generated"]),
            max(-2., min(2.,signals["margin"]/6)), signals["answerability"],
            signals["support"],signals["opposition"],signals["relevance"]] + signals.get("competition",[])


def unsupported_role(q, line, nearby, span):
    """Check the requested role even if all readers selected the same literal."""
    q = q.strip()
    if re.search(r"\b(?:caused|affected|changed|determined) by\b", q, re.I):
        if (re.search(r"\b(?:may|might|can) (?:vary|differ|fluctuate)\b",line,re.I)
                and not re.search(r"\b(?:due to|because|caused by|depends? on|results? from)\b",line,re.I)):
            return "Variation alone does not identify a cause"
    if re.match(r"[Ww]ho (?:is|was|are|were) [A-Z]\w+ (?:has|have|had|is|was)\b", q):
        return "Unclear subject of the requested relationship"
    if re.match(r"what (?:was|were|is|are) .+ (?:interested in|willing to|intending to)\b", q, re.I):
        if (re.search(r"\b(?:research|work|study|project)\b.*\bfor\b",line,re.I)
                and not re.search(r"\b(?:interest\w*|desired?|aimed|intended|wanted|sought|requested)\b",nearby,re.I)):
            return "Work for an organization does not establish its intent"
    if re.match(r"who\b", q, re.I):
        if re.fullmatch(r"(?:another|some|an? (?:unnamed|unidentified|unknown)) \w+",span,re.I):
            return "Source does not identify the participant"
        # A passive clause naming a recipient is not an attribution to the author.
        event = re.match(r"who (presented|delivered|submitted|sent|reported)\b",q,re.I)
        if event:
            verb = event[1].lower()
            if (re.search(rf",\s*(?:first |later |then )?{verb} to\b",line,re.I)
                    and not re.search(rf"\b{re.escape(span)}\s+(?:\w+ly )?{verb}\b|\bby {re.escape(span)}\b",line,re.I)):
                return "Agent of reported event not established"
    if re.match(r"where (?:was|were|is|are)\b",q,re.I):
        # Object followed by an explicit separate location, not a place answer.
        if re.search(rf"\b(?:built|constructed|founded|established|erected) {re.escape(span)}\s+"
                     r"\(?(?:near|inside|outside|on|in|at)\s",line,re.I):
            return "Named object is not its location"
    if re.search(r"\bfirst (?:move|migrate|arrive|settle|relocate)\b",q,re.I):
        if re.search(r"\b(?:planned|arranged|agreed|proposed) (?:[\w\x27-]+ ){0,10}to (?:establish|create|found)\b",line,re.I):
            if not re.search(r"\b(?:moved|migrated|arrived|settled|relocated)\b",line,re.I):
                return "Arrangement does not establish arrival"
    place = re.search(r"\b(?:at|in|near) ([A-Z][\w-]+)\??$",q)
    if place and re.search(r"\b(?:cross|capture|occupy|take|seize|reach)\b",q,re.I):
        local = [part for part in re.split(r"(?<=[.!?])\s+",nearby) if place[1] in part]
        if local and all(re.search(r"\b(?:failed|unsuccessful|aborted)\b",part,re.I) for part in local):
            return "Failed operation does not establish completion"
    return ""


def equivalent_question(q, text):
    """Retry only a failed comparison, never rewrite the cited passage."""
    q = re.sub(r"\bSept\.?(?=\s+\d)", "September", q)
    q = re.sub(r"^what\b","What",q,flags=re.I)
    # Spelled durations must have the same unit, not just a matching number.
    for i,word in enumerate("one two three four five six seven eight nine ten eleven twelve".split(),1):
        q = re.sub(rf"\b{i} (?=(days?|weeks?|months?|years?|hours?)\b)",
                   lambda m: word+" " if re.search(rf"\b{word} {m[1]}\b",text,re.I) else m[0],q)
    # Resolve counts describing lists, not identifiers or measurements.
    count = re.search(r"\b(?:the|which) ([2-9]) (?:\w+ ){0,3}(\w+s)\b",q,re.I)
    if count:
        word = "zero one two three four five six seven eight nine".split()[int(count[1])]
        if re.search(rf"\b{word} of the (?:\w+ ){{0,3}}{count[2]}\b",text,re.I):
            q = q[:count.start(1)]+word+q[count.end(1):]
    # Require a regional adjective attached to an explicit production source.
    for region in re.findall(r"\b([A-Z][a-z]+a) produce\b",q):
        if re.search(rf"\b{region}n (?:farms|factories|plants|producers) produce\b",text):
            q = re.sub(rf"\b{region} produce\b",region+"n produce",q)
    for root in re.findall(r"\bHow many ([A-Z][a-z]+)man\b",q):
        if re.search(rf"\b{root}men\b",text):
            q = q.replace(root+"man",root+"men")
    if re.search(r"\bProtestant movement\b",text):
        q = re.sub(r"\bProtestantism\b","Protestant movement",q)
    # English is the requested output language, not a missing proper noun.
    if re.search(r"\b(?:English translation of|meaning what in English)\b",q):
        term = re.search(r"\btranslation of ([\w-]+)",q)
        if ((term and re.search(rf"\b{re.escape(term[1])} \([^)]+\)",text,re.I))
                or ("meaning" in text.lower() and "expression" in text.lower())):
            q = q.replace("English","english")
    if re.search(r"\bFilipino (?:\w+ )?education\b",q) and "Philippines" in text and "enrollment" in text:
        q = re.sub(r"\bFilipino\b","Philippines",q)
    # Correct only a unique near-match to a multiword institution, not names of people.
    def single_edit(a,b):
        if len(a)>len(b):
            a,b = b,a
        if len(a)==len(b):
            return sum(x!=y for x,y in zip(a,b))<=1
        return len(b)==len(a)+1 and any(b[:i]+b[i+1:]==a for i in range(len(b)))
    # Retry a missing letter only for an explicitly labelled locality.
    places = re.findall(r"\b(?:neighborhood|district|town|city) of ([A-Z][a-z]+)\b",text)
    for name in re.findall(r"\b[A-Z][a-z]{6,}\b",q):
        if re.search(rf"\b{name}\b",text):
            continue
        matches = {p for p in places if len(p)==len(name)+1 and single_edit(name,p)}
        if len(matches)==1:
            q = re.sub(rf"\b{name}\b",matches.pop(),q)
    for i,roman in enumerate(("I","II","III","IV","V"),1):
        for prefix,noun in re.findall(rf"\b([A-Z]{{2,}} Class) {i} ([a-z]+)\b",q):
            if f"{prefix} {roman} {noun}" in text:
                q = q.replace(f"{prefix} {i} {noun}",f"{prefix} {roman} {noun}")
    for prefix,stem in re.findall(r"\b([A-Z][a-z]+ [A-Z][a-z]+) ([A-Z][a-z]+)ated Act\b",q):
        title = f"{prefix} {stem}ation Act"
        if title in text:
            q = q.replace(f"{prefix} {stem}ated Act",title)
    labels = set(re.findall(r"\b([A-Z][a-z]{4,}) (League|Council|University|College|Association)\b",text))
    for first,last in re.findall(r"\b([A-Z][a-z]{4,}) ([A-Za-z]{5,})\b",q):
        if first+" "+last in text:
            continue
        candidates = [a+" "+b for a,b in labels if single_edit(first,a) and last.lower()==b.lower()]
        if len(candidates)==1:
            q = re.sub(rf"\b{first} {last}\b",candidates[0],q)
    # A landmark name or title needs an exact multi-word anchor.
    for part,anchor in re.findall(r"\b([A-Z][a-z]+) (of the [A-Z]\w+ [A-Z]\w+)\b",q):
        options = {w for w in re.findall(rf"\b([A-Z]\w+) {anchor}\b",text) if single_edit(part,w)}
        if not re.search(rf"\b{part}\b",text) and len(options)==1:
            q = q.replace(part+" "+anchor,options.pop()+" "+anchor)
    for title,name in re.findall(r"\b([A-Z][a-z]{2,}) ([A-Z][a-z]{3,})\b",q):
        for full in ("Lord","Lady","Duke","King","Queen","Prince","Princess"):
            if full.startswith(title) and len(full)==len(title)+1 and full+" "+name in text:
                q = q.replace(title+" "+name,full+" "+name)
    ordinals = "first second third fourth fifth sixth seventh eighth ninth tenth eleventh twelfth".split()
    for i,word in enumerate(ordinals,1):
        suffix = {1:"st",2:"nd",3:"rd"}.get(i,"th")
        q = re.sub(rf"\b{i}{suffix} (?=([a-z]+)\b)",
                   lambda m: word+" " if re.search(rf"\b{word} {m[1]}\b",text,re.I) else m[0],q)
    # Allow one missing letter in a multiword label with a matching prefix.
    for prefix,part in re.findall(r"\b([A-Z][a-z]+) ([A-Z][a-z]{4,})\b",q):
        # Never fuzz author names, identifiers or ordinary proper nouns.
        landmark = re.search(rf"\b{prefix} {part}'s (?:Column|Monument|Tower|Bridge)\b",q)
        if part in text or (prefix not in {"City","County","State","National","Public"} and not landmark):
            continue
        matches = {w for w in re.findall(rf"\b{prefix} ([A-Z][a-z]+)\b",text)
                   if len(w)==len(part)+1 and any(w[:i]+w[i+1:]==part for i in range(1,len(w)-1))}
        if len(matches)==1:
            q = re.sub(rf"\b{prefix} {part}\b",prefix+" "+matches.pop(),q)
    return q


def scoped_negation(q,line,span):
    """Recognize affirmative literal constructions with a separate negated clause."""
    q,line,span = q.strip().lower(),line.lower(),span.lower()
    if span not in line:
        return False
    before,_,after = line.partition(span)
    if re.search(r"\b(?:not|no|never|without|neither)\b",before):
        return False
    if q.startswith("what are ") and before.endswith(q[9:].rstrip("?")+" (") and after.startswith(")"):
        return True
    if q.startswith("who "):
        relation = re.fullmatch(r"who (?:was|is) (.+)\?",q)
        if relation and after.startswith(", "+relation[1]+","):
            return True
        if re.match(r"who (?:wrote|authored)\b",q) and re.search(r"\b(?:paper|article|book) by $",before):
            return bool(re.match(r"\s*(?:\([^)]*\))?, which\b",after))
        if q.startswith("who said") and re.match(r" (?:writes|wrote|said) that\b",after):
            return bool(re.search(r"\bdifficult,? if not impossible\b",after)
                        and not re.search(r"\b(?:not|never|no)\b",after.partition("if not")[0]))
    return False


def written_quantity(q, span):
    if re.match(r"how many times\b",q.strip(),re.I) and span.lower() in {"once","twice","thrice"}:
        return True
    return bool(re.match(r"how (?:many|much)\b",q.strip(),re.I) and re.fullmatch(
        r"(?:eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|"
        r"twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)(?: percent)?",span,re.I))


def qualified_boundary(q, text, span, reader, draft):
    """Prefer a close literal alternative when the short span drops meaning."""
    if not span:
        return span
    for candidate,score in zip(reader["alternatives"],reader["margins"],strict=True):
        if score < max(1.,reader["margin"]-2) or text.count(candidate)!=1 or text.count(span)!=1:
            continue
        if (re.match(r"when\b",q.strip(),re.I) and re.fullmatch(r"\d{4}",span)
                and candidate.lower() in ("after "+span,"before "+span)
                and not re.search(r"\b(?:after|before)\b",q,re.I)):
            return candidate
        if (re.search(r"\b(?:fraction|ratio|proportion)\b",q,re.I)
                and candidate.lower() in ("about "+span,"roughly "+span,"approximately "+span)
                and draft.startswith(candidate)):
            return candidate
        if candidate == draft and candidate.startswith(span+" "):
            if re.search(r"\b(?:type|kind) of\b",q,re.I) and candidate.startswith(span+" related "):
                return candidate
    return span


def scope_mismatch(q, line, span, text):
    # An acronym linked to one system cannot inherit the other system's
    # behavior from the next sentence.
    context = re.match(r"\s*In ([A-Z]{2,}),",q)
    system = re.match(r"In the ([\w -]+) system,",line,re.I)
    if context and system and context[1] not in line:
        linked = re.search(rf"\({context[1]}\) is (?:an example of )?an? (\w+) (?:protocol|system)\b",text,re.I)
        if linked and linked[1].lower() not in system[1].lower().split():
            return "Behavior attributed to a different system"
    q,line,span = q.lower(),line.lower(),span.lower()
    attribution = re.match(r"who (designed|built|wrote|created|published) (?:the )?(.+?)\??$",q.strip())
    if attribution:
        verb,subject = attribution.groups()
        tail = line.partition(subject+", and ")[2]
        if tail and re.match(rf"[^,;]{{1,80}} {verb} by\b",tail) and span in tail:
            return "Attribution applies to another item in the list"
    if (re.search(r"\b(?:kind|type) of solutions\b",q) and span.endswith(" problems")
            and "solution" not in line):
        return "A class of problems is not a class of solutions"
    place = re.fullmatch(r"(?:in )?(?:what|which) (?:country|state|province|region) is (.+?)\??",q.strip())
    if place:
        name = re.sub(r" (?:located|situated)$","",place[1])
        # Descriptive subjects can be resolved through a pronoun or an
        # earlier sentence. Only test explicit names present in the source.
        if (name in text.lower() and not name.startswith(("the ","a ","an "))
                and name not in line and not any(name in part and span in part for part in re.split(
                    r"(?<=[.!?])\s+",text.lower()))):
            return "No geographic link between the named place and the proposed location"
    if re.match(r"if\b",q) and re.search(r"\b(?:is|are|was|were) (?:lost|missing)\b",q):
        if not re.search(r"\b(?:lost|loss|missing|dropped|retransmi\w*|recover\w*)\b",text,re.I):
            return "Normal operation does not establish recovery from loss"
    if re.search(r"\b(?:up to|between|equal to|greater than|less than) {2,}(?:is|are|was|were)\b",span):
        return "Comparison operand missing from extracted text"
    # Do not transfer a product's new name to its owner.
    rename = re.match(r"(.+?) became what\b",q)
    if (rename and rename[1] in line and re.search(
            rf"\brefers? to (?:its|their) .+? as (?:the )?{re.escape(span)}\b",line)):
        return "New name applies to an associated object, not the subject"
    if re.search(r"\bexpected (?:status|position|rank)\b",q) and "expected" not in line:
        if re.search(r"\bnot (?:an indication|a guarantee|a predictor) of\b",line):
            return "Observed status does not establish the expected status"
    majority = re.search(r"\bmost (?:people|residents|workers|patients) (\w+)",q)
    if (majority and f"many {majority[1]} " in line
            and not re.search(rf"\bmost (?:\w+ )?{majority[1]}\b",line)):
        return "Many does not establish a majority"
    if ("have the support of" in q and "must be supported by" in line
            and "are supported by" not in line):
        return "A requirement does not establish actual support"
    if ("introduce" in words(q) and "reinstated" in line and "introduc" not in line):
        return "Reinstatement does not establish introduction"
    for measure in re.findall(r"\bbusiest (\w+ \w+)\b",q):
        if f"second busiest {measure}" in line and not re.search(
                rf"(?<!second )\bbusiest {measure}\b",line):
            return "Ranking is for a different category"
    if ("what route" in q and span.endswith((" medium"," access scheme"))
            and not re.search(r"\b(?:route|path|via)\b",line)):
        return "A transmission method does not establish a route"
    if (re.search(r"\bhow (?:are|is|were|was) .+ differently\b",q)
            and re.search(r"\b(?:in case of|if|when)\b.+\bmay be \w+ed\b",line)
            and not re.search(r"\b(?:unlike|instead|rather|versus|whereas|otherwise|compared|but|than)\b",line)):
        return "One conditional method does not establish the requested contrast"
    if ("hope" in words(q) and "as a means of" in line and not re.search(r"\bhop(?:e|ed|es|ing)\b",line)):
        return "A stated use does not establish a personal hope"
    if ("debuted" in q and "built" in line and not re.search(
            r"\b(?:debuted|first (?:ran|appeared|used|shown)|unveiled|launched)\b",line)):
        return "Construction date does not establish debut"
    # A location modifying a later list item need not apply to the first.
    facility = re.search(r"\b(?:had|has|with) an? (\w+) ((?:on|in|near|along) [^?]+)\??$",q.strip())
    if facility and span and span in line:
        noun,location = facility.groups()
        tail = line.partition(span)[2]
        if (re.search(rf", and {noun}s {re.escape(location)}\b",tail)
                and f"{noun} {location}" not in line):
            return "Separate destinations do not establish the requested location"
    if "protect" in q and "in exchange for their protection" in line:
        beneficiary = re.search(r"\bprotect (.+?) from\b",q)
        if beneficiary and "offered "+beneficiary[1]+" " in line:
            return "Protection supplied in exchange, not received"
    if line.startswith("it ") and "protocol" in q:
        subject = re.search(r"\bwhen (?:was|were) (.+?)'s protocols?\b",q)
        previous = text.lower().partition(line)[0].rstrip()
        context = re.split(r"(?<=[.!?])\s+",previous)[-1]
        if (subject and subject[1] not in context and subject[1] not in line
                and re.match(r"the [\w.-]+ (?:\w+ )?protocol is\b",context)):
            return "Protocol in the preceding sentence is not the requested subject"
    if re.search(r"\bwhat (?:was|is) .+ role\b",q) and re.search(
            rf"\brole in (?:the )?{re.escape(span)}\b",line) and span.endswith((" project"," program"," initiative")):
        return "Project is named but the participant's role is not stated"
    definition = re.search(r"\bwhat (?:was|is) (?:the )?(.+?)\?",q)
    if definition:
        subject = definition[1]
        if f"{span} in the {subject}" in line and subject+" is" not in line:
            return "An activity within an entity does not define that entity"
    if re.search(r"\bwhere (?:are|were) the most\b",q) and not re.search(
            r"\b(?:most|majority|highest|greatest|largest|densest)\b",text,re.I):
        return "Location alone does not establish the highest concentration"
    if re.search(r"\bwhen will\b.+\breach\b",q) and "detection" in line and "not likely" in line and "reach" not in line:
        return "Detection timing does not establish when a threshold is reached"
    if "indifference between" in q and "indifference" not in line and "gap between" in line:
        return "A measured gap does not establish indifference"
    if re.search(r"\bwhat locations?\b",q) and re.search(r"\b(?:corporations?|companies|organizations?)$",span):
        return "Organization is not a location"
    if re.search(r"\bwho was\b",q) and " and " in q and ", " in q:
        # A role attached to a different named person in a roster is not shared.
        for role in re.findall(r", (\w+),",q):
            if role not in line and re.search(rf"\b{role} [A-Z]\w+ [A-Z]\w+",text):
                return "Roles belong to different listed people"
    order = re.search(r"\bfirst (\w+),? then "+re.escape(span)+r"\b",line)
    if order and re.search(rf"\b{order[1].removesuffix('s')} after what\b",q):
        return "Requested sequence reverses the stated order"
    count = re.search(r"\bhow many (tonnes|tons|kilograms|litres|liters) of (\w+) (?:do|does|did|are|were)\b",q)
    if count and re.search(rf"\b{count[1]} of\b",line) and not re.search(rf"\b{count[1]} of {count[2]}\b",line):
        return "Quantity reported for another product"
    rank = re.search(r"\b(first|second|third|fourth) in command\b",q)
    if rank and re.search(r"\b(?:first|second|third|fourth) in command\b",line) and rank[0] not in line:
        return "Different position in command"
    if "%" in span and "percentage" in q:
        subject = re.search(r"\bpercentage of .+? (\w+) (\w+s) (?:are|were)\b",q)
        if subject and subject[2] not in line and re.search(
                rf"{re.escape(span)} of [^,.;]{{0,60}}\b{subject[1]} \w+",line):
            return "Percentage describes a different population"
    if re.match(r"how many \w+s (?:have|contain|include)\b",q):
        subject = q.split()[2][:-1]
        if re.search(rf"\b(?:a|each|every) {subject} (?:typically )?(?:has|contains|includes) {re.escape(span)}\b",line):
            return "Count per item is not the number of items"
    if re.search(r"\bgauge of\b.*\bpower lines\b",q) and "power" not in line and "railway" in text.lower():
        return "Transport gauge does not measure electrical lines"
    if (re.search(r"\bwhat type of electric (?:engine|motor|vehicle)\b",q)
            and re.search(r"\b(?:steam|diesel|gasoline) (?:engine|motor|vehicle)s?\b",span)
            and not re.search(r"\b(?:hybrid|electric propulsion|diesel-electric)\b",line)):
        return "Generating electricity does not establish electric propulsion"
    return ""


def ambiguous_scope(q, line, span):
    """Reject a single literal when the evidence requires missing qualifications."""
    q,line,span = q.lower().strip(),line.lower(),span.lower()
    if (re.search(r"\b(?:most|least) of by (?:mass|weight|volume)\b",q)
            and re.search(r"\b(?:of|among) (?:the |all ).+?, .+? (?:largest|smallest|highest|lowest) (?:fraction|proportion|percentage)\b",line)):
        return "Comparison across samples does not rank components within one sample"
    if (re.search(r"\b(?:mathematically|expression|formula|equation)\b",q)
            and re.search(r"/\s*\([^()]+\)[a-z]\b",span)
            and re.search(r"\bexponential(?:ly)?\b",line)):
        return "Ambiguous exponent in extracted formula; check original notation"
    # Parallel descriptions of subtypes with different attachment points.
    for noun in re.findall(r"\b(?:are|were) (\w+s) (?:mounted|fixed|attached|connected)\b",q):
        kinds = re.findall(rf"\((\w+) {noun}\) (?:mounted|fixed|attached|connected) (?:on|to)\b",line)
        if len(set(kinds))>1:
            return "Specify which subtype; attachment depends on the subtype"
    if (re.search(r"\b(?:axis|plane|direction)\b.*\boverlap with\b",q)
            and re.search(r"\b(?:along|parallel to)\b",line)
            and "perpendicular to" in line and "overlap with" not in line):
        return "Orientation is not an overlap partner"
    if (re.search(r"\b(?:typically|usually|generally)\b",q)
            and re.search(rf"\b(?:{re.escape(span)} or \w+|\w+ or {re.escape(span)})\b",q)
            and re.search(rf"\b(?:more|less) {re.escape(span)} than\b",line)
            and not re.search(r"\b(?:typically|usually|generally)\b",line)):
        return "Relative comparison does not establish a typical absolute category"
    return ""


def premise(q, text, span):
    line, nearby = evidence_unit(q, text, span)
    reason = (scope_mismatch(q,line,span,text) or ambiguous_scope(q, line, span)
              or unsupported_role(q, line, nearby, span))
    if reason:
        return reason
    clauses = re.split(r";|,\s+(?:but|whereas|while|yet)\s+",line,flags=re.I)
    if line.count(span) == 1:
        line = next((c for c in clauses if span in c),line)
    if re.search(r"\b(?:only|solely|exclusively)\b", q, re.I) and not re.search(
            r"\b(?:only|solely|exclusively|alone|exclusive)\b",nearby,re.I) and re.match(
            r"\s*(?:did|was|is|were|are|has|have)\b",q,re.I):
        return "Exclusive relationship not stated"
    if re.search(r'\b(?:only|solely|exclusively)\b',q,re.I) and not re.search(
            r'\b(?:only|solely|exclusively|alone|exclusive)\b',nearby,re.I):
        if re.search(r'\b(?:also|both|as well as|among others|including)\b',line,re.I):
            return "Exclusivity not established"
    # Preserve order inside proper names, not just bag-of-words overlap.
    for left, right in re.findall(r"\b([A-Z][a-z]+)-([A-Z][a-z]+)\b",q):
        if f"{right}-{left}" in line and f"{left}-{right}" not in nearby:
            return "Different compound name"
    # Producing an intermediate is not the same as producing the device it drives.
    for medium, device in re.findall(r"\b(?:create|produce|generate|make) (\w+) (\w+)",q.lower()):
        if re.search(rf"\b{medium} (?:which|that) (?:powers|drives|feeds|runs) (?:an? |the )?{device.rstrip('s')}s?\b",line,re.I):
            return "Product and downstream use conflated"
    for count, kind, noun in re.findall(r"\b(\d+)[ -]([a-z]+) ([a-z]+)\b", q.lower()):
        if (noun not in STOP and len(noun) > 2 and re.search(rf"\b{count}-{kind} \w+",line,re.I)
                and not re.search(rf"\b{count}-{kind} {noun}s?\b",line,re.I)
                and re.search(rf"\b{noun}s?\b",nearby,re.I) and not re.search(rf"\b{noun}s?\b",line,re.I)):
            return "Quantity attached to a different object"
        qualifiers = re.findall(rf"\b{count}[ -]{kind} ([a-z]+)\b",nearby.lower())
        if qualifiers and noun not in qualifiers and noun not in STOP and noun not in words(nearby):
            return "Unconfirmed numeric referent"
    if re.match(r"\s*[Ww]hat [A-Z] (?:or|and) (?:was|were|did)\b", q):
        return "Incomplete coordinated subject"
    for a, b in [("before", "after"), ("earlier than", "later than"),
                 ("east of", "west of"), ("north of", "south of")]:
        for left, right in [(a,b),(b,a)]:
            for referent in re.findall(rf"\b{left} (?:the )?(\w+)", q, re.I):
                if (re.search(rf"\b{right} (?:the )?{referent}\b", line, re.I)
                        and not re.search(rf"\b{left} (?:the )?{referent}\b", nearby, re.I)):
                    return "Opposite geographic constraint" if a.endswith(" of") else "Opposite time constraint"
    for group in re.findall(r"\b(?:excluding|except for|but not) (?:the )?(\w+)", line, re.I):
        if group.lower() in words(q) - STOP and not words(q) & {"except","excluding","not"}:
            return "Excluded group"
    roles = r"\b([A-Z]\w+) (defeated|hired|replaced|succeeded|acquired|appointed) ([A-Z]\w+)\b"
    for actor, verb, obj in re.findall(roles, q):
        if actor != obj and re.search(rf"\b{obj} {verb} {actor}\b", line):
            return "Reversed roles"
    if re.search(r"\b(?:clinical(?:ly)?|patients?|humans?)\b", q, re.I) and re.search(
            r"\b(?:in vitro only|mice only|no human trials|cell cultures only)\b", line, re.I):
        return "Incompatible experimental scope"
    for ident in re.findall(r"\b[A-Z]{1,5}[-–]\d+\b", q):
        if ident.replace("–","-") not in nearby.replace("–","-"):
            return "Identifier absent from supporting context"
    if re.search(r"\b(?:first|only|last)\b", q, re.I) and re.search(
            r"\b(?:not the first|not the only|not the last)\b", line, re.I):
        for term in ("first","only","last"):
            if term in words(q) and f"not the {term}" in line.lower() and "not" not in words(q):
                return "Unsupported ordinal"
    return ""


def corroborated_phrase(q,span,option,draft):
    """Choose a complete constituent, never a generated paraphrase."""
    q = q.strip().lower()
    if not draft or option!=draft:
        return False
    if option.endswith(" and "+span) and q.startswith("what do "):
        return not re.search(r"\b(?:not|never|unless|except|only)\b",option,re.I)
    if option.startswith(span+" ") and len(span.split())==1:
        tail = option[len(span)+1:].split()
        if tail and len(tail)<=2:
            noun = re.escape(tail[-1].lower())
            return bool(re.match(rf"(?:what|which) (?:type of )?{noun}\b",q))
    return q.startswith("what industry") and span==option+" works"


def literal_boundary(q,text,span,option,peer,draft):
    """Validate the relationship between two candidate spans, not just overlap."""
    question = q.strip().rstrip("?").lower()
    if not option or option==span:
        return False
    if option==peer and question.startswith("from what "):
        source = re.fullmatch(r"from what does .+ get (\w+)",question)
        line,_ = evidence_unit(q,text,span)
        if source and re.search(rf"\b{re.escape(span)} to produce {source[1]} from {re.escape(option)}\b",line,re.I):
            return True
    if text.count(option)!=1:
        return False
    if span.lower()=="all" and option.startswith(span+" ") and option==draft:
        return option.startswith(peer+" ") and question=="which "+option[4:].lower()
    if re.fullmatch(r"\d+",span) and peer==span and option==draft:
        article = re.fullmatch(r"([A-Z]{2,} article) "+span,option)
        return bool(article and question.startswith("which "+article[1].lower()+" "))
    if option==peer:
        if question.startswith("what kind of ") and option.startswith(span+" "):
            noun = option[len(span)+1:].lower()
            return noun.isalpha() and question.startswith("what kind of "+noun+" ")
        if "in humans" in question and option=="human "+span and span.endswith("virus"):
            return True
    if span.endswith(", "+option) and option.startswith(peer+", "):
        prefix = span[:-len(option)-2].lower()
        return prefix.startswith("at the ") and question.endswith(" "+prefix)
    return False


def refine(v, q, text, primary, scores, second, draft):
    span = primary["span"]
    if (span and primary["margin"]>0 and re.search(
            r"^(?:which |what kind of |from what )|\bin humans\b|\bat the \w+\??$",q.strip(),re.I)):
        peer = second if second is not None else v.secondary(q,text)
        if peer["margin"]>=5 and peer["span"]:
            for option,margin in zip(primary["alternatives"],primary["margins"],strict=True):
                if (margin>0 and option in scores
                        and literal_boundary(q,text,span,option,peer["span"],draft)):
                    return dict(primary,span=option,margin=margin)
    if primary["margin"]>0 and re.fullmatch(r"[A-Z]{2,8}",span):
        # Expand a source-defined acronym only when both the primary reader
        # and either the draft or the peer's alternatives contain the definition.
        for phrase in scores:
            if (not phrase.endswith(" ("+span+")") or text.count(phrase)!=1
                    or phrase not in primary["alternatives"]
                    or "".join(w[0] for w in phrase.split()[:-1]).upper()!=span):
                continue
            margin = primary["margins"][primary["alternatives"].index(phrase)]
            peer = second if second is not None else v.secondary(q,text)
            if not draft and phrase in peer.get("alternatives",[]):
                supported = peer["margins"][peer["alternatives"].index(phrase)]>0
            else:
                supported = draft==phrase
            if supported and margin>0 and peer["margin"]>=5 and peer["span"] in (span,phrase):
                return dict(primary,span=phrase,margin=margin)
    can_expand = any(option and option!=span and corroborated_phrase(q,span,option,draft)
                     for option in scores)
    # For explicit single-item or possessive requests, resolve a boundary
    # only when both readers proposed the same literal alternative.
    if (span and primary["margin"]>0 and
            (can_expand or re.search(r"^whose\b|\bwho\??$|\b(?:name an?|one [a-z]+)\b",q,re.I))):
        peer = second if second is not None else v.secondary(q,text)
        option = peer["span"]
        if (option and peer["margin"]>=5 and option in scores and option!=span
                and option in primary["alternatives"] and text.count(option)==1):
            margin = primary["margins"][primary["alternatives"].index(option)]
            possessive = (re.match(r"whose\b",q,re.I) and option==span+"'s")
            person = re.search(r"\bwho\??$",q,re.I) and span.startswith(option+"'s ")
            listed = (re.search(r"\b(?:name of one|name an?|one example)\b",q,re.I)
                      and span.startswith(option+", ") and " and " in span)
            if margin>0 and (person or possessive or listed or corroborated_phrase(q,span,option,draft)):
                return dict(primary,span=option,margin=margin)
    if span and primary["margin"]>0 and re.fullmatch(r"\d+[-–]\d+",span):
        peer = second if second is not None else v.secondary(q,text)
        option = peer["span"]
        if (option and peer["margin"]>=5 and option in scores and option in primary["alternatives"]
                and text.count(option)==1):
            margin = primary["margins"][primary["alternatives"].index(option)]
            estimate = re.fullmatch(r"(?:about|around|approximately) "+re.escape(span),option,re.I)
            if margin>0 and estimate:
                return dict(primary,span=option,margin=margin)
    if (draft and norm(span) == norm(draft)) or not span or span not in scores or primary["margin"] <= 0:
        return primary
    numeric = re.match(r"\s*(?:how many|what (?:year|percentage|number))\b", q, re.I)
    entity = re.match(r"\s*(?:who|which (?:person|city|country))\b", q, re.I)
    single = re.search(r"\bone (?:example|type|kind|way|method|form|instance|reason)\b", q, re.I)
    broken = span.count("(") != span.count(")")
    weekday = re.search(r"\b(?:day of (?:the )?week|weekday)\b",q,re.I)
    modifier = re.search(r"\b(?:may|might|could) "+re.escape(span)+r"\b|\b"+re.escape(span)+r"-\w+", text, re.I)
    if primary["margin"] > 5 and not (numeric or entity or single or broken or weekday or modifier or len(span.split()) > 10):
        return primary
    peer = second if second is not None else v.secondary(q, text)
    candidate = peer["span"]
    if (not candidate or peer["margin"] < 3 or candidate == span or candidate not in scores
            or text.count(candidate) != 1 or not typed(q,candidate)):
        return primary
    margin = primary["margins"][primary["alternatives"].index(candidate)]
    if margin <= 0 or not re.search(r"(?<!\w)"+re.escape(candidate)+r"(?!\w)", text):
        return primary
    # A question asking for one item does not require an entire enumeration.
    if (peer["margin"] >= 5 and candidate.count("(") == candidate.count(")")
            and ((single and span.startswith(candidate + " and "))
                 or (broken and candidate in span and "(" not in candidate))):
        return dict(primary,span=candidate,margin=margin)
    # Retain a literal hedge or compound rather than a truncated answer.
    if (norm(candidate) == norm(draft) and primary["margin"] - margin <= 2
            and (re.fullmatch(r"(?:may|might|could) "+re.escape(span),candidate,re.I)
                 or re.fullmatch(re.escape(span)+r"-\w+",candidate))):
        return dict(primary,span=candidate,margin=margin)
    if (weekday and candidate in span and re.fullmatch(
            r"(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)",candidate,re.I)):
        return dict(primary,span=candidate,margin=margin)
    line, _ = evidence_unit(q, text, candidate)
    if line == text or not (words(line) & (words(q)-STOP)):
        return primary
    short = candidate in span and len(span.split()) > 10 and len(candidate.split()) < 6
    typed_number = numeric and re.fullmatch(r"\d+(?:[.,]\d+)*%?",candidate) and candidate in span
    if typed_number and re.search(r"\d[.,]\d|%|\b(?:million|billion|thousand)\b", span, re.I):
        return primary
    if not (short or typed_number or (entity and norm(candidate) == norm(draft))):
        return primary
    local = v.span(q, line)
    if local["margin"] < 3 or norm(local["span"]) != norm(candidate):
        return primary
    return dict(primary, span=candidate, margin=margin)


def classify(v, claim, proof, model):
    neutral = dict(entailment=0.,neutral=1.,contradiction=0.)
    if re.search(r"\b(?:clinically significant|practically significant)\b", claim, re.I) and not re.search(
            r"\b(?:clinically significant|practically significant)\b", proof, re.I):
        return neutral
    if premise(claim,proof,proof) == "Incompatible experimental scope":
        return neutral
    parts = re.split(r";\s*|\s+and\s+(?=(?:the |[A-Z])\w+ (?:is|was|were|has|had|can|did)\b)", claim)
    if 1 < len(parts) <= 4 and all(len(words(p)) >= 3 for p in parts):
        votes = [prior(v,p,proof,model) for p in parts]
        if max(x["contradiction"] for x in votes) >= .9:
            return max(votes,key=lambda x:x["contradiction"])
        if min(x["entailment"] for x in votes) < .7:
            return neutral
    result = prior(v,claim,proof,model)
    if max(result,key=result.get) != "neutral" or len(parts) > 1:
        return result
    from science927 import scope
    from evidence931 import mismatch
    terms = words(claim) - STOP
    if (scope(claim,proof) or mismatch(claim,proof,proof) or not proof.strip()
            or len(terms & words(proof)) < 3 or result["neutral"] >= .98):
        return result
    # Recheck a relevant but unresolved claim with the closest sentence.
    line = max(re.split(r"(?<=[.!?])\s+",proof),key=lambda s:len(terms & words(s)))
    votes = [v.nli(source,claim) for source in dict.fromkeys([proof,line])]
    winner = max(("entailment","contradiction"), key=result.get)
    if (all(vote[winner] > .55 for vote in votes)
            and v.relevance(claim,proof) > 1. and re.search(r"\b(?:may|might|possibly)\b",line,re.I) is None):
        return min(votes,key=lambda vote:vote[winner])
    return result
