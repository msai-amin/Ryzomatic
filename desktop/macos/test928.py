"""M1/M2 contracts, including the offline verifier protocol when --offline is specified."""
import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
from fit928 import threshold
from precision928 import admissible, decide928, screen928
from premise928 import polar_issue, preflight, pro_screen, sentence_issue
from pro928 import check, keep_prior
from score928 import prior_agreement
from semantic928 import semantic_issue

OFFLINE = "--offline" in sys.argv
if OFFLINE:
    sys.argv.remove("--offline")


def reader(span):
    return dict(span=span, alternatives=[span], margins=[12], margin=12)


class Policy(unittest.TestCase):
    def setUp(self):
        self.v = Mock()
        self.v.span.side_effect = lambda q, t: reader("Rome" if "Rome" in t else "Paris")
        self.v.nli.return_value = dict(entailment=.98, neutral=.01, contradiction=.01)
        self.fit = {"general": dict(rank=[5] + [0]*22, calibration={"curve": 1})}
        self.gate = dict(weights=[5] + [0]*5, cutoff=.5, secondary=False)

    def decide(self, *texts, q="Where is the museum?", proposal="", hashes=None):
        ids = [str(i) for i in range(len(texts))]
        return decide928(self.v, q, list(texts), proposal, self.fit, self.gate, ids, hashes or ids)

    def test_agreement_and_margin_cannot_bypass_gate(self):
        self.gate["weights"][0] = -5
        result = self.decide("The museum is in Rome.", proposal="Rome")
        self.assertEqual(result["category"], "Insufficient")
        self.assertFalse(result["answer"])
        self.assertLess(result["answerability"], .5)
        self.assertTrue(result["audit"])

    def test_other_reader_cannot_supply_an_answer(self):
        self.gate["secondary"] = True
        self.gate["weights"] += [0, 0]
        self.v.secondary.return_value = reader("Paris")
        result = self.decide("The museum is in Rome.", proposal="Paris")
        self.assertEqual(result["answer"], "Rome")
        self.v.secondary.assert_called_once()

    def test_distinct_proof(self):
        texts = ("The museum is in Rome.", "A second guide places the museum in Rome.")
        self.assertEqual(self.decide(*texts)["category"], "Verified")
        self.assertEqual(self.decide(*texts, hashes=["a", "a"])["category"], "Supported")
        self.assertEqual(self.decide(texts[0], texts[0])["category"], "Supported")
        self.assertEqual(self.decide(texts[0], "The museum is in Paris.")["category"], "Ambiguous")

    def test_conflict_is_not_cherry_picked(self):
        q = "Where did Alice hire Bob?"
        result = self.decide("Alice hired Bob in Rome.", "Bob hired Alice in Paris.", q=q)
        self.assertEqual(result["category"], "Ambiguous")
        self.assertEqual((result["index"], result["counterpoint"]), (1, 0))
        self.assertFalse(result["answer"])

    def test_correction(self):
        texts = ("Alice hired Bob. First account.", "Alice hired Bob. Second account.")
        q = "Bob hired Alice?"
        result = self.decide(*texts, q=q)
        self.assertEqual(result["category"], "Corrected")
        self.assertEqual(result["answer"], "Alice hired Bob")
        for extra in ("Alice did not hire Bob.", "Bob hired Alice.", "Alice was hired by Bob."):
            self.assertNotEqual(self.decide(*texts, extra, q=q)["category"], "Corrected")
        self.assertEqual(self.decide(*texts, q=q, hashes=["x", "x"])["category"], "Contradicted")

    def test_relationships_and_dates(self):
        for q, t in [
            ("Where did Alice teach Bob?", "Bob taught Alice in Rome."),
            ("Where did Alice hire Bob?", "Alice hired David. Carol hired Bob."),
            ("Where was Alice hired by Bob?", "Alice hired Bob in Rome."),
            ("Where did Alice hire Bob in 2022?", "Alice hired Bob in 2018. Rome hosted a meeting in 2022."),
            ("Why was Alpha larger than Beta?", "Beta was larger than Alpha."),
            ("Did Alpha cause Beta?", "Alpha was associated with Beta."),
            ("What caused the rise?", "No causal effect was reported."),
            ("What happened to Alpha before Beta?", "Alpha after Beta was unexpected.")]:
            self.assertTrue(preflight(q, t), (q, t))
        self.assertTrue(sentence_issue("What happened in 1997?", "In 1996 sales improved."))
        self.assertTrue(sentence_issue("What caused it?", "One theory was static electricity."))

    def test_names_and_passives(self):
        for q, t in [
            ("When did Spain and Portugal join?", "Spain and Portugal joined in 1986."),
            ("What was invented by Savery?", "A pump was invented by Savery."),
            ("Where was Bob hired by Alice?", "Alice hired Bob in Rome."),
            ("Where did Alice hire Bob?", "Bob was hired by Alice in Rome."),
            ("Where was Andre born?", "Andr\u00e9 was born in Rome.")]:
            self.assertFalse(preflight(q, t), (q, t))
        self.assertTrue(preflight("Where did Andrew live?", "Andre lived in Rome."))
        self.assertFalse(preflight("What was the Nubian capital?", "The capital of Nubia was Kerma."))
        self.assertTrue(preflight("Where was Marian born?", "The birthplace of Maria was Rome."))
        self.assertTrue(preflight("Who visited Marian?", "A visitor came from Maria."))

    def test_no_loss_threshold(self):
        rows = [dict(accepted=True, exact=True, correct=True, possible=True, prob=.2)] * 25
        with self.assertRaises(ValueError):
            threshold(rows)
        rescued = [dict(accepted=False, exact=False, correct=True, possible=True, prob=.9)] * 10
        result = threshold(rows + rescued)
        self.assertLessEqual(result["cutoff"], .2)
        self.assertEqual(result["after"][:2], [35, 35])

    def test_pro_verifier_only_masks_the_literal_span(self):
        gate = json.loads(Path("verifier928-pro.json").read_text())
        self.v.relevance.side_effect = [8., 2.]
        result = decide928(self.v, "Where is the museum?",
                           ["The museum is in Rome, not Romeo."], "Rome", self.fit, gate)
        self.assertEqual(result["answer"], "Rome")
        self.assertIn("masked relevance change", " ".join(result["audit"]))
        self.assertEqual([c.args[1] for c in self.v.relevance.call_args_list],
                         ["The museum is in Rome, not Romeo.", "The museum is in [MASK], not Romeo."])
        self.assertEqual(self.v.span.call_count, 1)

    def test_invalid_pro_signal_fails_closed(self):
        gate = json.loads(Path("verifier928-pro.json").read_text())
        self.v.relevance.return_value = float("nan")
        args = (self.v, "Where is it?", "It is in Rome.", "", reader("Rome"), "Rome")
        with self.assertRaisesRegex(ValueError, "Invalid Pro"):
            check(*args, gate)
        with self.assertRaisesRegex(ValueError, "Pro reader"):
            check(*args, dict(gate, edition="std"))

    def test_prior_needs_independent_support(self):
        values = dict(bias=1, margin=1, draft=True, agreement=False, conflict=0, quoted_conflict=0, relevance=-1)
        passing = dict(weights=[2, 0, 0, 0, 0, 0], cutoff=.5)
        self.assertFalse(keep_prior(values, passing))
        self.assertTrue(keep_prior(dict(values, agreement=True), passing))
        self.assertTrue(keep_prior(dict(values, relevance=1), passing))
        self.assertFalse(keep_prior(dict(values, agreement=True), dict(passing, cutoff=.99)))
        gate = json.loads(Path("verifier928-pro.json").read_text())
        result = decide928(self.v, "Did Alice hire Bob?", ["Bob hired Alice in Rome."], "Rome", self.fit, gate)
        self.assertEqual(result["category"], "Contradicted")
        self.v.relevance.assert_not_called()

    def test_neutral_evidence_is_flagged_not_vetoed(self):
        gate = json.loads(Path("verifier928-pro.json").read_text())
        self.v.relevance.return_value = -1
        self.v.nli.return_value = dict(entailment=.05, neutral=.9, contradiction=.05)
        args = (self.v, "Where is the museum?", ["Guide. The museum is in Rome."], "", self.fit, gate)
        result = decide928(*args, reader=dict(reader("Rome"), margin=4.5))
        self.assertEqual(result["answer"], "Rome")
        self.assertIn("review: weak relevance", " ".join(result["audit"]))
        self.assertNotIn("review: weak relevance", " ".join(decide928(*args, reader=reader("Rome"))["audit"]))
        self.v.span.assert_not_called()

    def test_qualifiers_are_anchored(self):
        for a, b in [("first", "last"), ("highest", "lowest"), ("east", "west"), ("before", "after")]:
            q = f"Who spoke {a} the meeting?" if a == "before" else f"Where was the {a} station?"
            noun = "the meeting" if a == "before" else "station"
            self.assertTrue(sentence_issue(q, f"Lee spoke at the {b} {noun}."))
            self.assertFalse(sentence_issue(q, f"The {b} count was taken {a} {noun}."))
            self.assertFalse(sentence_issue(q, f"We considered the {b} estimate."))
        self.assertTrue(sentence_issue("What did the project promise?", "It did not promise jobs."))
        self.assertFalse(sentence_issue("What did the project promise?", "It did not promise jobs but did promise training."))
        self.assertFalse(sentence_issue("What did the project not promise?", "It did not promise jobs."))
        self.assertFalse(sentence_issue("What happened after taking office?", "It occurred before taking the test."))

    def test_action_questions_need_an_answer_to_the_predicate(self):
        for q, assertion, fragment in [
            ("Did Alice and Bob collaborate?", "They collaborated in Rome", "Rome"),
            ("Did Alice pay the invoice?", "She paid it yesterday", "yesterday"),
            ("Does the library lend books?", "It lends books", "books"),
            ("Did the device work?", "It did not work", "the device")]:
            self.assertFalse(polar_issue(q, assertion))
            self.assertFalse(polar_issue(q, "No"))
            self.assertTrue(polar_issue(q, fragment))
        self.assertFalse(polar_issue("Did the city choose rail or roads?", "roads"))
        self.assertFalse(polar_issue("Does the company own the building?", "It does not"))
        self.assertFalse(polar_issue("Did the agency approve?", "There is no evidence of that"))
        q, passage = "Did Alice visit Rome?", "Alice visited Rome."
        self.assertTrue(admissible(q, passage, "Rome"))
        self.assertFalse(admissible(q, passage, "Alice visited Rome"))
        for profile in ("answerability928-std.json", "verifier928-pro.json"):
            result = decide928(self.v, q, [passage], "Rome", self.fit, json.loads(Path(profile).read_text()))
            self.assertFalse(result["answer"])
            self.assertIn("yes/no question", result["reason"])
        self.v.relevance.assert_not_called()
        self.v.secondary.assert_not_called()

    def test_matching_alternative_forms_still_requires_the_right_entity(self):
        pairs = [
            ("Where did the Irish team play?", "Ireland", "Iceland"),
            ("Where did the Filipinos play?", "Philippines", "Portugal"),
            ("What occurred in the Second World War?", "World War II", "World War I"),
            ("What occurred in World War I?", "First World War", "Second World War")]
        for q, yes, no in pairs:
            self.assertFalse(pro_screen(q, yes), q)
            self.assertTrue(pro_screen(q, no), q)

    def test_pro_forms_do_not_replace_the_evidence(self):
        for q, text, wrong in [
            ("What did phase 2 cover?", "Phase II covered costs.", "Phase III covered costs."),
            ("Which 4 trials ended?", "Four trials ended in May.", "Five trials ended in May."),
            ("Who spoke in Feb 2020?", "He spoke in February 2020.", "He spoke in April 2020."),
            ("Where was Boleslaw born?", "Boles\u0142aw was born in Rome.", "Andrew was born in Rome.")]:
            self.assertFalse(pro_screen(q, text), q)
            self.assertTrue(pro_screen(q, wrong), q)
        self.assertTrue(pro_screen("Where was Maria born?", "Marian was born in Rome."))
        self.assertTrue(pro_screen("Where was Marian born?", "Maria was born in Rome."))
        self.assertTrue(pro_screen("Who spoke to Maria?", "John spoke to Marian."))
        self.assertTrue(pro_screen("What river is in Niger?", "This Nigerian river is wide."))
        self.assertFalse(pro_screen("What river is in Nigeria?", "This Nigerian river is wide."))
        self.assertTrue(pro_screen("What did phase II cover?", "Phase 3 covered 2 trials."))
        self.assertTrue(pro_screen("What caused the change?", "The study did not establish causality."))
        self.assertFalse(pro_screen("What did phase II cover?", "Phase 2 covered costs."))

    def test_supported_negation_and_passive(self):
        self.assertFalse(preflight("Who cannot participate?", "Visitors cannot participate."))
        self.assertFalse(preflight("Why has Alice praised Bob?", "Bob has been praised by Alice."))
        self.assertTrue(preflight("Why has Alice praised Bob?", "Alice has been praised by Bob."))
        self.assertTrue(preflight("Did Alice hire Bob in 2020?", "Alice hired Bob in 2018, Carol hired Dan in 2020."))

    def test_paired_premises(self):
        profiles = [json.loads(Path(p).read_text()) for p in ("answerability928-std.json", "verifier928-pro.json")]
        for i in range(200):
            y = 1800 + i
            cases = [
                ("Who was hired in @?", "Alice hired Bob in @.", "Alice hired Bob in #."),
                ("What weighed @ mg?", "The sample weighed @ mg.", "The sample weighed @ kg."),
                ("Why was Alpha larger than Beta?", "Alpha was larger than Beta.", "Alpha was not larger than Beta."),
                ("Where was Alice hired by Bob?", "Bob hired Alice.", "Alice hired Bob."),
                ("Why did Alice pay Bob?", "Alice paid Bob.", "Bob paid Alice."),
                ("Where did Alice hire Bob?", "Alice hired Bob.", "Alice did not hire Bob."),
                ("Why did Alice hire Bob in @?", "Alice hired Bob in @.", "Alice hired Bob in #, Carol arrived in @."),
                ("What caused the increase?", "Demand caused the increase.", "Demand was associated with the increase."),
                ("Did every site improve?", "Every site improved.", "Some sites improved."),
                ("Which study included adults?", "The study included adults.", "The study included children.")]
            for case in cases:
                q, yes, no = [s.replace("@", str(y)).replace("#", str(y+1)) for s in case]
                prefix = "" if "@" in case[0] else f"In {y}, "
                q = prefix + q
                for gate in profiles:
                    self.assertFalse(screen928(gate, q, prefix + yes), (q, yes))
                    self.assertTrue(screen928(gate, q, prefix + no), (q, no))
                    result = decide928(self.v, q, [prefix + no], "Alice", self.fit, gate)
                    self.assertFalse(result["answer"], (q, no))
        self.v.span.assert_not_called()

    def test_semantic_roles_keep_the_literal_but_change_the_relation(self):
        for q, span, supported, unsupported in [
            ("Where did Dana Lake work?", "Peru", "Dana Lake of Peru also worked in Peru.",
             "The building served as a library.Dana Lake of Peru addressed the audience."),
            ("Where did Dana Lake study?", "Chile", "Dana Lake studied in Chile.",
             "Dana Lake, born in Chile, moved abroad."),
            ("Who directed The Lantern?", "Dana Lake", "The Lantern was directed by Dana Lake.",
             "Guests included the subject of The Lantern Dana Lake, director Lee Smith."),
            ("Who had direct access?", "the archive", "The server and the archive had direct access.",
             "Researchers had direct access to the archive."),
            ("When was the Harbor Charter written?", "1991", "The Harbor Charter was drafted in 1991.",
             "The Harbor Charter was signed in 1991."),
            ("In what year was the Harbor Charter ratified?", "1991",
             "The Harbor Charter was signed and ratified in 1991.", "The Harbor Charter was published in 1991."),
            ("When was the mark last used?", "1904", "The mark was last used in 1904.",
             "The mark has been used since 1904."),
            ("How many left after the merger?", "120", "After the merger 120 left.",
             "Both before and after the merger, a total of 120 left."),
            ("What was not effective?", "the filter", "The team found the filter was not effective.",
             "The team found the filter was not always effective."),
            ("What site has the most variety?", "Hill Park", "Hill Park has the most variety.",
             "Hill Park is one of the more unusual sites with considerable variety.")]:
            with self.subTest(q=q):
                self.assertTrue(semantic_issue(q, unsupported, span, unsupported))
                self.assertFalse(semantic_issue(q, supported, span, supported))

    def test_separate_evidence_and_scope(self):
        q = "When was the charter written?"
        s = "The charter was signed in 1998."
        self.assertFalse(semantic_issue(q, s + " It was written in 1998.", "1998", s))
        s = "Both before and after the merger, 180 left, of whom 80 left after the merger."
        self.assertFalse(semantic_issue("How many left before and after the merger?", s, "180", s))
        self.assertFalse(semantic_issue("How many left after the merger?", s, "80", s))
        s = "Dana Lake was the subject of The Lantern and directed it."
        self.assertFalse(semantic_issue("Who directed The Lantern?", s, "Dana Lake", s))

    def test_unanimous_extraction_does_not_override_wrong_event(self):
        q = "When was the treaty written?"
        texts = ["The treaty was ratified in 2001.", "The treaty was drafted in 2001."]
        prediction = reader("2001")
        for path in ("answerability928-std.json", "verifier928-pro.json"):
            gate = json.loads(Path(path).read_text())
            self.v.relevance.return_value = 6
            self.v.span.side_effect = lambda *_: prediction
            self.v.secondary.return_value = prediction
            result = decide928(self.v, q, texts[:1], "2001", self.fit, gate, reader=prediction)
            self.assertEqual(result["category"], "Insufficient")
            self.assertIn("ratification", result["reason"])
            self.assertFalse(result["answer"])
            result = decide928(self.v, q, texts, "2001", self.fit, gate, ["a", "b"], ["x", "y"])
            self.assertEqual((result["answer"], result["index"], result["category"]), ("2001", 1, "Supported"))

    def test_three_way_group_uses_only_prior_false_accepts(self):
        prior = dict(missing="1", refused="0")
        prediction = reader("Rome")
        args = ("Where was the exhibition?", "The exhibition was in Rome.", "Rome", prediction)
        self.assertTrue(prior_agreement(prior, *args, prediction))
        for row in (dict(prior, missing="0"), dict(prior, refused="1")):
            self.assertFalse(prior_agreement(row, *args, prediction))
        for peer in (reader("Paris"), dict(prediction, margin=0)):
            self.assertFalse(prior_agreement(prior, *args, peer))

    def test_unrelated_year_does_not_supply_event(self):
        self.assertTrue(preflight("Who was hired in 2012?", "Bob was hired in 2010. Alice retired in 2012."))
        self.assertFalse(preflight("Who was hired in 2012?", "Bob was hired in 2010. Alice was hired in 2012."))

    def test_template_controls(self):
        for i in range(300):
            year = 1800 + i
            t = f"Alice hired Bob in {year}. The sample weighed {i+2} mg. The survey measured an association."
            for q in (f"Who was hired in {year+1}?", f"Who weighed {i+2} kg?",
                      f"Did every sample weigh {i+2} mg?", f"Who was not hired in {year}?",
                      f"Bob hired Alice in {year} for what role?"):
                self.assertFalse(self.decide(t, q=q)["answer"], q)
        self.v.span.assert_not_called()

    def test_correction_controls(self):
        for year in range(1800, 2550):
            a = f"Alice hired Bob in {year}. First account."
            b = f"Alice hired Bob in {year}. Second account."
            q = f"Bob hired Alice in {year}?"
            good = self.decide(a, b, q=q)
            self.assertEqual((good["category"], good["answer"]), ("Corrected", f"Alice hired Bob in {year}"))
            bad = self.decide(a, b.replace(str(year), str(year+1)), q=q)
            self.assertFalse(bad["answer"])
        self.v.span.assert_not_called()


