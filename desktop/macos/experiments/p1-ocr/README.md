# P1 offline OCR experiment

Separate executables, not part of either desktop edition. No app dependency,
model integration, API, model training, generated TeX execution or packaging.
Results and gate decisions: [acceptance record](../../ACCEPTANCE-0.9.3.3.md).

## Reproduce

From `desktop/macos`, on Apple silicon with macOS 26 and its SDK, stage the
public data and weights **once** while online. Use a fresh experiment folder
and only the selected public one-page PDFs in the three input folders.
The scripts check hashes for model files and reference JSONL. The headers,
labels and resize parameters of the two ONNX exports are fixed in the adapter.

```sh
E=.build/930/p1-eval
D=.build/930/independent
S=experiments/p1-ocr
uv venv --python 3.12 "$E/venv"
PY="$E/venv/bin/python"
uv pip install --python "$PY" --only-binary=:all: rapid-latex-ocr==0.0.9 \
  numpy==1.26.4 onnxruntime==1.22.1 opencv-python==4.11.0.86 \
  tokenizers==0.21.4 pillow==11.3.0 matplotlib==3.10.3
curl -fsSL --retry 2 --create-dirs \
  'https://github.com/RapidAI/RapidLaTeXOCR/releases/download/v0.0.0/{decoder.onnx,encoder.onnx,image_resizer.onnx,tokenizer.json}' \
  -o "$E/formula/#1"
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/Xenova/table-transformer-detection/resolve/187ac355617c8fee3d69c00d461ecf8eb8a4a5b7/onnx/model.onnx' \
  -o "$E/detect/onnx/model.onnx"
curl -fsSL --retry 2 --create-dirs \
  'https://huggingface.co/Xenova/table-transformer-structure-recognition-v1.1-all/resolve/76c3afa174a0f36bafa9438934f57dcdb6e486a5/onnx/model.onnx' \
  -o "$E/structure/onnx/model.onnx"
BASE=https://huggingface.co/datasets/allenai/olmOCR-bench/resolve/54a96a6fb6a2bd3b297e59869491db4d3625b711/bench_data
curl -fsSL --retry 2 --create-dirs "$BASE/{table_tests,old_scans_math,arxiv_math}.jsonl" -o "$D/#1.jsonl"
"$PY" -B "$S/score.py" --list | while IFS= read -r pdf; do
  curl -fsSL --retry 2 --create-dirs "$BASE/pdfs/$pdf" -o "$D/$pdf" || exit 1
done
```

Compile and export. This step uses Apple Vision, PDFKit and the unchanged
production extractor. The exporter has no annotation reader. Both table
paths see identical literal OCR text; mismatched re-reads stop export.
Native output is separate from model inputs.

```sh
swiftc -j 8 -target arm64-apple-macosx14.0 PageLayout.swift PaperLayout.swift \
  BM25.swift Verification.swift Citations.swift Workspace.swift Models.swift \
  Knowledge.swift Integrity.swift Academic.swift Ranking.swift Maintenance.swift \
  GraphTools.swift Extraction.swift Discussion.swift Lab.swift Project.swift \
  Intelligence.swift Review.swift Local.swift Audiobook.swift Narration.swift \
  Research.swift Visualization.swift PaperTools.swift "$S/Export.swift" -o "$E/export"
"$E/export"
```

Run each candidate in a separate network-denied process. The score step
is independent of inference. A re-export invalidates predictions if the
metadata or page pixels change. Missing files are errors, not abstentions.

```sh
OFFLINE='(version 1)(allow default)(deny network*)'
"$PY" -B "$S/test_evaluation.py"
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" tables
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/predict.py" math
sandbox-exec -p "$OFFLINE" "$PY" -B "$S/controls.py"
"$PY" -B "$S/score.py" --check
```

`--check` writes `scores.json` with gained and lost reference IDs before
exiting nonzero for regressions or lack of improvement. Without that
flag, a completed diagnostic is not an acceptance pass. The script checks
minimum conditions, not automatic approval. Re-run the native regression
suite separately. Never use a union chosen by the reference answers.

## Scope

- [RapidLaTeXOCR](https://github.com/RapidAI/RapidLaTeXOCR): ONNX CPU,
  default temperature, seed 0 per page, 256-token cap, one draft per
  native equation region, excluding separately localized equation numbers.
  Only pixels enter the decoder. The 20 clean Matplotlib MathText fixtures
  are fixed synthetic inputs to test the decoder separately from detection.
- [Table Transformer](https://github.com/microsoft/table-transformer/blob/main/docs/INFERENCE.md):
  Xenova ONNX detection and v1.1-all structure recognition on CPU. RGB,
  longest side 800, bilinear resize, ImageNet normalization, 0.5 minimum
  class probability, 20-pixel padding around detected tables. This is a
  conservative local adapter, not Microsoft's full postprocessor. Exclude
  rotated detections, projected headers and spanning regions. Require one
  OCR token centered in a unique row and column, one token per cell.
  Keep gaps. Recheck text, UTF-16 offsets, source box and PDF digest.
  This checks provenance, not the semantic correctness of every placement.
- [olmOCR-Bench](https://huggingface.co/datasets/allenai/olmOCR-bench/tree/54a96a6fb6a2bd3b297e59869491db4d3625b711/bench_data):
  only verified labels. Rank PDFs per task by eligible label count descending
  then path ascending. Use all historical math pages, the first 12 arXiv
  math pages, and consecutive sets of 12 table pages (numeric targets
  with at least one directional neighbor). Keep the existing exact criteria.
  This is a local forced-OCR diagnostic, not the official benchmark protocol.
  Labels are sparse; a non-match is not necessarily a transcription error.
  Extra pages were new to this local test, not guaranteed unseen by the
  pretrained models. Do not tune thresholds on them.
