import sys
import unittest
from unittest.mock import Mock, patch
from pathlib import Path
import subprocess

sys.path.insert(0,str(Path(__file__).resolve().parent))
from evidence933 import premise, refine, classify, incomplete_number, insufficient, unsupported_role, report_features


class Strict30(unittest.TestCase):
    def test_label_recovery(self):
        from evidence933 import equivalent_question as retry
        q = "When was Pinevill built?"
        self.assertEqual(retry(q,"The town of Pineville was built in 1890."),
                         "When was Pineville built?")
        self.assertEqual(retry(q,"Pineville was built in 1890."),q)
        self.assertEqual(retry(q,"The city of Pineville and town of Pinevilla."),q)
        q = "Which ABC Class 2 standard applies?"
        self.assertEqual(retry(q,"ABC Class II standard"),q.replace("2","II"))
        self.assertEqual(retry(q,"ABC Class III standard"),q)
        self.assertEqual(retry(q,"ABC Class II guideline"),q)

    def test_evidence_strength(self):
        from evidence933 import scope_mismatch
        for q,weak,strong,span in [
            ("Where do most people work?", "Many work in town.", "Most work in town.", "town"),
            ("Which changes have the support of voters?", "Cuts must be supported by voters.",
             "Cuts are supported by voters.", "Cuts"),
            ("What did they introduce?", "They reinstated grants.", "They introduced grants.", "grants"),
            ("What debuted in 2001?", "They built Atlas in 2001.", "Atlas debuted in 2001.", "Atlas"),
            ("Which is the busiest rail station?", "West is the second busiest rail station.",
             "West is the busiest rail station.", "West"),
        ]:
            with self.subTest(q=q):
                self.assertTrue(scope_mismatch(q,weak,span,weak))
                self.assertFalse(scope_mismatch(q,strong,span,strong))

    def test_source_acronym(self):
        phrase = "rapid eye movement (REM)"
        pred = dict(span="REM", margin=9, alternatives=["REM",phrase],margins=[9,7])
        def answer(text,draft):
            return refine(Mock(),"What phase?",text,pred,{"REM":1,phrase:1},pred,draft)["span"]
        self.assertEqual(answer(phrase,phrase),phrase)
        self.assertEqual(answer("Only REM.",phrase),"REM")
        self.assertEqual(answer(phrase,"REM"),"REM")

    def test_corroborated_boundaries(self):
        from evidence933 import corroborated_phrase
        option = "identifies and repairs errors"
        self.assertTrue(corroborated_phrase("What do reviewers do?", "repairs errors",option,option))
        negative = "never identifies and repairs errors"
        self.assertFalse(corroborated_phrase("What do reviewers do?", "repairs errors",negative,negative))
        pred = dict(span="10-20",margin=8,alternatives=["10-20","about 10-20"],margins=[8,7])
        def answer(margin):
            return refine(Mock(),"How many?", "There were about 10-20 people.",pred,
                          {"10-20":1,"about 10-20":1},dict(span="about 10-20",margin=margin),
                          "10-20")["span"]
        self.assertEqual(answer(6),"about 10-20")
        self.assertEqual(answer(1),"10-20")

    def test_numeric_fragment(self):
        for value in ["3.14", "3,000", "13", "3rd"]:
            self.assertTrue(incomplete_number(value,"3"))
        self.assertFalse(incomplete_number("Trials: 3.","3"))

    def test_uncertain_relation(self):
        v = Mock()
        peer = dict(span="a station",margin=-2)
        args = "The report mentions Oslo.", "Oslo", peer, {"entailment":.1}
        self.assertTrue(insufficient(v,"Where was the trial run?",*args))
        self.assertTrue(insufficient(v,"What triggered the incident?",*args))
        self.assertFalse(insufficient(v,"What city was named?",*args))
        self.assertFalse(insufficient(v,"Where was the trial run?",*args[:-1],{"entailment":.9}))

    def test_direction(self):
        self.assertTrue(premise("When did Ada hire Bob before 1998?", "Ada hired Bob after 1998.", "Ada"))
        self.assertFalse(premise("What did Ada do after 1998?", "She studied before 1998, but then retired.", "retired"))
        self.assertTrue(premise("Which city is east of Lima?", "A is west of Lima.", "A"))

    def test_consensus(self):
        self.assertTrue(premise("When Alice replaced Ben?", "Ben replaced Alice in May.", "May"))
        self.assertTrue(premise("What benefit for patients?", "Benefits in mice only.", "Benefits"))
        self.assertTrue(premise("When did A-127 start?", "A-125 started in May.", "May"))

    def test_protect_answer(self):
        pred = dict(span="plan and combine the statistics", margin=3)
        self.assertIs(refine(Mock(),"What?",pred["span"],pred, {pred["span"]:1},None,pred["span"]), pred)

    def test_single_example(self):
        span = "solar and wind"
        reader = dict(span=span,margin=7,alternatives=[span,"solar"],margins=[7,6])
        peer = dict(span="solar",margin=8)
        def answer(q):
            return refine(Mock(),q,"The options are solar and wind.",reader,
                          {span:.7,"solar":.6},peer,"")["span"]
        self.assertEqual(answer("Name one type of power."),"solar")
        self.assertEqual(answer("Name both types of power."),span)

    def test_binding(self):
        self.assertTrue(premise("Which output does a 3-stage compressor produce?",
                                "The compressor is separate. A 3-stage filter produces air.","air"))
        self.assertFalse(premise("Which output does a 3-stage filter produce?",
                                 "A 3-stage filter produces air.","air"))
        self.assertTrue(premise("What is used to generate gas engines?",
                                "Coal provides gas that powers an engine.","Coal"))
        self.assertTrue(premise("Who manages South-North?", "Lee manages North-South.","Lee"))

    def test_agents_and_plans(self):
        q = "Who presented the paper?"
        self.assertTrue(unsupported_role(q,"Kim wrote an article, later presented to the panel.","","Kim"))
        self.assertFalse(unsupported_role(q,"Kim presented the paper to the panel.","","Kim"))
        self.assertTrue(unsupported_role("Who named the method?","Another employee named it.","","Another employee"))
        self.assertTrue(unsupported_role("When did they first arrive?","They planned to establish a post.","","1900"))
        self.assertTrue(unsupported_role("When did they first move there?",
                                         "They arranged with Lee-Jones to establish a post in 1900.","","1900"))
        self.assertFalse(unsupported_role("When did they first arrive?","They arrived and planned to establish a post.","","1900"))

    def test_location_and_intent(self):
        q = "Where was the fort built?"
        line = "They built Fort Hill near York."
        self.assertTrue(unsupported_role(q,line,line,"Fort Hill"))
        self.assertFalse(unsupported_role(q,line,line,"York"))
        line = "The team performed research for the institute."
        self.assertTrue(unsupported_role("What was the institute interested in?",line,line,"research"))
        self.assertFalse(unsupported_role("The project was intended to help which institute?",line,line,"institute"))

    def test_uncertain_causes(self):
        q = "What is affected by temperature?"
        self.assertTrue(unsupported_role(q,"The weight may vary.","","weight"))
        self.assertFalse(unsupported_role(q,"The weight may vary due to temperature.","","weight"))

    def test_screen_equivalents(self):
        from evidence933 import equivalent_question
        q = "Who was the 5th director?"
        self.assertEqual(equivalent_question(q,"The fifth director was Jo."),"Who was the fifth director?")
        self.assertEqual(equivalent_question(q,"The fifth paper cited a director."),q)
        self.assertEqual(equivalent_question("When in Sept. 1980?",""),"When in September 1980?")
        self.assertEqual(equivalent_question("Who led City Counil?","City Council"),"Who led City Council?")
        self.assertEqual(equivalent_question("Did John Smit publish it?","John Smith"),"Did John Smit publish it?")

    def test_duration_and_organization(self):
        from evidence933 import equivalent_question
        q = "Did it last 8 days?"
        self.assertEqual(equivalent_question(q,"It lasted eight days."),"Did it last eight days?")
        self.assertEqual(equivalent_question(q,"It lasted eight months."),q)
        q = "When did the Rivar League form?"
        self.assertIn("River League",equivalent_question(q,"River League"))
        self.assertEqual(equivalent_question(q,"River League and Rival League"),q)
        self.assertEqual(equivalent_question(q,"River College"),q)

    def test_separate_negation(self):
        from evidence933 import scoped_negation
        self.assertTrue(scoped_negation("Who was Jo's son?","Ben, Jo's son, did not attend.","Ben"))
        self.assertFalse(scoped_negation("Who was Jo's son?","Ben was not Jo's son.","Ben"))
        self.assertTrue(scoped_negation("What are sensors?",
                        "Sensors (devices without batteries) were installed.","devices without batteries"))
        self.assertFalse(scoped_negation("Who wrote the book?",
                         "This was not a book by Kim, which is relevant.","Kim"))

    def test_circa_and_wrong_year(self):
        from precision928 import admissible
        text = "In 1910, c. 500 people lived here, but in 1920 only 400."
        self.assertFalse(admissible("How many lived here in 1910?",text,"500",strict30=True))
        self.assertTrue(admissible("How many lived here in 1900?",text,"500",strict30=True))

    def test_place_and_loss(self):
        from evidence933 import scope_mismatch
        q = "In which country is Porto?"
        self.assertTrue(scope_mismatch(q,"Spain has cities.","Spain","Porto is busy. Spain has cities."))
        self.assertFalse(scope_mismatch(q,"Porto is in Portugal.","Portugal","Porto is in Portugal."))
        self.assertFalse(scope_mismatch("In which state is the largest chapter located?",
                         "The one in Ohio is largest.","Ohio","The one in Ohio is largest."))
        self.assertFalse(scope_mismatch("If a stone is dropped into water, what happens?",
                         "It sinks.","sinks","It sinks."))
        q = "If a block is lost, what happens?"
        self.assertTrue(scope_mismatch(q,"Blocks are assembled.","assembled","Blocks are assembled."))
        self.assertFalse(scope_mismatch(q,"A lost block is restored.","restored","A lost block is restored."))

    def test_single_item_and_possessive(self):
        for q,span,alt in [("Whose plan?","Kim","Kim's"),("Name one example.","salt, flour and oil","salt")]:
            pred = dict(span=span,margin=9.,alternatives=[span,alt],margins=[9.,7.])
            result = refine(Mock(),q,max(span,alt,key=len),pred,{span:.8,alt:.7},dict(span=alt,margin=8.),"")
            self.assertEqual(result["span"],alt)

    def test_list_and_title_variants(self):
        from evidence933 import equivalent_question
        q = "Which 3 major libraries are open?"
        self.assertIn("three",equivalent_question(q,"These are three of the major libraries."))
        self.assertEqual(equivalent_question(q,"Three of the museums are open."),q)
        self.assertIn("Lord Hale",equivalent_question("Who assisted Lor Hale?","Lord Hale arrived."))
        self.assertEqual(equivalent_question("Who assisted Lor Hale?","Lord Hall arrived."),"Who assisted Lor Hale?")

    def test_quantity_binding(self):
        from evidence933 import scope_mismatch
        q = "How many tonnes of pears did they ship?"
        self.assertTrue(scope_mismatch(q,"They shipped ten tonnes of apples.","ten",""))
        self.assertFalse(scope_mismatch(q,"They shipped ten tonnes of pears.","ten",""))
        self.assertFalse(scope_mismatch("How many tonnes of fine sand were delivered?",
                                       "They delivered ten tonnes of sand.","ten",""))
        self.assertTrue(scope_mismatch("Who was second in command?",
                                       "Kim was third in command.","Kim",""))

    def test_destination_binding(self):
        from evidence933 import scope_mismatch
        q = "Which town had a station on the coast?"
        weak = "The route reached Linden, and stations on the coast."
        strong = "Linden had a station on the coast, and stations on the coast closed early."
        self.assertTrue(scope_mismatch(q,weak,"Linden",weak))
        self.assertFalse(scope_mismatch(q,strong,"Linden",strong))

    def test_role_binding(self):
        from evidence933 import scope_mismatch
        self.assertTrue(scope_mismatch("What was Jo's role?",
                        "Jo's role in the lake project began in May.","lake project",""))
        self.assertFalse(scope_mismatch("What was Jo's role?",
                         "Jo directed the lake project.","directed",""))
        self.assertTrue(scope_mismatch("Where are the most houses?",
                        "Houses are near the port.","near the port","Houses are near the port."))

    def test_owner_and_pronoun(self):
        from evidence933 import scope_mismatch
        q = "Acme became what in 2011?"
        self.assertTrue(scope_mismatch(q,"Acme refers to its service as Stream.","Stream",""))
        self.assertFalse(scope_mismatch(q,"Acme became Stream in 2011.","Stream",""))
        q = "When was Alpha's protocol used?"
        line = "It was used in 1998."
        self.assertTrue(scope_mismatch(q,line,"1998","The Beta protocol is open. "+line))
        self.assertFalse(scope_mismatch(q,line,"1998","The Alpha protocol is open. "+line))

    def test_reliability_tiers(self):
        from reliability933 import adjust,metrics,offsets
        for delta in (-4.,4.):
            scores = [0.,.2,.8,.8999999999999999,.9,.92,1.]
            adjusted = [adjust(p,[delta,delta]) for p in scores]
            self.assertEqual(sorted(adjusted),adjusted)
            self.assertEqual([p>=.9 for p in scores],[p>=.9 for p in adjusted])
        with self.assertRaises(ValueError):
            adjust(float("nan"),[0.,0.])
        with self.assertRaises(ValueError):
            offsets([("a",.6,1)])
        rows = [("a",.6,0),("b",.95,1)]*5
        fit = offsets(rows)
        self.assertLess(fit[0],0)
        self.assertGreater(fit[1],0)
        self.assertLess(metrics(rows,fit)[1],metrics(rows)[1])

    def test_measurement_and_subject(self):
        from review933 import relation_issue as scope_mismatch
        cases = [
            ("On what is the council based?", "charter",
             "A document based on the charter, which establishes the council.",
             "The council is based on the charter."),
            ("What limits engine temperatures?", "coolant",
             "Efficiency is limited by the coolant.", "Temperature is limited by coolant."),
            ("How are messages routed?", "separately",
             "Packets are routed separately.", "Messages are routed separately."),
            ("Who sets the time limit?", "Board",
             "Board allocates time and sets the spending limit.", "Board sets the time limit."),
            ("Where was Lee originally from?", "Canadian",
             "Lee was a Canadian writer.", "Lee was from the Canadian Arctic."),
            ("What uses four expansion cylinders?", "A",
             "A uses four expansion stages; two cylinders may be used per stage.",
             "A uses four expansion cylinders.")
        ]
        for q,span,weak,strong in cases:
            with self.subTest(q=q):
                self.assertTrue(scope_mismatch(q,weak,span,weak))
                self.assertFalse(scope_mismatch(q,strong,span,strong))

    def test_framed_answers(self):
        from review933 import framed_answer
        q = "What does access require?"
        text = "Access requires a pass before entry."
        primary = dict(span=text[:-1])
        peer = dict(span="a pass",margin=4)
        self.assertEqual(framed_answer(q,text,primary,peer,"a pass before entry."),"a pass before entry")
        self.assertFalse(framed_answer(q,text,primary,peer,"a pass"))
        self.assertFalse(framed_answer(q,text,primary,dict(peer,margin=-1),"a pass before entry."))
        self.assertEqual(framed_answer("Why was it delayed?", "due to heavy rain",
                                       dict(span="due to heavy rain"),dict(span="rain",margin=5),""),
                         "heavy rain")

    def test_single_reader_reporting(self):
        from evidence933 import sentence_votes,confirmed_probability
        reader = Mock()
        reader.span.return_value = dict(span="Rome",margin=5.)
        reader.secondary.return_value = dict(span="Bari",margin=7.)
        self.assertEqual(sentence_votes(reader,"Where?","Rome or Bari","Rome"),(True,False))
        for ed,agrees in [("std",False),("std",True),("pro",True)]:
            self.assertEqual(confirmed_probability(.6,ed,agrees,primary_only=True),.6)
        self.assertLess(confirmed_probability(.89,"pro",False,primary_only=True),.9)
        self.assertEqual(confirmed_probability(.91,"pro",False,primary_only=True),.91)

    def test_route_and_contrast(self):
        from evidence933 import scope_mismatch
        route = "Via what route can data arrive?"
        compare = "How are signals handled differently?"
        weak = "When congested, signals may be delivered using an access scheme."
        explicit = "When congested, signals may be delivered via path B instead of path A."
        self.assertTrue(scope_mismatch(route,weak,"an access scheme",weak))
        self.assertTrue(scope_mismatch(compare,weak,"using an access scheme",weak))
        self.assertFalse(scope_mismatch(route,explicit,"path B",explicit))
        self.assertFalse(scope_mismatch(compare,explicit,"via path B instead of path A",explicit))

    def test_literal_source(self):
        from evidence933 import literal_boundary
        q = "From what does the mill get flour?"
        self.assertTrue(literal_boundary(q,"It uses power to produce flour from wheat.",
                                         "power","wheat","wheat",""))
        self.assertFalse(literal_boundary(q,"It uses power. Others produce flour from wheat.",
                                          "power","wheat","wheat",""))
        q = "Which ABC article discusses voting?"
        self.assertTrue(literal_boundary(q,"ABC article 7","7","ABC article 7","7","ABC article 7"))
        self.assertFalse(literal_boundary(q,"XYZ article 7","7","XYZ article 7","7","XYZ article 7"))

    def test_sentence_confirmation(self):
        from evidence933 import confirmed,confirmed_probability
        reader = Mock()
        reader.secondary.return_value = dict(span="Berlin",margin=4.)
        reader.span.return_value = dict(span="Paris",margin=6.)
        self.assertFalse(confirmed(reader,"Where?","Berlin or Paris","Paris"))
        reader.secondary.return_value = dict(span="Paris",margin=.5)
        self.assertFalse(confirmed(reader,"Where?","Paris","Paris"))
        reader.secondary.return_value = dict(span="Paris",margin=7.)
        self.assertTrue(confirmed(reader,"Where?","Paris","Paris"))
        self.assertFalse(confirmed(reader,"Where?","The","The"))
        for edition in ("std","pro"):
            for agreed in (True,False):
                self.assertEqual(confirmed_probability(.95,edition,agreed),.95)
                self.assertEqual(confirmed_probability(.9,edition,agreed),.9)
                self.assertLess(confirmed_probability(.89999,edition,agreed),.9)
                self.assertLess(confirmed_probability(.87,edition,agreed),
                                confirmed_probability(.89,edition,agreed))
                self.assertGreater(confirmed_probability(.5,edition,agreed),.5)

    def test_corroboration(self):
        from evidence933 import corroborated_phrase
        q = "Which branch made the ruling?"
        self.assertTrue(corroborated_phrase(q,"civil","civil branch","civil branch"))
        self.assertFalse(corroborated_phrase(q,"civil","civil branch","civil case"))
        self.assertFalse(corroborated_phrase(q,"civil","civil court","civil court"))

    def test_written_types(self):
        from evidence933 import written_quantity
        for q,span in [("How many visits?","eleven"),("How much more?","fifty percent"),
                       ("How many times?","twice")]:
            self.assertTrue(written_quantity(q,span))
        self.assertFalse(written_quantity("How many days?","twice"))
        self.assertFalse(written_quantity("What year?","fifty"))

    def test_qualified_boundary(self):
        from evidence933 import qualified_boundary
        reader = dict(margin=8.,alternatives=["1900","after 1900"],margins=[8.,7.])
        def expand(q,text):
            return qualified_boundary(q,text,"1900",reader,"")
        self.assertEqual(expand("When did it open?","It opened after 1900."),"after 1900")
        self.assertEqual(expand("When did it open?","In 1900 or after 1900."),"1900")
        self.assertEqual(expand("After which date?","It opened after 1900."),"1900")

    def test_attribution_scope(self):
        from evidence933 import scope_mismatch
        q = "Who designed the station?"
        self.assertTrue(scope_mismatch(q,"A station, and several houses designed by Jo.","Jo",""))
        self.assertFalse(scope_mismatch(q,"The station was designed by Jo.","Jo",""))
        q = "In ABC, what is transferred?"
        text = "Alpha (ABC) is a message protocol."
        self.assertTrue(scope_mismatch(q,"In the stream system, data is transferred.","data",text))
        self.assertFalse(scope_mismatch(q,"In the message system, data is transferred.","data",text))

    def test_mismatched_counts_and_order(self):
        from evidence933 import scope_mismatch
        for q,span,weak,strong in [
            ("How many books have sections?","two","Each book has two sections.","Two books have sections."),
            ("What percentage of local dairy farms are large?","40%",
             "40% of local dairy cattle are large.","40% of local dairy farms are large."),
            ("Costs rise after what?","fall","Costs first rise, then fall.","Costs rise after a fall.")]:
            self.assertTrue(scope_mismatch(q,weak,span,weak))
            self.assertFalse(scope_mismatch(q,strong,span,strong))

    def test_scope_and_qualified_controls(self):
        from evidence933 import ambiguous_scope
        cases = [
            ("What does the alloy have the most of by weight?",
             "Of the samples, this alloy contains the largest percentage of iron.",
             "Iron accounts for most of the alloy by weight.", "iron"),
            ("What is the decay formula?", "It falls exponentially as A/(b+c)t.",
             "It falls exponentially as A/(b+c)^t.", "A/(b+c)t"),
            ("Where are plates attached?", "A (upper plates) attached to rods, B (lower plates) fixed to rails.",
             "A (upper plates) attached to rods.", "rods"),
            ("Which plane do the waves overlap with?",
             "Waves overlap along one plane and perpendicular to another.",
             "Both waves overlap with the reference plane.", "reference plane"),
            ("Is the material typically rigid or flexible?",
             "It is more rigid than rubber.", "It is typically rigid.", "rigid")]
        for q,weak,strong,span in cases:
            with self.subTest(q=q):
                self.assertTrue(ambiguous_scope(q,weak,span))
                self.assertFalse(ambiguous_scope(q,strong,span.replace(")t",")^t")))

    def test_bootstrapped_article_precision(self):
        from calibrate_p0 import typical_precision
        articles = {i:[(.95,int(j<i)) for j in range(20)] for i in range(16,21)}
        estimate = typical_precision(articles)
        self.assertTrue(.89 < estimate < .91)
        articles[21] = [(.95,0)]
        self.assertEqual(estimate,typical_precision(articles))

    def test_article_precision_target(self):
        from calibrate_p0 import article_offsets
        from evidence933 import tier_probability
        from precision926 import predict
        data,pairs = [],[]
        for group,n,hits in [(0,100,92),(1,25,24),(2,10,10)]:
            data.append(dict(group=group))
            pairs.append((group,[0.],0))
            for i in range(n):
                data.append(dict(group=group))
                pairs.append((group,[3.],int(i<hits)))
        _,offset = article_offsets(data,pairs,[1.])
        self.assertAlmostEqual(tier_probability(predict([1.],[3.]),offset),.96,places=6)

    def test_tier_calibration(self):
        from evidence933 import tier_probability
        for offset in (-4.,0.,4.):
            prev = -1.
            for i in range(1001):
                p = i/1000
                actual = tier_probability(p,offset)
                self.assertEqual(actual>=.9,p>=.9)
                self.assertGreater(actual,prev)
                self.assertLessEqual(actual,1.)
                if not offset:
                    self.assertAlmostEqual(actual,p)
                prev = actual

    def test_reader_competition(self):
        from evidence933 import reader_signals
        primary = dict(span="The Moon",alternatives=["The Moon","Moon","Mars"],
                       margin=9.,margins=[9.,8.9,5.])
        peer = dict(span="Mars",alternatives=["Mars","Moon"],margin=4.,margins=[4.,2.])
        result = reader_signals(primary,peer,"Moon")
        self.assertFalse(result["peer"])
        self.assertEqual(result["competition"][:2],[.5,-.25])
        self.assertEqual(reader_signals(primary,peer,"Earth")["competition"][:2],[-1.,-1.])
        self.assertTrue(reader_signals(peer,primary,"Moon")["peer"])

    def test_reporting_inputs(self):
        row = dict(confidence=1.,generated=True,margin=4.,answerability=.8,
                   support=.2,opposition=.3,relevance=.4)
        before = row.copy()
        self.assertEqual(len(report_features(row,True,False)),10)
        self.assertEqual(row,before)

    def test_fold_robustness(self):
        from calibrate_p0 import robust_intercept
        def adjust(counts):
            samples = [(fold,[1.,0.],int(i < hits)) for fold,hits in enumerate(counts)
                       for i in range(20)]
            return robust_intercept([0.,1.],samples)

        self.assertEqual(adjust([10]*5),([0.,1.],"pooled"))
        self.assertEqual(adjust([1,9,10,11,19]),([0.,1.],"pooled"))
        weights,method = adjust([2,12,12,12,12])
        self.assertEqual(method,"median-fold")
        self.assertAlmostEqual(weights[0],.405465,places=5)
        self.assertEqual(weights[1],1.)

    def test_statistics(self):
        self.assertEqual(classify(Mock(),"Clinically significant effect","Statistically significant effect",{})["neutral"],1)

    @patch("evidence933.prior")
    def test_conjunction(self, prior):
        prior.side_effect = [dict(entailment=.91,neutral=.06,contradiction=.03),
                             dict(entailment=.02,neutral=.96,contradiction=.02)]
        self.assertEqual(classify(Mock(),"A rose sharply; B rose slowly","A rose sharply.",{})["neutral"],1)


if __name__ == "__main__":
    if "--probes" in sys.argv:
        sys.argv.remove("--probes")
        root = Path(".build/933")
        with (root/"probes.log").open("w") as log:
            for _ in range(3):
                subprocess.run([root/"probe",root/".build/927/PaperLibrary"],stdout=log,check=True)
    unittest.main()
