"""One offline voice per process. Each JSON line returns a length-prefixed WAV."""
import io
import json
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

    engine = PiperVoice.load(sys.argv[3])
    config = SynthesisConfig(length_scale=1 / speed)

    def render(text, wav):
        engine.synthesize_wav(text, wav, syn_config=config)
else:
    from kokoro_onnx import Kokoro

    engine = Kokoro(str(root / "kokoro-v1.0.onnx"), str(root / "voices-v1.0.bin"))
    language = "en-gb" if voice.startswith("b") else "en-us"

    def render(text, wav):
        phonemes = engine.tokenizer.phonemize(text, language)
        if not phonemes.strip():
            return
        samples, rate = engine.create(phonemes, voice, speed=speed, is_phonemes=True)
        wav.setparams((1, 2, rate, 0, "NONE", "NONE"))
        wav.writeframes((np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())


for line in sys.stdin.buffer:
    text = json.loads(line)
    output = io.BytesIO()
    with wave.open(output, "wb") as wav:
        wav.setparams((1, 2, 24000, 0, "NONE", "NONE"))
        render(text, wav)
    data = output.getvalue()
    sys.stdout.buffer.write(struct.pack(">I", len(data)) + data)
    sys.stdout.buffer.flush()
