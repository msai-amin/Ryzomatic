"""Strict Academic Mode 2.7. Protected extraction, independent answerability, then corroboration."""
import re
from answerability928 import hypothesis, score
from arbitrate import words
from precision924 import calibrated
from precision926 import correction, norm, predict, refusal
from precision927 import NEG, boundary, domain, evidence_unit, features
from premise928 import CONTRADICTIONS, negation_forms, polar_issue, preflight, pro_screen, sentence_issue
from semantic928 import semantic_issue


def screen928(gate, q, text):
    return pro_screen(q, text) if "fields" in gate else preflight(q, text)


def admissible(q, text, span, *, extended=True, strict29=False, strict30=False, anchor=None):
    if not span:
        return "No literal candidate"
    sentence = anchor or evidence_unit(q, text, span)[0]
    if strict30 and text.count(sentence)==1:
        # The sentence splitter may have treated a circa abbreviation as a full stop.
        prefix = re.search(r"\b[Ii]n \d{4}, (?:c|ca)\.\s+$",text.partition(sentence)[0])
        if prefix and re.match(r"^\d",sentence):
            sentence = prefix[0]+sentence
    if words(q) & NEG and not words(sentence) & NEG and not (
            extended and words(q) & {"not", "no", "without"} and words(negation_forms(sentence)) & NEG):
        return "Negated premise not supported by answer sentence"
    issue = sentence_issue(q, sentence, extended=extended)
    if strict29:
        import evidence932 as checks
        if issue == "Tentative explanation, not an established cause" and checks.qualified(q, sentence, span):
            issue = sentence_issue(q, sentence.replace("may have "+span, "have "+span), extended=extended)
        issue = issue or checks.challenge(q, sentence, span)
    if issue or not extended:
        return issue
    return polar_issue(q, span) or semantic_issue(q, text, span, sentence)


