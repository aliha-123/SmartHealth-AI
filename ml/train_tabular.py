"""Train the tabular SmartHealth AI models and export them for on-device (pure Dart) inference.

Models
  diabetes_future  : 3-year diabetes risk (China 211k), validated on Japan NAGALA and Bangladesh DiaHealth
  diabetes_now     : probability of having diabetes now (Bangladesh DiaHealth, South Asian)
  hypertension     : high blood pressure risk WITHOUT a BP machine (China 211k), validated on Japan + Bangladesh

"Works with or without devices": during training, glucose and BP are randomly hidden (set to missing)
so the same model gives a sensible answer when the user has no glucometer or BP cuff.

Export format (one JSON per model): trees as flat arrays with an expected value at every node, so the
app can compute the prediction AND the per-feature contributions (Saabas / tree path attribution,
identical to xgboost pred_contribs(approx=True)).

Usage: python3 train_tabular.py <datasets_dir> <out_dir>
"""
import json, sys, os, datetime
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, pandas as pd, xgboost as xgb
from sklearn.metrics import roc_auc_score, average_precision_score, recall_score, brier_score_loss
from sklearn.model_selection import GroupShuffleSplit, train_test_split
from xgb_export import export_booster, predict_from_export

DATA, OUT = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
RNG = np.random.default_rng(42)
REPORT = {}


def smoker(s):
    return s.map({"current": 1.0, "never": 0.0, "past": 0.0, "none": 0.0})


def augment_missing(X, y, cols_groups, frac=0.5):
    """Copy part of the rows with device readings hidden, so the model also learns the 'no device' case."""
    parts, ys = [X], [y]
    for cols in cols_groups:
        idx = RNG.random(len(X)) < frac
        Xc = X[idx].copy()
        Xc[cols] = np.nan
        parts.append(Xc)
        ys.append(y[idx])
    return pd.concat(parts, ignore_index=True), pd.concat(ys, ignore_index=True)


def metrics(y, p, thr):
    return {"auc": round(roc_auc_score(y, p), 4), "pr_auc": round(average_precision_score(y, p), 4),
            "recall_at_threshold": round(recall_score(y, p >= thr), 4),
            "flagged_share": round(float((p >= thr).mean()), 4), "brier": round(brier_score_loss(y, p), 5),
            "n": int(len(y)), "positives": int(y.sum())}


