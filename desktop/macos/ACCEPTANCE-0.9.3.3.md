# Ryzomatic macOS 0.9.3.3 (25)

**Research test candidates only. Promotion blocked.** Ad-hoc signed, not
notarized. Strict Academic Mode 3.0 is an English-first preview, not the
default. Use a backup library and quit the other edition before switching.

## P1: PDF Studio document processing (in progress)

P1 development was authorized in parallel with the unresolved P0 replay
calibration issue. Earlier P1 holds below record the decision at each
checkpoint. The model and release gates remain closed. This is a source
change only: no new scientific model, confidence changes or DMG rebuild.

### Paired film confirmation

**Combined film check passed on this table; hold integration.**
[Reproduction](experiments/p1-ocr/README.md#paired-film-confirmation).
Settings were selected on known errors and screened against this same
table. This is not document-disjoint validation.

| Evidence | Values | Complete pairs |
| --- | ---: | ---: |
| Earlier fixed reads | 39/46 | 6/11 |
| New fixed reads alone | 45/46 | 10/11 |
| Combined, no losses | 46/46 | 11/11 |

Recovered zero-based slots 8, 19, 25, 26, 28, 40 and 46. Only slot 24
needed its earlier fixed verification. All 20 leaders retained. Two live
captures and replay gave identical review SHA256
0605318b17b924e581353fa8f7ed2ca73dd85d97c8886fe8f20431ea6caf874a.
Both Vision views and both mandatory views from a single Tesseract
profile must agree on the whole decimal. Per-word minimum remains 80;
extra views can veto but never fill a gap. No confident rival in the new
capture. Historical disagreements remain flagged, including slot 25.
The old restoration check still fails in isolation. No change to the
original low-resolution PDF (320/322 digits and 0/11 verified pairs).

234 experiment and 145 desktop tests passed. Both builds retained
173/173 PDFView anchors. Both rendering cohorts repeated with no scored
page losses. Raw numbered holdout detections varied from 4/5 to 5/5;
consensus retained 5/5 and development 11/11. Source replay retained 814
values, equation holdouts 10/57, reviewed borderless 111/111. Structure,
placement, primary optical and single-image punctuation gates still fail.
Keep this experiment out of runtime and packages.

### Restored film and separator review

**Hold integration.** [Reproduction](experiments/p1-ocr/README.md#restored-film-and-separator-review).
Development on known errors, not a new holdout. No production changes.

| Film evidence | Values | Pairs |
| --- | ---: | ---: |
| Prior fixed whole reads | 30/46 | 3/11 |
| Restored fixed views alone | 32/46 | 4/11 |
| Prior plus fixed restored views | 39/46 | 6/11 |
| Prior plus restored views with retries, diagnostic | 41/46 | 7/11 |

Both live captures reproduced the counts. Both restored Vision views
matched all values. Of six conflicts only slot 37 cleared both fixed
Tesseract views as well. Slots 8 and 28 needed retries; 19 has matching
original Tesseract reads but only one qualified restored read. Slot 25
has a new competing 2201.294 and 46 has no qualified Tesseract read.
Slots 26 and 40 also lack fixed confirmation. All prior intact cells
retained. Cross-scan consensus remains 322/322 digits; the primary-only
gate is unchanged at 0/11 verified pairs.

**Separator 193:** transcribe the visible mark as a point (2.852).
Keep the inferred grouped value 2,852 separate, never automatically parse
the literal as a decimal measurement. Both scans show a compact mark
without a descending tail. In the four right-hand blocks 39 of 106
other controls had concordant shape calls, all consistent with column
conventions; 67 abstained. This adjudicates appearance, not printer intent.

229 experiment and 145 desktop tests passed. Both scan suites repeated;
no scored page regressions. Both PDFView builds retained 173/173 anchors,
marker consensus 11/11 and 5/5, 814 source readings and 10/57 equation
holdouts. Earlier structure, placement, punctuation and optical gates
remain open blockers.

### Independent microfilm audit

**Hold integration.** [Reproduction](experiments/p1-ocr/README.md#independent-microfilm-audit).
Internet Archive SIM microfilm, reel IA1630027-03, scanned in Cebu at
400 ppi. These are separate physical images, not renders of the NIST
PDFs. The tables and disputes are known, not a fresh accuracy benchmark.

[January 1952, printed page 25](https://archive.org/details/sim_united-states-national-bureau-of-standards-journal_1952-01_48_1/page/n24/mode/1up):
microfilm-only consensus matched 46/46 values and 20/20 leaders across
11/11 pairs. Count each engine once; require at least one literal point
reading. Six zero-based slots have competing digit readings (8, 19, 25,
28, 37, 46). Only 30/46 values and pairs 1, 10 and 11 pass both intact
Vision and both Tesseract reads without digit conflict. Consensus does
not authorize indexing.

All four intact reads and both PP-OCR digit strings support 2199.046
and 2291.302. Cross-scan review changed only slots 18 and 34, reaching
322/322 digits. Primary alone remains 320/322, 9/11 digit-only pairs and
0/11 verified pairs. The reference joins only after draft generation.

[July 1949, printed page 39](https://archive.org/details/sim_united-states-national-bureau-of-standards-journal_1949-07_43_1/page/n42/mode/1up):
mark 183 extends two pixels below the leading numeral at all three
thresholds, supporting a comma in 3,165. Mark 193 has depths -1, 0, -1
pixels, supporting the earlier point-like reading despite the contextual
grouping 2,852. Do not silently normalize either. Of 30 other separators,
23 shape calls agreed with column labels, seven abstained. One film
frame is not proof of the original typesetter's intent.

223 OCR and 145 desktop tests passed. Both rendering cohorts repeated
without trace changes or scored page regressions. Both viewer builds
retained 173/173 anchors, marker consensus 11/11 and 5/5, source replay
814 correct readings, nine complete pairs and equation holdouts 10/57.
Placement, structure, single-image punctuation, primary optical and film
verification checks remain red. No production or packaging changes.

### Shared digits and external rendering

**Hold integration.** [Reproduction](experiments/p1-ocr/README.md#shared-digits-and-external-rendering).
This is development on known errors, not independent numerical validation.

| Pixel-only draft | Correct digits | Complete strings | Digit-only pairs |
| --- | ---: | ---: | ---: |
| Original | 313/322 | 37/46 | 4/11 |
| Shared convolution | 314/322 | 38/46 | 7/11 |
| Combined, twice | 320/322 | 44/46 | 9/11 |

Seven corrections, no lost original digits or previously correct challenge
strings. Pair 4 still reads 2199040 instead of 2199046; pair 6 reads
2291802 instead of 2291302. No separator assumed. All 11 placements and
assisted pairs retained. The intact optical gate still verifies 2/46
values and **0/11 pairs**. Neither embedded text nor the reference can
authorize an indexed cell.

Independent baseline measurement on the same JPEG, not a second physical
scan: 112/192 control shapes called, none conflicting, 80 withheld.
Mark 183 descends 5.6–8.3% of numeral height (inconclusive); 193 descends
0–2.8% (point-like, consistent with the five nearest shapes). Both
contextual groupings survive, but neither literal comma is confirmed.

Three new NIST documents, two launches each of debug and optimized:
identical trace and reopened text per page (451, 646 and 558 output
words). Repeatability only; no reference transcripts. MP 240 page 8
failed searchability in both builds with 0.13% dark pixels; reported
separately, replaced by page 9 for the three text-page comparisons.
The ten earlier pages retained 19/1,483 edits in all four runs with no
per-page regression.

217 experiment and 145 desktop tests passed. Both PDFView builds retained
173/173 anchors; marker consensus 11/11 and 5/5. Source replay retained
814 readings and nine complete pairs across the broader corpus. Reviewed
borderless placements 111/111, frozen 107/111. Equation holdouts 10/57.
Structure, placement (25/27 pairs), single-image punctuation and optical
gates still fail. No runtime model or package changes.

### Source grid, microprint and glyphs

**Scan gate passed on the development cohort; hold integration.**
[Reproduction](experiments/p1-ocr/README.md#source-grid-microprint-and-glyphs).

For the 300 dpi fixtures, round the target grid outward for reductions
and inward for enlargements. For at most ten recognized lines, retry
at double resolution. Retain the first pass unless line counts match
and corresponding boxes overlap. No page IDs or reference words enter
these decisions. The two flags are diagnostic only.

| Page | Previous reference | Inward | Candidate |
| --- | ---: | ---: | ---: |
| b013 | 5 | 7 | 5 |
| d011 | 2 | 0 | 0 |
| g006 | 3 | 2 | 2 |
| i012 | 3 | 4 | 3 |
| All ten / 1,483 words | 22 | 22 | 19 |

No page lost against either comparator. Two debug and two optimized
launches matched in angle, all three raster fingerprints, Vision
transcript, reopened words and edit counts on this machine. The
source-grid pass alone scored 20 but missed i012. Both 1.5x and 2x
scored 19 overall; only 2x met every page threshold. This is selection
on known pages, not evidence for other resolutions or unseen documents.

**Microprint.** Trained on 120,000 synthetic random seven-digit
strings at native pitch. Final synthetic exact 942/2,048 on separate
fonts. The pinned primary image yielded 313/322 individual digits,
37/46 strings and 4/11 complete digit pairs (2, 3, 9, 10). No reference,
neighbor, embedded text or draft input. The fixed-layout reader cannot
validate punctuation. No optical promotion: 2/46 verified values and
0/11 verified pairs. Assisted drafts remain 44/44 and 11/11.

**Native glyphs.** Compared the final block with 130 optically
corroborated samples from other blocks of the same original JPEG.
The test supported the other 30 marks with no swaps. Neither disputed
glyph met the criteria. The 8 x 10 mark in 3,165 had mixed neighbors
(best point .976 vs comma .968). The 6 x 8 mark in 2,852 had five point
neighbors (.981 vs .961), insufficient margin and conflicting intact
reads. Do not change either label or infer a literal point. Both
remain supported by context only (zero accepts on 192 mismatch controls).

**Retest.** 212 evaluator and 145 desktop tests passed. All 814
verified values and nine verified pairs retained. Prior five marks
recovered, all 127 integers withheld. Assisted synthetic 228/228,
zero negative accepts. Both viewer builds retained all 173 anchors
in three orders. LaTeX 84/527 and 10/57, borderless 107/111 frozen
and 111/111 reviewed. Placement 48/52 endpoints, 25/27 pairs and
22/26 unique references. Structure, single-image controls and optical
completion remain blocked. No P0 or 100-paper rerun.

### Fixed raster and independent ink trials

**Hold integration.** The fixed render is compiled only for diagnostic
builds. No app or package changes. [Reproduction](experiments/p1-ocr/README.md#fixed-render-and-ink-trials).

**Repeatability.** Explicit sRGB bitmap, white background, PDFKit
page draw, 2,400-pixel long edge and inward rounding. On this machine
all three debug and two optimized launches matched exactly on all ten
pages: raw, cleaned and deskewed pixels, angles, Vision transcripts,
reopened word hashes and counts. Not a cross-machine guarantee.

| Page | Previous 22-edit reference | Inward |
| --- | ---: | ---: |
| b013 | 5 | 7 |
| d011 | 2 | 0 |
| g006 | 3 | 2 |
| i012 | 3 | 4 |
| All (1,483 words) | 22 | 22 |

Other pages unchanged. The per-page gate fails despite the equal
total. Nearest rounding gave 24 edits, outward 23. Rejected other
pilots included a native-resolution run (34) and direct Core Graphics
draws with unsearchable pages. This is development on a known cohort.

**Image-only findings.** The primary bilevel image matches the 96 dpi
render after removing two top rows and a right column. Different
renderings do not supply new samples. Among the 44 withheld values,
none can satisfy the earlier whole-read prerequisite even before the
confirmation pass. Two new stroke profiles produced at least one
exact Vision read for 12/46 values and Tesseract for 2/46 (four
opportunities per engine, not comparable to single-view accuracy).
None met the joint threshold. No weaker rule or replacement of old
conflicts: 2/46 verified, 11/11 placed, 0/11 pixel-verified pairs.
Assisted review retained 44/44 and 11/11 pairs.

The separate original JPEG audit on all 32 marks in the last spectral
block confirmed 13/16 points and 12/16 commas, no swaps. Both disputed
commas remain unknown optically. Contextual support remains separate:
2/2 with zero accepts on 192 mismatch controls. All five earlier
recoveries and 127 withheld integer controls remain intact.

**Retest.** 209 evaluator and 145 desktop tests passed. All 814
values and nine verified pairs retained. Assisted synthetic controls
228/228 with no negative accepts. Both ordinary viewer builds retained
173/173 anchors across three orders, with PDF diagnostics. Consensus
markers 11/11 and 5/5. LaTeX 84/527 and 10/57, borderless 107/111
frozen and 111/111 reviewed. Placement, structure and single-image
controls remain incomplete. No P0 or full 100-paper rerun.

### Whole-cell witnesses and scan variability

**Hold integration.** Experimental only. No new indexed values or
production OCR changes. [Reproduction](experiments/p1-ocr/README.md#whole-cell-and-stage-checks).

**Table 24.** The distance-field trial interpolates the signed distance
to ink rather than raw brightness. It uses the same primary raster,
not the embedded text or drafts. Vision matched 7/46 numbers in at
least one view (previously 3); Tesseract matched none at the existing
floor (previously 1). Both found 42 candidate points using the same
geometry. Do not replace the previous path. No new approvals: 2/46
verified numbers and 0/11 verified pairs, 11/11 placed. Separate
document-assisted review remains 44/44 drafts and 11/11 pairs.

**Punctuation, development only.** Two intact views each from Vision
and Tesseract confirmed the three commas (93,000; 1,443; 1,542) and
two points (5990.6; 3.382). All 127 integer controls remained withheld.
The two dense-table marks still fail the optical rule. No prior
accepted mark was rewritten. These crops were explored during
development; this is not a new blind test.

**Separate contextual review.** In the [hydrocarbon table, p. 3](https://nvlpubs.nist.gov/nistpubs/jres/43/jresv43n1p37_A1b.pdf#page=3),
both 3,165 and 2,852 have a literal comma reading from Tesseract
and the independent whole-cell reader. Their paired wavelengths are
3.160 and 3.506 micrometres. Only the grouped readings fit the
reciprocal units at printed precision. No alternative left cell
passed among 192 attempted mismatches, including unreadable controls.
The page, columns and units are supplied. This does not verify
the marks in isolation or restore the lost comma in the frozen gate.

**Scan variability.** Repeated the ten hash-checked TIFF scans in
fresh processes. Initially six debug runs had 22 edits and two
optimized runs 24. The same rebuilt debug executable subsequently
produced both 24 and 22. In this comparison the first different
fingerprints were the PDFKit thumbnails of a006 and b013, before
cleanup or Vision. Only b013 changed transcript and reopened words
(7 to 5 edits); the angle was unchanged. In earlier runs f012 and
g006 also varied by one edit in opposite directions. This localizes
the first observed divergence, not its cause. Both totals remain
below the 10% threshold on 1,483 words. Stability remains open.

**Retest.** 206 evaluator and 145 desktop tests passed. Prior 814
values and nine verified pairs retained. Assisted synthetic check
228/228, zero negative accepts. Both viewer builds retained 173/173
anchors across three orders. Consensus markers 11/11 and 5/5.
LaTeX 84/527 and 10/57; borderless 107/111 frozen, 111/111 reviewed;
four context checks passed. Placement still 48/52 endpoints,
25/27 pairs and 22/26 unique references. Structure, single-image
controls, pixel-only verification and dense completion still fail.
No P0 or full 100-paper rerun.

### Pixel-only pairs and dense punctuation

**Hold integration.** Isolated test code only. No changes to app,
index, confidence, weights or installers.
[Reproduction](experiments/p1-ocr/README.md#pixel-only-and-dense-retry).

**Primary Table 24.** The separate bilevel pass reads no embedded
strings, archive or draft reports. A 96 dpi raster supplies 46 bodies
and 20 leaders. The new component test found 42 possible points.
Across two whole-cell views, Vision matched three numbers at least
once and Tesseract one at the existing confidence floor. No new
value met the full optical rule. All 11 pairs placed; 2/46 numbers
and 0/11 complete pairs verified. Assisted review remains 44/44
drafts and 11/11 pairs, strictly separate from optical support.

**Development.** The retry changes only unknown marks. On the six
affected papers, recovered 7/10 commas and 6/8 points. Final:
120/123 commas, 178/180 points and 126/126 integers withheld, no
swaps. The other five papers retained 296 commas, 211 points and
12 integer controls. The former holdouts are development data now.

**New dense scans.** Frozen rule, manually supplied bands and visual
labels. First numeric column pair in each of nine blocks on the
hydrocarbon page; both numeric columns on the cellulose page.

| Paper | Commas | Points | Swaps | Integers withheld |
| --- | ---: | ---: | ---: | ---: |
| [Hydrocarbons, p. 3](https://nvlpubs.nist.gov/nistpubs/jres/43/jresv43n1p37_A1b.pdf#page=3) | 95/97 | 97/97 | 0 | n/a |
| [Cellulose, p. 4](https://nvlpubs.nist.gov/nistpubs/jres/46/jresv46n1p38_A1b.pdf#page=4) | 17/17 | 18/18 | 0 | 1/1 |

The earlier conflict check withheld three correct marks on the first
page. The retry restored both points but not the comma in 3,165.
The comma in 2,852 also remains withheld. Aggregate counts alone hide
the lost comma. After the initial audit stopped on loss, the evaluation
harness recorded every transition before failing; no detector or label
changes. No claim of automatic table location or numeric transcription.

**Retest.** 201 evaluator and 145 desktop tests passed. All 814
verified values and nine previously verified pairs retained. Assisted
synthetic check 228/228, zero negative accepts; single-image variants
still fail. PDFView 173/173 anchors across three orders in both builds;
book scans 24/1,483 word edits (previous run 22). Consensus markers
11/11 and 5/5. LaTeX 84/527 and 10/57. Borderless 107/111 frozen and
111/111 reviewed. Four context checks passed. Placement incomplete:
48/52 endpoints, 25/27 pairs, 22/26 unique. No P0 or 100-paper rerun.

### Primary PDF registration and frozen scan checks

**Hold integration.** All three remaining drafts improved with the
primary PDF's own embedded text. No new value meets the pixel-only
verification rule. No runtime, indexing, model or packaging changes.
[Reproduction](experiments/p1-ocr/README.md#primary-registration-and-scan-confirmation).

| Table 24, p. 25 | Result |
| --- | ---: |
| Registered positions (46 numbers and 20 printed leaders) | 66/66 |
| Image-only drafts matching the reference | 41/44 |
| Document-assisted drafts matching the reference | 44/44 |
| Pairs complete in image-only / assisted review | 8/11 / 11/11 |
| Optically verified numbers / complete pairs | 2/46 / 0/11 |

The [primary PDF](https://nvlpubs.nist.gov/nistpubs/jres/048/1/V48.N01.A01.pdf#page=25)
contains a separate OCR layer. A second grid measured from a 96 dpi
bilevel render located all 11 pairs. Registration uses the same
horizontal correction within a column. Six brace-centered entries
would map closer to a printed leader than to the number. Allow the
larger baseline offset only if the mate is visibly a leader. Neither
the archived copy nor the answer key is used to read or place values.
All positions matched the frozen reference after assignment.

| Row | Bottle | Image draft | Document-assisted proposal |
| ---: | ---: | --- | --- |
| 7 | 3 | 2199.040 | 2199.046 |
| 12 | 6 | 2291.802 | 2291.302 |
| 21 | 25 | 2401.162 | 2401.163 |

The new intact optical pass used no text hints. Vision matched 4/46
values in at least one view, 2/46 in both. Tesseract matched none at
the existing confidence floor. These crops are another read of the
same source, not an independent acquisition. The provenance of the
embedded OCR is unknown. This assisted result on a known document
does not transfer to image-only PDFs or authorize indexing.

**Fresh physical scans.** Labels and regions were supplied visually,
not independently annotated by a second human. Results measure
punctuation, not digit accuracy or automatic table detection.

| First test of each frozen rule | Correct marks | Withheld | Swaps | Integers withheld |
| --- | ---: | ---: | ---: | ---: |
| [Hardness](https://nvlpubs.nist.gov/nistpubs/jres/5/jresv5n1p19_A2b.pdf#page=13) and [fatigue](https://nvlpubs.nist.gov/nistpubs/jres/37/jresv37n2p123_A1b.pdf#page=7), previous detector | 79/81 | 1 | 1 | 30/30 |
| [Wave numbers](https://nvlpubs.nist.gov/nistpubs/jres/44/jresv44n5p521_A1b.pdf#page=5), single-scale veto | 42/68 | 24 | 2 | 9/9 |
| [Methane](https://nvlpubs.nist.gov/nistpubs/jres/041/jresv41n6p615_a1b.pdf#page=4), final rule | 107/110 | 3 | 0 | 55/55 |
| [Alcohols](https://nvlpubs.nist.gov/nistpubs/jres/048/jresv48n4p281_A1b.pdf#page=3), final rule | 27/32 | 5 | 0 | 32/32 |
| [Iron, body text](https://nvlpubs.nist.gov/nistpubs/jres/16/jresv16n2p105_a1b.pdf#page=11), final rule | 12/12 | 0 | 0 | n/a |

**Development replay only.** Withhold a single-scale conflict or a
mark opposed by two strong whole reads. Do not invert a conflicting
mark. All three original swaps (93,000; 1,867; 2,667) are now withheld.
The two earlier faint commas were recovered. Across eight development
papers: 397/407 commas, 249/249 points, 51/51 integers withheld, no
swaps or lost correct marks. The final three unseen papers scored
146/154 marks, all 87 integers withheld, no swaps. Their commas are
in prose, so fresh dense-table comma validation remains open.

**Regression replay.** 196 evaluator and 145 desktop tests passed.
Retained 814 values across 1,406 slots and nine verified pairs;
assisted synthetic controls 228/228 with 0/3,072 negative accepts.
Both PDFView builds retained 173/173 anchors in all three orders.
Book scans: 22 edits in 1,483 words. Consensus markers 11/11 and
5/5. LaTeX 84/527 and 10/57. Borderless 107/111 frozen, 111/111
reviewed; four context checks passed. Placement still fails at 48/52
endpoints, 25/27 pairs and 22/26 unique references. Structure,
single-image controls, pixel verification and mark completion still
fail. No P0 or full 100-paper rerun.

### Independent OCR and faint punctuation

**Hold integration.** Two of the five errors improved in review only.
The new reader corroborated the archival print, not the degraded scan.
No runtime, indexing, confidence or package changes.
[Reproduction](experiments/p1-ocr/README.md#third-reader-checks).

| Table 24, page 25 | Previous | Current |
| --- | ---: | ---: |
| Correct drafts among withheld values | 39/44 | 41/44 |
| Complete pairs including drafts | 7/11 | 8/11 |
| Placed pairs | 11/11 | 11/11 |
| Verified primary values | 2/46 | 2/46 |
| Fully verified primary pairs | 0/11 | 0/11 |

**Primary scan.** All 39 earlier correct drafts survived. Two synthetic
print trials favored 2401.156 over 2401.166 (row 13, bottle 25).
Row 14, bottle 6 now shows a competing whole read of 2291.302 alongside
2291,802. The point and suffix have support, but Vision disagrees on
the prefix. These are development results on the known table. The
unprompted intact reader matched only 10/46 numbers in at least one
of three views and none across all three. Neither drafts nor archival
values count as primary evidence.

| Pair | Row | Bottle | Remaining draft | Reference (scoring only) |
| ---: | ---: | ---: | --- | --- |
| 4 | 7 | 3 | 2199.040 | 2199.046 |
| 6 | 12 | 6 | 2291.802 | 2291.302 |
| 11 | 21 | 25 | 2401.162 | 2401.163 |

**[Archival print](https://nvlpubs.nist.gov/nistpubs/jres/048/jresv48n1p1_A1b.pdf#page=25).**
A separate OCR engine matched all 46 numbers on both views. Together
with 20 printed leaders identified by geometry and no contrary digits,
that gives 66/66 positions and 11/11 complete archival pairs. The
earlier counter check still arbitrates the conflicting OCR at row 12.
This is an independent reader on the reference PDF, not a new physical
acquisition or independent human annotation.

**Punctuation.** The supplemental check resolved all five previously
withheld commas without changing the old detector: 152/152 commas,
139/139 points, all 12 integer controls withheld. No swaps. The
[fifth paper, table 3, p. 8](https://nvlpubs.nist.gov/nistpubs/jres/9/jresv9n4p509_A2b.pdf#page=8)
used separate, manually supplied columns. Only the first row below
is a holdout result. The follow-up used that page to improve baseline
estimation. Two commas still failed the two-view score floor of 0.95.

| New paper | Commas | Points | Withheld | Swaps |
| --- | ---: | ---: | ---: | ---: |
| Frozen punctuation rule | 100/144 | 58/72 | 58 | 0 |
| Dense-row follow-up (development) | 142/144 | 72/72 | 2 | 0 |

**Retest.** 185 evaluator and 145 desktop tests passed. All 814
correct values retained across 1,406 slots (487 physical, 281 faded,
46 pixelated), with all nine previously verified pairs. Assisted
synthetic controls: 228/228 retained, 0/3,072 negative accepts.
Single-image alternatives still fail. Both PDFView builds retained
173/173 anchors in each of three orders. Scans: 24/1,483 word edits.
Markers: 11/11 and 5/5 with consensus (base 4/11 and 5/5). LaTeX:
84/527 and 10/57, no losses. Borderless: 107/111 frozen, 111/111
reviewed; four context checks passed. Placement still fails at 48/52
endpoints, 25/27 pairs and 22/26 unique references. Structure, paired
verification and fresh punctuation remain incomplete. No P0 or full
100-paper rerun.

### Native-grid drafts and physical punctuation

**Hold integration.** Eight of the 13 incorrect review drafts improved.
No new primary reading met the unchanged optical threshold. No runtime,
index, confidence, packaging or model promotion changes.
[Reproduction](experiments/p1-ocr/README.md#native-grid-pair-review).

| Viscosity Table 24, page 25 | Previous | Current |
| --- | ---: | ---: |
| Correct drafts among withheld values | 31/44 | 39/44 |
| Complete pairs including drafts | 3/11 | 7/11 |
| Placed pairs | 11/11 | 11/11 |
| Verified values from the primary scan | 2/46 | 2/46 |
| Fully verified pairs | 0/11 | 0/11 |

Pairs 1, 2, 3, 5, 8, 9 and 10 match in draft. All 31 earlier
correct drafts were retained. These are development results on a
known table. The left group uses similar shapes from other pairs as
a ranking signal, not independent evidence. Fractions use the target
crop alone. The four readers are correlated. A separate intact pass
on 46 crops supplied no text hints. For the 44 withheld values both
Vision views matched the draft five times; both Tesseract views met
the optical confidence criterion and matched zero times. The
archival 44/44 check remains separate from all primary decisions.

| Row | Bottle | Remaining draft | Reference (scoring only) |
| ---: | ---: | --- | --- |
| 7 | 3 | 2199.040 | 2199.046 |
| 12 | 6 | 2291.802 | 2291.302 |
| 13 | 25 | 2401.166 | 2401.156 |
| 14 | 6 | 2291,802 | 2291.302 |
| 21 | 25 | 2401.162 | 2401.163 |

**Physical punctuation.** Four previously unused NIST articles, with
manually supplied table columns and row bands. Mark labels were
recorded from the rendered print, not independent human annotations.
The first three papers informed the projection rule. The fourth
was scored after the rule was frozen. This is single-scan punctuation
classification, not a trial of automatic table location, full numeric
accuracy or real scanner bursts. Different scales are not separate
acquisitions.

| Paper and PDF page | Points | Commas | Withheld integers |
| --- | ---: | ---: | ---: |
| [Aging, p. 6](https://nvlpubs.nist.gov/nistpubs/jres/38/jresv38n5p465_A1b.pdf#page=6) | n/a | 46/50 | n/a |
| [Infrared spectra, p. 5](https://nvlpubs.nist.gov/nistpubs/jres/14/jresv14n4p487_A1b.pdf#page=5) | 100/100 | n/a | n/a |
| [Corrosion, p. 14](https://nvlpubs.nist.gov/nistpubs/jres/041/jresv41n1p69_A1b.pdf#page=14) | 18/18 | 59/60 | 12/12 |
| [Wire ropes, p. 23 (holdout)](https://nvlpubs.nist.gov/nistpubs/jres/17/jresv17n3p401_A1b.pdf#page=23) | 21/21 | 42/42 | n/a |

The previous detector recognized 137 points and 66 commas. The new
one kept each of those and reached 139/139 points and 147/152 commas,
with zero swaps. Five tails disappeared at dark contrast. They remain
unknown, never positive decimals. Strict completion still fails.

**Regression checks.** 174 evaluator and 145 desktop tests passed.
All 814 verified values remain: 487/585 physical, 281/401 faded,
46/184 pixelated. All nine prior verified pairs remain. The assisted
synthetic check retained 228/228 with no negative accepts; single-image
comparators still fail. Both builds retained 173/173 anchors in each of
three orders despite a CoreGraphics diagnostic. Book scans: 24/1,483
word edits. Marker checks: 11/11 and 5/5 (base 4/11 and 4/5). LaTeX:
84/527 and 10/57. Borderless: 107/111 frozen, 111/111 reviewed.
All four context checks passed. Placement still fails at 48/52
endpoints, 25/27 pairs and 22/26 unique references. Structure,
physical punctuation and paired verification remain incomplete.
No P0 or full 100-paper rerun.

### Reference dispute, low-resolution punctuation and paired drafts

**Hold integration.** No runtime, indexing or package changes.
[Reproduction](experiments/p1-ocr/README.md#reference-dispute-and-rescan-controls).

**Archive only.** Table 24, row 12, bottle 6 reads **2291.302 mg**.
The competing 2291.802 OCR result remains recorded. The first fractional
digit has no enclosed paper region at three contrast cuts. Outside the
target pair, 12 examples of 3 and eight examples of 8 separated correctly
in 20/20 leave-pair-out tests with no reversed matches. The adjudicated
readings match 44/44 withheld labels. The archive is the label source,
not independent confirmation of the degraded scan. Both unmodified
whole-reading checks still fail.

**Punctuation.** The single-image geometry trial flagged the three
original DIN commas but lost 18 correct decimals on the earlier 14
sheets. Across 24 synthetic sheets (768 decimals, 3,072 negatives),
ten of the 25 accepted commas were byte-identical to a period sampled
at the same phase. The other false accept was a dropped minus on -1.28.

| Candidate | Exact decimals retained / 228 | Negative accepts / 3,072 |
| --- | ---: | ---: |
| Prior single raster | 228 | 26 |
| Dark-core geometry | 184 | 15 |
| Synthetic mark classifier | 224 | 24 |
| Earlier original-print tail veto | 228 | 1 |
| Nine grayscale exposures, veto only | 228 | 3 |
| Nine exposures, positive point required | 224 | 0 |
| Positive point or original-print recheck | 228 | 0 |

All three original errors showed tails on rescan. Seven of 254 proposed
readings needed the original print: four points, three tails. The last
method retained 121, 32, 37 and 38 correct readings on the four groups
of 14, 4, 3 and 3 sheets. The last group exposed the missing sign before
the dash check was added. These are development results after review,
not blind validation of the final detector or real scanner registration.
All three reduced-control commands still fail on unsafe or lossy methods.

**Primary scan.** Ranking native-grid proposals retained all 28 correct
figure drafts and improved to 31/44. Complete draft pairs improved
from 2 to 3 of 11. Split voting alone reached only 26/44 with seven
abstentions. Thirteen ranked readings are wrong, including the 8 on
row 12. No draft entered verification. Viscosity remains 2/46 verified
values, 11/11 pairs located, **0/11 verified**. All 1,406 positions
matched the source checkpoint, including 487/585 physical, 281/401
faded and 46/184 pixelated exact values. The nine previously verified
physical pairs remain intact.

**Retest.** 166 evaluator and 145 desktop tests passed. Both ordinary
PDFView builds retained 173/173 anchors in each opening order.
Standalone markers were 11/11 and 5/5 (base 4/11 and 4/5); book scans
were unchanged at 24/1,483 word edits. LaTeX remained 84/527 and 10/57.
Borderless cells remained 107/111 frozen and 111/111 reviewed; all four
context checks passed. Structure, placement (48/52 endpoints, 25/27
pairs, 22/26 unique references), reduced-only OCR and verified paired
transcription remain blocked. No P0 or full 100-paper rerun.

### Source reread and punctuation

**Hold integration.** One more real pair is complete with access to
the original PDF. All 11 missing real pairs are now on the degraded
viscosity scan. No reference-archive number was used to fill a primary
cell. The comma fix requires access to the original print. No runtime,
indexing, model promotion or package changes.
[Reproduction](experiments/p1-ocr/README.md#source-reread-and-punctuation).

| Block | Prior exact | Source reread | Complete pairs |
| --- | ---: | ---: | ---: |
| First seven physical pages | 304/401 | 304/401 | 0/11 |
| Copper | 22/22 | 22/22 | 3/3 |
| Bearing bronzes | 160/162 | 161/162 | 6/6 |
| **Nine physical pages** | **486/585** | **487/585** | **9/20** |
| Simulated fades | 281/401 | 281/401 | 0/11 |
| Pixelated copies | 46/184 | 46/184 | 0/9 |

**Primary scans.** A 7,800-pixel render of the same bronze PDF confirmed
10.5 at block row 7, column 6. Its crop registered at 0.973 correlation.
Both intact views from both engines read 10.5; the earlier 10,6 and its
reason remain in the record. The upright 5 matched specimens from three
other rows. The remaining bronze value is outside the scored pairs.
On viscosity, 35 of 44 withheld crops registered, 17 had clear points
and none met the complete verification rule. The original remains
2/46. Across 1,406 slots all 813 previously verified values retained
their boxes and literals. The only changed outcome was the correct
bronze recovery. No wrong or unscored values were accepted inside the
reviewed blocks.

**Eight reference disputes.** Visual inspection of the enlarged
archival print on page 25 agrees with the following values. This
review was not blind or by an independent human. Each had supporting
split, shape, punctuation, Vision and Tesseract evidence. Seven had
no contradictory reading in the two additional whole-cell views.

| Row | Bottle | Reading (mg) |
| ---: | ---: | ---: |
| 3 | 25 | 2401.135 |
| 7 | 6 | 2291.289 |
| 11 | 25 | 2401.151 |
| 12 | 6 | 2291.302 |
| 14 | 6 | 2291.302 |
| 15 | 25 | 2401.153 |
| 16 | 6 | 2291.301 |
| 20 | 6 | 2291.299 |

Row 12, bottle 6 has an open 3 rather than an 8. One Tesseract
view still reads 2291.802. Its strict automatic check remains blocked.
The reference-only paired sheet explicitly marks this discrepancy.
It contains all 46 printed values and 20 dash positions, not 11 new
primary-scan successes.

**Punctuation.** When pre-sampling ink is retained, a measured tail
rejected all three DIN Alternate Bold comma errors, retaining 94/94
previous exact readings (94/352 coverage; 0/1,408 negative accepts).
On three new seeds for DIN, Gill Sans and Times New Roman Italic the
same check rejected three further errors and retained 27/27 correct
readings (27/96 coverage; 0/384 negative accepts). These are synthetic
two-resolution tests. The original low-resolution-only suite still
fails. A byte-identical period/comma collision cannot be disambiguated
from the reduced raster alone.

**Retest.** 154 evaluator and 145 desktop tests passed. Both native
builds retained 173/173 offsets in all three opening orders, despite
a CoreGraphics diagnostic in debug. Standalone markers were 11/11
and 5/5; the native base alone returned 4/11 and 4/5. LaTeX remained
84/527 and 10/57, borderless cells 107/111 frozen and 111/111 reviewed,
and four context checks passed. Book scans returned 24/1,483 edits,
two more than last time and within the earlier range. Placement still
fails at 48/52 endpoints, 25/27 pairs and 22/26 unique references.
Strict structure, placement, reduced-only controls, reference recheck
and paired source reread still exit 1. No P0 or full 100-paper rerun.

### Degraded print and reference audit

**Hold integration.** The new verifier completed one of the 13
remaining real pairs. All 11 viscosity pairs and one bearing-bronze
pair are still incomplete. The reference audit below is separate from
source recognition. Nothing from the clearer PDF is used to train,
decode or index the primary scan. No application or DMG change.
[Reproduction](experiments/p1-ocr/README.md#degraded-print-and-reference-audit).

| Reviewed block | Previous exact | Now exact | Complete pairs |
| --- | ---: | ---: | ---: |
| Original three pages | 205/205 | 205/205 | n/a |
| Aluminum | 5/16 | 5/16 | n/a |
| Heat-resisting alloys | 50/58 | 50/58 | n/a |
| Viscosity | 2/46 | 2/46 | 0/11 |
| Nickel | 41/76 | 42/76 | n/a |
| Copper | 22/22 | 22/22 | 3/3 |
| Bearing bronzes | 156/162 | 160/162 | 5/6 |
| **Nine real pages** | **481/585** | **486/585** | **8/20** |
| Seven simulated fades | 281/401 | 281/401 | 0/11 |
| Two severely pixelated copies | 44/184 | 46/184 | 0/9 |

**Reference-only audit of the 44 withheld masses.** Two OCR engines
agreed on 36 complete numbers in the clearer archival print. Six had
competing readings and two lacked a confident whole-line witness.
Splitting at the measured point gave matching Vision digits and at
least one matching Tesseract group for each of those eight. An
additional shape check matched 44/44 frozen labels, using printed
examples from other weighing pairs only. The first unaligned attempt
confused the final 6 of 2199.046 with 0. One-pixel registration resolved
that error. This is a second machine reading of the same print used for
the labels, not a new independent source or a human review. Whole-line
disputes remain visible and the strict reference check fails.

**Primary evidence.** The coarse reader alone got only 15/44 exact
drafts on the original viscosity crops, versus 28/44 for the earlier
reader. It did not replace the earlier reader. None of the 44 could be
promoted. On pixelated bronze it proposed 81 exact and 20 wrong strings;
on pixelated copper, three exact and 17 wrong. Only two new pixelated
values passed, both on bronze. Four real recoveries involved isolated
orientation errors and one used an upright glyph witness. On bronze,
rows 10 and 11 now form a complete pair. Row 7, column 6 still has a
fused 10,6 versus 10.5 conflict; row 19, column 5 is also withheld.
Coordinates are one-based within the block. Across 1,406 slots the
806 previous exact readings and their boxes were unchanged. The only
outcome changes were seven newly correct values. No wrong or unscored
value was accepted in those blocks. Physical pages are development data.

**Typography hold.** The two prior suites went from 58 to 59/256
positives with zero accepts among 1,024 negatives. Three new fonts
gave 35/96 exact positives but **three false accepts in 384 negatives**,
all DIN Alternate Bold commas already accepted by the comparator.
The first retry added a fourth mistake. Requiring split-group agreement
for the coarse route removed that addition. Two of the initial four
comma scans were byte-identical to a period rendered at the same phase,
including one of the remaining three. None were removed from scoring.
The new seeds are now development controls, not a new blind estimate.

**Retest.** 147 evaluator and 145 desktop tests passed. Ordinary
PDFView retained 173/173 raw offsets across three orders on both builds
(a CoreGraphics diagnostic on optimized direct open did not affect
selections). Standalone markers were 11/11 and 5/5, LaTeX 84/527 and
10/57, borderless cells 107/111 frozen and 111/111 reviewed. All four
context checks passed. Ten book scans returned 22/1,483 word edits,
within the observed 22-24 range. Strict placement remains 48/52
endpoints, 25/27 pairs and 22/26 unique references. Structure,
placement, whole-cell, reference-only, coarse and expanded typography
checks still exit 1. No P0, release or full 100-paper rerun.

### Text figures and whole-cell evidence

**Hold integration.** Copper is complete, but none of the remaining
44 bottle masses in the viscosity table passed independent verification.
No change to the app, indexing, P0 models or DMGs. The physical documents
are development controls. The new holdout consists of synthetic strings,
not newly annotated scans.
[Reproduction](experiments/p1-ocr/README.md#text-figures-and-whole-cell-evidence).

| Reviewed block | Previous exact | Now exact | Complete pairs |
| --- | ---: | ---: | ---: |
| Original three pages | 205/205 | 205/205 | n/a |
| Aluminum | 5/16 | 5/16 | n/a |
| Heat-resisting alloys | 50/58 | 50/58 | n/a |
| Viscosity | 2/46 | 2/46 | 0/11 |
| Nickel | 41/76 | 41/76 | n/a |
| Copper | 20/22 | 22/22 | 3/3 |
| Bearing bronzes | 150/162 | 156/162 | 4/6 |
| **Nine real pages** | **473/585** | **481/585** | **7/20** |
| Seven simulated fades | 271/401 | 281/401 | 0/11 |
| Two severely pixelated copies | 28/184 | 44/184 | 0/9 |

**Retention.** Across 1,406 slots including blanks and unscored
positions, all 772 previous exact readings retained their literal and
box. The only changed outcomes were 34 additional correct readings.
No wrong or unsupported values were accepted in the reviewed regions.
This does not cover the rest of each page. All 20 real and nine
pixelated pairs were located. The pixelated gains were all on bronze;
pixelated copper remains 0/22. Placement is not transcription.

**Viscosity.** On the 44 withheld positions, the earlier line reader
was exact on 17, wrong on 24 and silent on three. The new one was
exact on 28 and wrong on 16. Requiring agreement with both views of
each digit group gave 17 exact drafts and one error, versus six exact
and two errors previously. Both models misread 2199.046 as 2199.040.
None of these drafts count as verified. Across both attempts, 25
positions lacked confident line/group agreement, 16 had conflicting
readings, two had an uncertain punctuation baseline and one lacked
whole-cell confirmation. A separate, reference-free transcription
sheet contains all 44 original crops in shuffled order. No independent
human adjudication is claimed. The clearer reference PDF was not an
input to any reader.

**Typography.** In the two existing seeds Athelas rose from 0 to 7/64
and Cochin from 10 to 14/64. A low-resolution Athelas comma fooled
both optical engines. Measuring the mark relative to the digit ink
withheld that case. On four new seeds (32 positives each), Athelas
improved 3 to 9, Cochin 5 to 6, Rockwell 6 to 8 and Verdana 11 to 14:
25 to 37/128 overall. Both suites passed the nonzero-per-seed gate.
No wrong positives or accepted non-targets across 1,024 negative
controls, including five erased signs. Synthetic coverage remains low.

**Retest.** 138 evaluator and 145 desktop tests passed. Two PDFView
builds retained 173/173 raw offsets in each of three orders. Standalone
markers were 11/11 and 5/5, LaTeX 84/527 and 10/57, and borderless
cells 107/111 frozen and 111/111 reviewed. All four context checks
passed. Placement remains 48/52 endpoints, 25/27 pairs and 22/26
unique references. Two native runs and one optimized run on ten book
scans each produced 24/1,483 word edits, two above the last checkpoint
but seen in earlier runs. No native code changed. Strict structure,
placement, numeric, restoration, paired, digit and whole-cell checks
still exit 1. No P0 or full 100-paper rerun.

### Digit verification and paired transcription

**Hold integration.** Two of 46 viscosity measurements passed the
optical checks. All 11 pairs were located but none was transcribed
completely. The old paired and pixelated pages are now development
controls. No new blind physical-document score is claimed. The two
experimental readers and their weights are not in the app or DMGs.
[Reproduction](experiments/p1-ocr/README.md#digit-verification-and-paired-transcription).

| Reviewed block | Previous exact | Now exact | Fully transcribed pairs |
| --- | ---: | ---: | ---: |
| Original three pages | 205/205 | 205/205 | n/a |
| Aluminum | 5/16 | 5/16 | n/a |
| Heat-resisting alloys | 50/58 | 50/58 | n/a |
| Viscosity | 0/46 | 2/46 | 0/11 |
| Nickel | 40/76 | 41/76 | n/a |
| Copper | 4/22 | 20/22 | 1/3 |
| Bearing bronzes | 150/162 | 150/162 | 3/6 |
| **Nine real pages** | **454/585** | **473/585** | **4/20** |
| Faded copies of first seven | 267/401 | 271/401 | 0/11 |
| Pixelated copies of last two | 1/184 | 28/184 | 0/9 |

**Viscosity audit.** The original low-resolution image, not the
clearer reference edition, supplied all OCR evidence. In Table 24
the first line reader proposed 43 values (19 exact, 24 wrong).
The whole-line and split-group checks together left ten proposals,
including two wrong ones. Model agreement alone is unsafe. The
independent checks retained 2199.037 at row 1, column 1 and 2401.147
at row 5, column 3. Of 44 withheld values, 33 had conflicting or
weak probe readings, three lacked a stable point, four had original
punctuation or numeric conflicts and four lacked unambiguous optical
confirmation. The audit file records all 46 decisions. The two
verified values are bottle masses, not measured viscosity.

**Placement and evidence.** Tracking local rules resolved the missing
copper position and recovered clipped digits. Actual and pixelated
copper/bronze blocks each had 184/184 regions and 9/9 placed pairs,
up from 183 and 18 regions respectively. All 28 verified pixelated
values were on bronze. Regional counts are not transcriptions.
No prior exact value was lost and no incorrect, uncertain or dash
position was accepted within the reviewed blocks. This says nothing
about unreviewed regions. Both models use synthetic labels only, but
share rendering assumptions and can make the same mistake.

**Negative controls.** The initial New York fixture was invalid: its
sign glyphs were empty and 16 nominally signed samples were accepted.
The replacement checks glyph availability and identifies signs lost in
resampling. Two Cochin commas were then initially mistaken for periods.
Rejecting a tail below both digit baselines at two contrast cuts fixed
both without losing document gains. Final two-seed results: 4/32 then
6/32 exact Cochin decimals, 0/32 then 0/32 Athelas decimals; zero false
accepts across 512 non-targets including three erased signs. Athelas
still fails the nonzero coverage gate. These are not physical scans.

**Regression checks.** 129 evaluator and 145 desktop tests passed.
Ordinary PDFView retained 173/173 raw offsets in three opening orders
on both builds. Standalone markers were 11/11 and 5/5, exact LaTeX
84/527 and 10/57, borderless cells 107/111 frozen and 111/111 reviewed,
and book scans 22/1,483 word edits. All four contextual checks passed.
Placement remains 48/52 endpoints, 25/27 pairs and 22/26 unique references.
Strict structure, placement, numeric, restoration, paired, digit and
type-control checks still exit 1. No P0 or full 100-paper rerun.

### Paired rows and pixelated digits

**Hold integration.** The new detector located all 11 viscosity pairs,
but neither engine combination verified a complete value there. On the
two new papers the candidate matched the previous exact score, with no
demonstrated gain on unseen documents. No shipping code, indexing,
model, P0 or packaging change.
[Reproduction](experiments/p1-ocr/README.md#paired-rows-and-pixelated-digits).

| Real scans | Number regions | Previous exact | Current exact | Pairs located / exact / total |
| --- | ---: | ---: | ---: | ---: |
| Original three controls | 205/205 | 205 | 205 | n/a |
| Aluminum | 16/16 scorable | 3 | 5 | n/a |
| Heat-resisting alloys | 58/58 | 50 | 50 | n/a |
| Viscosity | 46/46 | 0 | 0 | 11 / 0 / 11 |
| Nickel | 76/76 | 39 | 40 | n/a |
| [Copper, p. 2](https://nvlpubs.nist.gov/nistpubs/jres/39/jresv39n5p419_A1b.pdf#page=2) (new) | 21/22 | 4 | 4 | 2 / 0 / 3 |
| [Bearing bronzes, p. 5](https://nvlpubs.nist.gov/nistpubs/jres/12/jresv12n3p391_A2b.pdf#page=5) (new) | 162/162 | 150 | 150 | 6 / 3 / 6 |

**Controls.** Viscosity previously had zero located values. The
fallback recovered the 22 lines, leaving all 20 dash positions empty,
on both the scan and its faded copy. It requires sustained brace ink,
repeated spacing and evidence for each sparse row. Placement is not
transcription. A separate digit-spacing retry recovered aluminum 24.4
and 23.4 (row 9 column 3 and row 10 column 2), and nickel 14.5 (row 6
column 5). There were no lost exact values, no supported numbers on
dashes or uncertain positions, and no wrong supported values inside
the reviewed blocks. The 18 uncertain aluminum labels and one spurious
dash region are unchanged. Faded controls retained 202/205 on the first
three pages, 0/16 aluminum, 36/58 alloys and 0/46 viscosity; nickel
improved from 28/76 to 29/76.

**New documents.** The two additional NIST papers are distinct works
with visual transcriptions frozen before inference, not second-human
labels. No page cuts or reference strings entered recognition. The
184 values include 154 exact and 30 missing; all 28 dashes stayed
empty. The missed copper region was 17.5. Pair placement requires every
number region and empty position in two consecutive rows with consistent
grid offsets. It does not establish that the system read the parent
sample label. The new pages used the original grids, so they do not
independently validate the narrow brace fallback. A final extra veto
for contradictory first-pass digit groups changed no replay outcome.

**Severe degradation.** Reducing each new page to 40% linear size,
binarizing and enlarging to the original dimensions left only 18/184
regions and 1/184 verified values, unchanged versus the previous
method. These are paired stress tests, not additional papers. Recovering
the grid at low resolution and verifying ambiguous digits on separate
brace-grouped scans remain open.

**Regression checks.** 120 evaluator and 145 desktop tests passed.
Both ordinary PDFView builds retained 173/173 raw anchors in each
opening order. Standalone markers 11/11 and 5/5, exact LaTeX 84/527
and 10/57, borderless cells 107/111 frozen and 111/111 reviewed,
placement 48/52 endpoints, 25/27 pairs and 22/26 unique references,
four context checks and ten book scans (24/1,483 word edits) were
unchanged. Strict structure, placement, numeric, restoration and paired
gates still exit 1. No P0 or full 100-paper rerun.

### Low-resolution decimals and scan restoration

**Hold integration.** Three additional exact readings on the coarse
aluminum scan and one on a fresh document. The recognizer still missed
91/180 values on the three new papers, including an entire table.
No app, index, P0, model or packaging change.
[Reproduction](experiments/p1-ocr/README.md#low-resolution-decimals-and-scan-restoration).

| Physical page | Before | With retry | Simulated fade with retry |
| --- | ---: | ---: | ---: |
| Original three development pages | 205/205 | 205/205 | 202/205 |
| Aluminum, now development | 0/16 | 3/16 | 0/16 |
| [Heat-resisting alloys, p. 13](https://nvlpubs.nist.gov/nistpubs/jres/7/jresv7n6p1031_A2b.pdf#page=13) | 49/58 | 50/58 | 36/58 |
| [Viscosity, p. 25](https://nvlpubs.nist.gov/nistpubs/jres/048/1/V48.N01.A01.pdf#page=25) | 0/46 | 0/46 | 0/46 |
| [Nickel alloys, p. 2](https://nvlpubs.nist.gov/nistpubs/jres/58/jresv58n2p89_A1b.pdf#page=2) | 39/76 | 39/76 | 28/76 |
| **New documents only** | **88/180** | **89/180** | **64/180** |

**Evidence.** On the aluminum block the recovered positions are row 8,
columns 3 and 5 (24.4 and 25.4), and row 9, column 5 (25.4). A match
requires a stable original mark in two contrast cuts, two restored
full readings and independent Tesseract confirmation of both digit
groups. No number was accepted on any of the 18 uncertain aluminum
positions or on a dash. One dash still has a spurious region. No
previously correct position was lost, and no supported value was wrong
inside the reviewed blocks. This says nothing about unreviewed cells.

**Document split.** The last three papers are separate works, not
different pages of a training document. Visual references were frozen
before inference. For viscosity the
[clearer archival copy](https://nvlpubs.nist.gov/nistpubs/jres/048/jresv48n1p1_A1b.pdf#page=25)
was used to read the reference only. It counts as the same work. These
are visual transcriptions, not independent second-human annotations.
The first two new papers scored 50/104 on first exposure and again
after tightening the veto on conflicting original text. Nickel was
held back until that change. All 45 new dash positions stayed empty.
This is a small, single-archive test, not cross-archive validation.

**Restoration limits.** The last column uses the same pages with
simulated uneven illumination, reduced contrast and blur. The baseline
had zero exact hits on these variants. A page without a detected grid
can retry after background correction. This does not repair an
incomplete grid. On the real viscosity scan, the rules were visible
but braces joined paired rows in the first column and many second
rows contained just one number. No three-column grid survived.
The next priority is to reconstruct paired rows with explicit holes
and revalidate on another unseen paper, without supplying cell cuts.

**Retest.** 113 evaluator and 145 desktop tests passed. Both ordinary
PDFView builds matched 173/173 raw offsets in all three orders. Retained
11/11 and 5/5 standalone markers, 84/527 and 10/57 exact LaTeX, 161/293
neighbor references, 107/111 frozen and 111/111 reviewed borderless
cells, and 24/1,483 word edits on ten book scans. All four contextual
checks passed, but original placement is still 48/52 endpoints, 25/27
pairs and 22/26 unique references. Strict placement, structure,
baseline numeric and restoration gates still exit 1. Offline replay
reproduced the restoration results. No full 100-paper or P0 rerun.

### Scientific grids and reference context

**Hold integration.** The automatic numeric-block candidate recovered
every reviewed development position, but the frozen low-resolution
validation returned **no verified numbers**. This is a raster-only
experiment, not a replacement for the general table extractor. No
production indexing, UI, model, P0, reference-label or packaging change.
[Reproduction](experiments/p1-ocr/README.md#scientific-grids-and-reference-context).

**Automatic numeric blocks.** The recognizer gets full page images, not
cell rectangles, row counts, known values or text from the PDF.
It measures repeated rules, aligns local baselines, preserves holes
and checks the decimal mark before asking Tesseract for independent
digit readings. No implied leading zeros. The scorer requires each
reviewed rectangle of values to occupy consecutive rows and columns
in a single predicted grid. A matching string elsewhere cannot count.

| Page | Previous or first result | Current exact | Status |
| --- | ---: | ---: | --- |
| Thermal expansion, p. 4 | 0/54 | 54/54 | Development |
| Heat of vaporization, p. 60 | 6/42 | 42/42 | Development |
| [Iron and steel, p. 7](https://nvlpubs.nist.gov/nistpubs/jres/12/jresv12n4p441_A2b.pdf#page=7) | 0/109 | 109/109 | Development retest |
| [Aluminum, p. 2](https://nvlpubs.nist.gov/nistpubs/jres/048/3/V48.N03.A08.pdf#page=2) | 0/16 | 0/16 | Blind failure |

On the original 96 positions this preserves all six prior hits, fixes
the wrong value and fills all 89 missing slots. On the third paper,
aligned digit strokes initially looked like rules: zero blocks. Testing
the unclosed raster, then addressing joined rows, isolated specks and
leading punctuation, recovered 109/109 and left the dash empty. The
**205/205** aggregate is therefore development evidence only, not an
estimate of general accuracy. Other predicted cells are unscored.
Row labels and header semantics are outside this numeric check.

The fourth paper was scored separately after freezing recognition.
The visual reference covers all 60 slots in group A: 34 printed numbers
(16 transcribed, 18 too coarse to label confidently) and 26 dashes.
All 34 printed regions were located with one consistent grid offset.
One dash also produced a region, but no accepted number. All 16
scorable numbers were withheld. This fails the automatic coverage
requirement; the absence of accepted errors is not a precision gain.
The new labels are visual transcriptions, not second-human annotation.

**Four held references.** The original 22/26 single-location decisions
are unchanged. A separate [context review](experiments/p1-ocr/reference-context.json)
adds one fully headed pair, one component-level interpretation and two
explicit disambiguation requirements:

- The missing period headings for the nine-month reported EPS pair
  are FY11 and FY10, respectively. [Wiley's filing, Exhibit 99.1](https://www.sec.gov/Archives/edgar/data/107140/000010714011000006/fy11q38k.htm)
  corroborates the ordering; the reviewed snapshot requires the adjacent
  quarter, both amounts and both rates of change to match. The headings
  are not on the supplied PDF page. Cite the filing for those headings.
- The two stacked cells have two fields each: entry 4 has 72 and 9:1;
  entry 5 has 93 and 8:1. Each part retained its individual OCR source
  span and was reread on both renders. The pair 9:1 / 93 is not two
  complete adjacent cell literals.
- The 6.3 over 6.1 pair occurs in columns 2 and 3. Both are supported.
  Require a column; no first-match selection.
- The $150 over $200 pair occurs at NEWC/NEWD and BLDB/BLDC. Require
  a fee code or distinguishing column context. No default location.

**Regression checks.** 106 evaluator and 145 desktop tests passed.
Both ordinary PDFView preflight binaries matched all 173 raw keys in
all three fresh traversal orders, without adjustments. Retained
161/293 neighbor IDs, 48/52 original full-cell endpoints, 25/27
physical pairs, 107/111 frozen borderless cells (111/111 reviewed),
84/527 and 10/57 exact LaTeX, and standalone markers 11/11 and 5/5.
The 10 book scans had 24/1,483 word edits (1.62%). The strict
structure, original placement and new numeric checks still exit 1.
The full 100-paper corpus was not rerun for this experimental change.

### Ordinary viewer, full cells and fresh scans

**Hold integration.** Native PDFView preflight passed on the affected
archived paper, but four table references are still unsafe and the new
scan test exposed an automatic grid failure. No shipping reader, index,
model, reference, P0 or package change.
[Reproduction](experiments/p1-ocr/README.md#ordinary-viewer-full-cells-and-fresh-scans).

**Ordinary PDFView.** The candidate opens the original PDF bytes in the
viewer process. It verifies archived single-line literals at their raw
UTF-16 positions on a native PDFDocument before display. It rejects
inconsistent documents, without patching text, transferring ranges from
another process, or substituting saved offsets for observed ones. The
first opening precedes AppKit initialization. The reverse and individual
page opens are fresh documents after initialization. A cold direct open
checks the requested page; a full open checks all pinned pages.

| Test on 1807.06212.pdf | Traversals | Raw keys per traversal | Live adjustments |
| --- | ---: | ---: | ---: |
| Debug, fresh | 9 | 173/173 | 0 |
| Optimized, fresh | 9 | 173/173 | 0 |
| Debug, same session | 6 | 173/173 | 0 |
| Optimized, same session | 6 | 173/173 | 0 |

Two harness builds per configuration, including the rebuild for the
fresh scans. All 5,190 selections matched. No isolated raw-reader
process in these viewer runs. Earlier prototypes failed and were
discarded. Without preflight the debug control returned 171, 169 and
172 raw matches. The preflight is synchronous test code requiring the
matching archive. Do not put it on a shipping UI thread or assume every
document can be opened consistently.

The paired 100-paper regression before the scan-only rebuild retained
**24,468/24,468** on the isolated path in both builds. The unchanged
headless control still failed (four debug and five optimized misses on
the same paper); it does not use the new viewer path. The library
retained 200/200 raw. The 10 positive and 40 negative reader controls
passed. No expected keys were regenerated.

**Full-cell review.** The original 161/293 neighbor matches remain
review-only. Replayed the optical evidence and checked all newly matched
locations against [wider source regions](experiments/p1-ocr/placement-review.json),
including row and column context, ink outside the proposed literal on
both rasters, shared boundaries and repeated values. These are manually
reviewed coordinates, not an automatic grid reconstruction.

- 48/52 endpoints and 25/27 physical pairs passed full-cell checks.
- 22/26 reference IDs have a single verified placement (21 distinct
  pairs because two IDs describe one pair). No index promotion.
- Two references have two plausible placements each. One reported-EPS
  table lacks period headings on the supplied page. One pair contains
  only parts of two stacked yield/ratio cells. All four IDs stay held.

**Fresh physical scans.** The first unused TIFF per book from the
[pinned old-books set](https://github.com/PedroBarcha/old-books-dataset/tree/9a0378e1188741ac6061d51adac5a9eef1c59d20)
was scored against its published Project Gutenberg transcript after
reopening each searchable PDF. These are unseen pages from known books.
Debug: 22 edits / 1,483 words (1.48%); optimized: 24/1,483 (1.62%).
Both passed the aggregate <10% gate. On the earlier 18-page holdout,
debug varied from 49 to 46 edits / 4,281 words, optimized scored 46,
and shadow correction 45. Earlier default: 47. Exact stability of the
word error count is not established.

For a document-disjoint table challenge, froze 96 numeric readings
before inference from NIST scans of [thermal expansion, p. 4](https://nvlpubs.nist.gov/nistpubs/jres/7/jresv7n6p1133_A2b.pdf#page=4)
and [heat of vaporization, p. 60](https://nvlpubs.nist.gov/nistpubs/jres/23/jresv23n2p197_a1b.pdf#page=60).
These visual transcriptions are separate from model output, not a
second human annotation. Only image-only copies reached recognition.

| Method | Correct | Wrong | Missing |
| --- | ---: | ---: | ---: |
| Page OCR, whitespace joined in each reference slot | 73 | 23 | 0 |
| Automatic table proposal, same slot scoring | 6 | 1 | 89 |
| Supplied cells, literal Vision output | 30 | 66 | 0 |
| Supplied cells, decimal spacing diagnostic | 95 | 1 | 0 |
| Supplied cells, literal two-engine consensus | 6 | 10 | 80 |
| Same consensus, decimal spacing diagnostic | 16 | 0 | 80 |

Removing only spaces immediately after the decimal point explains
65 errors on supplied crops. One dot was read as a bullet and remains
wrong. The diagnostic is not an automatic result or a change to the
recognizer. Slot scoring measures literal coverage, not header identity.

**Other regressions.** 96 evaluator tests, 145 desktop tests and native
PDF Studio checks passed. Earlier borderless OCR stayed 107/111 frozen
and 111/111 reviewed. LaTeX retained 84/527 and 10/57. Standalone
markers: 11/11 and 5/5; page anchors: 15/16 and 16/16. The full
structure, placement and physical-table checks still exit nonzero.

### Isolated raw reads and optical table evidence

**Hold integration.** The isolated indexing candidate passed on both
host builds. The ordinary in-process reader still fails its raw-offset
gate. Local neighbor evidence is not an approved grid address. The
checks below change no application, index, package or reference data.
[Reproduction](experiments/p1-ocr/README.md#isolated-raw-reads-and-optical-table-evidence).

**Cold opens.** On `1807.06212.pdf` the same optimized PDFKit worker
serves debug and optimized test hosts. It computes unmodified UTF-16
positions from the PDF bytes and unique, overlapping selections without
receiving any old offset. The parent requires a complete native page
consistent with the matching saved archive. It can reject and retry
whole reads. This is not a deterministic first read or a fix inside
Apple's PDFView. Archive rebinding and relocation receive no raw credit.

| Host, three orders per run | First fresh opens | Reuse | Second fresh opens | Isolated, each traversal |
| --- | --- | --- | --- | --- |
| Debug | 153, 167, 166 | 167, 167, 167 | 169, 171, 170 | 173/173 |
| Optimized | 168, 168, 171 | 168, 168, 168 | 168, 168, 168 | 173/173 |

The worker was rebuilt between the first fresh and reuse trials. All
18 traversals matched the 173 original keys in the isolated path, and
every live highlight matched its source. The paired commands still fail
on the in-process controls. PDFKit logged a drawing warning on document
switches. Ten further cold starts accepted the valid line and rejected
all 40 negative controls.

Both 100-paper trials matched **24,468/24,468** with zero new keys when
using the worker for the one archived PDF and unchanged reads for the
other 99. In-process counts: debug 24,468; optimized 24,463 (file pages
5, 29, 30, 31). No relocated matches. Both retained 2,751 pages, 713/713
Markdown tables, 22,784/22,784 cells, 18 axes, 1,666/1,666 captions,
3,883 equation spans and zero placement warnings. Library: 200/200 raw.

**Image-only follow-up.** Retained all 87 automatic placements and
filled all 24 gaps on the same five development pages (11, 1, 4, 7, 1
in the order below). Frozen exact improved from **86 to 107/111**;
**111/111** with the four existing, separately audited corrections.
The native corroboration control repeated both scores. The image path
uses raster crops and prior page OCR, not the PDF text layer. These
are rendered documents, not a new sample of physical scans.

**Neighbor review.** On 99 pages, the previous filtered preview plus
optical pairs covered **161/293** reference IDs, up from **135/293**.
All 13 gaps relative to the unfiltered preview (148/293) were covered,
plus 13 other matches. By split: dev 16 to 22, reserve 31 to 33,
extra 23 to 26, fresh 15 to 17, holdout 11 to 14, validation 9 to 11,
remaining 6 to 7, text 24 to 31. This is a coverage score, not precision.

Source renders were inspected for the additional links. The 26 IDs
have 27 distinct location pairs: two IDs each have two possible
locations, and two IDs share a single pair. Seven of the 13 recovered
IDs involve earlier fragment or row/column warnings. None of those
warnings is cleared. No ambiguous location, partial cell or local
relationship is promoted to a fully verified citation. No claim of
independent validation on unseen papers.

**Regression checks.** 91 evaluator and 145 desktop tests, native PDF
Studio checks, the table fallback check and four glyph checks passed.
LaTeX retained 84/527 previous and 10/57 recent exact matches. Equation
review: 11/11 and 5/5, including standalone detection. Page anchors:
15/16 and 16/16. The unchanged strict structure check still fails on
full-cell coverage, placements and filtered-grid neighbors. It does not
count the new review-only pairs. Keep P1 isolated pending ordinary
reader stability, whole-cell verification and independent scan validation.

### Viewer sessions and native corroboration

**Hold integration.** Verified in-session navigation, recovery of 24
withheld cells with a native text layer and standalone numbered-equation
detection passed their focused checks. The historical raw-offset gate
is not stable across builds and the OCR-only coverage gate remains
open. Reader changes require `P1_VERIFIED_VIEWER`; the shipping builds
do not enable this flag. No model, index, release or P0 changes.
[Reproduction](experiments/p1-ocr/README.md#viewer-sessions-and-native-corroboration).

**Viewer.** A citation keeps its original offset and identity. Navigate
with a separately verified live range, then check the selected page,
literal and bounds in PDFView. Reuse an existing document for subsequent
verified jumps only while the book, document object and digest match.
The ordinary file-hash check still runs before following a citation.

| Same-document PDFView trial | Selections verified across 3 traversals | Movement within session | Raw historical matches per traversal |
| --- | ---: | ---: | ---: |
| Debug | 519/519 | 0 | 170/173 |
| Optimized | 519/519 | 0 | 165/173 |

In an earlier cold-reopening control, live positions changed 3 and 5
times relative to the first traversal. Even though all displayed
selections and saved coordinates were correct, **neither session passed
the historical raw-offset requirement**. Rebinding is not raw credit.
The negative tests include repeated cell values, changed documents
and ambiguous geometry. The opt-in reader compiled; the automated UI
check exercises the PDFView helper, not an entire interactive user session.

The headless 100-paper archive test returned **24,468/24,468** in the
optimized build and **24,464/24,468** during debug development. The four
missing addresses were on file pages 29-31 of `1807.06212.pdf`. No
relocation credit. The previous headless binary still returned 173/173
for this paper in all three reading orders. Both corpus runs retained
2,751 pages, 713/713 Markdown tables, 22,784/22,784 cells, 1,666/1,666
captions, 18 axis labels, 3,883 equation spans and zero placement
warnings. Saved-library raw offsets: 200/200.

**Borderless tables.** All 87 earlier placements were retained, 86
correct under the frozen references and one disputed. A separate pass
using native PDF selections and optical readings recovered the remaining
24 on these five development pages. Neither references nor supplied
table rectangles are used for proposals.

| Page | Added | Frozen exact | Reviewed exact |
| --- | ---: | ---: | ---: |
| 8ec7ac | 11 | 35/36 | 36/36 |
| 4b8f75 | 1 | 32/32 | 32/32 |
| 529eeb | 4 | 10/11 | 11/11 |
| cf7ccd | 7 | 10/12 | 12/12 |
| f86995 | 1 | 20/20 | 20/20 |
| Total | 24 | 107/111 | 111/111 |

**Disputed reference.** The printed minimum is **1: 1.15**, not
1: 1.5. Ghostscript extracted the same digits independently of PDFKit
and OCR. Three more mismatches involved a name (hash only), a seven-dot
leader and a period following a closing quote. All four were checked
against Poppler renders and independently reproduced from the original
PDF glyphs. [Review record](experiments/p1-ocr/natural-adjudication.json)
is separate from the unchanged labels. These are post-hoc technical
checks, not independent human annotation or evidence of generalization.
The OCR-only result remains 86/111. No new evidence is indexed.

**Equations.** Three unmasked reads at different scales, with a veto
for contradictory tags or positions. Debug and optimized runs both
located 11/11 development and 5/5 holdout markers with zero false
proposals, including a separate score with all original detections
removed. In these runs the original detector also found all 16; this
does not erase its earlier intermittent misses. Page-text anchors:
15/16 and 16/16. Marker locations are not transcriptions.

**Regression checks.** No lost exact LaTeX IDs: 84/527 prior and
10/57 recent references. The 252-cell audit, 28 preview positions,
48/130 corroborated withheld locations and eight row paths remain
unchanged. 83 evaluator tests, 145 desktop 933 tests, the native PDF
Studio suite and fallback table check passed. The broader structure
gate still exits 1 for neighbor and coverage failures.

### Archived offsets and fresh holdouts

**Hold integration.** The isolated archive reader recovered the historical
raw keys; ordinary AppKit reads still drift. The frozen LaTeX serializer
earned one new exact match on previously unused papers. The natural-table
trial improved coverage but did not meet the strict placement gate.
No application extraction, indexing, model, P0 or package change.
[Commands and checks](experiments/p1-ocr/README.md#archived-offsets-and-fresh-holdouts).

**Citations.** The previous two runs lost 21 raw keys on `1807.06212.pdf`.
The experiment uses the matching research archive for this document only,
never the expected key list, to choose between unmodified native page
reads. The baseline file is unchanged. Four full experimental passes,
including the final build, matched **24,468/24,468 raw**, zero new keys, zero
relocation credit. Each covered 100 papers, 2,751 pages, 713/713 Markdown
tables, 22,784/22,784 cells, 1,666/1,666 captions, 18 axis labels, 3,883
equation spans and no placement warnings. Saved library: 200/200 raw.

| Affected paper, final harness | Sequential | Reverse | Direct |
| --- | ---: | ---: | ---: |
| Ordinary AppKit raw control | 165 | 166 | 166 |
| Headless raw, retries disabled | 173 | 172 | 173 |
| Headless raw, verified retry (two runs) | 173 | 173 | 173 |
| Saved coordinates, with and without retry | 173 | 173 | 173 |
| Literal and physical identity, all paths | 173 | 173 | 173 |

Archive addresses require the same full passage, page, digest and
physical selection. Separate fragments may cover a dotted table label;
overlapping boxes do not count twice. Raw failures still fail the
archive-enabled check. An intermediate build produced only 169/166/168
raw hits even with retries. Do not infer stability across builds or in
the viewer from the headless results. Test the viewer against additional
documents before promotion.

**Natural tables.** These five pages are now development data. All five
had one page-level detection; the change is in isolating usable rows,
columns and complete cells, not a new detector. No reference bounds
are supplied to the automatic modes. First pass 0/111; supplied region
7/111; earlier automatic refinement 7/111. The new trial retained all
seven placements and produced **86/111 exact**, including two multi-line
entries. One other placement disagrees with the reference; 24 abstentions.

| Page prefix | Exact | Disputed | Withheld |
| --- | ---: | ---: | ---: |
| 8ec7ac | 25/36 | 0 | 11 |
| 4b8f75 | 31/32 | 0 | 1 |
| 529eeb | 6/11 | 1 | 4 |
| cf7ccd | 5/12 | 0 | 7 |
| f86995 | 19/20 | 0 | 1 |

Both wraps were checked against separate page renders. Each preserves
the original ranges and physical boxes for each word. For example,
cf7ccd row 3 uses [219,239) and [287,296), not a synthetic contiguous
quote containing the intervening columns. The spacing check withheld a
collapsed ratio despite agreement of both OCR engines. The remaining
disagreement is row 2, column 2 of 529eeb: the source image and both
readers show `1: 1.15`, the frozen reference says `1: 1.5`. Leave the
label unchanged pending independent adjudication. Both the strict
wrapped check and the broader neighbor/coverage gate exit 1. No new
indexable evidence. The 252-cell audit, 28 original preview locations,
48/130 supported withheld locations and eight row paths remain intact.

**New math test.** Network-denied inference, 57 previously unused
papers, one verified expression each. The recognizers generated 1,130
drafts; the pinned serializer changed 34. One draft per crop scored by
the existing whitespace-insensitive exact-expression rule. No lost IDs.

| Split | Before | After |
| --- | ---: | ---: |
| Historical and earlier modern | 81/527 | 84/527 |
| Fresh A | 5/28 | 5/28 |
| Fresh B | 4/29 | 5/29 |

All 84 earlier exact IDs retained. Fresh **9 to 10/57**. The only gain,
`2503.08345_pg8_math_006`, was visually confirmed on a separate Poppler
render. It removes redundant braces around atomic Greek subscripts.
This validates one serialization improvement, not better visual decoding
or a general accuracy claim. Both new splits have now been evaluated.

**Scan retests.** The original recognizer fell to 4/11 development
markers on both the prior and new binaries. Holdout varied between 4/5
and 5/5. Text anchors remained 15/16 and 16/16. The isolated unmasked
two-scale review reached 11/11 and 5/5 in two runs, no extra proposals.
These are image locations only. The default development gate still
fails. The grouped number check is unchanged. Native PDF Studio, 77
evaluator tests, 145 desktop 933 tests and the fallback table check passed.

### Modern notation and natural table validation

**Hold integration.** Three additional exact modern expressions, no
lost exact IDs. The dense scan's numeric interpretation is corroborated
without changing the source literal. The independent natural-table test
found inadequate coverage. The combined check still exits 1. No change
to production extraction, indexing, bundled models or either DMG.
[Reproduction and evidence](experiments/p1-ocr/README.md#modern-notation-and-natural-tables).

**Math.** Same 84 pages and exact full-expression scorer. One serialization
per original draft. Preserve the original alongside each change. The
three new matches were visually checked on separate Poppler renders:

| Reference | Change |
| --- | --- |
| `2503.03949_pg1_math_003` | Remove a one-entry array wrapper |
| `2503.06939_pg20_math_003` | Use an atomic Greek control word as a subscript |
| `2503.06967_pg8_math_022` | Remove redundant sizing of a flat tuple |

Modern **17 to 20/69**. All three gains were on the development split
(7 to 10/26). Holdout 1/19, validation 4/12, next 5/12 and historical
64/458 unchanged. Total **81 to 84/527**. This is representation recovery,
not a new decoder or a demonstrated holdout gain. A separate two-render
trial on 525 unvisited inline crops yielded no additional exact matches
and was excluded. The five prior display drafts, full 252-cell audit,
eight row paths, four merged column paths, 28 original preview positions
and 48/130 corroborated withheld positions were preserved.

**Independent natural tables.** Five previously unused, visually selected
pages from the pinned benchmark, disjoint by PDF digest and original URL.
The [visual references](experiments/p1-ocr/natural-review.json) were
transcribed from the printed pages before inference. These are real
borderless documents, not stripped images. This small sample includes
administrative and instructional tables; it is not a representative
scientific-paper holdout or an independent second human annotation.

| Test | Correct placements | Wrong | Unsupported |
| --- | ---: | ---: | ---: |
| First automatic pass | 0 | 0 | 111 |
| Supplied table rectangle | 7 | 0 | 104 |
| Automatic refinement, development only | 7 | 0 | 104 |

All seven matches are from one table, including three identical values
in consecutive rows. They are the same seven in the last two rows of
the report, not 14. The refinement isolated a table from surrounding
sections. Two near-duplicate boxes described row 9; that entire row
remains withheld. Incomplete detections, wrapped rows and missing
headers still cause abstention. Prior neighbor coverage blockers remain.
No automatic evidence admission.

**Dense scan.** Page 10 of `jresv11n5p691_A2b` prints a gap after the
comma. Two cell-level Vision passes both returned `206, 360` at 1.0
confidence. A separate Poppler/Tesseract check also read the two groups.
The review-only numeric value `206,360` requires the same grouping
convention in other cells of the row and column. The original string at
UTF-16 offset 421 is unchanged. No global whitespace removal, digit
replacement, fixture rewrite or additional indexed cell. The opt-in
grouped-value check passes; the original raw-only comparison still
reports the space. Development: 15/16 anchors, 11/11 numbered equations.
Holdout: 16/16 and 5/5.

**Retests.** 66 evaluator tests, 145 desktop Python 933 tests, the
original table-only gate, native PDF Studio suite and 200/200 raw
saved-library citations passed. Both 100-paper runs covered 2,751
pages, 713/713 Markdown tables, 22,784/22,784 located cells, 1,666/1,666
captions, 3,883 equation spans and zero placement warnings.

**Strict citation gate failed twice.** Both corpus runs returned
24,447/24,468 raw anchors (previous checkpoint 24,468). All 21 moved
keys belong to `1807.06212.pdf`. The corpus verifier relocated 18/21.
No relocated key counts as a raw hit. In the separate reading-order test,
all 173 literal anchors had matching bounds in each order. Raw counts
were 173 sequential, 172 reverse and 173 direct. The pre-change binary
also showed drift: 167, 167 and 168 raw, 173 physical in each order.
The saved baseline has not been rewritten. Raw stability and three
unreconciled corpus offsets remain open. No P0 replay or packaging.

### Multiline recovery and open table placement

**Hold integration.** The offline trial added one review draft, eight
hierarchical row paths and evidence for 15 more locations. It did not
add an exact modern reference match or prove both axes for a new cell.
The combined gate still exits 1. The native development scan also has a
literal OCR mismatch. No production extraction, indexing, model or package
changes. [Reproduction](experiments/p1-ocr/README.md#open-layout-checkpoint).

**Math.** The four previous drafts are unchanged. Five of nine formerly
unresolved displays now have drafts, including all three modern two-line
cases in this small subset. On `2503.04993_pg18.pdf`, display index 4,
one decoder closed a square bracket on line one. The alternate complete
reading matched except for that closing fence. PDFKit and Poppler show
the opening bracket on line one and closing bracket on line two. This
display expands I1; the page's sole scored reference is a different
equation. No partial or extra credit: **81/527**, 64/458 historical and
17/69 modern (7/26, 1/19, 4/12, 5/12), zero exact IDs lost.

**Row hierarchy.** The same four labels occur under Topsoil and Subsoil.
Two projected sections, indentation and separate readings support all
[eight parent-child paths](experiments/p1-ocr/row-review.json). Six labels
needed a shorter source range before dot leaders. The original words and
their ranges remain available. These are label paths only, not corrections
to the original cell judgments.

**Positions.** Across the same 99 pages and 14 fallback grids, two tables
with horizontal rules but no vertical rules qualified for placement.
Of 25 occupied candidates on complete lines, 15 matched the independent
whole-cell reading and the physical word in both rasters; 10 abstained.
All 15 were previously withheld (14 literal-only and one unresolved).
None overlapped the 33 closed matches or the 94 flagged cells. Thus
**48/130** withheld correct proposals now have positional support; 82
still lack it. Removing all three horizontal rules from each table in
memory and rerunning placement and OCR gave the same 25 decisions.
This is a stress test, not independent validation on naturally borderless
tables. All 252 prior records, four merged column paths, 28 retained
positions and four supplementary axis labels are unchanged. No new
index entries. Numeric preview still lacks eight neighbor IDs versus the
unfiltered proposals.

**Retests.** 60 evaluator tests, 145 desktop Python 933 tests, original
table-only gate and native PDF Studio suite passed. Native corpus: 100
papers, 2,751 pages, 713/713 Markdown tables, zero placement warnings,
22,784/22,784 cells, 1,666/1,666 captions, 3,883 equation spans and
24,468/24,468 raw anchors. Saved library: 200/200 raw. Each reading order
matched 173/173 physical anchors. NIST holdout passed with 16/16 anchors
and 5/5 numbered equations in this run.

**Native discrepancy.** NIST development: 15/16 anchors and 11/11
numbered equations. The pre-existing binary failed dense alignment.
The rebuilt check reports the exact difference on page 10 of
`jresv11n5p691_A2b`: first data row, fourth column reads `206, 360`
versus `206,360`. Grid shape, required gaps, source ranges, continuation
and zero indexed values passed. The same four literal comparisons
remain mandatory and the development test still fails. No whitespace
normalization or fixture change. P0 replay and packaging were not run.

### Display structure and independent cell review

**Hold integration.** One additional exact determinant identity. No
additional exact arXiv expression. Re-reading all 130 previously withheld
correct cells confirmed 33 complete cell readings with closed boundaries,
but did not establish the necessary row and column context for indexing.
The combined gate returned nonzero. No app source, index, dependency,
model distribution, confidence or bundle changes.
[Reproduction and evidence](experiments/p1-ocr/README.md#display-structure-and-cell-rereads).

**Math.** Same 84 pages and 527 verified full-expression references.
No replacement of completed drafts, alternative scoring or partial
credit. Exact IDs on historical pages increased from **63 to 64/458**
(`4_pg433_equation_00`). The four arXiv splits remained 7/26, 1/19,
4/12 and 5/12. Overall **80 to 81/527**, zero lost IDs.

Of nine previously unresolved display regions, four produced review
drafts: a pair of systems separated by a printed connective, a chain
of three 3-by-3 determinants, a two-line mapping and a two-line derivative.
Both decoders missed the printed equals sign in the determinant chain.
Two distinct horizontal strokes supported it; both recognized the
plus-minus sign. The other three drafts are not additional benchmark
matches. Five unresolved displays include expressions ending in an
equals sign, an oversized region and incomplete or inconsistent lines.
No display is automatically admitted to the evidence index.

**Merged headers.** On 99 table pages, 113 detections produced 55
span candidates on 23 pages. Four had exact full-word agreement for
the parent and all children. Independent source inspection and local
line checks supported two groups, four paths: Temperature past week
over High and Low; Occurrence localities reported in previous work over
Occurrence locality and Authors. These are partial paths, not complete
column assignments. Temperature also has a units tier. A correct Total
heading had no vertical divider; Spring Semester was followed by data
rather than child headings. Both were withheld.
[Four source judgments](experiments/p1-ocr/header-review.json).

**Independent reread.** A separate Poppler render of the original PDFs
at twice the export resolution and a new Tesseract pass examined all
252 occupied original proposals before joining the prior audit labels.
The previous verifier also used Tesseract. This is independent of the
original Vision extraction, not a third engine or human annotation.
Cell text and position checks do not establish the meaning of its axes.

| Frozen cohort | Closed-cell match | Literal only | Neither | Total |
| --- | ---: | ---: | ---: | ---: |
| Prior preview, original positions | 28 | 0 | 0 | 28 |
| Correct but withheld | 33 | 55 | 42 | 130 |
| Flagged or uncertain | 0 | 48 | 46 | 94 |

The 33 closed matches came from one numbered-column table (18) and
two assessment schedules (8 and 7). Fifteen matched both the isolated
token and full-cell readings; 18 matched only the full-cell reading.
Do not infer acceptance from a literal match: even 48 flagged tokens
passed that check. All four additional multiline axis labels from the
prior checkpoint are retained and excluded from the 252 denominator.
No new values indexed. Preview neighbor counts stayed at 111/215
numeric and 24/78 mixed-format; no prior matches lost. The numeric
preview remains eight neighbor IDs below the unfiltered proposals.

**Retests.** 48 evaluator tests, 145 Python 933 tests with the desktop
dependencies, original table-only check and native PDF Studio suite
passed. 100 papers, 2,751 pages, 713/713 Markdown tables, 22,784/22,784
located cells, zero placement warnings, 1,666/1,666 captions, 3,883
equation spans and 24,468/24,468 raw anchors. Saved library: 200/200
raw. Reading-order test: 173/173 physical anchors in each order.
NIST development and holdout: 15/16 and 16/16 anchors, 11/11 and
4/5 numbered equations. These are repeat checks on existing inputs,
not a new blind validation set. P0 replay and packaging were not rerun.

### Specialist math and contextual verification

**Hold integration.** More exact math and ten more verified numeric
values, but no additional neighbor matches. The combined checkpoint
returned nonzero. No change to the app, desktop dependencies, index,
confidence, weights shipped or DMGs.
[Offline reproduction](experiments/p1-ocr/README.md#specialist-fallback-and-contextual-verification).

**Math.** Compare on identical inputs, counting case-sensitive whole
expressions ignoring whitespace only. Preserve the prior scientific draft
whenever one exists. An initial attempt to compact existing letter
subscripts lost four exact historical IDs and was discarded. Additional
formatting applies only to new hypotheses. No reference-based selection.

| Split | Previous | With MFR fallback | References | Prior IDs lost |
| --- | ---: | ---: | ---: | ---: |
| Historical | 59 | 63 | 458 | 0 |
| First arXiv | 4 | 7 | 26 | 0 |
| Previous arXiv holdout | 0 | 1 | 19 | 0 |
| Previous arXiv validation | 4 | 4 | 12 | 0 |
| Additional arXiv | 3 | 5 | 12 | 0 |
| Total | 70 | 80 | 527 | 0 |

The previous 515 references alone improved from 67 to 75. MFR 1.5
scored 15/20 on clean synthetic crops versus 18/20 for PP-FormulaNet.
It is not a replacement. Added 406 previously skipped inline regions
and retried 16 abstentions. 406 new drafts in total; just one of ten
display retries produced a draft. **All ten new exact hits were new
inline crops**, including the first on the 19-reference holdout. Visual
review against independent Poppler renders confirmed those ten printed
expressions. That is a check of gains, not a precision estimate for all
drafts. No evidence yet of better exact complex display recognition.

**Tables.** Re-reading each original cell reproduced its saved OCR
decision. Four previously missing multiline axis labels passed exact
word, position, confidence, uniqueness and source review checks on one
correlation table. The preview retained all 18 prior positions and
recovered ten additional values; 20 values plus 12 labels now qualify.
Four labels are newly reconstructed and counted separately from the
original 209 proposals. No inferred numeric values or merged source
ranges. On the original 87 table pages:

| Metric | Native | Unfiltered | Prior preview | Context preview |
| --- | ---: | ---: | ---: | ---: |
| Targets / 215 | 128 | 146 | 131 | 131 |
| Neighbors / 215 | 108 | 119 | 111 | 111 |
| Correct original cells withheld / 143 | n/a | n/a | 125 | 115 |

No native or prior preview hits lost. No admission of the 66 flagged
cells. Still 15 targets and eight neighbor matches below unfiltered
review. The ten recovered values were outside the sparse neighbor labels.

**Additional table check.** Keep 12 new mixed-format pages separate.
Audited all 43 proposed cells on four grids against the printed source
before inspecting verification results: 15 correct, one wrong reading,
six wrong rows and 21 wrong columns. All withheld for unsupported layout.
Five apparent neighbor gains came from a missing header and two merged
tables with a missing column. Native and preview remained at 28/78
targets and 24/78 neighbors versus 35 and 29 unfiltered.
[Source judgments](experiments/p1-ocr/context-review.json). Across both
sets, none of 94 flagged cells were admitted, but 130/158 correct original
cells were withheld. Reviews are assistant checks, not human annotation.

All 183 PDFs had distinct bytes. Additional URLs did not overlap the
prior inputs. All are from the same pinned dataset, not a guarantee of
paper-level or pretraining independence. Inference ran network-denied.

**Regressions.** 36 evaluator tests, the original table-only check and
native PDF Studio suite passed. 100 papers, 2,751 pages, 713/713 Markdown
tables, 22,784/22,784 cells, zero placement warnings, 1,666/1,666
captions, 3,883 equation spans, 24,468/24,468 original raw anchors.
Saved library 200/200 raw. Reading-order test 173/173 physical anchors
in all orders (167, 167, 168 raw). NIST development and holdout:
15/16 and 16/16 anchors, 11/11 and 4/5 numbered equations.

The 145 Python 933 tests passed with the local Research Pro desktop
dependencies (ONNX Runtime 1.32.0). In the isolated OCR environment
(1.22.1), one failed reproducibly: the Toulouse conflict was refused
with zero confidence but the reason was "Answer type mismatch" instead
of the required population distinction and quote. Keep runtimes separate.
This comparison does not isolate which dependency caused the difference.
P0 replay and packaging were not rerun.

### Multiline equations and pre-index verification

**Hold integration.** No lost prior exact equation IDs, but one arXiv
split still has no exact hits. The preview rejects all observed table
errors at a substantial coverage cost. Both extended checks returned
nonzero. No production model, index, dependency, confidence or bundle
changes. [Reproduction](experiments/p1-ocr/README.md#multiline-equations-and-cell-verification)
and [visual judgments](experiments/p1-ocr/review.json).

**Scope.** Reused the previous 120 PDFs, then added 12 ranked arXiv
pages and 12 table pages from the same pinned olmOCR-Bench revision.
The new table split emitted no supplementary grid, so also evaluated
all 15 remaining eligible table pages separately. All 159 PDF digests
were distinct. New source URLs did not overlap the earlier sets. This
does not prove paper-level or pretraining independence. Model inference
and cell OCR ran with networking denied. Extraction never reads labels.

**Math.** Compare the previous reconstruction with the new drafts on
the same 72 pages. Case-sensitive full expressions, whitespace ignored,
each hypothesis consumed at most once. No partial or visual credit.

| Split | Prior | New | References | Prior IDs lost |
| --- | ---: | ---: | ---: | ---: |
| Historical scans | 49 | 59 | 458 | 0 |
| First arXiv | 0 | 4 | 26 | 0 |
| Previous arXiv holdout | 0 | 0 | 19 | 0 |
| Additional arXiv | 2 | 4 | 12 | 0 |
| Total | 51 | 67 | 515 | 0 |

Added 142 non-overlapping wide crops. Of 30 token-limit retries, 23
produced structurally accepted drafts, including one three-line and
one five-line system. The latter matched the printed arrows and indices
on visual inspection of `2503.04116` page 9, not a benchmark match.
Draft completion is not accuracy. Reject incomplete rows, unpaired
environment markers and ragged simple arrays. Preserve grouped limits.
An interim cleanup changed a previously exact integral; the comparison
caught it and the control-word boundary was fixed before retesting.
These are development results, not a blinded final evaluation.

**Tables.** Native grids are always retained. The preview independently
checks proposed cells against ruling lines and a second full-cell OCR
reading, then requires verified row and column context for numeric data.
No positions are collapsed or written to the library.

| All 87 pages | Native | Unfiltered review | Index preview |
| --- | ---: | ---: | ---: |
| Numeric targets / 215 | 128 | 146 | 131 |
| Correct neighbors / 215 | 108 | 119 | 111 |
| Lost native target or neighbor IDs | 0 | 0 | 0 |

The original four-split fallback check still passes (92/161 neighbors).
On the additional 12 and remaining 15 pages, neighbor counts were
9/9/9 and 6/7/6 respectively (native/review/preview, each out of 15).
The one apparent new gain was a shifted grid: six printed columns
became seven. All ten emitted tokens had the wrong column even though
one relative neighbor check passed. All ten were withheld.

Across ten proposed grids, the separate Poppler visual audit found
143/209 correct cells, 12 typographic differences, 17 wrong readings,
22 fragments, 13 misplaced and two unresolved. This is assistant
review, not human annotation or a measure of missing-cell recall.
58 passed pixel corroboration. Only **18** (10 values and eight labels
in one grid) passed context checks. Neither stage admitted any of the
66 flagged cells, but the preview withheld 125 visually correct cells
and lost 15 target and eight neighbor IDs relative to unfiltered review.
Do not promote until coverage recovers without accepting unverified
cells and exact math improves across splits.

**Regression checks.** 24 evaluator tests, 145 Python 933 tests and
the native PDF Studio suite passed. Clean math controls: 18/20.
The 100-paper run retained 24,468/24,468 raw anchors without relocation,
713/713 Markdown tables, 22,784/22,784 cells and 1,666/1,666 captions
over 2,751 pages, zero placement warnings and 3,883 equation spans.
Saved-library probe: 200/200 raw. Separate order stress test: 173/173
physical anchors in each order (167, 167, 168 raw). On 18 scans, 47
word errors in 4,281 words, 46 with shadow correction. NIST development
and holdout: 15/16 and 16/16 anchors, 11/11 and 4/5 numbered equations.
P0 replay and DMG tests were not rerun.

### Equation segmentation and table audit

**Hold integration.** The historical gain did not transfer to the new
scientific pages. Desktop sources, models, bundles, confidence settings
and frozen baseline keys were not changed at this checkpoint.
[Reproduction and audit codes](experiments/p1-ocr/README.md#segmentation-and-independent-audit).

**Equation experiment.** Reuse the frozen display pass. Add inline
regions and retry separated lines of truncated displays. Reconstruct
review drafts separately from scoring: preserve exponent groups, compact
single-token inline indices, separate sentence punctuation and abstain
on unbalanced braces. No TeX execution. Inference ran with networking
denied. Across 60 pages:

| Split | Display only | Segmented | Reconstructed | References |
| --- | ---: | ---: | ---: | ---: |
| Historical scans, 36 | 9 | 21 | 49 | 458 |
| Previous arXiv, 12 | 0 | 0 | 0 | 26 |
| New arXiv, 12 | 0 | 0 | 0 | 19 |

Counts are case-sensitive full-expression matches ignoring whitespace
only. No lost exact reference IDs at either step. Historical pages
without proposals fell from nine to one; 119 inline and three line
proposals were added there. These are not detection recall or precision
figures. An earlier cleanup trial changed three correct braced powers;
it was rejected before scoring the new math holdout.

As a separate qualitative check on the 12 new arXiv pages, inspect
the first output region per page (first display in reading order, else
highest-ranked accepted inline) against a Poppler rendering of the PDF.
The assistant recorded the printed content before inspecting these
drafts. Nine matched the visible mathematical content, one added a dot
under a symbol and two stopped at the token limit. The latter include
a five-line system outside the split policy. These proposals were not
necessarily the expressions labeled by the benchmark. No extra credit
was given for this check.

**Tables.** All four previous splits retained 114/161 target hits and
92/161 neighbor hits, no lost IDs. The 12 additional table documents
added one grid: targets improved from 13 to 14 of 24, but neighbors
stayed at 11/24. The new sources include both research and technical
documents. The two new sets were selected before prediction from the
same pinned olmOCR-Bench revision. All 120 PDFs had distinct SHA-256
digests. Holdout source URLs were disjoint from the earlier samples.

**Direct source audit.** Compared every emitted fallback cell with
the printed source using an independent PDF renderer, with row and
column context. This is an AI-assisted visual review, not independent
human annotation. It measures emitted cells, not missing-cell recall.

| Outcome | Previous 8 grids | New grid |
| --- | ---: | ---: |
| Verified content and placement | 113 | 30 |
| Typography or leader dots | 12 | 0 |
| Incorrect text or value | 12 | 5 |
| Wrong column | 0 | 3 |
| Fragment | 22 | 0 |
| Uncertain assignment | 2 | 0 |
| Total | 161 | 38 |

For example, one printed 454 became 45450, two columns were fused into
a single token, and the fresh grid misplaced 328 and 2,500. Only 143/199
cells cleared the stricter visual check. Do not use the proposed tables
as automatic evidence. See [source judgments](experiments/p1-ocr/review.json).

The 13 evaluator tests and 145 Python 933 tests passed. The saved-library
probe returned 200/200 original offsets. The targeted PDFKit order test
retained 173/173 physical anchors in each order (raw: 167, 167, 168).
The full native corpus and P0 replay were not rerun for this experiment.

### Citation repair and offline model follow-up

**Saved citations passed. Table fallback passed its isolated check.
Combined model integration remains blocked.** Only the citation changes
affect desktop sources. No model, dependency, weights, confidence changes
or rebuilt DMG in either edition. See the
[experiment commands](experiments/p1-ocr/README.md#follow-up-detection-and-fallback).

**Citations.** Reopening the same PDF can change PDFKit's line breaks
inside chart labels, shifting later captions. A saved sidecar range now
reads the original exported text, verifies the stable ID and rebinds to
the current page. Index repair only moves a passage after matching the
digest, file page, UTF-16 literal and selection geometry. Table labels
are retained only for cells independently verified at their new offsets.
Repeated values, invalid offsets, changed text, wrong digest/page and
wrong cell position are covered by the native fixture.

Two full 100-paper corpus passes matched **24,468/24,468** original raw
keys, including the nine previously missing. One was during diagnosis,
one after the index changes. No baseline rewrite or relocation credit.
Both runs: 2,751 pages, 713/713 Markdown tables, zero placement warnings,
22,784/22,784 located cells, 1,666/1,666 captions, 3,883 equation spans.
This does **not** establish deterministic PDFKit offsets. In a separate
stress test on `1807.06212.pdf`, sequential, reverse and direct opens
matched 167, 167 and 168 of the 173 historical offsets on the final run.
All three retained **173/173** physical identities. Reverse and direct
reads successfully resolved every saved sequential anchor, including
two and three moved offsets respectively. Historical keys seen across
orders are diagnostic only, never substituted for an exact corpus pass.

Run `.build/930/p1-check --corpus --verify-anchors` and
`.build/930/p1-check --order-check .build/927/papers/1807.06212.pdf --verify-anchors`
against the original frozen inputs. Three separate Probe933 runs found
200/200 saved library locations each, without relocation.

**Math.** Same 48 frozen pages and exact full-expression rules. The
PP-FormulaNet-plus-L decoder matched 18/20 clean synthetic crops (prior
decoder 9/20). It still changed a summation variable. On the app's
original crops it scored 0/458 historical and 0/26 additional. Pix2Text
MFD plus that decoder produced:

| Split | Display regions | Completed drafts | Exact / verified |
| --- | ---: | ---: | ---: |
| Historical | 128 | 116 | 9/458 |
| Additional arXiv | 66 | 62 | 0/26 |

Nine historical pages had no display proposals. 16 crops reached the
token cap and abstained. 1,055 inline proposals were not decoded; no
references were removed. This is a display-equation experiment, not
per-crop precision. The additional split failed the improvement gate.
Do not generate automatic transcripts from either pipeline.

**Tables.** The isolated fallback preserved native grids and accepted
eight separate non-overlapping proposals. All 161 added spans verified
against Vision words, offsets and boxes. There were **zero lost target
or neighbor IDs**. Native and fallback use the same page OCR.

| Split | Checks | Native targets / pairs | With fallback targets / pairs |
| --- | ---: | ---: | ---: |
| Development | 60 | 23 / 16 | 29 / 20 |
| Reserve | 40 | 31 / 28 | 37 / 32 |
| Additional | 36 | 29 / 23 | 31 / 24 |
| Fresh pages 37-48 | 25 | 15 / 15 | 17 / 16 |
| Total | 161 | 98 / 82 | 114 / 92 |

The table-only gate passed all four splits. OCR artifacts, fragmented
headers and unverified placements remain in proposed grids. Require
separate semantic review before indexing new claims; traceable words
are not proof of a correct relationship.

**Other regressions.** Optimized ARM64 build, native workflow checks,
145 Python 933 tests and eight evaluator tests passed. NIST development
retained 15/16 text anchors and 11/11 numbered locations; held-out
16/16 and 4/5, no false proposals. Historical scan errors stayed at
47/4,281 default and 46/4,281 with shadow correction. Both original
Swift independent splits reproduced. CoreGraphics warnings did not
exclude any sample. No P0 replay or release qualification.

### Earlier offline OCR candidates: both blocked

Ran [isolated CPU experiments](experiments/p1-ocr/README.md) with network
access denied during model inference. No desktop code, app environment,
bundle or saved baseline was changed. On frozen inputs, two runs produced
identical drafts and grid contents on all 84 pages, excluding timings.
Reused the local verified olmOCR-Bench criteria below. Added 12 previously
unused arXiv math pages and the next 12 table pages before prediction.
The candidates ran independently of each other and the native scores.
Require a primary metric gain on each split and no previously correct
reference lost, including table targets. These are necessary conditions,
not sufficient evidence to publish output automatically.

| Math sample | Verified | Native drafts / exact | RapidLaTeXOCR drafts / exact |
| --- | ---: | ---: | ---: |
| Historical scans | 458 | 48 / 0 | 114 / 0 |
| Additional arXiv | 26 | 15 / 0 | 43 / 0 |

**Reject automatic transcription.** Nine historical pages had no equation
regions. At one draft per region even a perfect decoder could match at most
114/458 historical and 23/26 additional references on those pages. Some
crops contained prose or fragments. Separately, only 9/20 clean synthetic
formula crops matched exactly. Some misses were formatting only, others
changed meaning (e.g. theta equals two pi became theta equals two n).
Do not interpret sparse page-label matches as per-crop precision.
Next isolate equation detection and evaluate a different decoder on
independently boxed, transcribed expressions before further app work.

| Tables | Tests | Native targets / pairs | Table Transformer targets / pairs | Pairs gained / lost |
| --- | ---: | ---: | ---: | ---: |
| Development | 60 | 23 / 16 | 31 / 23 | 9 / 2 |
| Reserve | 40 | 31 / 28 | 34 / 30 | 5 / 3 |
| Additional | 36 | 29 / 23 | 32 / 25 | 3 / 1 |

**Reject replacement.** Exact adjacency rose from 67 to 78 of 136, but
six prior relationships and eight target IDs were lost. Every lost pair
lacked at least one literal in the candidate grids. Two involved multi-word
neighbors; the adapter does not assemble fragmented OCR. All 1,370 emitted
cell spans passed literal, UTF-16 offset and token box checks. Provenance
does not guarantee a correct row or column. Next evaluate missing-table
proposals without replacing native evidence, and audit contradictory
placements on fresh pages. No reference-guided union was scored.

Approximate model files: 183 MiB math, 224 MiB detection plus structure.
On this ARM64 host the two timed runs took 132-134 s for math and 5-7 s
for tables. Excludes load, PDF rendering, Vision, image reads and scoring;
other regression work ran concurrently. Not end-to-end latency.

### Native recheck at this checkpoint

**Strict raw-offset gate failed twice.** Both runs matched 24,459/24,468
baseline keys, with two of nine verified relocations. The first reported
misses were in `1807.06212.pdf`. Its separate sequential, reverse and direct
order tests passed 173/173 literal anchors with matching bounds each.
This is not a substitute for exact raw offsets. Do not refresh the baseline.
Both runs covered 100 papers and 2,751 pages: 713/713 Markdown tables,
zero placement warnings, 22,784/22,784 located cells, 1,666/1,666 captions
and 3,883 located equation spans.

The optimized ARM64 build, native workflow suite, 145 Python 933 tests
and five evaluator tests passed. Scientific development retained 15/16
text anchors and 11/11 numbered locations; holdout retained 16/16 and
4/5 with no false proposals. Historical scans retained 47/4,281 errors
by default and 46/4,281 with shadow correction. The Swift independent
diagnostic reproduced both prior splits below. CoreGraphics warnings
were retained, no pages dropped. No P0 replay or release qualification.

### Transcription and dense scans

**Partial P1 result. Existing regression checks passed. Complex scan
transcription is not validated for automatic use.** The controlled
converter emits math fragments, not full documents. It maps Greek
symbols, powers, subscripts, square roots, a small function vocabulary
and explicitly grouped fractions. It never executes TeX. Five focused
conversion cases passed, as did malformed input and command rejection.
These checks are not a substitute for reading complex scanned formulas.

Native equation drafts are available in page JSON and separate
`page-N-equation-I.tex` files. Direct OCR and restoration batches do not
automatically write TeX files. A PDF with an existing text layer may
itself be OCR-derived; verify against the image. Equation review
keeps manual edits separate from the literal quotation, accepts the
alternate reading when explicitly selected, and supports copying or
exporting the draft. An OCR disagreement suppresses the initial draft.
Image-only leads start with a blank transcript.

Numeric scan panels use recurring column positions and split baseline
recovery. On macOS 26 with a compatible SDK, Vision table hints can
also recover non-overlapping rows with matching local OCR evidence.
Unknown headings are positional; they cannot label an indexed answer
or authorize a cross-page merge. The NIST vapor scan now recovers an
eight-column, five-row panel. Selected printed values, empty positions,
offsets and bounds were checked. OCR artifacts such as trailing marks
remain visible. This is not an audit of every numeric value.

### Stable anchors

Structured export includes `page-N.anchors.json`. IDs use the source
digest, zero-based file page, extraction method, literal text and boxes
rounded to 0.01 point. They exclude changing stream offsets. Offsets and
lengths remain UTF-16. For single-box native PDF citations, lookup checks
literal occurrences against the recorded position even when the old
offset still points to the same number. Ambiguous matches are rejected.
The reader, project view and annotation export use the page-aware path.
This does not make changed OCR text or a modified PDF interchangeable.

The native corpus retained 24,468/24,468 raw anchors on this run,
713/713 table exports, zero placement warnings and 3,883 traceable
equation/marker spans. The order test now clears offsets and checks
stable IDs and recovery of the 173 anchors in all three access orders.
Raw PDFKit offset variability remains a separate risk.

### Independent diagnostic

Used externally verified labels from
[olmOCR-Bench, pinned revision](https://huggingface.co/datasets/allenai/olmOCR-bench/tree/54a96a6fb6a2bd3b297e59869491db4d3625b711/bench_data).
This is a local diagnostic, **not** the official benchmark scoring
protocol. All pages went through forced Vision OCR, including tables
that may have native text. References are only used for selection
and scoring, not passed to extraction. Keep test data outside the app.

| Sample | Result |
| --- | --- |
| 36 historical math pages | 48 drafts, **0/458** case-sensitive full-expression matches ignoring whitespace |
| First 12 table pages | 53/60 target numbers present in OCR, 23/60 in grids, **16/60** exact neighbors |
| Next 12 table pages, held out | 38/40 target numbers present in OCR, 31/40 in grids, **28/40** exact neighbors |

An equation draft can match once per page. No partial credit or
algebraic equivalence scoring. The full denominator includes unsupported
expressions and missed detections. The first table set informed fallback
development (15 to 16 correct pairs). The second set was not used for
tuning. Each test requires an exact cell and its labeled, immediately
adjacent neighbor, with no inferred headers. A CoreGraphics JBIG2
warning occurred in the first set; the page was not excluded.

For reproduction, place `old_scans_math.jsonl` and `table_tests.jsonl`
from the pinned `bench_data` in `.build/930/independent/`. Put PDFs
from `bench_data/pdfs/` under that same local directory, preserving
the relative `pdf` paths in the label files. Use all verified math pages.
For tables, group verified signed decimal/integer targets with a directional
neighbor by PDF; sort by descending count, then ascending path. Use
the first 12 and next 12. Run `.build/930/paper --independent`, then
`.build/930/paper --independent --reserve`. These commands report scores;
successful execution does not certify accuracy.

The existing scientific development and holdout gates below reproduced
their prior results. Historical holdout errors remained 47/4,281 by
default and 46/4,281 with shadow correction. The ARM64 build, native
suite and 145 Python 933 tests passed. No change to P0 or release gates.

### Continued tables and scientific equations

Structured preparation links adjacent pages of the same document with
one matching numbered table caption per page and a printed continuation
marker. The original page JSON, CSV, text and Markdown remain page-local.
`Document.md` links to `table-pages-START-END.md` and the matching JSON
records the digest, printed page labels, one-based file pages, captions
and available grids. A single CSV and combined Markdown table require
matching unique headers, compatible relative column centers, row labels
and no ambiguous merged cells. The first two CSV columns give the file
page and UTF-16 start of that row's label in the original page text or
OCR transcript. The printed continuation alone never licenses a row join.
Unnumbered continuations and pages with competing captions are skipped.

The native fixture checks a three-page join with repeated values, empty
cells, a single header and per-row offsets. Different documents, page
gaps, changes in table number and changes in schema cannot combine.
In the scanned vapor paper, file pages 9-10 both refer to Table 2 but
the substances and columns change. The captions linked; the dense
grids could not be reconstructed and no combined CSV was inferred.

PDF Studio shows equation candidates with source navigation and PNG
export. The page JSON contains the literal span, number when identified,
optional separate marker, crop bounds and any alternative OCR reading.
The batch output also includes `page-N-equation-I.png`. No mathematical
expression is executed. Native recognition uses physical text runs;
scanned pages use Vision observations. Aligned adjacent numbers near an
identified formula can yield **image-only** leads. These are not text.
The first 16 scanned candidates are eligible for a second cropped read.
The three native test equations matched exactly. On the generated scan
the primary read substituted uppercase X for lowercase x. The second
read recovered the lowercase variable. Both readings remain visible;
the stored quote is not silently corrected. This is not a LaTeX parser
or a guarantee of case, exponent, fraction or operator fidelity.

### Scientific scan checks

Visually selected two printed text anchors per page and annotated the
numbers and vertical positions of displayed equations before OCR.
The sample is small, manually annotated here, not independently
double-labeled. Rendered each page to an image-only PDF, checked that
the old text layer was absent, ran local Vision, and separately scored
the text anchors in reopened searchable copies. Source digests were
checked before and after. Use the PDFs below under `.build/930/science/`
with the same volume subdirectories and filenames as the archive:

| Split | NIST archive PDF | File pages |
| --- | --- | --- |
| Development | [Water and steam](https://nvlpubs.nist.gov/nistpubs/jres/5/jresv5n2p481_A2b.pdf) | 1, 3, 5, 21 |
| Development | [Saturated vapors](https://nvlpubs.nist.gov/nistpubs/jres/11/jresv11n5p691_A2b.pdf) | 1, 4, 9, 10 |
| Holdout | [Prism refractometry](https://nvlpubs.nist.gov/nistpubs/jres/14/jresv14n4p393_A1b.pdf) | 1, 2, 3, 13 |
| Holdout | [Optical glass](https://nvlpubs.nist.gov/nistpubs/jres/32/jresv32n1p39_A1b.pdf) | 1, 3, 4, 5 |

After `bash build-paper-checks.sh --samples`, run `.build/930/paper`
with `--science --dev` then `--science`. New gates per split: >=90%
normalized text anchors, >=80% numbered equation location recall,
>=90% numbered location precision. Require the printed number and center
within 17 units of its annotated position on a 940-unit-high page.
Require every extracted equation span to match its transcript and fall
on the page. The tests count image-only locations separately.

| Eight pages per split | Text anchors | Numbered locations | False numbers | Image only |
| --- | ---: | ---: | ---: | ---: |
| Development | 15/16 | 11/11 | 0 | 4 |
| Holdout | 16/16 | 4/5 | 0 | 0 |

The development miss was the printed page number 691. The holdout
miss was equation (2) on file page 3 of the optical glass paper.
Location accuracy is not transcription accuracy. No claim is made
about unnumbered-equation precision or scientific table recall.

The optimized ARM64 build, full native suite (`--science-ui`) and all
145 Python 933 tests passed. Historical holdout errors stayed at
47/4,281 by default and 46/4,281 with shadow correction.

The final `--corpus --verify-anchors` run located all 24,468 baseline
offsets and 3,883 additional equation/marker spans. All 713 candidate
tables were exported, with zero placement warnings. The 3,883 spans
measure traceability, not the number of correct formulas.

**Repeatability caveat:** two earlier runs missed the strict raw-offset
gate on `1807.06212.pdf`, including one with 24,463/24,468 exact matches.
The input digest was unchanged. An isolated comparison of fbe981d and
this change in sequential, reverse and direct page order found the same
173 literal quotes and boxes on every run, but variable UTF-16 positions
on both revisions. Do not treat the final exact run as proof of stable
offsets. Reproduce the independent identity check with
`.build/930/paper --order-check .build/927/papers/1807.06212.pdf`.
It compares literal UTF-16 units and page coordinates rounded to 0.01
point, including multiplicity. It does not relax the offset gate.

### Complex tables and real scans

**Passed this P1 checkpoint.** Unequal metric groups must start with the
same metric and line up with distinct centered headings. With no complete
row, require at least three labeled rows, no merged cells and at least
two observations per column. The viewer spans merged values without
hiding genuine blanks. Tests cover a 2+3 panel, sparse rows, rejected
groupings, merged values, citations, CSV, Markdown and a grouped table
recovered from a restored searchable PDF.

The two warnings were not misplaced tables. Inspection of
`1807.06217.pdf`, file page 8, identified repeated vertical titles and
ticks from Figures 4 and 5. These stay in the source text and page JSON
(`axisLabels`), not table exports. The fallback warning for genuinely
unplaced grids remains active and now fails the corpus test.

| Native-text corpus (100 PDFs, 2,751 pages) | Initial | Current |
| --- | ---: | ---: |
| Candidate tables in Markdown | 715/715 | 713/713 |
| Placement warnings | 2 | 0 |
| Located cells and group headings | 22,802 | 22,784 |
| Separately located axis labels | 0 | 18 |
| Located captions | 1,666 | 1,666 |
| Original source anchors retained | 24,468 | 24,468 |

Compared document digest, page and literal UTF-16 start/end, with no
missing or added anchors. Each span also intersects PDFKit selection
bounds. This does not measure recall or verify every semantic label.
`--corpus --record-anchors` creates a non-overwriting local baseline
in `.build/930/p1-anchors.json`; use `--corpus --verify-anchors` on
subsequent builds. The pre-change anchor file SHA-256 was
`212497d0b06a6c9de845a291c85691823176ebd089262e613629853ff7ca19c1`.

### Restoration validation

The old invisible layer split words that Vision had recognized correctly.
Scale the entire text run to the observation box, including advances.
Require agreement on deskew angle. Optional **Reduce shadows on text
pages** estimates paper brightness locally and limits amplification;
leave it off for photographs. Synthetic checks cover inconsistent skew,
dark paper, ink contrast and preservation of highlights.

Used 30 original 300 dpi TIFF pages from the
[old-books dataset](https://github.com/PedroBarcha/old-books-dataset/tree/9a0378e1188741ac6061d51adac5a9eef1c59d20)
with its independently sourced Project Gutenberg references. For each
book prefix, selected the third, sixth and last reference IDs in sorted
order. Used a-d for development, then froze settings before scoring e-j.
Each image was wrapped in an image-only PDF. Reopened all 30 searchable
outputs and verified text selection and unchanged input digests.

| Normalized word edits / reference words | Before | Default | Shadow correction |
| --- | ---: | ---: | ---: |
| Development (12 pages, four books) | 2,989/3,568 | 96/3,568 | 96/3,568 |
| Holdout (18 pages, six other books) | 1,963/4,281 | 47/4,281 | 46/4,281 |
| Holdout word error rate | 45.85% | 1.10% | 1.07% |

The holdout passed the new aggregate <10% gate and improved over the
baseline; no individual holdout page regressed. Score edit distance on
reopened PDF words after line-break dehyphenation, lowercasing, Unicode
compatibility normalization and splitting on non-alphanumeric characters.
This metric does not validate punctuation, equations, exact numeric
formatting or scientific table accuracy. Illustrated pages can still
be difficult: a014 (a map and body text) had 52/158 edits by default.

To repeat from this directory, use the sample build below. For the
IDs in `PaperCheck.scanChecks`, place the pinned dataset's
`300dpi/tiff/ID.tiff` and `groundtruth/ID.txt` side by side under
`.build/930/scans/`. Run `.build/930/paper --scans --dev` and
`.build/930/paper --scans`; append `--shadows` to test leveling.
No scans or reference text are bundled. The optimized ARM64 build,
full native PDF Studio suite and 145 Python 933 tests passed. This
checkpoint did not rerun the scientific models or change P0 status.

### Initial P1 implementation

- M1: PDF Studio recognizes two-tier headers when distinct, centered
  group names cover identical sequences of metrics. It keeps sparse cells
  empty. Ambiguous groupings do not qualify duplicate columns for citation.
- M2: Markdown, CSV and indexed citations distinguish, for example,
  "Control / Mean" from "Exposed / Mean". Group titles have their own
  source anchors. Inspecting a matching cached page can refresh labels
  without changing passage text or embeddings.
- M3: Vision uses word boxes for numeric pages and preserves the OCR
  transcript and UTF-16 offsets in the page export. Missing or overlapping
  word boxes fall back to the observed line. General scan restoration
  and more complex header layouts remain outside this first increment.

### Initial P1 checks

The optimized ARM64 app built. The native PDF Studio suite passed,
including a forced Vision read of a generated table (five columns,
four rows including the header), cached-index isolation, exports,
chapter retrieval, PDF repair and offline Manim. All 145 Python 933
regression tests passed. These are not a rerun of Pro model calibration.

The 100-PDF corpus had 2,751 native-text pages. All 715 detected grids
appeared in Markdown; two still require placement review. All 22,802
nonempty cells and group titles and 1,666 captions matched source offsets
and intersecting PDF bounds. This checks traceability, not correct
interpretation, detection recall or performance on real scans.

On macOS, build with `bash build-paper-checks.sh --samples`. Run
`.build/930/paper --p1` for focused tests with Vision, or
`.build/930/paper --grouped-ui` for the full suite and grouped preview
with the offline runtime. Run `.build/930/paper --corpus` with the
100 local PDFs in `.build/927/papers`.

## P0: source intervention audit

**Rejected. P1 remains blocked.** The interval checkpoint stays intact.
No draft bonus, new scientific model, label edits or desktop changes.
The trial retained all 1,275 exact IDs, 1,350 attempts, 1,470 correct
refusals, 30 false accepts including 10 consensus errors, and 787/803
high-confidence precision. It did not retain calibration.

| Pro replay | ECE | Brier |
| --- | ---: | ---: |
| Prior evidence | .662% | .062797 |
| Interval | 2.288% | .063963 |
| Source intervention | 2.175% | .064415 |

### Verification method

After selection, use the 505 pre-existing draft-assisted lower-tier
answers. The probe never sees the generator draft or a label. On a
temporary passage copy replace a unique whole answer with a stand-in
(preserve units for numbers). On another copy remove its evidence
sentence. Require the primary reader to match the original answer after
normalization and the sentence to have positive relevance. Both readers
must follow the substitution exactly, both answer margins must drop on
deletion and at least one must prefer no answer. Empty controls, repeated
spans and replacement collisions cannot qualify. This tests sensitivity
to the source location, not independent proof of the answer's meaning.

Of 637 development answers, 97 qualified across 41 documents. One
exact rate per document with add-one smoothing gave .784496. Only raise
lower estimates to that rate. Five document-grouped folds improved
general Brier slightly (.196588 to .196575) but worsened general ECE
(11.735% to 11.809%). The fit did not use replay or reserve outcomes.
The frozen trial raised 11 replay forecasts: seven exact, two inexact
on answerable questions and two false accepts. No selected spans changed.

### Independent validation

Collected 168 more offline Qwen3 8B drafts before scoring. Excluded the
previous reserve and the prior short-passage screen. The remaining
reference sample has 32 answerable and eight unanswerable questions,
narrative 32 of each, and SciQ 64 new literal positives. These are
held out from calibration, not necessarily from model pretraining.
All 505 eligible replay decisions and 168 new predictions matched the
direct rerun. Standard and all five reader-only comparisons passed.

| Generator check | Changes vs interval | ECE interval to trial | Brier interval to trial |
| --- | ---: | ---: | ---: |
| Earlier reserve narrative | 1 | 26.968% to 27.049% | .29883 to .30009 |
| Earlier reserve science | 1 | 7.296% to 7.371% | .08893 to .09005 |
| New reference | 1 | 10.628% to 10.776% | .13563 to .13789 |
| New narrative | 0 | 32.539% unchanged | .30745 unchanged |
| New science | 0 | 10.680% unchanged | .11300 unchanged |

Other historical forecasts matched interval, including its existing
failures. The three changed external answers all had incorrect boundaries:
an incomplete parenthetical, a modifier without its noun, and a quoted
term with extra explanatory text. Replacing the entire span can erase
the evidence that the boundaries were wrong. Do not reuse these sets
as fresh validation. The paired replay also exposed one live/cache tie
in batch 4: the largest float below .9 cannot receive a strict increase.
Aligned the live interval check, regenerated that batch, and reproduced
the prior acceptance results without changing answers or thresholds.

### Feasibility check

The broad test (both follow the substitution and at least one reader
abstains on deletion) covers 119 replay answers. Even allowing each
to reach .9 adds at most 8.809 expected hits. With all other scores
fixed, ECE is at least the absolute mean residual:
`(31.573 - 8.809) / 1380 = 1.650%`, above the 1.5% gate. This bound
applies only to this upward-only evidence family and the fixed tier.
The deficit is never a scoring input.

A post-validation diagnostic requiring both original readers to agree
qualified 74 development answers across 38 documents. A conservative
Wilson-style estimate (.629807) would change none of the 75 qualifying
replay or 34 qualifying external forecasts. This is not a second
independent validation or a fix. More evidence is needed for exact
boundaries, especially when plausible shorter and longer spans compete.

### Reproduction

Use the pinned local interval and reserve caches. On a new cache run
`counter933.py drafts`, then `counter933.py paired`, then
`counter933.py 925 development weak-reference weak-narrative 926 0 1 2 3 4 5 validation science reserve independent`.
Probe files contain answer digests and reader measurements, not edited
passages. Use `counterfit933.py --fit` for grouped development,
`--drafts` for replay and all generator checks, `--diagnostic` for the
bound, and `--verify` for direct inference. The full `--checkpoint`
also runs the source audit and reader-only comparisons. Components were
tested separately. Nonzero development and generator exits are expected.

## P0: removing nested draft increases

**Independent gains, failed retention. P1 blocked.** No desktop changes,
promotion, new scientific model or relaxed gate. All 1,275 exact IDs,
1,350 attempts, 1,470 correct refusals, 30 false accepts (10 consensus),
1,380 literal traces and 787/803 high-confidence precision retained.

The interval trial no longer applies an exact-agreement likelihood ratio
to overlapping phrases. Start at the fallback score. For the eligible
nested group below .9, reduce only when the score exceeds every source's
upper estimate. One vote per document within each development source;
use the largest Wilson-style upper bound (z=1.96, 86.5831% limit).
This is a heuristic for fractional document votes, not an interval
guarantee. No source identity, labels or IDs are used when scoring.
The frozen draft gate is still evaluated as a separate comparator.

| Eligible development | Documents | Exact | Grouped Brier, fallback to interval |
| --- | ---: | ---: | ---: |
| General | 35 | 280/377 | .18451 to .18361 |
| Reference | 46 | 27/46 | .30561 to .30148 |
| Narrative | 10 | 2/10 | .50019 to .49127 |

Five folds grouped by document. All three grouped ECE checks also
improved. Development and replay diagnostics informed design. These
are not independent tests. No reserve labels entered fitting.

### New generator validation

288 local Qwen3 8B drafts on unique questions and passages. Reference:
96 distinct SQuAD train articles with passages longer than the previous
weak-answer screen allowed. Narrative: 96 long DuoRC test plots not
in the earlier short-plot evaluation, using fixed leading windows.
Both include 48 unanswerable questions. Science: the next 96 SciQ
validation literal positives, not a multiple-choice or refusal test.
These sources are held out from this calibration fit, not guaranteed
unseen during model training. Do not tune on this reserve.

| Reserve | Exact | ECE previous evidence to interval | Brier previous evidence to interval |
| --- | ---: | ---: | ---: |
| Reference | 37/48 | 8.988% to 8.046% | .11913 to .11355 |
| Narrative | 14/48 | 32.369% to 26.968% | .31422 to .29883 |
| Science | 82/96 | 8.161% to 7.296% | .09494 to .08893 |

Both metrics also beat fallback on each reserve, but only 12/43, 1/23
and 7/94 returned forecasts changed versus fallback. Paired resampling
of returned documents (10,000 draws, seed 933) gave 95% Brier-difference
percentile intervals including zero in all three. Narrative **fails**
against guard (26.794%, .29722). Do not interpret point improvements
as general calibration or accuracy gains.

The previous 124 reference, 80 narrative and 200 literal science checks
now pass against guard, fallback, transfer and the previous evidence
trial. Both targeted weak sets pass against guard and fallback. Four of
six older generator batches (0 through 3) fail at least one comparison.

### Replay blocker

Removed all 363 extra draft-gate increases. Of these, 180 scores also
decreased versus fallback. The same pattern has 319/363 exact on replay
(87.9%) but only 280/377 on general development (74.3%), despite similar
fallback means (83.7% and 84.0%). More clipping cannot correct this.

| Pro replay | ECE | Brier |
| --- | ---: | ---: |
| Previous evidence trial | .662% | .062797 |
| Fallback | 1.971% | .063847 |
| Interval | 2.288% | .063963 |

The fallback sum of predicted probabilities is 27.205 below actual
exact hits on 1,380 returns. ECE is at least the absolute mean residual,
so **no decrease-only change from fallback can pass 1.5%**. To match
the previous evidence ECE requires at least 18.07 additional expected
hits over fallback. Seek independently validated positive evidence of
correct boundaries; do not use the replay deficit to set a bonus.

### Reproduction

Use the local pinned caches described below. On a fresh reserve cache
run `reserve933.py collect` then `reserve933.py paired`. Run
`interval933.py --fit` for grouped development, `--drafts` for all
generator comparisons and replay, or `--checkpoint` for the full check.
This run tested components separately: `--verify-replay` matched all
505 eligible literal answers and forecasts, and the direct reserve
rerun matched all 288 predictions (`--verify-reserve`). All five
reader-only checks passed with the unchanged missing-draft fallback.
Standard `candidate933.py std --check` passed. The combined gate and
replay command must exit nonzero for the reported regressions.

## P0: sentence evidence calibration

**Replay passes. P1 remains blocked. No desktop or model promotion.**
The prior weak-answer cap lost replay calibration. Returning to the draft
gate accounts for nearly all of the recovery. The new evidence adjustment
changes only two of 505 eligible replay forecasts. It does not fix the
draft gate's cross-domain regression.

| Pro replay (1,380 returned) | ECE | Brier |
| --- | ---: | ---: |
| Weak-answer cap | 2.101% | .06403 |
| Fallback | 1.971% | .06385 |
| Draft gate | .6631% | .062804 |
| Evidence trial | .6619% | .062797 |

All 1,275 exact IDs retained, 1,350/1,500 attempts, 1,470/1,500 correct
refusals, 30 false accepts including 10 consensus errors, and 787/803
high-confidence precision. Independently reran all 505 eligible decisions
with the saved reader outputs and generator drafts. Literal answer hashes
and forecasts matched. Standard cached checks and the five reader-only
comparisons passed. No new scientific model was integrated.

The trial changes only the reported confidence of a returned span with
a literal generator draft and a score below .9. Group by the number of
full-passage readers and generator agreeing with the final answer. On a
distinct relevant evidence sentence, both readers must recover the span
for positive support. A negative signal needs two competing reader spans
and both NLI conflict tests. Each document contributes one exact rate
per group. Use the conservative side of a Wilson-style bound (z=1.96,
at least five documents), not a statistical confidence guarantee.
Only three support groups qualified (18, 46, 44 documents); no conflict
group qualified. Do not infer a refusal improvement.

Fit on 637 development answers from 123 documents, excluding two repeated
replay questions. Five-fold document-grouped Brier **worsened** from
.229926 to .230111. All 35 original replay articles are also represented
in development. Replay was inspected during experimentation, not used
as an independent test. Broad odds corrections and penalties based on
weak relevance also failed replay retention. Freeze the trial before
scoring the separate science sample.

| Held-out generator sample | ECE fallback to trial | Brier fallback to trial |
| --- | ---: | ---: |
| Reference 124 | 18.580% to 19.228% | .18517 to .19499 |
| Narrative 80 | 25.466% to 27.518% | .21780 to .24761 |
| New SciQ literal 200 | 10.984% to 11.139% | .12409 to .12582 |

All three match the draft gate but regress against fallback and guard.
The six older generator batches also fail at least one retention gate.
In batch 1 one adjustment improved ECE but worsened draft-gate Brier
from .077504 to .077666. Both enriched weak-answer holdouts match
fallback and pass against guard (only four and three returned answers).

The fresh sample is 200 unique literal-answer questions and passages
from SciQ validation, using new offline Qwen3 8B drafts, not the official
multiple-choice benchmark. 165 exact, 196 returned, 142/151 high correct.
It contains no unanswerable questions. The source audit checks normalized
titles, passages and questions across development, separate validation
and science; this does not establish independence from model training.
Do not tune on these held-out cases. The next P0 issue is the nested-span
confidence increase inherited from the draft gate.

Reproduce with the existing local frozen inputs for blend933 and weak933:

1. On empty support caches, run `support933.py 925 926 development validation weak-reference weak-narrative 0 1 2 3 4 5`,
   then `support933.py gate`. Run `support933.py collect` with the original
   offline generator, then `support933.py science`. Use the original
   pinned extracts for exact replay; regenerated drafts can differ.
2. `calibrate933.py --fit` reports development only. `--drafts` evaluates
   replay and all generator sets. A nonzero exit is required on regression.
3. `calibrate933.py --checkpoint` also runs `support933.py audit`, the
   `--verify-replay` literal check and the five reader-only comparisons.
   This run executed the components separately. Standard uses
   `candidate933.py std --check`.

## P0: targeted weak-answer collection

**P1 blocked. No promotion or desktop changes.** The cap restores the
original guard calibration on both previously failing independent sets
but discards useful gains elsewhere. Do not tune on the new holdout.

Screened 2,133 reference and 552 narrative questions on unused documents.
The reference pool includes up to ten short passages per article; the
narrative pool retains the earlier literal-answer selection. The screen
tests each reader's span as a possible draft without consulting correctness.
It identified 15 reference and 29 narrative questions where the fallback
could increase a weak score without changing the literal answer.
Collected actual offline Qwen3 8B drafts for all 44. Only real draft
forecasts count. The screen is enriched, not a representative sample.

| Split | Questions | Documents | Actual adjusted documents |
| --- | ---: | ---: | ---: |
| Development | 29 | 27 | 9 |
| Held out | 15 | 15 | 3 |

No shared normalized titles, passages or questions between these splits
or with the prior 668-question collection. This is independence from
calibration development, not evidence of exclusion from pretraining.
Each document gets one vote. Combined with three previous development
documents, the fit uses five reference and seven narrative documents.
Shrink the domain exact rate toward the pooled add-one rate with eight
prior votes. The resulting caps are 46.154% and 53.333%, respectively.
They limit only increases below .7, never reduce the original guard
score, and do not apply to changed spans. Of 33 replay forecast changes
between guard and fallback, rerunning both readers' saved predictions
confirmed 26 unchanged answers and seven changed spans.

The previous six generator batches and both prior independent sets pass
against guard. Reference 124 returns to 18.543% ECE and .18468 Brier;
narrative 80 returns to 25.452% and .21761. Compared with fallback,
three older batches regress on ECE or Brier. In the targeted holdout,
only one reference and two narrative documents exercised the rule.
The cap matched guard but failed to retain fallback gains: Brier .12108
to .12756 on four returned reference answers and .07953 to .08961 on
three narrative answers. No answer changes. These samples are too small
to generalize. The original guard comparisons alone do not clear P0.

The 3,000-question Pro replay retains 1,275 exact IDs, 1,350 attempts,
1,470 correct refusals, 30 false accepts, 10 consensus errors and 787/803
high precision. ECE 2.101% and Brier .06403 fail retention against both
the fallback (1.971%, .06385) and draft gate (.663%, .06280). Standard
cached acceptance and all five reader-only checks passed.

On a new cache, run weak933.py with each domain (reference, narrative)
followed in turn by screen, collect and evaluate. Screen and draft files
are local and pinned. Run ceiling933.py --fit for development only,
ceiling933.py for paired replay and draft checks, or add --checkpoint
to include reader-only checks. This run tested the components separately.
The nonzero draft-check exit is intentional until all gates pass.

## P0: document-separated generator calibration

**P1 blocked. No promotion.** The independent fit selected the existing
fallback in both domains, not a new improvement over it. It passes all
six previous draft checks against guard but fails both new checks and
the replay calibration requirement. Keep the previously frozen models.

Collected 668 new Qwen3 8B drafts offline using the existing prompt.
Reference questions came from [SQuAD 2.0 train](https://rajpurkar.github.io/SQuAD-explorer/dataset/train-v2.0.json),
one per label per article. Narrative questions use the remaining long
DuoRC dev windows after the first 340, with at most one per label per
plot. Excluded four reference articles (eight questions) with title
collisions in the plot archives before fitting and scoring. No shared
normalized titles, questions or passages between development (456
questions, 250 documents) and validation (204 questions, 117 documents).
These are independent of the calibration fit, not necessarily of model
pretraining or reader fine-tuning. The SQuAD training set uses single
answer annotations, unlike the multi-answer replay.

Fit a convex blend of the two frozen final forecasts using five folds
grouped by document, minimizing Brier score. Compared fallback, a pooled
weight and separate weights for unanimous and non-unanimous proposals.
Only 41 reference and eight narrative development answers had differing
forecasts. All fits selected zero uplift. Only three development answers
had differing guard and fallback forecasts, insufficient to characterize
the residual error. No validation labels enter the fit. Do not treat
these validation documents as fresh again.

| Fresh generator check | ECE guard to fit | Brier guard to fit | Result |
| --- | --- | --- | --- |
| Reference 124 | 18.543% to 18.580% | .18468 to .18517 | Fail |
| Narrative 80 | 25.452% to 25.466% | .21761 to .21780 | Fail |

No answer changes. One incorrect answer received a higher forecast
from the underlying fallback in each set. The pinned 3,000-row paired
replay retains every exact ID (1275/1500), 1350 attempts, 1470 correct
refusals, 30 false accepts, 10 consensus errors and 787/803 high
precision. Relative to the draft gate, ECE rises from 0.663% to 1.971%
and Brier from .06280 to .06385. The 1.5% ceiling is unchanged.

Reproduce with the pinned data under .build/933, including train-v2.0.json:

1. On an empty collection cache, run fresh933.py development validation
   with the installed local model. Run blend933.py development validation
   0 1 2 3 4 5 to generate paired prediction snapshots. Existing raw
   drafts and prediction files are never overwritten.
2. Run blend933.py --fit for development only. Run blend933.py --drafts
   for the paired replay and all eight generator-assisted comparisons.
   The nonzero exit is expected. Cached features contain answer digests,
   not source text. Both endpoints must have identical decisions.
3. Run blend933.py --checkpoint to also run the five reader-only checks.
   This round ran the two components separately. Reader-only predictions
   are identical between endpoints because there is no draft vote.

## P0: missing drafts and transfer

**Reader-only regression fixed in offline trials. P1 remains blocked.**
No desktop changes, label edits, relaxed thresholds or model updates.
Run reference933.py --checkpoint for the draft-gate replay and all 11
validation comparisons. This round ran the component checks separately.
The aggregate exit logic is unit tested. A pass from draftgate933.py
alone covers the replay only. Use fallback933.py for the ablation.

Both trials preserve all 1,275 exact IDs, 1,350 attempts, 1,470 correct
refusals, 30 false accepts (10 consensus), 1,380 literal traces and
787/803 high precision on the 3,000-question replay. The frozen
constituent CSV is now a mandatory retention comparison.

| Pro replay | ECE | Brier | Result |
| --- | ---: | ---: | --- |
| Previous constituent | 1.877% | .06337 | Fail |
| Missing-draft fallback only | 1.971% | .06385 | Fail |
| Fallback with draft gate | 0.663% | .06280 | Pass |

The fallback skips the extra pooling step without a usable draft;
literal answer selection and phrase-specific scoring remain independent.
The broader trial also requires both readers to have positive margins
before applying an additional adjustment below .9. The peer must have
whole-word containment in either direction with each of the draft,
primary and selected span. It borrows the smoothed likelihood ratio for
exact three-way agreement on 925 (95 correct, 22 incorrect vs 426/196).
This is a heuristic chosen after replay diagnostics, not an independent
estimate for nested spans. It proved too aggressive on other sources.

### Reader only

Against guard, the draft gate restored the same forecasts on all 400
reference questions, 235 external questions and 142 reserved questions.
For explicitly narrative collections with generation disabled, also
tested the existing frozen transfer933 profile after selection. It is
not used for reference questions or for blank individual drafts in
generator-assisted runs. No answers, refusals or high-tier IDs changed.

| Sample | Guard ECE / Brier | New ECE / Brier | High precision |
| --- | --- | --- | --- |
| Reference 400 | 4.336% / .11048 | 4.336% / .11048 | 70/72 |
| External 235, narrative | 22.211% / .24566 | 13.644% / .20895 | 27/33 |
| Reserved 142, narrative | 31.075% / .31081 | 15.135% / .19974 | 8/12 |

The narrative improvements do not establish reliable absolute precision.
The new set uses the next 120 eligible long DuoRC dev windows after
the previous 220, excluding earlier titles and questions. 101 documents
contributed 97 answerable and 45 unanswerable questions. The other
new batch uses the second 100 questions per label from shared-article
batch 4. Source selection and offline Qwen3 8B drafts are pinned.
Neither sample should be counted as fresh again.

### With generator drafts

Each entry is ECE percent / Brier. Run reference933.py --fallback
with the option shown to compare both trials to guard. No answers
changed on any set. The fallback alone passes all six against guard,
but cannot be combined with the broader trial's replay metrics.

| Batch | Guard | Fallback | Draft gate | Gate result |
| --- | --- | --- | --- | --- |
| 64 (default) | 17.644 / .16877 | 17.644 / .16877 | 18.227 / .17503 | Fail |
| 128 --validation | 5.026 / .08552 | 3.127 / .07765 | 3.779 / .07750 | Pass |
| 208 --final | 3.594 / .06389 | 3.594 / .06389 | 3.071 / .06691 | Fail |
| 200 --boundary | 6.581 / .10114 | 5.507 / .09884 | 6.231 / .10190 | Fail |
| 200 --transfer | 3.544 / .07104 | 3.492 / .07067 | 4.185 / .07864 | Fail |
| 142 --reserved | 29.169 / .29298 | 29.169 / .29298 | 29.957 / .29843 | Fail |

The previous constituent result on --boundary (5.142 / .09450) was
better than either new trial. Keep that regression visible. The next
calibration fit needs independent draft-assisted development data,
not additional tuning on these validation labels.

## P0: reader alignment and literal phrases

**P1 blocked. Neither candidate promoted.** No desktop, threshold or label
changes. Run aligned933.py, then constituent933.py (or --check for each
cached replay). The second gate also checks the pinned aligned CSV.
All four rows below use the same 3,000 Pro questions, 1,350/1,500
answerable attempts, 30 false accepts, 10 consensus false accepts and
1,380 literal traces. No lost exact, attempt, refusal or high-correct IDs.

| Offline trial | Exact / 1500 | High correct | ECE | Brier |
| --- | ---: | ---: | ---: | ---: |
| Guard | 1256 | 785/803 | 0.925% | .06912 |
| Previous boundary | 1260 | 785/803 | 0.915% | .06784 |
| Aligned | 1260 | 785/803 | 0.900% | .06781 |
| Constituent | 1275 | 787/803 | 1.877% | .06337 |

Aligned keeps all four recoveries. When two positive readers disagree
and neither matches the returned span, do not transfer the draft's
agreement with a discarded span. Permit pooling when the peer and draft
both support the final span. This removes the only change on the 208
questions. The aligned replay fails only the 1,275 exact target.

Constituent adds 15 exact matches by selecting nested literal phrases
on supported single-passage answers, never by accepting refused cases.
It preserves the larger span for inspection. For low forecasts on
changed answers, the 925 proxies are nested peer proposals (324/479)
and nested drafts (253/411) with positive peer margin, add-one smoothed.
These proxies do not estimate the success rate of the individual rules.
The replay is underconfident by about 25.9 expected correct answers.
It fails both the 1.5% ECE ceiling and paired non-regression. No global
offset: a separate no-draft pilot (batch 5, 400 questions) found the
opposite direction below .9 (83 correct vs 89.16 expected). The pilot
used an earlier experimental revision and is not a release check.

Run reference933.py --paired alone and with --validation, --final and
--boundary separately. Against guard, both trials passed all four.
ECE on 64/128/208/200 questions was 17.644/3.127/3.594/5.142 percent,
Brier .16877/.07765/.06389/.09450. No answer changes, respectively
0/4/0/2 changed forecasts. The 208 check retained 83 exact, 90 attempts,
101 correct refusals and 48/49 high precision. These are reused diagnostics.

**Reader-only non-regression failed for both candidates.** Against guard
on the newly evaluated batch 6 (reference933.py --reader-check; 400
question-disjoint cases on shared articles), ECE rose from 4.336% to
4.507%, Brier .11048 to .11169. Exact 152, attempts 170, refusals 186,
high 70/72. On the previously used 235-question external DuoRC sample
(reference933.py --external) ECE rose from 22.211% to 22.719%, Brier
.24566 to .25005. Exact 52, attempts 74, refusals 107, high 27/33.
Three forecast changes on each set, zero answer changes. Neither sample
validates the new span rules. Do not reuse batch 6 as fresh validation.

### Independent source review

Run audit_spans933.py, optionally with --additional. Qwen3 14B
(digest bdbd181c33f2) saw only the passage and question, not labels
or proposed answers. This is a second model of the same family, not
human adjudication or new independent ground truth. The original four
all match published spans. The reviewer agreed in substance on all four:
one identical answer (CYCLADES), two omitted leading words ("that" and
"by"), one added the imperial equivalent (120 m / 390 ft). The fee
description is conditional on billable services.

The additional 15 are replay-guided, not independent accuracy gains.
One of the 19 recovered normalized question/passage pairs also appears
in 925: Rankine cycle heat rejection. 925 marks it unanswerable;
926 and the blind reader say "in the condenser", literally in the text.
Keep both labels and report the conflict. The additional review also
found alternate targets for physician interests and protest goals,
an abstention on the policy question, a nonliteral reconstructed river
name by the reviewer and a citation-needed aviation claim. Do not use
these reviewer outputs as labels. Independently annotated new passages
covering these transformations are still needed.

## P0: rescoring shortened answers

**Experimental only. P1 blocked.** Run boundary933.py after guard933.py
and focus933.py, or add --check for the cached replay. The gate pins
both preceding CSVs. All four narrowed answers survived, bringing
Pro to 1260/1500 (84%), still 15 short. Relative to guard, no lost
exact, attempted, correct refusal or high-correct IDs. Attempts 1350,
false accepts 30, high precision 785/803. Replay ECE 0.925% to 0.915%,
shared Brier .06912 to .06784. These numbers are for one candidate.

None of the four exact rules fired in 925. For shortened answers the
proxy is a lower-tier literal draft nested inside a different primary
span with positive peer margin. Of drafts retaining at least half the
words, 16/22 were exact; otherwise 16/31. Use add-one smoothing.
Separately, low forecasts on eligible unchanged answers are pooled
toward the lower-tier development rate (426/622 before smoothing).
Compare original reader spans before reranking. Positive competing
readers and long primary answers require agreement with the draft or peer.
The weight, eligibility criteria and length limit were selected with
replay and earlier holdout diagnostics. Do not treat these as new tests.

Run reference933.py --rescore against guard, then repeat with
--validation, --final and --boundary separately. For the new batch,
first run reference933.py collect --boundary once with the local model.
The frozen candidate was scored on the first 100 cases per label in
batch 4. Those 200 questions are disjoint by normalized question, not
by article. Do not reuse them as fresh data.

| Questions | ECE: guard to boundary | Brier: guard to boundary | Changed forecasts | Result |
| --- | ---: | ---: | ---: | --- |
| 64 | 17.644% to 17.644% | .16877 to .16877 | 0 | Pass |
| 128 | 5.026% to 3.127% | .08552 to .07765 | 4 | Pass |
| 208 | 3.594% to 3.622% | .06389 to .06371 | 1 | Fail |
| 200 reserved | 6.581% to 5.142% | .10114 to .09450 | 2 | Pass |

The 200-question sample retained 80 exact answers, 89 attempts, 97
correct refusals and 47/48 high precision. No answers changed on any of
the four checks, so they do not independently establish the accuracy
of the four span changes. Only two forecasts changed on the new set.
The 208-question ECE increase, exact shortfall and unresolved Toulouse
annotation conflict preclude promotion. Keep the guard frozen.

## P0: constituent confidence

**Offline only; P1 blocked.** Run boundary933.py after guard933.py and
focus933.py. The gate pins both snapshots and requires retention of the
four additional exact IDs as well as the guard's calibration, coverage,
correct refusals and high-confidence performance. Neither frozen trial
is modified. No changes to desktop defaults or benchmark labels.

The four transformations had no direct matches in 925. For shortened
spans use the smoothed exact rate of a broader proxy: lower-tier
answers where a literal draft is nested in the primary answer, the
normalized spans differ, and the peer has positive margin. The draft
was exact in 16/22 cases retaining at least half the words and 16/31
otherwise. These are small proxy groups, not independent validation.
For unchanged answers below the development lower-tier rate (426/622
before smoothing), pool eligible low forecasts toward that rate with
weight 3/4. Check agreement before reranking. A positive competing
peer or a long primary answer requires a matching draft or peer.
Do not adjust forecasts in the high tier.

The mixing weight, eligibility rules and candidate selection used
replay diagnostics and the 64/128/208 checks. Those are regression
checks, not fresh evidence. Use reference933.py --rescore alone,
then with --validation and --final. The separate --boundary check uses
the first 100 questions per label from batch 4, held out by question,
not article. Run reference933.py collect --boundary once to generate
the pinned local drafts. The model was frozen before scoring that
sample. Do not use these questions as fresh validation again.

## P0: guarded reference calibration

**Offline only, P1 blocked.** Run guard933.py after consistency933.py.
The guard leaves forecasts at or above 80% unchanged and caps increases
at 80%. It withholds boosts for negative-margin peers on already likely
answers. For disagreement it uses development counts from 925: a
smoothed ceiling for disputed partial matches and partial pooling for
strong primary spans without a confirming draft match. These are
heuristics; the original correction uses correlated signals. The 926
replay and both earlier draft checks informed rule selection, so do not
interpret them as independent evidence.

The Pro guard replay retains 1256 exact, 1350 attempts, 30 false accepts
and 785/803 high precision. ECE fell from 0.966% to 0.925%, clearing
the 0.936% ceiling. Shared Brier .06918 to .06912. All frozen paired
retention checks passed. Still 19 short of 1275; no release.

Run reference933.py --guard, also with --validation and --final.
For the last set, first use reference933.py collect --final once with
the same local model. All three draft caches are pinned. The first two
samples return to the pre-regression forecasts exactly. Guard rules were
frozen before evaluating the final 208 questions (104 per label, held
out by normalized question, not article). These exhaust the remaining
questions in batch 3. Do not reuse this batch as new validation.

| Reference sample | ECE: anchor / consistency / guard | Brier: same order |
| --- | ---: | ---: |
| 64 | 17.644% / 18.242% / 17.644% | .16877 / .17606 / .16877 |
| 128 | 5.026% / 7.273% / 5.026% | .08552 / .08817 / .08552 |
| 208 | 6.532% / 3.602% / 3.594% | .06574 / .06542 / .06389 |

On the last sample, all three returned the same 93 answers: 83 exact,
90 answerable attempts, 101 correct refusals, 48/49 high precision.
Ten guard forecasts differed from anchor. Small sample; no claim of
statistically significant improvement. The previous 400-question
draft-free check remains blocked by the Toulouse label conflict.

**Rejected boundary experiment:** focus933.py after guard933.py, and
reference933.py --focus --final for regression only. Four answers
improved by narrowing a verified span to a literal constituent while
keeping the original span as evidence. This trial reuses the original
confidence, not a newly fitted probability for the narrowed answer.
1260/1500 exact (zero lost), 1350 attempts, 30 false accepts, high
785/803, shared Brier .06912 to .06901. ECE worsened to 1.172%.
No answers changed on the 208-question check, so it does not confirm
the new boundaries. Do not combine this accuracy number with the
guard's calibration score. The guard remains the preferred experiment.

## P0: reference consistency

**Not approved.** Run consistency933.py after anchor933.py. The new
reference trial remains isolated from the desktop and narrative profile.
It checks literal span alternatives from both readers against the draft,
and retries weak answers only with agreement in the passage and isolated
sentence and entailment of the statement formed from the question.
Lower-tier support counts come from 925. The proposed confidence lift
combines correlated signals; the validation results below reject it.
The 926 replay informed development and is not independent validation.

The full Pro replay gained seven exact answers (1249 to 1256/1500) and
two attempts (1348 to 1350), with zero lost exact, attempted, refusal
or high-correct IDs. False accepts stayed at 30 and high precision
at 785/803. ECE went from 1.110% to 0.966%, shared Brier from .07143
to .06924. Still short by 19 exact answers and 0.030 percentage points
of ECE. The gate is not relaxed by the relative gains.

Run reference933.py collect, then reference933.py, and repeat both
with --validation. This uses local Qwen3 8B and the extraction prompt
in Academic.swift. The pinned draft snapshots are in the ignored local
cache. These are unused questions from batch 3 on shared articles, not
independent documents. The second batch was reserved for validation.

| Pro vs anchor | ECE | Brier | Exact | High correct |
| --- | ---: | ---: | ---: | ---: |
| 64 questions | 17.644% to 18.242% | .16877 to .17606 | 21/32 | 18/19 |
| 128 questions | 5.026% to 7.273% | .08552 to .08817 | 47/64 | 31/32 |

No answer changes in these two samples. Five and fourteen forecasts
changed respectively. Neither sample independently confirms the new
answer recoveries. Both calibration comparisons fail.

The live Toulouse regression test in test_consistency933.py requires
identical abstentions, a literal quote and a population distinction for
both paraphrases, with and without a draft. The source supplies the
Protestant count, not a separate count for Huguenots. The behavior is
consistent, but the two official labels cannot both be satisfied by
the same answerability decision. No label or denominator was changed.
The earlier 400-question check still loses that one exact answer
(156 to 155) and attempt (169 to 168); 188 correct refusals unchanged.
Keep the adjudication request and P1 block open.

## P0: cross-domain confidence

Offline experiment only. The caller must explicitly declare a narrative
collection. Only Pro reader-only results from document933 are adjusted.
There is no automatic genre inference, fallback to narrative on unknown
input, or use of filenames, IDs or labels to select a forecast. Academic,
reference, Standard and draft-assisted decisions retain their own
forecasts. No shipping change. Keep all previous release requirements.

Use ParaphraseRC_train.json and ParaphraseRC_dev.json from the same
revision as the test file below in .build/933/duorc-{train,dev}.json.
Run transfer933.py with the bundled Python for train, dev, test, long,
fit and evaluate, in that order. The four collection steps cache features
without source text. Evaluation verifies the model against a fresh fit.
Use transfer933.calibrated_result only after answer selection.

Training excludes all test documents. The short dev check excludes
both train and test. Block by document ID, normalized title or plot
and by question ID or normalized wording in addition to the previous
corpus checks. Train on 902 questions from 606 documents; select the
regularization penalty in five document-grouped folds using the
333 training answers from 297 documents. A regularized direct estimate
starts at tier midpoints with the original forecast as a feature. A second
estimate uses observed success rates, shrinking sparse reader agreement
groups toward confidence bands and tier means. Select band count by
grouped Brier. Average the two estimates equally. Keep refusals and the
90% boundary fixed. Neither model nor the blend is shipped.

The old test and short dev sample informed method selection and are
regression checks only. The independent long sample is from the same
task, not another academic corpus. It uses disjoint dev documents longer
than 1800 characters, a leading 1200-1800 character window ending at
a sentence boundary, and the same literal-answer and refusal rules.
Freeze transfer933-pro.json before scoring the long sample. Compare
with candidate933 and document933 on all and shared answers. Require
no increased ECE or Brier, no lost correct answers, correct refusals,
attempted answerable cases or correct high-tier IDs, and no high-tier
precision loss. The 95% intervals resample documents with returned
answers 2,000 times, paired across forecasts. They are diagnostic.

| Sample | Questions / documents | ECE: pre-regression / document / blend | Brier: same order | High correct |
| --- | ---: | ---: | ---: | ---: |
| Original external | 235 / 161 | 21.32% / 22.21% / 13.64% | .23984 / .24566 / .20895 | 27/33 |
| Short dev | 138 / 88 | 23.60% / 28.22% / 16.63% | .28098 / .28876 / .27207 | 7/11 |
| Longer documents | 281 / 184 | 19.17% / 19.90% / 11.45% | .21935 / .23108 / .18878 | 18/21 |

All three relative checks pass. On longer documents, 68 answers were
returned, including 43 exact and 6 false accepts. Relative to document933,
the 95% intervals for ECE change (-17.77 to +6.66 percentage points)
and Brier change (-.10766 to +.02140) include zero. These data do not
establish a general improvement. Preserving high-tier membership also
preserves poor high-tier precision on this task. No release approval.
The previous 400-question reference check still loses the disputed
Toulouse answer. Do not change its label or omit it from the gate.

**Reference replay remains blocked.** After the external checks, run
anchor933.py with the frozen document-pro.csv available. The generator
and both readers must support the literal span; a matching extent or
event sentence must survive the remaining evidence checks. The spatial
extent recovered one answer; a reconstruction with a high contradiction
score stayed refused. These rules were informed by replay diagnostics
and are not validated by the draft-free narrative tests.

Pro: 1249/1500 exact and 1348/1500 attempted, both up one, zero lost
IDs, 30 false accepts and 785/803 high precision unchanged. ECE moved
from 1.128% to 1.110%, with identical shared Brier (.07144). Still
26 exact answers and 0.174 percentage points of ECE from the thresholds.

## P0: document-disjoint Pro validation

**Rejected. No P1 or promotion.** Run document933.py after the scope
trial, disjoint933.py for a separate general-reader gate and blind933.py
model for an optional local second opinion. The combined decision requires
all gates, including the previous holdout. The scope CSV is hash-pinned.

Pro replay: 1247 to 1248 exact, 1346 to 1347 attempted, 30 false
accepts and 785/803 high precision unchanged. No paired losses against
scope. ECE 1.273% to 1.128%, shared Brier 0.07166 to 0.07148. Still
27 exact answers below target and 0.192 percentage points above the
original calibration ceiling. The event correction requires both readers
and a matching clause before moving a location modifier. The additional
confidence pooling uses 925 rates on peer-supported primary spans outside
the earlier compact group. The new calibration failed external testing.

To repeat the previous batch comparison with bundled Python from this
directory, run `python -c 'import holdout933 as h, document933 as d; raise SystemExit(not h.evaluate(trials=(h.candidate933,d)))'`.

The external source is the [DuoRC ParaphraseRC test set](https://raw.githubusercontent.com/duorc/duorc/f8520942ea5e98e135e1eae0f6851db86d3407d9/dataset/ParaphraseRC_test.json).
Store it in .build/933/duorc-test.json. Both source and selected rows
are SHA-256 pinned. Only complete plots up to 1800 characters, at most
one literal-answer and one unanswerable question per document. Exclude
normalized duplicate titles, plots and questions and screen against
prior SQuAD, QASPER, SciFact and SciQ material (where available).
This is a custom, reader-only cross-domain check, not an official score,
an academic certification or proof of exclusion from model pretraining.

Against candidate933, 161 new documents, 235 questions: both versions
52/121 exact, 74/121 attempted, 107/114 correct refusals and 27/33 high
precision. No answer changes. Fourteen forecasts changed; ECE 21.323%
to 22.211%, Brier 0.23984 to 0.24566. Fail. Do not tune on this sample.
On the previous shared-source batch 2, 156 to 155 exact, 169 to 168
attempts, 188/200 correct refusals unchanged, ECE 3.970% to 3.770%,
Brier 0.10833 to 0.10965. Fail. Neither sample contains the event
modifier pattern; fixing its sentence-level recheck does not affect them.

Local blinded review: Qwen3 14B, separate from the 8B generator but
same model family. Four isolated requests using only title, passage
and question, no labels or prior outputs. It marked all four supported.
The identical Toulouse quote reports Protestants, not explicitly
Huguenots. The Harvard quotes establish occupations but not attendance.
These are unresolved, not human adjudications. No official labels or
scores changed. Run blind933.py worksheet once to create a local
review-worksheet.json under .build/933; a reviewer must supply verdict
(supported, ambiguous or unsupported), literal quote and rationale.
Use blind933.py check to validate completeness, not correctness.

## P0: Pro scope and metadata trial

Offline only; P1 remains blocked. Keep 6f549a6 as the frozen recovery
comparison. Run scope933.py after the recovery replay below, then
holdout933.py. The --check flag on scope933.py only rescores the CSV.
The gate checks both previous trials and the original P0 checkpoint;
the recovery CSV is SHA-256 pinned. Standard is unchanged.

The trial uses article metadata for failed name checks only, never
as the answer passage. This is additional input compared with paragraph-only
replay. Inspect title attribution before considering deployment. Condition,
population and institutional scope checks target ambiguous evidence.
No official labels change. For short, high-margin primary spans below
the high tier, low forecasts are averaged with the smoothed 925 success
rate for the corresponding reader agreement group. The method was
selected after replay diagnostics; 926 is not an independent test.

Question-level holdout: 200 answerable and 200 unanswerable SQuAD 2.0
questions per batch, ordered by hashed ID, excluding IDs and normalized
questions in 923 through 926 and earlier batches. Existing annotations,
shared articles and passages, no generator drafts. This tests paired
reader behavior, not new documents or end-to-end generation. The first
two batches were used to reject earlier adjustments: the first increased
Brier and the second increased ECE. Use batch 2 (zero-based) for this
version. Do not reuse it as fresh evidence for subsequent changes.

**Rejected.** Pro replay gained six exact answers and attempts with no
paired losses (1247/1500 exact, 1346 attempted), 33 to 30 false accepts,
779/797 to 785/803 high precision, 1.279% to 1.273% ECE. Shared Brier
improved from 0.07262 to 0.07196. Still 28 short of 1275 and above the
0.936% ECE baseline. All six gains depend on title metadata. Two are
names from a list of people: the university title alone does not prove
attendance. Require section-level attribution before relying on these.

Batch 2 failed: 156 to 155 exact, 169 to 168 attempts, 188/200 refusals
and 75/77 high precision unchanged. ECE 3.970% to 3.674%, Brier 0.10833
to 0.10896. Nine forecasts changed, one answer changed. Question
57111428b654c5140001fb01 asks how many Huguenots were killed in Toulouse
and has three agreeing span references. Replay 5ad24600d7d075001a428acc
substitutes "slain" for "killed" on the identical passage and is labeled
unanswerable. The local count is for Protestants. The new population
rule refuses both, gaining a replay refusal but losing a holdout answer.
Do not fit to the verb distinction. Seek independent adjudication and
document-disjoint validation before promotion.

## P0: general recovery candidate

Offline only. Standard passes the paired replay; Pro fails. P1 remains
blocked. No changes to shipped profiles or independent academic fits.

| Review trial to candidate (926) | Standard | Research Pro |
| --- | ---: | ---: |
| Exact / 1500 | 1158 to 1158 | 1236 to 1241 |
| Attempted / 1500 | 1300 unchanged | 1340 unchanged |
| False accepts / 1500 | 31 to 29 | 34 to 33 |
| ECE | 1.577% to 0.969% | 1.479% to 1.279% |
| Shared Brier | 0.07755 to 0.07733 | 0.07569 to 0.07315 |
| High-confidence exact / returned | 677/691 unchanged | 779/799 to 779/797 |

No lost exact answers, correct refusals, answerable attempts or correct
high-tier answers by ID. Pro needs 1275 exact and at most 30 false
accepts. It clears the absolute ECE cap but misses the 1808f41 baseline
by 0.343 percentage points; shared ECE also rises from 1.105% to 1.279%.
Ten Pro consensus false accepts remain. Keep all official labels.

The candidate checks category, synonym and explanation scope. New span
boundaries require one literal alternative with positive support from
both readers. For lower-tier disagreements, Standard uses short peer
alternatives and Pro separates draft and peer support for the selected
answer. Smoothed support counts come from 925. Source articles overlap;
926 error review and diagnostic comparisons informed the rules. This
is regression testing, not an independent estimate of generalization.
The prior QASPER checks do not validate these new rules.

After the review and 925 cache steps below, run candidate933.py EDITION
for std and pro with the bundled Python. Append --check to rescore the
saved replay against both checkpoints. Run unittest discover -p 'test*933.py'
and test933.py --probes separately. Do not promote on replay alone.

## P0: evidence-conditioned calibration

**Offline experiment only. P1 blocked.** No desktop profile, generator,
answer-selection rule, high-confidence threshold or benchmark label
changed. Models are pinned in conditioned933-{std,pro}.json. The dev
key is for academic evidence; 925 is for the general paired replay.

The academic evaluation uses the separately released
[QASPER v0.3 test archive](https://qasper-dataset.s3.us-west-2.amazonaws.com/qasper-test-and-evaluator-v0.3.tgz)
and its existing annotations ([Dasigi et al., 2021](https://aclanthology.org/2021.naacl-main.365/)).
It is a custom text-only subset, not the official full QASPER score.
The archive is hash-checked. Exclusions include training and development
paper IDs and titles, prior benchmark questions and verbatim passages,
duplicate questions, disputed answerability, and cases without a usable
single-span text reference. For answerable questions the input is an
annotator-supplied evidence passage containing the span. For unanimous
unanswerables it is the paragraph with greatest lexical overlap. No
generator draft is provided. This is not full-paper retrieval testing,
fresh human grading of model outputs or the independent PDF suite.

Each edition fits a regularized correction to the original forecast
within its original confidence tier, using reader agreement and
competition, answerability, entailment, contradiction, relevance,
draft agreement and span length. Five document-grouped folds select
the penalty using ECE plus Brier. Refusals are excluded from both
metrics. Intervals use 2,000 paired document bootstrap replicates;
negative changes favor calibration. No test labels enter the fit.

| Held-out QASPER: 312 papers, 550 questions | Standard | Research Pro |
| --- | ---: | ---: |
| ECE before to after | 7.779% to 6.344% | 13.721% to 6.036% |
| Brier before to after | 0.19588 to 0.17497 | 0.23065 to 0.19295 |
| Attempted / 483 answerable | 288 | 290 |
| Exact / 483 answerable | 91 | 97 |
| False accepts / 67 unanswerable | 9 | 4 |
| High-confidence correct / returned at >=90% | 2/2 | 0/0 |

Paired 95% bootstrap intervals for Brier change were [-0.02837,
-0.01343] and [-0.06098, -0.01328]. ECE change intervals included
zero ([-5.46, +2.14] and [-12.20, +0.26] percentage points).
The academic high tier is too small to estimate precision reliably.
These results support continued testing, not deployment.

The separate general fits increased replay ECE to 5.113% and 5.715%.
They are diagnostic only. The retained offline path conditions only
explicit academic inputs. Across the two general replays all 6,000
trial outcomes and high-tier assignments matched, including six Pro
exact recoveries and 11 corrected refusals. Coverage stayed at
1,300/1,500 and 1,340/1,500; high precision at 677/691 and 779/799.
General ECE remains 1.577% and 1.479%, above 1808f41 retention limits.
Pro still needs 39 exact answers in the trial, and 31 and 34 false
accepts exceed the maximum of 30. Both gates correctly exit 1.

Reproduction from desktop/macos with the bundled evaluation runtime:

1. Put the linked archive at `.build/933/qasper-test.tgz` and run
   `review933.py` to generate the original offline trial results.
2. For each EDITION (std, pro) run `academic933.py EDITION STEP`
   with STEP in order: dev, 925, fit, 926, test, evaluate.
3. Run `test_academic933.py`, `test_checkpoint933.py` and
   `test933.py --probes`. Nonzero evaluation blocks promotion.

## P0: calibration retention after 3b64da1

**Not promoted.** The trial retains the six Pro exact recoveries, 11
corrected refusals and all high-tier memberships. The paired check
now pins ordered IDs, exact/refusal outcomes, categories, traces and
the 90% tier flag. The trial remains separate from desktop behavior.

| Returned-answer ECE | Standard | Pro |
| --- | ---: | ---: |
| Required: no worse than 1808f41 | 1.346% | 0.936% |
| Unmodified offline trial | 1.577% | 1.479% |
| Historical tier adjustment (rejected) | 4.350% | 5.058% |

Run `reliability933.py EDITION` for std and pro with the local model
runtime, then `reliability933.py EDITION --report` after generating
the review CSVs. The first step collects 2,000 frozen questions from
924 and 1,000 from 923 per edition. Question IDs are disjoint from
925 and 926, but the source articles overlap. The second fits two
regularized within-tier offsets on 924, validates on 923 and tests
the pinned trial without modifying its CSV. Exit 1 blocks promotion.

On 923 the adjustment decreased ECE from 3.558% to 3.347% Standard
and from 3.254% to 2.502% Pro, but Pro Brier worsened from 0.09280
to 0.09319. Below 90%, forecasts on the pooled historical questions
exceeded actual accuracy by 6.01 and 6.47 percentage points. The
review replay was mostly underconfident. A diagnostic applying
shrunken per-decile corrections only where both older sets agreed on
the residual sign also regressed (4.19% and 4.03% replay ECE).
Neither method ships. Do not derive offsets from 926 outcomes.

## P0: review of 1808f41

**P1 blocked.** The default verifier stays on the pinned 1808f41
behavior. See [the source review](REVIEW-1808f41.md) for all 76
flagged responses across 43 questions. Review judgments do not
override labels, consensus flags, thresholds or scoring. They are
not independent human certification.

From desktop/macos with the local model runtime and benchmark data,
run `review933.py` for the isolated extraction and refusal trial. It
writes `.build/933/review-{std,pro}.csv`, compares both editions
to the pinned replay and exits nonzero on a failed paired gate.
It does not use native suite logs to certify the trial. Run the
regular P0 replay and `release933.py --p0` separately for release
checks. The same questions informed rule design, so this is not
a held-out estimate.

| Metric | Standard default to trial | Pro default to trial |
| --- | ---: | ---: |
| Exact / 1,500 | 1,158 unchanged | 1,230 to 1,236 |
| Attempts / 1,500 | 1,300 unchanged | 1,340 unchanged |
| False accepts | 36 to 31 | 40 to 34 |
| Returned-answer ECE | 1.346% to 1.577% | 0.936% to 1.479% |
| Shared Brier | 0.07760 unchanged | 0.07639 to 0.07566 |
| Exact at confidence >=0.9 | 677/691 unchanged | 778/798 to 779/799 |

The trial lost no exact answers, answerable attempts or correct
refusals by ID. It fixed Pro rows 208, 769, 879, 999, 1308 and 1322.
New refusals were all rated unsupported: both editions 1853, 2040,
2585 and 2793; Standard 2667; Pro 1905 and 2559. The remaining
unsupported rows are Standard 1779 and 2246 and Pro 2017.
The ten Pro consensus errors remain. Both editions failed overall
ECE retention; Pro also failed shared ECE (1.090% to 1.479%).
Do not promote. Both default CSVs reproduced their pinned hashes.
45 verifier tests, three checkpoint tests and three 200/200 citation
probes passed. Science scores remained below target; independent PDF
review remains open. No fresh native integration run or DMG build.

An earlier experiment also raised confidence after both readers
repeated a span on the surrounding sentences. That increased ECE
to 1.672% Standard and 1.193% Pro and worsened Standard shared
Brier. The extra confidence adjustment was discarded.

## P0: literal boundaries and refusal checks

**Source only. P1 blocked.** The pinned comparison is now a3feb5b.
The previous references remain hash-checked. Acceptance thresholds,
question IDs and labels have not changed. These questions informed
the rule design and calibration method selection. Gains on this replay
do not establish generalization to unseen documents.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,152 to 1,158 | 1,222 to 1,230 | 1,140 / 1,275 |
| Attempts / 1,500 | 1,297 to 1,300 | 1,337 to 1,340 | 1,275 / 1,320 |
| False accepts / 1,500 | 42 to 36 | 48 to 40 | <=30 |
| Returned-answer ECE | 1.348% to 1.346% | 1.171% to 0.936% | <=2% / 1.5%, no increase |
| Shared-answer Brier | 0.08011 to 0.07898 | 0.07957 to 0.07840 | no increase |
| Exact at confidence >=0.9 | 676/691 to 677/691 | 776/796 to 778/798 | >=97%, no decrease |

No previously exact answer, answerable attempt or correct refusal
was lost by ID. Three newly answered questions were exact in each
edition. Pro gained five more exact spans, leaving 45 to target.
The ten Pro consensus errors remain. The P0 gate exits 1.

Strict 3.0 checks whether an asserted majority, ranking, introduction,
debut, route or contrast is actually stated. Source-bound alternatives
can restore an acronym definition, a qualified range, a citation label
or an omitted part of an answer. A spelling retry requires a labelled
locality or a formal title; no new fuzzy person matching was added.

Below 90%, the sentence-confirmation heuristic uses a complementary
log-log transform within the lower tier. When Pro's full-passage
readers disagree, the primary reader alone confirming the answer in
isolation is a separate event from both readers confirming. Reproduce
its counts using `calibrate_p0.py pro --confirm --primary-only` on
925 development data. Neither signal changes selection or refusal.
The ratios describe development observations, not independent votes
or a guarantee that an individual answer is correct.

43 verifier and two checkpoint tests passed. Each of three probes
located 200/200 PDF citations without relocation. Both science runs
retained SciFact 119/188, QASPER 51 and 59/250, and SciQ 202 and
213/250, still below the targets. The final route and contrast rules
matched no science questions. Native suite logs predate this change;
no native rebuild or independent PDF certification in this pass.

## P0: Pro recovery and evidence scope

**Source only. P1 blocked.** The paired reference is now daad850. The
thresholds are unchanged. Error analysis used the replay questions, so
these are regression results, not independent estimates of accuracy.

Strict 3.0 checks which entity, quantity or list item a statement
describes. It can recover a literal phrase boundary when both readers
support the alternative and the draft matches it. No generated text
is substituted for source evidence.

For unchanged primary spans below 90% confidence, both readers can
confirm the extraction on the isolated evidence sentence. Confirmation
adjusts reported confidence within that tier only. It does not change
the selected answer or refusal. Reproduce the smoothed likelihood
ratio inputs from the separate 925 development split with
`calibrate_p0.py std --confirm` and `calibrate_p0.py pro --confirm`.
This is a heuristic; the readers are not independent.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,146 to 1,152 | 1,211 to 1,222 | 1,140 / 1,275 |
| Attempts / 1,500 | 1,290 to 1,297 | 1,330 to 1,337 | 1,275 / 1,320 |
| False accepts | 49 to 42 | 56 to 48 | <=30 |
| Returned-answer ECE | 1.430% to 1.348% | 1.190% to 1.171% | <=2% / 1.5%, no increase |
| Shared-answer Brier | 0.08245 to 0.08221 | 0.08462 to 0.08223 | no increase |
| Exact at confidence >=0.9 | 672/687 to 676/691 | 769/789 to 776/796 | >=97%, no decrease |

No prior exact answers, answerable attempts or correct refusals lost
by ID. Pro recovered seven exact attempts and four span boundaries;
53 more exact answers are needed. Ten Pro consensus errors remain.
SciFact (119/188 both), QASPER (51 and 59/250), and SciQ (202 and
213/250) were unchanged and below target. Independent PDF review is
incomplete. The P0 gate correctly exits 1.

36 verifier and two checkpoint tests passed. Three PDF probes each
located 200/200 citations without relocation. Both native overlays
passed strict, small and corpus checks before the final destination
scope change; unit tests, probes, science and paired replays were
repeated after it. No installers rebuilt.

## P0: exact accuracy and retention

**P1 blocked. Source only.** Against the pinned 3753a89 CSVs, the two
3,000-question replays retained every prior exact answer, answerable
attempt and correct refusal by ID. Standard gained 15 exact answers
(12 recovered attempts and three better boundaries); Pro gained ten
(all recovered attempts). No confidence profile or threshold was changed.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,131 to 1,146 | 1,201 to 1,211 | 1,140 / 1,275 |
| Attempts / 1,500 | 1,278 to 1,290 | 1,320 to 1,330 | 1,275 / 1,320 |
| False accepts | 55 to 49 | 61 to 56 | <=30 |
| Prior consensus errors | n/a | 10 unchanged | <=10 Pro |
| Returned-answer ECE | 1.455% to 1.430% | 1.245% to 1.190% | <=2% / 1.5% |
| Shared-answer Brier | 0.08661 to 0.08553 | 0.08750 unchanged | no increase |
| Exact at confidence >=0.9 | 664/680 to 672/687 | 762/782 to 769/789 | >=97%, no decrease |

The P0 release check now requires high-confidence precision retention
against the pinned reference, in addition to the absolute threshold.
It compares integer counts without rounding. Use the replay and native
commands below, then release933.py --p0; failures still block promotion.

Strict 3.0 recognizes written durations with matching units, glossary
requests and constrained organization spelling variants. A negated
clause no longer automatically defeats explicit literal definitions or
attributions confirmed by a second reader. Date checks handle a circa
abbreviation before a count. Selected single-item and possessive answers
require literal candidates from both readers. New refusal checks cover
unsupported location links, missing conditions, role attribution and
incomplete comparison text. A first pass rejected a descriptive location
question and misread physical dropping as data loss; both patterns now
have regression controls.

These are targeted English heuristics informed by the reused replay,
not independent validation. Benchmark labels and the ten remaining
consensus cases have not been reclassified. Independent reviewed inputs
are outstanding. Pro exact accuracy, both refusal rates and scientific
scores remain below target. No new model or DMG.

## P0: answer recovery

**P1 blocked. Source only.** Against pinned ec93a59 CSVs, both editions
recovered eight answerable attempts. All eight were exact. No previously
exact answer, attempt on an answerable question or correct refusal was
lost by ID. No new consensus failures. Benchmark labels unchanged.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,131 (+9) | 1,201 (+11) | 1,140 / 1,275 |
| Attempts / 1,500 | 1,278 | 1,320 | 1,275 / 1,320 |
| False accepts | 62 to 55 | 69 to 61 | <=30 |
| Prior consensus errors | n/a | 10 unchanged | <=10 Pro |
| Returned-answer ECE | 1.941% to 1.455% | 1.372% to 1.245% | <=2% / 1.5% |
| Paired Brier | 0.08925 to 0.08870 | 0.09081 to 0.08913 | no increase |
| Exact at confidence >=0.9 | 664/680 | 762/782 | >=97% |

Strict 3.0 retries failed name and number checks with constrained spelling,
month and ordinal equivalents. A numeric type mismatch can be recovered
for written quantities with positive margins and agreement from both
readers. Close literal alternatives restore omitted qualifiers. Additional
checks cover reversed sequences, mismatched populations and counts,
list attribution and incompatible systems. These are English heuristics,
not a general entity resolver. The first candidate lost a correct answer
by unnecessarily appending a unit noun; that change was removed.

For reproducibility use the pre-change 925 development signal caches
with `calibrate_p0.py EDITION --fit` (collect on ec93a59 before applying
the recovery rules). The high tier uses the mean of 10,000 bootstrap
medians with seed 933. Only articles with at least ten high-tier answers
enter this estimate (32 Standard, 33 Pro). Shorter articles still enter
the base fit. This may not generalize to short documents. Replay feedback
informed rule and method selection, so these results are not independent
accuracy evidence.

Run the P0 commands below against the new checkpoint. Science scores
remain below target with no prior successes lost. The three final scope
checks added after science launch did not match any of the 500 science
QA questions. Independent reviewed inputs remain incomplete. The
combined release933.py --p0 gate still fails.

## P0: ambiguity and confidence

**P1 blocked. Source only.** Paired against 1a3b46b (the Pro CSV was
unchanged from a639d4e). No previously exact answer, answerable attempt
or correct refusal was lost across 3,000 questions per edition.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,122 | 1,190 | 1,140 / 1,275 |
| Attempts / 1,500 | 1,270 | 1,312 | 1,275 / 1,320 |
| False accepts | 66 to 62 | 74 to 69 | <=30 |
| Prior consensus errors | n/a | 15 to 10 | <=10 Pro |
| Returned-answer ECE | 2.203% to 1.941% | 1.413% to 1.372% | <=2% / 1.5% |
| Paired Brier | 0.09236 to 0.09231 | 0.09358 to 0.09353 | no increase |
| Exact at confidence >=0.9 | 656/674 | 754/779 | >=97% |

All five items in the [ambiguity review](P0-CONSENSUS-REVIEW.md)
now abstain on Pro; Standard already declined one. The checks distinguish
within-group from between-group rankings, ambiguous extracted notation,
subtype-specific attachments, orientation from interaction, and relative
from typical absolute properties. These are English heuristics, not a
general mathematical parser. The other ten cases still count as errors.

Both editions now use competing span scores in reporting. To regenerate,
run `python -IB calibrate_p0.py EDITION` for std and pro with fresh
development data. In the high tier, fit a bounded odds adjustment to the
median article precision instead of taking a median of potentially
saturated logit adjustments. This preserves the 90% threshold membership
of the new fit. Standard retains its lower-tier article adjustment; Pro
does not apply one. The first Pro fit without this high-tier correction
missed ECE. Reporting follows answer selection. Replay feedback informed
the methods; these gains require independent validation.

The science reruns retained all previous successes but missed their
targets: SciFact 119/188 both, QASPER 51/250 and 59/250, SciQ 202/250
and 213/250. PDF probes were 200/200 three times without relocation.
Independent reviewed inputs are still missing. Run release933.py --p0
for the combined gate; a nonzero exit blocks promotion.

## P0: Standard confidence and source review

**P1 blocked.** Relative to a639d4e (pinned checkpoint-a639d4e CSVs),
the paired 3,000-question replays per edition retain the same exact,
refusal, category and trace outcomes. Source changes only.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,122 | 1,190 | 1,140 / 1,275 |
| Attempts / 1,500 | 1,270 | 1,312 | 1,275 / 1,320 |
| False accepts | 66 | 74 | <=30 |
| Returned-answer ECE | 3.350% to 2.203% | 1.413% | <=2% / 1.5% |
| Brier | 0.10168 to 0.09464 | 0.09637 | no increase |
| Exact at confidence >=0.9 | 678/710 to 656/676 | 745/778 | >=97% |

Standard high-confidence errors fell from 32 to 20, with 22 fewer correct
answers in that tier, not fewer correct answers overall. The Standard
report now uses both readers' margins against competing answers and span
length. The first fit alone missed the ECE retention gate. A monotone
adjustment within each tier uses median article offsets from the same
1,353 development answers. It preserves tier membership after the new
fit. Regenerate with `python -IB calibrate_p0.py std` (old caches lack
the new signals). The replay informed method choice; do not interpret
these figures as independent validation.

See [the 15-case source review](P0-CONSENSUS-REVIEW.md). Ten likely
supported and five needing qualification or abstention. All 15 count
against the Pro limit of ten. No benchmark relabeling, model integration
or science profile change. Independent human review remains outstanding.

## P0 follow-up: calibration and consensus

**P1 blocked. Source only.** Relative to 2cd2d24 (pinned checkpoint-p0
CSVs), no previously correct answer, answerable attempt or correct refusal
was lost by ID. No newly accepted consensus errors. No DMG update.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,122 unchanged | 1,190 unchanged | 1,140 / 1,275 |
| Attempts / 1,500 | 1,270 unchanged | 1,312 unchanged | 1,275 / 1,320 |
| Correct refusals / 1,500 | 1,428 to 1,434 | 1,418 to 1,426 | 1,470 |
| False accepts | 72 to 66 | 82 to 74 | <=30 |
| Prior consensus errors | n/a | 23 to 15 | <=10 Pro |
| Returned-answer ECE | 3.591% to 3.350% | 2.017% to 1.413% | <=2% / 1.5% |
| Exact at confidence >=0.9 | 678/710 | 745/778 | >=97% |
| Shared-answer ECE | 3.950% to 3.350% | 2.496% to 1.413% | no increase |
| Shared-answer Brier | 0.11919 to 0.10168 | 0.10042 to 0.09637 | no increase |

Reporting runs after selection on general and numeric answers. It can
require an extra reader call. The shared comparisons hold the set of
answered questions fixed (1,336 Standard, 1,386 Pro). Science uses its
original profile. The new premise checks distinguish participants from
recipients, objects from locations, and plans from completed actions.
Some remaining consensus questions have apparent literal support.
Keep scoring them as errors pending independent adjudication.

To regenerate reporting weights after the original fit933 profiles,
run `python -IB calibrate_p0.py EDITION` with the evaluation environment
for std and pro. The span ranker is cross-fitted over five article folds
of 925 development data, excluding 926 replay IDs. Older components are
fixed, not independently cross-fitted. Grouped Brier plus ECE selects
reporting width and penalty before intercept adjustment. One-sided
outlying fold errors trigger a median fold intercept (Pro); otherwise
retain the pooled intercept (Standard). Selection scores are not final
validation scores. Replay inspection informed rule and method changes;
this is regression testing, not an independent generalization estimate.
Use the P0 commands below for acceptance. Do not advance on paired
improvements alone.

## P0 source checkpoint: M4 and M10

**P1 blocked.** These source changes are not in the packaged DMGs. The
baseline is the previous checkpoint (7bd67bb), not the earlier signed app.
The Standard replay was identical to build 25. The additional frozen Pro
baseline is checkpoint933-pro.csv. The paired comparison retains all
previously correct answers, attempts and correct refusals by question ID.

| Metric | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,118 to 1,122 (74.80%) | 1,188 to 1,190 (79.33%) | 76% / 85% |
| Attempts / 1,500 | 1,270 unchanged | 1,312 unchanged | 85% / 88% |
| Correct refusals / 1,500 | 1,425 to 1,428 (95.20%) | 1,415 to 1,418 (94.53%) | 98% |
| False accepts | 75 to 72 | 85 to 82 | <=30 |
| Prior consensus errors | n/a | 26 to 23 | <=10 Pro |
| Returned-answer ECE | 3.187% to 3.591% | 1.686% to 2.017% | <=2% / 1.5% |
| Exact at confidence >=0.9 | 358/383 | 605/631 | >=97% |

The 3.0 verifier preserves hedges and compound boundaries, checks for
a single requested example and distinguishes an intermediate from the
device it powers. It rejects mismatched compound names and measurements
belonging to different objects. Failure analysis informed these heuristics.
These small gains on reused data are not independent accuracy evidence.
All three scientific scores were unchanged, with no prior successes lost.
Calibration regressed. Independent labels are still incomplete.

M4: Project and annotation selections now share reader validation.
Wrong-occurrence and missing-answer fixtures passed. The fresh three
200/200 runs had no relocations. Both native corpus suites located 200/200
and both reference questions had correct answers and exact selected text
in the small and full libraries. These runs use a disposable overlay of
current source with the existing mounted weights, not a new signed DMG.

After build-paper-checks.sh, run test933.py --probes. For each EDITION
(std or pro) run score928.py EDITION --933 --p0 (nonzero on missed floors),
measure.py .build/921 science EDITION --933 --p0, and check933.py --p0
EDITION APP MODE for strict, small and corpus. Run independent with the
reviewed inputs when available. Use release933.py --p0 for the combined
decision. P0 logs and candidate CSVs live under .build/933 separately
from historical build results.

## Mandatory checkpoint after build 25

The following source changes are not in the signed images below. **No new
scientific model is approved.** Run `bash build-paper-checks.sh` and
`python -IB checkpoint933.py` with the local evaluation environment.
Before proposing a model change, require exit code zero. Offline packaging
checks the staged QA, secondary, NLI and ranker weights and scientific
profile. A change or an additional recognized weight file under Verifier
or Ranker triggers the checkpoint against the original models for BOTH
editions. Failure, missing inputs or changed references stop packaging.
An unchanged model inventory permits test packaging, not promotion.

- M1: three consecutive 200/200 runs, each with 199 unchanged offsets and
  one unique literal relocation on p. 29 of 1807.06212.pdf checked against
  the original line boxes. This is location recovery, not offset stability.
- M2: no lost exact answers or attempts. Standard 1,118 exact / 1,270
  attempted; Pro 1,188 / 1,312. Both below the required floors.
- M3: Standard 1,425 correct refusals, 75 false accepts. Pro 1,415 correct
  refusals, 85 false accepts, 26 consensus errors. Still blocked.
  A broader veto cost two Pro exact answers and was rejected. The retained
  veto applies to weakly supported cause and location answers when the
  independent reader rejects the extraction. No independent claims of
  generalization. Ambiguous corroboration is insufficient evidence.

## Replay results

| Check | Standard | Research Pro | Required |
| --- | ---: | ---: | --- |
| Exact / 1,500 | 1,118 (74.53%) | 1,188 (79.20%) | 76% / 85% |
| Answerable attempts | 1,270 (84.67%) | 1,312 (87.47%) | 85% / 88% |
| Correct refusals / 1,500 | 1,425 (95%) | 1,412 (94.13%) | 98% |
| False accepts | 75 | 88 | <=30 |
| Prior consensus false accepts | n/a | 26 | <=10 Pro |
| Literal trace | 1,345/1,345 | 1,400/1,400 | 100% |
| SciQ | 202/250 | 213/250 | 85% / 88% |
| QASPER | 51/250 | 59/250 | 40% / 50% |
| SciFact | 119/188 | 119/188 | 80% |
| Returned-answer ECE | 3.187% | 1.699% | <=2% / 1.5% |
| Exact at confidence >= 0.9 | 358/383 | 604/633 | >=97% |

[Paired comparisons](intervals933.csv) include 0.9.3.0 (928d/927),
0.9.3.1 (931) and 0.9.3.2 (932). Wilson 95% intervals and exact McNemar
tests are descriptive only: questions can share documents and errors
informed development. Differences versus 932 do not establish a general
improvement. Standard gained two exact answers. Pro preserved its 932
answers, still missing two prior 930 successes. Both retained all prior
932 attempts. Correct refusals increased by one and two respectively.

## Milestone evidence

**M1.** The stale citation in 1807.06212.pdf, p. 30, UTF-16 offset 92,
ended in a different mathematical symbol than current PDFKit text.
Refreshing the stale cache exposed offset drift on p. 29. The migration
checks archived PDF text after an OS change, rebuilds stale pages, and
tracks pages requiring future validation. Citation fallback maps UTF-16
ranges across canonical Unicode, common ligatures, wrapped words and
whitespace, declining ambiguous matches. The reader validates selection
text and bounds. The isolated migration suite and three consecutive
standalone probes each located 200/200. The probes select first and middle
passages, so re-chunking can change what is sampled; these are not 200
independent human judgments. Old quotes with different symbols must not
silently jump to a different literal.

**M2-M3.** [Standard](results933-std.csv) and [Pro](results933-pro.csv)
use frozen proposals and reader outputs, not a fresh end-to-end evaluation.
3.0 confirms typed alternatives with the peer and isolated sentence,
protects generator agreement, and checks clause-scoped temporal, geographic,
role, group and identifier constraints. These limited checks have not
resolved the consensus error problem. The priority checkpoint failed.

**M4-M6.** [Standard](science933-std.csv) and [Pro](science933-pro.csv)
use supplied evidence, not whole-paper retrieval. Clause and scope checks,
local NLI retries and section-aware companion retrieval use existing
models. Science scores did not change. No new specialist was validated
or installed. No independent multi-section synthesis benchmark was run.
The seven-case routing smoke passed in both modes on each staged edition.
In one sequential run 2.9 / 3.0 peak verifier memory was 1,722 / 1,847 MiB
Standard and 1,524 / 2,016 MiB Pro. Elapsed times were 1.77 / 1.45 s and
2.07 / 1.49 s. Cache order confounds timing. These results do not establish
a better model combination; Pro memory increased.

**M7.** Domain-specific beta calibration includes answerability. A grouped
validation split of development examples selects regularization by Brier
loss. Ten-bin replay ECE improved but missed both targets. Inspector
signals are not independent calibrated probabilities. Novel-domain
detection and external calibration remain outstanding.

**M8.** Both initial builds needed fallback termination in all three
10,000-book runs. The toolbar now builds the comparison list on demand.
On the revised mounted executables both editions completed 20/20 paired
launches (ten fresh and ten reused test homes) and 3/3 cycles with 1,000
documents. Repeat-home medians were 304 ms Standard and 275 ms Pro.
Standard passed 3/3 at 10,000 documents. Pro passed 1/3 on first mount:
two launches timed out before app registration and opening the library.
After the previous image was ejected, the separate large-retry passed 3/3
with IDs and notes intact. This does not prove the cause. The first-mount
failure still blocks promotion. No OS-cold measurements were inferred
from test homes. Background workload cancellation remains uncertified.

**M9.** Independent certification is blocked: no frozen 9,500 reviewed
text items or 500 completed PDF labels. The 933 intake enforces the new
3,000 answerable, 2,000 false-premise, 2,000 unanswerable, 1,500 claim and
1,000 scientific QA quotas. Missing evidence must not be imputed.
OS-cold launch certification and 500 shutdowns per edition are not established.

**M10.** The opt-in inspector reports Verified, Supported, Qualified,
Contradicted or Insufficient evidence. It retains source and counterevidence
details. A qualified outcome does not establish a causal claim.
63 Python cases passed. The original signed candidates passed PDF Studio,
OCR, Manim, offline figure and selection checks, including 266 native arm64
Manim dependencies. The offline suites verified 11,687 / 11,695 resources,
Llama 3.2 1B in both editions and Qwen3 8B in Pro. The native strict fixture uses the legacy 2.7 label
with 3.0 enabled by launch argument. Small and cached 100-paper suites
each located and answered both reference questions on both editions.
Both full runs reported 200/200 locations. Harness tests use a separately
compiled suite and the mounted resources. Only the reader executable
changed for the comparison picker. Final signed images were remounted,
checked against the unchanged offline inventories and evaluation manifests,
and tested directly for startup, persistence and shutdown.

- Standard offline arm64: 3,087,602,786 bytes, SHA-256
  `5aacaeeba8ef861b64224f358f255d17f5a394808410d3ba9f1c93f84aaeb05d`
- Research Pro offline arm64: 8,184,231,651 bytes, SHA-256
  `1d75cb4ec1bedfc43375a98d2bacbe69de9700fb4207d99c19695f635b4da795`

## Reproduction

From desktop/macos use the packaged Python with -IB, the frozen inputs and
cached offline assets. For each edition (std or pro), fit933.py EDITION
writes the profile. score928.py EDITION --933 now writes a diagnostic CSV
under .build/933 without replacing the pinned results933 baseline.
measure.py .build/921 science EDITION --933 replaces science CSVs. Run paired933.py to compare.
Use build.sh, build-paper-checks.sh and offline-dmg.sh as in the earlier
release, with cached MANIM_BUNDLE. Under .build/933 place the rebuilt suite
and an isolated copy of .build/932/.build with paper data. The paper build
compiles Probe933.swift with the native citation implementation.
Run check933.py EDITION APP corpus before test933.py --probes.
Use repeat, library, large, strict, small, corpus, offline and shutdown
for the signed checks. Independent mode requires reviewed labels. Run
release933.py to evaluate; a nonzero result is expected.
