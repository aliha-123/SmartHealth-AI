"""Train the anemia and jaundice models (small datasets) and export them for the app.

  anemia_eyelid      : eyelid colour features -> anemic yes/no (Ghana, 497 unique photos)          [beta]
  anemia_child_risk  : diet / care questions -> anemia risk, children 6-23 months (Qinghai, 751)
  anemia_cbc         : full CBC values -> anemia (India + Bangladesh, 1,326) - double-checks the WHO rules
  jaundice_bili      : calibration-card skin colour + age/weight -> bilirubin mg/dL (NeoJaundice, 2,235 photos)
  jaundice_treat     : same inputs -> needs treatment yes/no

Small data, so metrics come from 5-fold cross-validation grouped by person.
Usage: python3 train_small.py <datasets_dir> <out_dir>
"""
import json, os, sys, datetime
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, pandas as pd, xgboost as xgb
from PIL import Image
from sklearn.model_selection import StratifiedGroupKFold, GroupKFold
from sklearn.metrics import roc_auc_score, recall_score, mean_absolute_error, average_precision_score
from xgb_export import export_booster, predict_from_export, base_margin_of
from color_features import eyelid_features, jaundice_features, EYELID_FEATURES, JAUNDICE_FEATURES

DATA, OUT = sys.argv[1], sys.argv[2]
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "cache")
os.makedirs(OUT, exist_ok=True); os.makedirs(CACHE, exist_ok=True)
REPORT = {}


def cv_and_fit(name, X, y, groups, features, params, rounds, objective, desc, label, extra=None):
    oof = np.zeros(len(y))
    splitter = (StratifiedGroupKFold(5, shuffle=True, random_state=3) if objective.startswith("binary")
                else GroupKFold(5))
    for tr, te in splitter.split(X, y, groups):
        b = xgb.train(params, xgb.DMatrix(X.iloc[tr][features], label=y.iloc[tr], missing=np.nan), rounds)
        oof[te] = b.predict(xgb.DMatrix(X.iloc[te][features], missing=np.nan))
    booster = xgb.train(params, xgb.DMatrix(X[features], label=y, missing=np.nan), rounds)
    model = export_booster(booster, features, base_margin_of(booster, objective))
    s = X[features].head(200)
    m_ref = booster.predict(xgb.DMatrix(s, missing=np.nan), output_margin=True)
    m_my, _, _ = predict_from_export(model, s)
    assert np.allclose(m_ref, m_my, atol=1e-3), (name, np.abs(m_ref - m_my).max())
    if objective.startswith("binary"):
        p_all = booster.predict(xgb.DMatrix(X[features], missing=np.nan))
        thr_high = float(np.quantile(oof, 1 - y.mean())) if y.mean() < 0.5 else 0.5
        rep = {"cv_auc": round(roc_auc_score(y, oof), 4), "cv_pr_auc": round(average_precision_score(y, oof), 4),
               "cv_recall_at_0.5": round(recall_score(y, oof >= 0.5), 4), "n": int(len(y)), "positives": int(y.sum())}
        thresholds = {"moderate": 0.35, "high": 0.5}
        quant = [float(v) for v in np.quantile(p_all, np.linspace(0, 1, 101))]
    else:
        rep = {"cv_mae": round(mean_absolute_error(y, oof), 3),
               "cv_corr": round(float(np.corrcoef(y, oof)[0, 1]), 4), "n": int(len(y))}
        thresholds, quant = {}, []
    if extra:
        rep.update(extra(oof))
    REPORT[name] = rep
    gain = booster.get_score(importance_type="gain")
    out = {"name": name, "description": desc, "label": label, "objective": objective, "features": features,
           "trained": datetime.date.today().isoformat(), "n_trees": len(model["trees"]),
           "thresholds": thresholds, "population_quantiles": quant,
           "feature_importance": {f: round(gain.get(f, 0.0), 3) for f in features}, "validation": rep, **model}
    json.dump(out, open(os.path.join(OUT, f"{name}.json"), "w"), separators=(",", ":"))
    print(name, rep)
    return oof


CLS = {"objective": "binary:logistic", "max_depth": 3, "eta": 0.05, "subsample": 0.8, "colsample_bytree": 0.9,
       "min_child_weight": 3, "lambda": 2.0, "nthread": 2, "seed": 1, "eval_metric": "auc"}
REG = CLS | {"objective": "reg:squarederror", "eval_metric": "mae"}

