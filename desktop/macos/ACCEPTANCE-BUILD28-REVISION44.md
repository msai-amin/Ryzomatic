# Apple-first build 28: M7, revision 44

**Hold.** Two prior results are newly available for review. No increase
in verified comparisons on fresh papers. Isolated local test candidate
only; not a release. No P1 changes, DMG refresh or push.

## What changed

- Trial entity resolution is scoped to one book, digest and page selection.
  It runs only after the earlier cohort and contextual matchers find no
  path. Scans, captions, tables, ambiguous anchors and unsupported source
  combinations cannot provide these links.
- Bind named trial arms to their explicit allocation and resolve unique
  abbreviations through cited definitions. Keep population wording,
  assignment order and result order separate. An endpoint in a list
  needs an explicit shared predicate. Average/mean is a review hint only.
- For responder contrasts, require complementary cutoffs with the same
  value and unit, the named response at end of treatment, both groups in
  the comparison and a literal expansion of the endpoint abbreviation.
  A scale name inside a purpose statement can identify the scale only.
  It cannot supply a result.
- For long regimens, match the complete schedules, including drug order,
  doses, numbers and durations. Require both labels on the same Methods
  page and an explicit comparison of that pair. No transfer of a third
  group's test or use of p-values to infer significance.
- These new context records are review only, with separate definition,
  group and result anchors. An individual name or quantity gap is not a
  vote. Reject other vetoes and require the joint literal excerpts to
  clear the original preflight within its existing length limit. Record
  the contextual screen separately from the raw passage rejection.
