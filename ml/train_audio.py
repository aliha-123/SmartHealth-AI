"""Train the breathing-module audio models and export them for the app.
  resp_cough     : phone cough recording -> has breathing symptoms (Coswara, India)
  resp_breath    : phone deep-breathing recording -> has breathing symptoms (Coswara, India)
  resp_lung      : stethoscope lung sound -> abnormal (crackle / wheeze) (SPRSound, China)
Usage: python3 train_audio.py <datasets_dir> <out_dir>
"""
import json, os, sys, subprocess
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, pandas as pd
from concurrent.futures import ThreadPoolExecutor
from audio_features import features, FEATURES
import train_small_helpers as H

DATA, OUT = sys.argv[1], sys.argv[2]
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache")


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "quiet", "-i", path, "-t", "10", "-ac", "1", "-ar", "16000", "-f", "f32le", "-"],
                         capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32)


def feats_for(paths, cache_name):
    cache = os.path.join(CACHE, cache_name)
    if os.path.exists(cache):
        return pd.read_csv(cache)
    def one(p):
        try:
            f = features(load(p))
        except Exception:
            f = None
        return {"path": p, **(f or {})}
    with ThreadPoolExecutor(2) as ex:
        rows = list(ex.map(one, paths))
    df = pd.DataFrame(rows); df.to_csv(cache, index=False); return df


cd = f"{DATA}/5_Respiratory/Respiratory_CoughBreathing_India_Coswara"
lab = pd.read_csv(f"{cd}/labels.csv")
for sound, name in [("cough_heavy", "resp_cough"), ("breathing_deep", "resp_breath")]:
    L = lab[lab[f"quality_{sound}"].fillna(0) >= 1].dropna(subset=[f"file_{sound}"]).copy()
    L["path"] = cd + "/" + L[f"file_{sound}"]
    F = feats_for(L.path.tolist(), f"{name}.csv")
    D = L.merge(F, on="path").dropna(subset=FEATURES).reset_index(drop=True)
    H.cv_and_fit(name, D, D.label_respiratory_symptoms, D.participant_id, FEATURES, H.CLS | {"max_depth": 3}, 200,
                 "binary:logistic", f"Breathing symptoms from a phone {sound.replace('_', ' ')} recording",
                 "Self-reported cough / breathlessness / fever / cold / sore throat (Coswara, India)", OUT)

sd = f"{DATA}/5_Respiratory/Respiratory_LungSounds_China_SPRSound"
S = pd.read_csv(f"{sd}/labels.csv").dropna(subset=["label_abnormal"]).copy()
S["path"] = sd + "/" + S.file
F = feats_for(S.path.tolist(), "resp_lung.csv")
D = S.merge(F, on="path").dropna(subset=FEATURES).reset_index(drop=True)
H.cv_and_fit("resp_lung", D, D.label_abnormal.astype(int), D.patient_id, FEATURES, H.CLS | {"max_depth": 4}, 250,
             "binary:logistic", "Abnormal lung sound (crackles or wheeze) from a digital stethoscope recording",
             "Expert-annotated abnormal record (SPRSound, Shanghai Children's Medical Center)", OUT)
json.dump(H.REPORT, open(os.path.join(OUT, "audio_report.json"), "w"), indent=1)
