#!/bin/bash
set -euo pipefail
root="$HOME/Library/Application Support/Ryzomatic/Piper"
python="$root/runtime/bin/python"
mkdir -p "$root"
if [[ ! -x "$python" ]]; then
    uv venv --python 3.12 "$root/runtime"
fi
uv pip install --python "$python" --only-binary :all: piper-tts==1.4.1 pathvalidate==3.3.1
if [[ ! -s "$root/en_US-lessac-medium.onnx" || ! -s "$root/en_US-lessac-medium.onnx.json" ]]; then
    "$python" -I -m piper.download_voices --download-dir "$root" en_US-lessac-medium
fi
"$python" -I -c 'from piper import PiperVoice; import sys; PiperVoice.load(sys.argv[1])' "$root/en_US-lessac-medium.onnx"
printf 'Restart Ryzomatic and select Piper in the voice menu.\n'