- A direct sentence with a preposed arm ("recall in A was significantly
  higher than in B") may enter the existing inference checks. Preserve
  exact endpoint, intervention, comparator, visit, unit and statistical
  qualification. Retain raw and resolved checks, explicit negative
  evidence, conflicting-result vetoes and terminal provider declines.
  Positive: entailment >= 0.90 and contradiction <= 0.10. Negative:
  contradiction >= 0.70 and entailment <= 0.30 with local negation.
  No changes to P1, the Python verifier, research models or thresholds.

## Fresh sample

[Evidence Inference](https://github.com/jayded/evidence-inference/tree/a661e8c14f973398380c8865cf2f27a535aaaf6d/annotations)
ev1 test excluding ev2 test and previously fetched papers. Hash order
SHA256("binding44:<stratum>:<PMCID>") selected ten per stratum before
runtime changes. First screen: technical forms in an intervention,
comparator or outcome. Second: explicit comparison phrases in a
rationale. Third: remaining valid prompts. These screens are not gold
entity annotations, and these are not population-prevalence estimates.

One source was empty in the pinned release (PMC2206488). No replacement.
After validity, agreement, overlap and unique reference checks, 28
papers remained, one question each. 25 had multiple valid annotations
and three had one. No overlap with earlier EI IDs or matches to the
first 60 normalized characters of the earlier CT inputs. Direction labels
(12 positive, eight negative, eight null) and reference offsets were
withheld from the inference runner. Repeated runs on this sample are not
new independent evaluations.

- Inputs: 17b36dcfdfc63386b7a099191c5476f47c7a1ae48f7a27743c3f7b36f68c05cb
- References: 85d450e3d7b265b9d4fee620cfd2d127647e041563644dafa312bce5671ed213

### Apple and verifier-only outcomes

| Stratum | Retrieved | Passed raw screen | Candidate on reference | Complete review | Verified |
| --- | ---: | ---: | ---: | ---: | ---: |
| Technical labels | 9/9 | 3 | 2 | 3 | 0 |
| Explicit comparisons | 10/10 | 5 | 2 | 5 | 0 |
| Remaining | 9/9 | 4 | 2 | 3 | 0 |
| Total | 28/28 | 12 | 6 | 11 | 0 |

Both modes and both revisions agree on these 28 papers. Seven reference papers were stopped by name
checks, seven by date/quantity/unit checks, one by both, and one by a
contradiction veto before trial screening. Of the 12 remaining, six
had no candidate on the reference and six had no complete binding.
Review is a separate outcome, not a verification step. No new context
record on this set. Zero verified comparisons fails acceptance;
precision is undefined.

Post-run inspection: PMC3295238 reports several different measurements
in one sentence, so a test on one cannot be assigned to another.
PMC3412848 uses short treatment labels and an endpoint initialism.
PMC3536709 includes two ordered values and a test but the order alone
is not an explicit direction. PMC5551214 was stopped as contradicted;
an interaction is not itself an isolated arm effect. These cases did
not change the runtime or gold. Future validation needs untouched
papers and role-level annotations as well as rationale spans.

## Earlier sample audit

Both modes recovered two review references on the earlier 31-paper scope set
(11/31 to 13/31). Raw screening stayed 12/31; two of the 15 name or
quantity rejections now have separately screened, complete source links.
Both remain abstentions. Anchors below are paragraph:UTF-16 offset,
not printed PDF page numbers.

| PMCID | Raw veto | Evidence anchors | What was recovered |
| --- | --- | --- | --- |
| 3329148 | Quantity | 2:789, 2:1002, 2:1937 | Full schedules for A and B, then their comparison. No test assigned from C. |
| 5934937 | Name | 42:294, 2:209, 98:172 | Complementary responder thresholds, exact scale expansion and the change from baseline. No between-group test inferred. |

These are development recoveries. Each result contains the independent
reference and the fields were checked against the cited text. The
original annotations do not independently certify the new field mappings.

## Controls

- Both verifier-only and Apple plus verifier passed 8/8 sourced answers
  and 8/8 required abstentions. End-to-end tests covered allocation,
  complementary populations and ordered schedules. Twelve unsafe
  substitutions, conflicting labels, missing source pages, unsupported
  direction, non-significance and a mismatched comparator were rejected.
- No changes in the 80-question, 451-context Apple replay. Archived
  attribution checked 3,355 passages in 232 papers. Neither replay is
  counted as fresh inference.
- Build 28 ARM64 Research Pro test candidate passed the native Writer
  suite, network-disabled WebKit, pinned model and offline asset checks,
  and strict ad-hoc signature verification. Not notarized.
  `.build/Apple-first/Revision-44/Ryzomatic Research Pro.app`.
- Across 246 earlier Apple full texts, complete review references rose
  from 84 to 86. Verified comparisons stayed at 2/246, both correct
  and anchored to the same sources. No prior decisions, references,
  links or structured records were lost. The earlier six reconstruction
  rationales, 22 field checks and both cohort audits passed. Six of the
  eight earlier sets still fail for zero verified comparisons.
- The 136 paired treatment questions retained provider decisions and
  six consistent Apple declines with no order disagreements. All 94
  Apple and 98 verifier-only records across both orders retained their
  fields and source positions. RCT-ART exact pairs remained 19/42 and
  12/25; CT raw pairs remained 5/36, 2/23, 3/10 Apple and 5/36, 2/23,
  4/10 verifier-only. CT literal source audits: 6/36, 5/23, 4/10 Apple
  and 7/36, 5/23, 5/10 verifier-only. Existing raw held RCT-ART span
  and CT pair mismatches still fail. No label changes or waivers.

## Reproduction

Use desktop/macos with the pinned inputs and offline test assets.
Revision 43 scope outputs are the previous release candidate's runs.
For ei-entities, revision43 denotes the unchanged baseline run on the
new papers before editing runtime code. The two scoring commands below
intentionally exit nonzero when no verified comparison was published.
Use new tags when repeating inference; archives are not overwritten.

```sh
PAPER_SET=ei-entities ruby Writer/ei-evidence.rb --files
PAPER_SET=ei-entities ruby Writer/ei-evidence.rb
PAPER_SET=ei-entities PAPER_RUN=revision44 bash Writer/compare.sh papers apple verifier
PAPER_SET=ei-entities PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision43-apple revision44-apple
PAPER_SET=ei-entities PRESERVE_EVIDENCE=1 ruby Writer/ei-evidence.rb revision43-verifier revision44-verifier
ruby Writer/order-audit.rb revision43 revision44
bash Writer/compare.sh verifier
bash Writer/compare.sh apple-strict
bash build.sh
bash Writer/test.sh
bash Writer/package-offline.sh Research-Pro --candidate
```

SHA-256:

- Verification.swift: c0877ca94b6d96e1c4b617a3e2498344ae5a42441e891e89ae77d292e17a3602
- Research.swift: f8b6daa334ddcb346299bcdc4d77561724357e921f67b9fd6f024e87f72ffdd9
- Academic.swift (unchanged): b63cb2c9c498dce15c4418d1f0c842134dc56b85cd92b362782880c937641c2d
- Writer/ei-evidence.rb: d940a7892025e612f15bbe645bd71614c618b5ece6f8fdd159edeb338e9a43cf
