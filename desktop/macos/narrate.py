"""One offline voice per process. Each JSON line returns a length-prefixed WAV."""
import io
import json
import os
from pathlib import Path
import struct
import sys
import wave

import numpy as np

root = Path(__file__).resolve().parent
voice = sys.argv[1]
speed = float(sys.argv[2])

if voice == "piper":
    from piper import PiperVoice, SynthesisConfig
    from piper.phonemize_espeak import ESPEAK_DATA_DIR

    # Keep the native eSpeak data path short even in deeply nested installations.
    os.chdir(ESPEAK_DATA_DIR.parent)
    engine = PiperVoice.load(sys.argv[3], espeak_data_dir=ESPEAK_DATA_DIR.name)
    config = SynthesisConfig(length_scale=1 / speed)

    def render(text, wav):
        engine.synthesize_wav(text, wav, syn_config=config)
else:
    from kokoro_onnx import Kokoro

    engine = Kokoro(str(root / "kokoro-v1.0.onnx"), str(root / "voices-v1.0.bin"))
    languages = {"a": "en-us", "b": "en-gb", "e": "es", "f": "fr-fr",
                 "i": "it", "p": "pt-br", "h": "hi"}

    def render(text, wav):
        phonemes = engine.tokenizer.phonemize(text, languages[voice[0]])
        if not phonemes.strip():
            return
        samples, rate = engine.create(phonemes, voice, speed=speed, is_phonemes=True)
        wav.setparams((1, 2, rate, 0, "NONE", "NONE"))
        wav.writeframes((np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())


automatic = voice == "auto"
for line in sys.stdin.buffer:
    request = json.loads(line)
    if automatic:
        voice = request["voice"]
        text = request["text"]
    else:
        text = request
    output = io.BytesIO()
    with wave.open(output, "wb") as wav:
        wav.setparams((1, 2, 24000, 0, "NONE", "NONE"))
        render(text, wav)
    data = output.getvalue()
    sys.stdout.buffer.write(struct.pack(">I", len(data)) + data)
    sys.stdout.buffer.flush()