def train_model(name, X, y, features, groups_missing, valsets, params, desc, label_desc, rounds=300):
    Xtr, Xte, ytr, yte = train_test_split(X, y, test_size=0.2, stratify=y, random_state=7)
    Xtr_a, ytr_a = augment_missing(Xtr, ytr, groups_missing)
    dtr = xgb.DMatrix(Xtr_a[features], label=ytr_a, missing=np.nan)
    dte = xgb.DMatrix(Xte[features], label=yte, missing=np.nan)
    booster = xgb.train(params, dtr, num_boost_round=rounds, evals=[(dte, "test")],
                        early_stopping_rounds=30, verbose_eval=False)
    booster = booster[: booster.best_iteration + 1]
    cfg = json.loads(booster.save_config())
    base_score = float(cfg["learner"]["learner_model_param"]["base_score"].strip("[]"))
    base_margin = float(np.log(base_score / (1 - base_score)))
    model = export_booster(booster, features, base_margin)

    # check the exported model gives exactly the same answers as xgboost
    sample = Xte[features].sample(300, random_state=1)
    m_ref = booster.predict(xgb.DMatrix(sample, missing=np.nan), output_margin=True)
    c_ref = booster.predict(xgb.DMatrix(sample, missing=np.nan), pred_contribs=True, approx_contribs=True)
    m_my, c_my, b_my = predict_from_export(model, sample)
    assert np.allclose(m_ref, m_my, atol=1e-3), (name, np.abs(m_ref - m_my).max())
    assert np.allclose(c_ref[:, :-1], c_my, atol=1e-3), (name, np.abs(c_ref[:, :-1] - c_my).max())

    p_te = booster.predict(dte)
    # population quantiles -> 0..100 risk score ("higher than N of 100 adults")
    p_pop = booster.predict(xgb.DMatrix(X[features], missing=np.nan))
    quant = [float(x) for x in np.quantile(p_pop, np.linspace(0, 1, 101))]
    thr_high = float(np.quantile(p_pop, 0.85)); thr_mod = float(np.quantile(p_pop, 0.60))
    rep = {"internal_test": metrics(yte.values, p_te, thr_high)}
    for vname, (Xv, yv, scenario) in valsets.items():
        pv = booster.predict(xgb.DMatrix(Xv[features], missing=np.nan))
        rep[vname] = metrics(yv.values, pv, np.quantile(pv, 0.85)) | {"scenario": scenario}
    # no-device performance on the internal test set
    for label, cols in [("internal_test_no_glucose", ["fasting_glucose"]),
                        ("internal_test_no_bp", ["sbp", "dbp"]),
                        ("internal_test_questions_only", ["fasting_glucose", "sbp", "dbp"])]:
        cols = [c for c in cols if c in features]
        if not cols:
            continue
        Xn = Xte[features].copy(); Xn[cols] = np.nan
        pn = booster.predict(xgb.DMatrix(Xn, missing=np.nan))
        rep[label] = metrics(yte.values, pn, thr_high)
    REPORT[name] = rep
    gain = booster.get_score(importance_type="gain")
    out = {"name": name, "description": desc, "label": label_desc, "features": features,
           "trained": datetime.date.today().isoformat(), "n_trees": len(model["trees"]),
           "thresholds": {"moderate": thr_mod, "high": thr_high}, "population_quantiles": quant,
           "feature_importance": {f: round(gain.get(f, 0.0), 3) for f in features},
           "validation": rep, **model}
    with open(os.path.join(OUT, f"{name}.json"), "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print(name, json.dumps(rep, indent=1))
    return booster


params = {"objective": "binary:logistic", "eval_metric": "auc", "max_depth": 4, "eta": 0.05,
          "subsample": 0.8, "colsample_bytree": 0.9, "min_child_weight": 20, "lambda": 2.0,
          "tree_method": "hist", "nthread": 2, "seed": 42}

# ---------------- diabetes_future (China) ----------------
FEAT_DF = ["age", "sex_male", "bmi", "sbp", "dbp", "fasting_glucose", "family_history_diabetes", "smoker"]
c = pd.read_csv(f"{DATA}/1_Diabetes/Diabetes_China_211k.csv")
Xc = pd.DataFrame({"age": c.age, "sex_male": c.sex_male, "bmi": c.bmi, "sbp": c.sbp, "dbp": c.dbp,
                   "fasting_glucose": c.fasting_glucose_mgdl,
                   "family_history_diabetes": c.family_history_diabetes, "smoker": smoker(c.smoking)})
yc = c.label_diabetes_future
j = pd.read_csv(f"{DATA}/1_Diabetes/Diabetes_Japan_NAGALA_15k.csv")
Xj = pd.DataFrame({"age": j.age, "sex_male": j.sex_male, "bmi": j.bmi, "sbp": j.sbp, "dbp": j.dbp,
                   "fasting_glucose": j.fasting_glucose_mgdl, "family_history_diabetes": np.nan,
                   "smoker": smoker(j.smoking)})
b = pd.read_csv(f"{DATA}/1_Diabetes/Diabetes_Bangladesh_DiaHealth_5k.csv")
Xb = pd.DataFrame({"age": b.age, "sex_male": b.sex_male, "bmi": b.bmi, "sbp": b.sbp, "dbp": b.dbp,
                   "fasting_glucose": np.nan, "family_history_diabetes": b.family_history_diabetes,
                   "smoker": np.nan})
train_model("diabetes_future", Xc, yc, FEAT_DF, [["fasting_glucose"], ["sbp", "dbp"], ["fasting_glucose", "sbp", "dbp"]],
            {"external_japan": (Xj, j.label_diabetes_future, "Japan NAGALA, future diabetes, same task"),
             "external_bangladesh_no_glucose": (Xb, b.label_diabetes_now,
                                                "Bangladesh DiaHealth, current diabetes, glucose hidden (questions + BP only)")},
            params, "3-year risk of developing type 2 diabetes",
            "Developed diabetes during ~3 years of follow-up (China health check-up cohort)")

# ---------------- diabetes_now (Bangladesh, South Asian) ----------------
FEAT_DN = ["age", "sex_male", "bmi", "sbp", "dbp", "pulse", "random_glucose", "family_history_diabetes",
           "family_history_hypertension"]
Xbn = pd.DataFrame({"age": b.age, "sex_male": b.sex_male, "bmi": b.bmi, "sbp": b.sbp, "dbp": b.dbp, "pulse": b.pulse,
                    "random_glucose": b.glucose_mgdl, "family_history_diabetes": b.family_history_diabetes,
                    "family_history_hypertension": b.family_history_hypertension})
p2 = params | {"min_child_weight": 5, "max_depth": 3}
train_model("diabetes_now", Xbn, b.label_diabetes_now, FEAT_DN,
            [["random_glucose"], ["sbp", "dbp"], ["random_glucose", "sbp", "dbp", "pulse"]], {}, p2,
            "Probability of having diabetes now (South Asian model)",
            "Diagnosed diabetic (Bangladesh DiaHealth, Dhaka)")

# ---------------- hypertension (no BP machine) ----------------
FEAT_HT = ["age", "sex_male", "bmi", "fasting_glucose", "family_history_diabetes", "smoker", "drinker"]
h = pd.read_csv(f"{DATA}/2_Hypertension/Hypertension_China_211k.csv")
Xh = pd.DataFrame({"age": h.age, "sex_male": h.sex_male, "bmi": h.bmi, "fasting_glucose": h.fasting_glucose_mgdl,
                   "family_history_diabetes": h.family_history_diabetes, "smoker": smoker(h.smoking),
                   "drinker": h.drinking.map({"current": 1.0, "never": 0.0, "past": 0.0})})
hj = pd.read_csv(f"{DATA}/2_Hypertension/Hypertension_Japan_NAGALA_15k.csv")
Xhj = pd.DataFrame({"age": hj.age, "sex_male": hj.sex_male, "bmi": hj.bmi, "fasting_glucose": hj.fasting_glucose_mgdl,
                    "family_history_diabetes": np.nan, "smoker": smoker(hj.smoking),
                    "drinker": hj.alcohol.map({"none": 0.0, "light": 1.0, "moderate": 1.0, "heavy": 1.0})})
hb = pd.read_csv(f"{DATA}/2_Hypertension/Hypertension_Bangladesh_DiaHealth_5k.csv")
Xhb = pd.DataFrame({"age": hb.age, "sex_male": hb.sex_male, "bmi": hb.bmi, "fasting_glucose": np.nan,
                    "family_history_diabetes": hb.family_history_diabetes, "smoker": np.nan, "drinker": np.nan})
train_model("hypertension", Xh, h.label_hypertension, FEAT_HT, [["fasting_glucose"]],
            {"external_japan": (Xhj, hj.label_hypertension, "Japan NAGALA"),
             "external_bangladesh": (Xhb, hb.label_hypertension, "Bangladesh DiaHealth (age, sex, BMI, family history only)")},
            params, "Risk of high blood pressure (140/90 or above) without a BP machine",
            "Measured BP of 140/90 or more")

with open(os.path.join(OUT, "tabular_report.json"), "w") as f:
    json.dump(REPORT, f, indent=1)
