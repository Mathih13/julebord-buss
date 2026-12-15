"""Bake the announcer and short passenger lines. No speech engine is shipped."""

import hashlib
import json
import urllib.request
from pathlib import Path

import numpy as np
import onnxruntime
from piper_tts import PiperVoice, SynthesisConfig
from scipy.signal import resample_poly

from .studio import OUT, RATE, band, fade, save, time, unit

MODEL = (
    "https://huggingface.co/rhasspy/piper-voices/resolve/"
    "58a8b9408e89ae616f72cdef2df05ebce43aa58d/no/no_NO/talesyntese/medium/no_NO-talesyntese-medium"
)
CHECKSUMS = {
    "onnx": "f5f33d4e2a67cbef7cc5bab6d4b773a815e6a5cb02438509ea9b7493696f539f",
    "onnx.json": "373bcab7364e99f8ab9d4ffc79dfb7599171000e62c010d4354a3268bd2d404c",
}
# Spelling for the synthesizer only. Display and lookup always use the Entur name.
SPOKEN = {
    "Vågsbygd senter": "[[vˈoːɡsbyɡd sˈɛntər]]",
    "Lumberkrysset": "[[lˈʉmbərkrˌysːə]]",
    "Trekanten": "Tre kanten",
    "Hannevika": "[[hˈɑnnəvˌiːkɑ]]",
    "Kolsdalen": "[[kˈɔls dˈɑːlən]]",
    "Kvadraturen videregående skole": "[[kvadrɑtˈʉːrən]] videregående skole",
    "Østerveien": "[[ˈœstərvˌaɪʲən]]",
    "Oddemarka": "[[ˈɔdːəmˌɑrkɑ]]",
    "Prestebekken": "[[prˈɛstə bˈɛkːən]]",
    "Bjørndalssletta": "Bjørn dals sletta",
    "Vollevannet": "[[vˈɔlləvˌɑnnə]]",
    "Vige": "[[vˈiːɡa]]",
    "Strømsdalen": "[[strˈœmsdˌɑːlən]]",
    "Håneskrysset fv. 401": "[[hˈoːnɛs krˌysːə,]] fylkesvei fire null en",
    "Timeneskrysset": "[[tˈiːmənɛs krˌysːə]]",
    "Skibåsen": "[[ʃˈiːbˌoːsən]]",
    "Sørlandstunet": "Sørlands tunet",
}
# A little varispeed to give callers different characters.
CALLS = {
    "wait0": ("Her borte!", 1.15),
    "wait1": ("Har du plass til en ski?", 0.95),
    "thanks0": ("Takk, sjåfør!", 1.09),
    "thanks1": ("God jul til alle!", 0.965),
    "miss0": ("Hei, du glemte oss!", 0.985),
    "miss1": ("Vent på meg!", 1.13),
    "ouch0": ("Å nei, kaffen min!", 1.06),
    "ouch1": ("Oi, oi, oi!", 0.88),
    "fly": ("Jeg ser huset mitt!", 1.12),
    "santa": ("Ho, ho, ho. God jul til alle!", 0.94),
    "slide": ("Hold dere fast!", 1.05),
}


def build(cache):
    cache = Path(cache)
    cache.mkdir(exist_ok=True, parents=True)
    for suffix, digest in CHECKSUMS.items():
        path = cache / ("no." + suffix)
        if not path.exists():
            urllib.request.urlretrieve(MODEL + "." + suffix, path)
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"Unexpected model data in {path}")
    cfg = SynthesisConfig(length_scale=1.15, noise_scale=0.45, noise_w_scale=0.42)

    def record(file, line, speed=1.0):
        # Reset the noise stream per utterance so changing one line leaves the rest intact.
        onnxruntime.set_seed(77)
        voice = PiperVoice.load(cache / "no.onnx")
        chunks = voice.synthesize(line, cfg)
        x = np.concatenate([chunk.audio_float_array for chunk in chunks])
        x = resample_poly(x, 640, round(441 * speed))
        if file.startswith("stop"):
            # Small PA speaker, early reflection from the bus windows.
            x = np.tanh(band(x, 380, 3900) * 2.3)
            x = np.pad(x, (0, 1240)) + 0.15 * np.pad(x, (1240, 0))
        else:
            x = np.tanh(unit(band(x, 140, 7200)) * 2.1)
        voiced = np.flatnonzero(abs(x) > 0.024)
        x = x[max(0, voiced[0] - 850) : voiced[-1] + 2300]
        save("voice/" + file + ".ogg", x * fade(time(len(x) / RATE)), peak=0.82)
        print(file, line, "".join(voice.phonemize(line)[0]))

    names = {}
    route = json.loads((OUT.parents[1] / "data/route.json").read_text())
    for i, stop in enumerate(route["stops"]):
        name = stop["name"]
        file = f"stop{i:02d}"
        record(file, "Neste stopp, " + SPOKEN.get(name, name) + ".", 1.07)
        names[name] = file
    (OUT / "voice/index.json").write_text(json.dumps(names, ensure_ascii=False, indent=2) + "\n")
    for file, args in CALLS.items():
        record(file, *args)