# ---------------- eyelid ----------------
ed = f"{DATA}/3_Anemia/Anemia_C_EyelidPhotos_Ghana_beta"
cache = os.path.join(CACHE, "eyelid_features.csv")
if not os.path.exists(cache):
    lab = pd.read_csv(f"{ed}/labels.csv"); rows = []
    for _, r in lab.iterrows():
        f = eyelid_features(Image.open(os.path.join(ed, r.image_path)))
        if f:
            rows.append({"image_id": r.image_id, "label": r.label_anemia, **f})
    pd.DataFrame(rows).to_csv(cache, index=False)
E = pd.read_csv(cache)
cv_and_fit("anemia_eyelid", E, E.label, E.image_id, EYELID_FEATURES, CLS, 150, "binary:logistic",
           "Possible anemia from an eyelid (conjunctiva) photo - beta, always confirm with a blood test",
           "Hb below WHO cut-off (Ghana children, 6-60 months)")

# ---------------- child risk questions ----------------
Q = pd.read_csv(f"{DATA}/3_Anemia/Anemia_B_RiskQuestions_Children_China/Anemia_Risk_China_Qinghai_Children_751.csv")
Q["age_months_mid"] = Q.age_group_months.map({"6-11": 9, "12-17": 15, "18-23": 21})
QF = ["age_months_mid", "sex_male", "breastfed_last_24h", "took_vitamin_or_mineral_supplement", "ate_meat",
      "ate_organ_meat_liver", "ate_eggs", "ate_fish", "ate_beans_lentils_nuts", "ate_dark_green_leafy_veg",
      "ate_dairy", "ate_iron_sprinkles", "mother_education_level", "diet_diversity_score"]
cv_and_fit("anemia_child_risk", Q, Q.label_anemia, Q.child_id, QF, CLS | {"max_depth": 2}, 120, "binary:logistic",
           "Anemia risk for children 6-23 months from simple diet and care questions",
           "Altitude-adjusted Hb < 10.5 g/dL (WHO 2024), rural Qinghai")

# ---------------- CBC double-check ----------------
C = pd.read_csv(f"{DATA}/3_Anemia/Anemia_A_LabReport_CBC_India_Bangladesh/Anemia_CBC_SouthAsia_Combined.csv")
C = C.dropna(subset=["hb_g_dl"]).reset_index(drop=True)
CF = ["age_years", "sex_male", "hb_g_dl", "rbc_million_per_ul", "pcv_percent", "mcv_fl", "mch_pg", "mchc_g_dl"]
cv_and_fit("anemia_cbc", C, C.label_anemia, C.record_id, CF, CLS, 150, "binary:logistic",
           "Anemia from a full blood count (double-checks the WHO rules)", "Hb below WHO cut-off")

# ---------------- jaundice ----------------
jd = f"{DATA}/4_Jaundice/Jaundice_Newborn_SkinPhotos_China_NeoJaundice"
cache = os.path.join(CACHE, "jaundice_features.csv")
if not os.path.exists(cache):
    lab = pd.read_csv(f"{jd}/labels.csv"); rows = []
    for _, r in lab.iterrows():
        rows.append({"patient_id": r.patient_id, "image_file": r.image_file, **jaundice_features(Image.open(os.path.join(jd, r.image_path)))})
    feats = pd.DataFrame(rows)
    feats.merge(lab, on=["patient_id", "image_file"]).to_csv(cache, index=False)
J = pd.read_csv(cache)
JF = JAUNDICE_FEATURES + ["age_days", "gestational_age_weeks", "birth_weight_g"]
print("ref found share", J.ref_found.mean())


def bili_extra(oof):
    pred_flag = oof >= 12.0
    return {"cv_within_3mg": round(float(np.mean(np.abs(oof - J.bilirubin_mg_dl) <= 3)), 4),
            "cv_recall_bili_ge_15_flagged_at_12": round(float(pred_flag[J.bilirubin_mg_dl >= 15].mean()), 4)}


cv_and_fit("jaundice_bili", J, J.bilirubin_mg_dl, J.patient_id, JF, REG | {"max_depth": 4}, 250, "reg:squarederror",
           "Estimated bilirubin (mg/dL) from a skin photo on the colour card plus age and weight",
           "Blood (serum) bilirubin, NeoJaundice", extra=bili_extra)
cv_and_fit("jaundice_treat", J, J.label_treatment_needed, J.patient_id, JF, CLS | {"max_depth": 4}, 250,
           "binary:logistic", "Newborn may need jaundice treatment - see a doctor",
           "Doctor decided phototherapy/treatment needed, NeoJaundice")

json.dump(REPORT, open(os.path.join(OUT, "small_report.json"), "w"), indent=1)
