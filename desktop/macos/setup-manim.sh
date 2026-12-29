#!/bin/bash
# Developer/local install. Never modify the Piper or model environments.
set -euo pipefail
runtime="$HOME/Library/Application Support/Ryzomatic Tools/Manim"
if [[ ! -x "$runtime/bin/python" ]]; then
    uv venv --python 3.12 "$runtime"
fi
uv pip install --python "$runtime/bin/python" manim==0.19.0
"$runtime/bin/python" -IB -c 'import manim; print("Manim", manim.__version__)'
