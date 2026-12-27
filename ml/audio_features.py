"""Audio features for the breathing module. lib/core/ai/audio_features.dart implements the same steps.

Input: mono 16 kHz samples in -1..1 (the app records 16 kHz mono PCM). At most the first 10 s are used.
  1. Peak-normalise (divide by max |x|), so loudness / phone distance matters less.
  2. Frames of 400 samples (25 ms), hop 160 (10 ms), Hamming window, 512-point FFT power spectrum.
  3. 26 triangular mel filters (HTK mel scale, 0-8000 Hz), log(energy + 1e-10), DCT-II -> 13 MFCCs.
  4. Summary statistics over frames (see FEATURES).
"""
import math
import numpy as np

SR = 16000
N_FFT = 512
N_MELS = 26
N_MFCC = 13
FRAME = 400
HOP = 160

FEATURES = ([f"mfcc{i}_mean" for i in range(1, 13)] + [f"mfcc{i}_std" for i in range(0, 13)] +
            ["zcr_mean", "zcr_std", "centroid_mean", "centroid_std", "rms_cv", "active_frac", "duration_s",
             "low_band_ratio", "high_band_ratio"])


def mel(f):
    return 2595.0 * math.log10(1.0 + f / 700.0)


def mel_inv(m):
    return 700.0 * (10 ** (m / 2595.0) - 1.0)


def mel_filterbank():
    m_pts = [mel(0) + (mel(SR / 2) - mel(0)) * i / (N_MELS + 1) for i in range(N_MELS + 2)]
    bins = [int(math.floor((N_FFT + 1) * mel_inv(m) / SR)) for m in m_pts]
    fb = np.zeros((N_MELS, N_FFT // 2 + 1))
    for j in range(1, N_MELS + 1):
        l, c, r = bins[j - 1], bins[j], bins[j + 1]
        for k in range(l, c):
            if c > l:
                fb[j - 1, k] = (k - l) / (c - l)
        for k in range(c, r):
            if r > c:
                fb[j - 1, k] = (r - k) / (r - c)
    return fb


FB = mel_filterbank()
HAMMING = np.array([0.54 - 0.46 * math.cos(2 * math.pi * n / (FRAME - 1)) for n in range(FRAME)])
DCT = np.array([[math.cos(math.pi * k * (2 * n + 1) / (2 * N_MELS)) for n in range(N_MELS)] for k in range(N_MFCC)])
FREQS = np.arange(N_FFT // 2 + 1) * SR / N_FFT


def features(x):
    x = np.asarray(x, dtype=np.float64)[: SR * 10]
    if len(x) < FRAME * 3:
        return None
    peak = np.max(np.abs(x))
    if peak < 1e-4:
        return None
    x = x / peak
    n_frames = 1 + (len(x) - FRAME) // HOP
    idx = np.arange(FRAME)[None, :] + HOP * np.arange(n_frames)[:, None]
    frames = x[idx]
    rm = np.sqrt(np.mean(frames * frames, axis=1))
    zc = np.mean(np.abs(np.diff(np.sign(frames), axis=1)) > 0, axis=1)
    spec = np.abs(np.fft.rfft(frames * HAMMING, N_FFT, axis=1)) ** 2
    tot = spec.sum(axis=1) + 1e-12
    ce = (spec * FREQS).sum(axis=1) / tot
    lo = spec[:, FREQS < 500].sum(axis=1) / tot
    hi = spec[:, FREQS >= 2000].sum(axis=1) / tot
    mf = np.log(spec @ FB.T + 1e-10) @ DCT.T
    out = {}
    for i in range(1, 13):
        out[f"mfcc{i}_mean"] = float(mf[:, i].mean())
    for i in range(0, 13):
        out[f"mfcc{i}_std"] = float(mf[:, i].std())
    out.update({"zcr_mean": float(np.mean(zc)), "zcr_std": float(np.std(zc)),
                "centroid_mean": float(np.mean(ce)), "centroid_std": float(np.std(ce)),
                "rms_cv": float(rm.std() / (rm.mean() + 1e-9)), "active_frac": float(np.mean(rm > 0.1 * rm.max())),
                "duration_s": len(x) / SR, "low_band_ratio": float(np.mean(lo)), "high_band_ratio": float(np.mean(hi))})
    return out
