# P0: source review of the 15 remaining Pro consensus cases

Scope: checkpoint-a639d4e-pro.csv, prior_agreement=1, refused=0, missing=1.
All 15 remain errors for scoring. This is a source-support audit, not
independent human certification, external fact checking or training data.

Two separate local runs (Qwen3 14B and Llama 3.2 1B; temperature 0, no
history, one request per question) saw only the question and first 1,800
source characters, without drafts or labels. They were asked for the
shortest supported answer with necessary qualification, or insufficient
if missing or ambiguous. Qwen answered all; Llama abstained except on
the oil price, US monetary standard and embargo. Both are related to
generators already used by the product. The final review below was not
blind: I checked the passages against the question scope and prior
answers, not by majority vote. No reviewed IDs enter the verifier.

## Likely supported (10)

| Question ID | Evidence and limits |
| --- | --- |
| 5a1c8bb4b4fb5d00187146ae | The tower has 42 floors. Ordinary usage supports 42 stories; no alternate counting scheme is specified. |
| 5a550e6f134fea001a0e187e | The passage explicitly attributes connection-oriented operations to both protocols, including Frame Relay. |
| 5a63888168151a001a922344 | Victoria's count is 152,775 Muslims. Report it as the passage's figure, not a live census. |
| 5ad2456dd7d075001a428aa4 | The demonstration names liquid oxygen and describes its suspension between the poles. |
| 5ad02de177cf76001a686d17 | The named period starts around 1700, distinct from earlier practices. Preserve the approximation and source caveat. |
| 5a75082a97ca42001a521df4 | The posted price rose 70%; the separate 5% figure concerns production. |
| 5a75054b97ca42001a521dce | The sentence explicitly identifies the Gold Exchange Standard as abandoned. |
| 5a2ebb5fa83784001a7d2448 | Antioch is the immediately preceding city. North is the stated direction, not a confirmed destination. |
| 5a75082a97ca42001a521df6 | Libya made the announcement. Others joined later. |
| 5a55106f134fea001a0e18ae | The opening sentence links AppleTalk development to Apple Inc. and 1985. |

## Needs qualification or abstention (5)

| Question ID | Evidence gap and appropriate response |
| --- | --- |
| 5ad26479d7d075001a429151 | The text compares oxygen mass fractions across compounds, not elements within carbohydrates. Clarify the comparison before answering. |
| 5a892d303b2508001a72a4f2 | The probability notation is ambiguous in the extracted text. The blind 14B response supplied an exponent not explicit in the source. Do not reconstruct it; request the typeset original. |
| 5ad3f689604f3c001a3ff9e4 | Rotating discs mount on the shaft; static discs attach to the casing. A single attachment for all discs is unsupported. |
| 5ad24180d7d075001a428972 | The axis describes orientation, not an overlap partner. Distinguish the parallel and perpendicular orbital arrangements. |
| 5ad53e615b96ef001a10abde | A comparison to binary output does not establish typical absolute complexity. State the relative comparison only. |

For independent validation, have human reviewers answer shuffled
passages without predictions or labels before resolving disagreements.
Keep that evidence separate from this reused regression set.
