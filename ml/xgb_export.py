"""Export xgboost models to the flat JSON tree format the app reads, plus a reference predictor."""
import json
import numpy as np


def export_booster(booster, features, base_margin):
    trees_json = booster.get_dump(dump_format="json", with_stats=True)
    fidx = {f: i for i, f in enumerate(features)}
    out_trees = []
    for tj in trees_json:
        t = json.loads(tj)
        nodes = {}

        def walk(n):
            nodes[n["nodeid"]] = n
            for c in n.get("children", []):
                walk(c)

        walk(t)
        n_nodes = max(nodes) + 1
        feat = [-1] * n_nodes; thr = [0.0] * n_nodes; left = [-1] * n_nodes; right = [-1] * n_nodes
        miss = [-1] * n_nodes; val = [0.0] * n_nodes; cover = [0.0] * n_nodes

        def value(nid):
            n = nodes[nid]
            cover[nid] = float(n["cover"])
            if "leaf" in n:
                val[nid] = float(n["leaf"])
                return val[nid], cover[nid]
            feat[nid] = fidx[n["split"]]
            thr[nid] = float(n["split_condition"])
            left[nid], right[nid], miss[nid] = n["yes"], n["no"], n["missing"]
            vl, cl = value(n["yes"]); vr, cr = value(n["no"])
            val[nid] = (vl * cl + vr * cr) / (cl + cr)
            return val[nid], cover[nid]

        value(0)
        out_trees.append({"f": feat, "t": thr, "l": left, "r": right,
                          "m": miss, "v": [round(x, 7) for x in val]})
    return {"base_margin": base_margin, "trees": out_trees}


def predict_from_export(model, X):
    """Reference implementation of what the Dart code does (prediction + Saabas contributions)."""
    feats = np.asarray(X, dtype=np.float32).astype(float)  # xgboost compares in float32
    n, d = feats.shape
    margin = np.full(n, model["base_margin"])
    contrib = np.zeros((n, d))
    bias = np.full(n, model["base_margin"])
    for t in model["trees"]:
        for i in range(n):
            nid = 0
            bias[i] += t["v"][0]
            while t["f"][nid] >= 0:
                f = t["f"][nid]
                x = feats[i, f]
                if np.isnan(x):
                    nxt = t["m"][nid]
                else:
                    nxt = t["l"][nid] if x < float(np.float32(t["t"][nid])) else t["r"][nid]
                contrib[i, f] += t["v"][nxt] - t["v"][nid]
                nid = nxt
            margin[i] += t["v"][nid]
    return margin, contrib, bias


def base_margin_of(booster, objective="binary:logistic"):
    cfg = json.loads(booster.save_config())
    bs = float(cfg["learner"]["learner_model_param"]["base_score"].strip("[]"))
    return float(np.log(bs / (1 - bs))) if objective.startswith("binary") else bs