@unittest.skipUnless(OFFLINE, "Needs staged offline verifier assets")
class Worker(unittest.TestCase):
    def test_live_semantic_pairs(self):
        cases = [
            ("When was the agreement written?", "2005", "Date supports signature",
             "The agreement was signed in 2005.", "The agreement was written in 2005."),
            ("Where did David Wilson work?", "Scotland", "Origin does not establish",
             "David Wilson of Scotland addressed the audience.", "David Wilson worked in Scotland.")]
        tasks = [dict(query=q, texts=[t], proposed=span, strict27=True)
                 for q, span, _, wrong, right in cases for t in (wrong, right)]
        for ed in ("std", "pro"):
            results = self.run_tasks(ed, tasks)
            for (_, span, reason, _, _), denied, accepted in zip(cases, results[::2], results[1::2], strict=True):
                self.assertEqual(denied["answer"], "")
                self.assertIn(reason, denied["reason"])
                self.assertEqual(accepted["answer"], span)

    def run_tasks(self, ed, tasks):
        folder = Path(".build/928") / ed
        run = subprocess.run([folder/"Piper/runtime/bin/python", "-IB", folder/"Verifier/verify.py"],
                             input="".join(json.dumps(t)+"\n" for t in tasks), capture_output=True,
                             text=True, check=True, timeout=90)
        return list(map(json.loads, run.stdout.splitlines()))

    def test_protocol(self):
        for ed in ("std", "pro"):
            place = dict(query="Where is the museum?", texts=["The museum is in London."])
            conflict = dict(query="Why was Alpha larger than Beta?", texts=["Beta was larger than Alpha."])
            reversed_event = dict(query="Bob hired Alice?", texts=["Alice hired Bob. A.", "Alice hired Bob. B."],
                                  books=["a", "b"], digests=["one", "two"])
            tasks = [place, dict(place, strict27=True), dict(conflict, strict27=True, screen=True),
                     dict(conflict, strict27=True), dict(reversed_event, strict27=True),
                     dict(place, strict27=True, digests=[]), place]
            old, new, screen, denied, fixed, error, again = self.run_tasks(ed, tasks)
            self.assertEqual(old["answer"], "London")
            self.assertEqual(old, again)
            self.assertEqual(new["answer"], "London")
            self.assertEqual("Pro verifier" in " ".join(new["audit"]), ed == "pro")
            self.assertEqual(screen, ["Opposite comparison"])
            self.assertEqual(denied["category"], "Contradicted")
            self.assertFalse(denied["answer"])
            self.assertEqual(fixed["category"], "Corrected")
            self.assertEqual(error["error"], "ValueError")


if __name__ == "__main__":
    unittest.main()
