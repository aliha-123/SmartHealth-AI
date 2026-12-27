"""Make test fixtures so the Dart unit tests can check the app gives the same numbers as Python."""
import json, os, sys, glob, subprocess, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image
from xgb_export import predict_from_export
from color_features import eyelid_features, jaundice_features
from audio_features import features as audio_feats

DATA, MODELS, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
rng = np.random.default_rng(5)
fx = {"models": {}, "eyelid": [], "jaundice": [], "audio": []}
for f in sorted(glob.glob(f"{MODELS}/*.json")):
    m = json.load(open(f))
    if "trees" not in m:
        continue
    feats = m["features"]
    cases = []
    for k in range(4):
        x = {}
        for name in feats:
            if rng.random() < 0.15:
                x[name] = None
                continue
            lo, hi = {"age": (20, 80), "bmi": (17, 38), "sbp": (95, 190), "dbp": (60, 115), "fasting_glucose": (70, 125),
                      "random_glucose": (70, 300), "pulse": (55, 110), "hb_g_dl": (6, 16), "age_years": (5, 80)}.get(name, (0, 1))
            x[name] = float(round(rng.uniform(lo, hi), 2)) if (lo, hi) != (0, 1) else float(rng.integers(0, 2))
        row = [[np.nan if x[n] is None else x[n] for n in feats]]
        margin, contrib, _ = predict_from_export(m, row)
        val = 1 / (1 + np.exp(-margin[0])) if m.get("objective", "binary:logistic").startswith("binary") else margin[0]
        cases.append({"input": x, "value": float(val), "contrib": {n: float(c) for n, c in zip(feats, contrib[0])}})
    fx["models"][m["name"]] = cases
for p in sorted(glob.glob(f"{DATA}/3_Anemia/Anemia_C_EyelidPhotos_Ghana_beta/images/*/*.png"))[:2]:
    name = "eye_" + os.path.basename(p)
    shutil.copy(p, os.path.join(OUT, name))
    fx["eyelid"].append({"file": name, "features": eyelid_features(Image.open(p))})
for p in sorted(glob.glob(f"{DATA}/4_Jaundice/Jaundice_Newborn_SkinPhotos_China_NeoJaundice/images/*.jpg"))[:2]:
    name = "jx_" + os.path.basename(p).replace(".jpg", ".png")
    Image.open(p).convert("RGB").save(os.path.join(OUT, name))  # PNG so both decoders read identical pixels
    fx["jaundice"].append({"file": name, "features": jaundice_features(Image.open(os.path.join(OUT, name)))})
src = sorted(glob.glob(f"{DATA}/5_Respiratory/Respiratory_CoughBreathing_India_Coswara/audio/cough-heavy/*.flac"))[3]
wav = os.path.join(OUT, "cough_sample.wav")
subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-i", src, "-t", "4", "-ac", "1", "-ar", "16000", "-sample_fmt", "s16", wav], check=True)
raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", wav, "-f", "s16le", "-"], capture_output=True).stdout
x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
fx["audio"].append({"file": "cough_sample.wav", "features": audio_feats(x)})
json.dump(fx, open(os.path.join(OUT, "fixtures.json"), "w"), indent=1)
print({k: len(v) for k, v in fx.items()}, os.listdir(OUT))
