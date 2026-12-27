"""Shared cross-validation + export helper for the small models."""
import json, os, datetime
import numpy as np, xgboost as xgb
from sklearn.model_selection import StratifiedGroupKFold, GroupKFold
from sklearn.metrics import roc_auc_score, recall_score, mean_absolute_error, average_precision_score
from xgb_export import export_booster, predict_from_export, base_margin_of

REPORT = {}


def cv_and_fit(name, X, y, groups, features, params, rounds, objective, desc, label, out_dir, extra=None):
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
    json.dump(out, open(os.path.join(out_dir, f"{name}.json"), "w"), separators=(",", ":"))
    print(name, rep)
    return oof


CLS = {"objective": "binary:logistic", "max_depth": 3, "eta": 0.05, "subsample": 0.8, "colsample_bytree": 0.9,
       "min_child_weight": 3, "lambda": 2.0, "nthread": 2, "seed": 1, "eval_metric": "auc"}
REG = CLS | {"objective": "reg:squarederror", "eval_metric": "mae"}