def decide928(v, q, texts, proposal, fit, gate, books=None, digests=None, reader=None, academic=None, second=None, profiles=None, strict29=False, strict30=False, trial=None, source_title=None):
    if strict30:
        import evidence933 as specialist
        strict29 = True
    if strict29:
        import evidence932 as checks
    if not texts or not q.strip():
        return refusal("No question or evidence")
    if any(items is not None and len(items) != len(texts) for items in (books, digests, academic)):
        raise ValueError("Misaligned evidence")
    reasons = [screen928(gate, q, t) for t in texts]
    sentence_query = q
    audit = [f"#{i+1} premise: {r}" for i, r in enumerate(reasons) if r]
    if strict30:
        for i,reason in enumerate(reasons):
            if reason in ("Named entity not confirmed","Date, quantity or unit not confirmed"):
                variant = specialist.equivalent_question(q,texts[i])
                if variant != q and not screen928(gate,variant,texts[i]):
                    reasons[i] = ""
                    audit.append(f"#{i+1} matched normalized question: {variant}")
        if (source_title and reasons==["Named entity not confirmed"]
                and hasattr(trial,"title_context") and trial.title_context(q,source_title)
                and not screen928(gate,q,texts[0]+"\n"+source_title)):
            reasons[0] = ""
            audit.append("#1 entity confirmed in source title: "+source_title)
        if reasons==["Relationship not established"] and hasattr(trial,"event_variant"):
            variant = trial.event_variant(q,texts[0],reader,second)
            if variant!=q and not screen928(gate,variant,texts[0]):
                reasons[0] = ""
                sentence_query = variant
                audit.append("#1 location modifier confirmed: "+variant)
    if all(reasons) and "Denied relationship" not in reasons:
        fixed = correction(q, texts, books, digests)
        if fixed:
            # A denied reverse claim or support for the original in passive voice
            # must not be silently outvoted by a pair of matching documents.
            reverse = fixed["answer"]
            if not any(preflight(reverse, text) in CONTRADICTIONS for text in texts):
                return dict(fixed, audit=audit)

    rejected = []
    pool = []
    originals = {}
    anchors = {}
    for i, text in enumerate(texts):
        if reasons[i]:
            continue
        pred = reader if reader is not None and len(texts) == 1 else v.span(q, text)
        originals[i] = pred
        key = domain(q, academic and academic[i])
        if profiles:
            from evidence931 import choose, challenge
            alternative, scores = choose(q, text, proposal, pred, profiles[key])
            if alternative is not pred and norm(alternative["span"]) == norm(proposal):
                peer = second if second is not None else v.secondary(q, text)
                if peer["margin"] > 0 and norm(peer["span"]) == norm(alternative["span"]):
                    pred = alternative
            if strict29:
                revised = checks.refine(v, q, text, pred, scores, second, key == "science")
                if revised is not pred:
                    audit.append(f"#{i+1} isolated reader and peer agree on alternative")
                    pred = revised
            if strict30:
                alternative = specialist.refine(v, q, text, pred, scores, second, proposal)
                if alternative is not pred:
                    audit.append(f"#{i+1} typed span confirmed by isolated and peer readers")
                    pred = alternative
                if trial is not None:
                    pred = trial.refine(v,q,text,pred,scores,second,proposal)
        span, why = boundary(q, text, pred, proposal)
        if strict30 and proposal and len(texts)==1 and hasattr(trial,"anchor") and key!="science":
            match = trial.anchor(q,text,pred,second,proposal)
            if match and (span==pred["span"] or why=="Answer type mismatch"):
                anchors[i],why = match
                span = pred["span"]
                audit.append(why)
        if (strict30 and why=="Answer type mismatch" and pred["margin"]>0
                and specialist.written_quantity(q,pred["span"])):
            peer = second if second is not None and len(texts)==1 else v.secondary(q,text)
            if peer["margin"]>0 and norm(peer["span"])==norm(pred["span"]):
                span,why = pred["span"],"Written quantity confirmed by both readers"
        if strict30 and span:
            expanded = specialist.qualified_boundary(q,text,span,pred,proposal)
            if expanded != span:
                span,why = expanded,"Restored literal qualifier"
        issue = admissible(sentence_query, text, span, strict29=strict29, strict30=strict30,
                           anchor=anchors.get(i)) if span else why
        if strict30 and not issue and span:
            issue = specialist.premise(q, text, span)
            if not issue and trial is not None:
                issue = trial.relation_issue(q,anchors.get(i) or evidence_unit(q,text,span)[0],span,text)
            if not issue and specialist.incomplete_number(text, span):
                issue = "Incomplete numeric span"
        if issue:
            reasons[i] = issue
            audit.append(f"#{i+1} {issue}")
            continue
        x = features(q, text, proposal, pred)
        if x is None:
            continue
        profile = fit[key]
        protected = False
        if "fields" in gate:
            from pro928 import check
            probability, protected, detail = check(v, q, text, proposal, pred, span, gate)
            corroborated = False
            audit.append(f"#{i+1} Pro verifier: {detail}")
        else:
            probability, corroborated = score(v, q, text, proposal, pred, span, gate, second)
        audit.append(f"#{i+1} {key}: {why}; answerability {probability:.3f} vs {gate['cutoff']:.3f}")
        if profiles:
            quality = scores.get(span, 0.)
            issue = challenge(v, q, text, pred, span, quality, gate["edition"] == "pro", second)
            if issue:
                reasons[i] = issue
                audit.append(f"#{i+1} {issue}")
                continue
            if key == "science" and pred["margin"] >= profile["floor"]:
                related = predict(profile["answerable"], x)
                protected = protected or pred["margin"] >= 3 or related >= profile["minimum"]
        if (strict30 and key!="science" and len(texts)==1 and hasattr(trial,"isolated")
                and probability < gate["cutoff"] and not protected
                and trial.isolated(v,q,text,evidence_unit(q,text,span)[0],pred,second,proposal,span)):
            protected = True
            audit.append("Draft and both readers agree in passage and isolated sentence")
        if probability < gate["cutoff"] and not protected:
            rejected.append((probability, i))
            continue
        sentence, nearby = evidence_unit(q, text, span)
        if i in anchors:
            sentence = nearby = anchors[i]
        if not corroborated and (not proposal or proposal not in text):
            claim = hypothesis(q, span)
            conflict = v.nli(sentence, claim)["contradiction"] > .5 and v.nli(nearby, claim)["entailment"] < .5
            if conflict and strict29 and key == "science" and checks.resolve(v, q, text, pred, span, probability, second):
                audit.append(f"#{i+1} isolated literal evidence resolves rewritten claim")
            elif conflict:
                reasons[i] = "Context does not resolve a conflicting answer"
                audit.append(f"#{i+1} {reasons[i]}")
                continue
        nli = v.nli(sentence, f'The answer to "{q}" is {span}.')
        if i in anchors and nli["contradiction"]>.5:
            reasons[i] = "Conflicting evidence for the selected event or extent"
            audit.append(reasons[i])
            continue
        if (strict30 and protected and probability < gate["cutoff"]
                and specialist.insufficient(v, q, text, span, second, nli)):
            audit.append(f"#{i+1} weak answerability, no independent support")
            rejected.append((probability, i))
            continue
        if nli["contradiction"] > .90 and words(sentence) & NEG and not words(q) & NEG:
            scoped = strict30 and specialist.scoped_negation(q,sentence,span)
            if scoped:
                peer = second if second is not None and len(texts)==1 else v.secondary(q,text)
                scoped = peer["margin"]>0 and norm(peer["span"])==norm(span)
            if not scoped:
                reasons[i] = "Denied relationship"
                audit.append(f"#{i+1} explicit negation of the proposed answer")
                continue
            audit.append(f"#{i+1} affirmative clause confirmed by second reader")
        confidence = calibrated(predict(profile["rank"], x), profile["calibration"])
        if profiles:
            curve = profiles[key]["curve"]
            if strict29 and "support" in curve:
                a, b, intercept = curve["beta"]
                curve = {"beta": [a, b, intercept + curve["support"] * probability]}
            confidence = calibrated(quality, curve)
            audit.append(f"#{i+1} {'3.0' if strict30 else '2.9' if strict29 else '2.8'} {key} reranked {len(scores)} candidates")
        if strict29 and checks.qualified(q, sentence, span):
            why += "; possible outcome only, not certain"
            audit.append(why)
        pool.append(dict(index=i, span=span, margin=pred["margin"], reason=why,
                         extracted=span == pred["span"], generated=bool(proposal) and norm(proposal) == norm(span),
                         confidence=confidence, answerability=probability, relevance=x[8],
                         support=nli["entailment"], opposition=nli["contradiction"], **nli))

    conflict = next((i for i, reason in enumerate(reasons) if reason in CONTRADICTIONS), None)
    if strict30 and conflict is None:
        conflict = next((i for i, reason in enumerate(reasons) if reason in specialist.CONFLICTS), None)
    if profiles and conflict is None:
        conflict = next((i for i, reason in enumerate(reasons) if reason in
                         {"Mismatched quantity qualifier", "Wrong study arm", "Opposite direction", "Different measurement",
                          "Different chemical formula", "Unsupported spatial relation"}), None)
    if not pool:
        if conflict is not None:
            return refusal(reasons[conflict], conflict, "Contradicted", audit)
        if rejected:
            probability, i = max(rejected)
            return dict(refusal("Independent answerability check failed", i, audit=audit),
                        answerability=probability)
        return refusal(next(filter(bool, reasons), "No admissible reader answer"), audit=audit)

    def witness(row):
        if not books or not digests:
            return None
        i = row["index"]
        for other in pool:
            j = other["index"]
            if (books[i] and books[j] and books[i] != books[j]
                    and digests[i] and digests[j] and digests[i] != digests[j]
                    and norm(texts[i]) != norm(texts[j]) and row["span"] == other["span"]):
                return other

    # Companion passages can strengthen local support but cannot certify a
    # second source. Never concatenate text or move a citation between pages.
    companions = set()
    if strict29 and academic and books and len(pool) > 1:
        for row in pool:
            i = row["index"]
            if not academic[i] or not books[i]:
                continue
            for other in pool:
                j = other["index"]
                if (i == j or not academic[j] or books[i] != books[j]
                        or row["span"] != other["span"] or min(row["support"], other["support"]) < .8):
                    continue
                a, b = (words(evidence_unit(q, texts[k], row["span"])[0]) for k in (i, j))
                terms = words(q) - checks.STOP
                if (a - b) & terms and (b - a) & terms:
                    companions.add(i)
                    audit.append(f"#{i+1} complementary evidence in #{j+1}")
                    break

    def priority(r):
        return (.60 * r["confidence"] + .25 * r["answerability"] + .15 * r["relevance"]
                + .025 * (r["index"] in companions) - .015 * r["index"] + .05 * (witness(r) is not None))

    best = max(pool, key=priority)
    if conflict is not None:
        return dict(refusal("Evidence conflicts with the premise: " + reasons[conflict],
                            conflict, "Ambiguous", audit), counterpoint=best["index"])
    rival = next((r for r in pool if norm(r["span"]) != norm(best["span"])
                  and priority(best) - priority(r) < .035), None)
    if rival:
        return dict(refusal("Competing literal answers", best["index"], "Ambiguous", audit),
                    alternatives=[dict(index=r["index"], span=r["span"]) for r in (best, rival)])
    other = witness(best)
    verified = (other is not None and best["confidence"] >= .9
                and min(best["support"], other["support"]) >= .8)
    category = "Verified" if verified else "Supported"
    if strict30 and "possible outcome" in best["reason"]:
        category, verified = "Qualified", False
    if strict30 and profiles:
        i = best["index"]
        key = domain(q, academic and academic[i])
        reporting = profiles[key].get("report")
        if reporting:
            # Never feed a reporting adjustment back into ranking or abstention.
            peer = second if second is not None and len(texts)==1 else v.secondary(q,texts[i])
            signals = specialist.reader_signals(originals[i],peer,best["span"])
            agrees = signals["peer"]
            inputs = specialist.report_features({**best,**signals}, key=="numeric", agrees)
            weights = reporting["weights"]
            p = predict(weights, inputs[:len(weights)])
            if "tierOffsets" in reporting:
                p = specialist.tier_probability(p, reporting["tierOffsets"][int(p>=.9)])
            if p<.9 and originals[i]["margin"]>0 and best["span"]==originals[i]["span"]:
                line = anchors.get(i) or evidence_unit(q,texts[i],best["span"])[0]
                if line != texts[i]:
                    primary,secondary = specialist.sentence_votes(v,q,line,best["span"])
                    if primary and (secondary or (gate["edition"]=="pro" and not agrees)):
                        p = specialist.confirmed_probability(p,gate["edition"],agrees,not secondary)
                        voters = "both readers" if secondary else "primary reader alone"
                        audit.append(f"#{i+1} {voters} confirmed answer in isolation")
            if trial is not None and hasattr(trial,"report") and key!="science":
                p = trial.report(p,gate["edition"],q,best["span"],peer,proposal,agrees)
                if hasattr(trial,"compact") and best["span"]==originals[i]["span"]:
                    p = trial.compact(p,agrees,originals[i])
                if hasattr(trial,"pool") and best["span"]==originals[i]["span"]:
                    p = trial.pool(p,agrees,originals[i],peer)
                if hasattr(trial,"corroborate") and best["span"]==originals[i]["span"]:
                    p = trial.corroborate(p,agrees,originals[i],peer,proposal)
            best["confidence"] = p
            audit.append(f"#{i+1} independent reader agreement: {agrees}")
    if best["index"] in anchors:
        best["evidence"] = anchors[best["index"]]
    before_focus = best["span"]
    if (strict30 and len(texts)==1 and proposal and hasattr(trial,"focus")
            and not verified and category=="Supported" and not (academic and academic[0])):
        original = best["span"]
        focused = trial.focus(q,texts[0],original,proposal,second)
        if focused!=original and focused in original and not admissible(
                q,texts[0],focused,strict29=strict29,strict30=True):
            best.update(span=focused,evidence=original,generated=True,extracted=False)
            audit.append("Narrowed to a literal constituent of the supported span")
    if (strict30 and len(texts)==1 and gate["edition"]=="pro" and hasattr(trial,"rescore")
            and not (academic and academic[0]) and category=="Supported"):
        best["confidence"] = trial.rescore(best["confidence"],before_focus,best["span"],
                                           originals[0],second,proposal)
    if (strict30 and len(texts)==1 and gate["edition"]=="pro" and hasattr(trial,"constituent")
            and not verified and category=="Supported" and not (academic and academic[0])
            and before_focus==best["span"]):
        phrase = trial.constituent(q,texts[0],before_focus,proposal,second)
        if (phrase and phrase!=before_focus and phrase in texts[0]
                and (phrase in before_focus or before_focus in phrase)
                and not admissible(q,texts[0],phrase,strict29=True,strict30=True)
                and not specialist.premise(q,texts[0],phrase)
                and not specialist.incomplete_number(texts[0],phrase)
                and not trial.relation_issue(q,evidence_unit(q,texts[0],phrase)[0],phrase,texts[0])):
            evidence = max((before_focus,phrase),key=len)
            best["confidence"] = trial.phrase_confidence(best["confidence"],phrase,
                                                          originals[0],second,proposal)
            best.update(span=phrase,evidence=evidence,generated=phrase==proposal,
                        extracted=phrase==originals[0]["span"])
            audit.append("Selected a nested literal answer phrase")
    return dict(best, answer=best["span"], category=category,
                second=other["index"] if verified else None, audit=audit)
