import sys
import unittest
from pathlib import Path

sys.path.insert(0,str(Path(__file__).resolve().parent))
import disjoint933 as data
import document933 as trial


class Documents(unittest.TestCase):
    @unittest.skipUnless(Path(".build/926/data/dev-v2.0.json").exists(),"local review data")
    def test_blind_review(self):
        import blind933
        rows = blind933.worksheet()
        self.assertEqual(len(rows),4)
        for row in rows:
            self.assertEqual(set(row["source"]),{"question","title","passage"})
        with self.assertRaises(ValueError):
            blind933.check(rows)
        for row in rows:
            row.update(verdict="ambiguous",quote=row["source"]["passage"][:40],rationale="fixture")
        blind933.check(rows)
        rows[0]["quote"]="fabricated citation"
        with self.assertRaises(ValueError):
            blind933.check(rows)

    def test_sources(self):
        q = dict(id="one",question="What changed?",answers=["prices"],no_answer=False)
        p = dict(id="a",title="New Place",plot="New prices rose.",qa=[
            q,dict(q,id="two",question="What rose?"),
            dict(q,id="three",question="Where?",no_answer=True,answers=[])])
        docs = [p,dict(p,id="b",title="new_place"),dict(p,id="c",title="Other",plot=p["plot"].upper())]
        cases = list(data.select(docs,set(),set(),set()))
        self.assertEqual(len(cases),2)
        self.assertEqual(sum(bool(q["answers"]) for q,_,_ in cases),1)
        self.assertEqual(list(data.select(docs,{"new place","other"},set(),set())),[])
        self.assertEqual(list(data.select([p],set(),set(),{data.benchmark927.digest(b"new prices rose.")})),[])
        self.assertEqual(list(data.select([dict(p,plot="Z"*1801)],set(),set(),set())),[])
        self.assertEqual(list(data.select([p],set(),{"what changed","what rose","where"},set())),[])

    def test_location(self):
        q = "Which battle in Spain featured British troops?"
        text = "British troops fought in the first battle in Spain."
        a = dict(span="first battle",margin=6)
        self.assertNotEqual(trial.event_variant(q,text,a,a),q)
        for passage in [text.replace("fought","never fought"),text.replace("Spain","France")]:
            self.assertEqual(trial.event_variant(q,passage,a,a),q)
        self.assertEqual(trial.event_variant(q,text,a,dict(a,margin=-2)),q)
        self.assertEqual(trial.event_variant(q,text,a,dict(a,span="battle")),q)

    def test_forecast(self):
        a = dict(span="West",margin=2)
        b = dict(alternatives=["West"],margins=[4])
        self.assertGreater(trial.pool(.3,False,a,b),.3)
        self.assertEqual(trial.pool(.3,False,a,dict(b,margins=[-2])),.3)
        self.assertEqual(trial.pool(.95,False,a,b),.95)
        self.assertLess(trial.pool(.899,True,a,b),.9)


if __name__=="__main__":
    unittest.main()
