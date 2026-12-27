"""Colour features for the photo modules. The Dart file lib/core/ai/color_features.dart implements
EXACTLY the same steps, so the app and the training data give the same numbers.

Steps shared by both modules
  1. Sample pixels on a grid: step = max(1, floor(sqrt(w*h / 20000))).
  2. Convert sRGB (0-255) to CIE L*a*b* (D65), formula in srgb_to_lab().
"""
import math
import numpy as np
from PIL import Image


def srgb_to_lab(r, g, b):
    """r,g,b arrays in 0..255 -> L, a, b arrays (D65 white)."""
    def lin(c):
        c = c / 255.0
        return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    R, G, B = lin(r), lin(g), lin(b)
    X = (0.4124 * R + 0.3576 * G + 0.1805 * B) / 0.95047
    Y = (0.2126 * R + 0.7152 * G + 0.0722 * B) / 1.0
    Z = (0.0193 * R + 0.1192 * G + 0.9505 * B) / 1.08883
    def f(t):
        return np.where(t > 0.008856, np.cbrt(t), 7.787 * t + 16.0 / 116.0)
    fx, fy, fz = f(X), f(Y), f(Z)
    return 116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)


def sample(img):
    a = np.asarray(img.convert("RGB"), dtype=np.float64)
    h, w, _ = a.shape
    step = max(1, int(math.floor(math.sqrt(w * h / 20000.0))))
    ys = np.arange(0, h, step); xs = np.arange(0, w, step)
    s = a[np.ix_(ys, xs)]
    yy, xx = np.meshgrid(ys / h, xs / w, indexing="ij")
    return s[..., 0].ravel(), s[..., 1].ravel(), s[..., 2].ravel(), yy.ravel(), xx.ravel()


def q(x, p):
    """Percentile by sorting and nearest rank (same rule in Dart)."""
    if len(x) == 0:
        return 0.0
    xs = np.sort(x)
    k = int(round(p / 100.0 * (len(xs) - 1)))
    return float(xs[k])


EYELID_FEATURES = ["L_med", "a_med", "b_med", "a_p25", "a_p75", "L_p75", "erythema", "r_chroma", "g_chroma",
                   "sat_mean", "pale_frac", "a_over_L"]


def eyelid_features(img):
    """Pixels of eyelid tissue: not dark, and redder than they are blue/green (pink tissue)."""
    r, g, b, _, _ = sample(img)
    mx = np.maximum(np.maximum(r, g), b); mn = np.minimum(np.minimum(r, g), b)
    keep = (mx > 40) & (r >= g) & (r >= b) & (mx < 252)
    r, g, b, mx, mn = r[keep], g[keep], b[keep], mx[keep], mn[keep]
    if len(r) < 30:
        return None
    L, A, B = srgb_to_lab(r, g, b)
    s = r + g + b + 1e-6
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    feats = {
        "L_med": q(L, 50), "a_med": q(A, 50), "b_med": q(B, 50), "a_p25": q(A, 25), "a_p75": q(A, 75),
        "L_p75": q(L, 75),
        "erythema": float(np.mean(np.log10(r + 1) - np.log10(g + 1))),
        "r_chroma": float(np.mean(r / s)), "g_chroma": float(np.mean(g / s)),
        "sat_mean": float(np.mean(sat)), "pale_frac": float(np.mean(A < 20)),
        "a_over_L": q(A, 50) / max(q(L, 50), 1.0),
    }
    return feats


JAUNDICE_FEATURES = ["skin_L", "skin_a", "skin_b", "skin_r", "skin_g", "skin_bl", "skin_cb", "skin_cr",
                     "raw_b", "b_minus_a", "ref_found"]


def jaundice_features(img):
    """Skin = centre window of the calibration card (35%-65%). White reference = brightest grey pixels in the
    outer ring (outside 15%-85%). Skin colour is divided by the white reference (white balance)."""
    r, g, b, yy, xx = sample(img)
    centre = (yy >= 0.35) & (yy <= 0.65) & (xx >= 0.35) & (xx <= 0.65)
    ring = (yy < 0.15) | (yy > 0.85) | (xx < 0.15) | (xx > 0.85)
    mx = np.maximum(np.maximum(r, g), b); mn = np.minimum(np.minimum(r, g), b)
    sat = (mx - mn) / np.maximum(mx, 1e-6)
    grey = ring & (sat < 0.12) & (mx > 120)
    ref_found = 1.0
    if grey.sum() >= 30:
        lum = 0.299 * r + 0.587 * g + 0.114 * b
        cut = q(lum[grey], 90)
        sel = grey & (lum >= cut)
        rw, gw, bw = r[sel].mean(), g[sel].mean(), b[sel].mean()
    else:
        rw = gw = bw = 255.0; ref_found = 0.0
    sr, sg, sb = np.median(r[centre]), np.median(g[centre]), np.median(b[centre])
    br = min(255.0, sr / rw * 235.0); bg = min(255.0, sg / gw * 235.0); bb = min(255.0, sb / bw * 235.0)
    L, A, B = srgb_to_lab(np.array([br]), np.array([bg]), np.array([bb]))
    _, _, Braw = srgb_to_lab(np.array([sr]), np.array([sg]), np.array([sb]))
    s = br + bg + bb + 1e-6
    y = 0.299 * br + 0.587 * bg + 0.114 * bb
    return {"skin_L": float(L[0]), "skin_a": float(A[0]), "skin_b": float(B[0]),
            "skin_r": br / s, "skin_g": bg / s, "skin_bl": bb / s,
            "skin_cb": 128 - 0.168736 * br - 0.331264 * bg + 0.5 * bb - 0 * y,
            "skin_cr": 128 + 0.5 * br - 0.418688 * bg - 0.081312 * bb,
            "raw_b": float(Braw[0]), "b_minus_a": float(B[0] - A[0]), "ref_found": ref_found}
