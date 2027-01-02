# Review of revision 8 Apple false accepts

Scope: source-based second pass over the nine flagged answers in the local
QASPER v0.3 article text. This was a separate review of passage content,
not blinded human adjudication: the benchmark flags were already known.
For each item I checked the returned span, its local context and relevant
terms elsewhere in the article. A bad citation does not establish that the
entire paper is unanswerable. No labels were changed. IDs refer to QASPER
papers; the available article text can omit parts of the original publication.

| Paper | What the answer actually establishes | Judgment |
| --- | --- | --- |
| 1705.08142 | Reduced overfitting and task restrictions describe effects, not what hard sharing means. Other passages discuss sharing layers. | Reject the definition; review the paper label separately. |
| 2002.01359 | Zero-shot generalization is a capability. Mentions of BERT elsewhere include submitted systems, not necessarily this baseline. | Reject the model identity. |
| 1909.06522 | Around 160 hours per language describes the experiment. It does not establish a minimum requirement. | Reject necessity; preserve the distinction from a question about observed use. |
| 1607.01759 | The authors call tag prediction and sentiment analysis tasks. No datasets are identified in that citation. | Reject the dataset claim. |
| 2001.07209 | Longitudinal corpora is a category. The body names Google N-grams and discusses COHA. | Reject the generic span; flag potential label conflict. |
| 1907.11499 | English and Chinese identify languages, not genres. Mentions of Wikipedia versus other text do not imply a genre list. | Reject the genre claim. |
| 1906.01910 | Typical distributions describes tuning, not validation datasets. The paper separately mentions seven recruitment-domain datasets in English and German. | Reject the cited answer; review whether descriptive dataset identification suffices. |
| 1804.00079 | A common source language is a role. Other passages identify English and discuss French and German translation directions. | Reject the returned span; flag potential label conflict. |
| 2002.11402 | The model description explicitly identifies a private English news corpus. The returned phrase lacks the head noun but communicates a supported description. No proper name is established. | Disputed: descriptive answer supported, named identity unavailable. Retain the false-accept score. |

For independent adjudication, present article and question without model output
or label to two readers. Record whether the request requires a proper name,
a description or an exhaustive list, plus literal supporting spans. Adjudicate
disagreements separately before changing any reference set.
