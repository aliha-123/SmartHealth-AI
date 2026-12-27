import 'dart:math' as math;
import 'dart:typed_data';

/// Audio features for the breathing module. Mirrors `ml/audio_features.py`.
/// Input: mono 16 kHz samples in -1..1; only the first 10 seconds are used.
class AudioFeatures {
  static const sr = 16000;
  static const nFft = 512;
  static const nMels = 26;
  static const nMfcc = 13;
  static const frame = 400;
  static const hop = 160;

  static double _mel(double f) => 2595.0 * math.log(1.0 + f / 700.0) / math.ln10;
  static double _melInv(double m) => 700.0 * (math.pow(10, m / 2595.0) - 1.0);

  static final List<Float64List> _fb = _filterbank();
  static final Float64List _hamming =
      Float64List.fromList(List.generate(frame, (n) => 0.54 - 0.46 * math.cos(2 * math.pi * n / (frame - 1))));
  static final List<Float64List> _dct = List.generate(
      nMfcc, (k) => Float64List.fromList(List.generate(nMels, (n) => math.cos(math.pi * k * (2 * n + 1) / (2 * nMels)))));

  static List<Float64List> _filterbank() {
    final mPts = List.generate(nMels + 2, (i) => _mel(0) + (_mel(sr / 2) - _mel(0)) * i / (nMels + 1));
    final bins = mPts.map((m) => ((nFft + 1) * _melInv(m) / sr).floor()).toList();
    final fb = List.generate(nMels, (_) => Float64List(nFft ~/ 2 + 1));
    for (var j = 1; j <= nMels; j++) {
      final l = bins[j - 1], c = bins[j], r = bins[j + 1];
      for (var k = l; k < c; k++) {
        if (c > l) fb[j - 1][k] = (k - l) / (c - l);
      }
      for (var k = c; k < r; k++) {
        if (r > c) fb[j - 1][k] = (r - k) / (r - c);
      }
    }
    return fb;
  }

  /// In-place radix-2 FFT; returns the power spectrum (nFft/2+1 bins).
  static Float64List _power(Float64List frameData) {
    final re = Float64List(nFft), im = Float64List(nFft);
    for (var i = 0; i < frame; i++) {
      re[i] = frameData[i] * _hamming[i];
    }
    // bit reversal
    for (var i = 1, j = 0; i < nFft; i++) {
      var bit = nFft >> 1;
      for (; (j & bit) != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      if (i < j) {
        final t = re[i];
        re[i] = re[j];
        re[j] = t;
      }
    }
    for (var len = 2; len <= nFft; len <<= 1) {
      final ang = -2 * math.pi / len;
      final wr = math.cos(ang), wi = math.sin(ang);
      for (var i = 0; i < nFft; i += len) {
        var cr = 1.0, ci = 0.0;
        for (var k = 0; k < len ~/ 2; k++) {
          final ur = re[i + k], ui = im[i + k];
          final vr = re[i + k + len ~/ 2] * cr - im[i + k + len ~/ 2] * ci;
          final vi = re[i + k + len ~/ 2] * ci + im[i + k + len ~/ 2] * cr;
          re[i + k] = ur + vr;
          im[i + k] = ui + vi;
          re[i + k + len ~/ 2] = ur - vr;
          im[i + k + len ~/ 2] = ui - vi;
          final ncr = cr * wr - ci * wi;
          ci = cr * wi + ci * wr;
          cr = ncr;
        }
      }
    }
    final out = Float64List(nFft ~/ 2 + 1);
    for (var k = 0; k < out.length; k++) {
      out[k] = re[k] * re[k] + im[k] * im[k];
    }
    return out;
  }

  static double _sign(double v) => v > 0 ? 1 : (v < 0 ? -1 : 0);

  static Map<String, double>? compute(Float64List input) {
    final n = math.min(input.length, sr * 10);
    if (n < frame * 3) return null;
    var peak = 0.0;
    for (var i = 0; i < n; i++) {
      peak = math.max(peak, input[i].abs());
    }
    if (peak < 1e-4) return null;
    final x = Float64List(n);
    for (var i = 0; i < n; i++) {
      x[i] = input[i] / peak;
    }
    final nFrames = 1 + (n - frame) ~/ hop;
    final mf = List.generate(nFrames, (_) => Float64List(nMfcc));
    final rms = Float64List(nFrames), zcr = Float64List(nFrames), cen = Float64List(nFrames);
    final lo = Float64List(nFrames), hi = Float64List(nFrames);
    final fr = Float64List(frame);
    final binHz = sr / nFft;
    for (var f = 0; f < nFrames; f++) {
      var e = 0.0, z = 0;
      for (var i = 0; i < frame; i++) {
        fr[i] = x[f * hop + i];
        e += fr[i] * fr[i];
        if (i > 0 && (_sign(fr[i]) - _sign(fr[i - 1])).abs() > 0) z++;
      }
      rms[f] = math.sqrt(e / frame);
      zcr[f] = z / (frame - 1);
      final p = _power(fr);
      var tot = 1e-12, wsum = 0.0, lsum = 0.0, hsum = 0.0;
      for (var k = 0; k < p.length; k++) {
        tot += p[k];
        final hz = k * binHz;
        wsum += p[k] * hz;
        if (hz < 500) lsum += p[k];
        if (hz >= 2000) hsum += p[k];
      }
      cen[f] = wsum / tot;
      lo[f] = lsum / tot;
      hi[f] = hsum / tot;
      final logMel = Float64List(nMels);
      for (var m = 0; m < nMels; m++) {
        var s = 0.0;
        final row = _fb[m];
        for (var k = 0; k < p.length; k++) {
          s += row[k] * p[k];
        }
        logMel[m] = math.log(s + 1e-10);
      }
      for (var c = 0; c < nMfcc; c++) {
        var s = 0.0;
        for (var m = 0; m < nMels; m++) {
          s += _dct[c][m] * logMel[m];
        }
        mf[f][c] = s;
      }
    }
    double mean(Float64List v) => v.reduce((a, b) => a + b) / v.length;
    double std(Float64List v) {
      final m = mean(v);
      var s = 0.0;
      for (final e in v) {
        s += (e - m) * (e - m);
      }
      return math.sqrt(s / v.length);
    }

    Float64List col(int c) => Float64List.fromList([for (final r in mf) r[c]]);
    final out = <String, double>{};
    for (var i = 1; i <= 12; i++) {
      out['mfcc${i}_mean'] = mean(col(i));
    }
    for (var i = 0; i <= 12; i++) {
      out['mfcc${i}_std'] = std(col(i));
    }
    final rmsMax = rms.reduce(math.max);
    out['zcr_mean'] = mean(zcr);
    out['zcr_std'] = std(zcr);
    out['centroid_mean'] = mean(cen);
    out['centroid_std'] = std(cen);
    out['rms_cv'] = std(rms) / (mean(rms) + 1e-9);
    out['active_frac'] = rms.where((v) => v > 0.1 * rmsMax).length / nFrames;
    out['duration_s'] = n / sr;
    out['low_band_ratio'] = mean(lo);
    out['high_band_ratio'] = mean(hi);
    return out;
  }

  /// Decode a 16-bit PCM mono WAV file (what the app records) to samples in -1..1.
  static Float64List? decodeWav(Uint8List bytes) {
    if (bytes.length < 44) return null;
    final bd = ByteData.sublistView(bytes);
    // find "data" chunk
    var pos = 12;
    int channels = 1, bits = 16;
    while (pos + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
      final size = bd.getUint32(pos + 4, Endian.little);
      if (id == 'fmt ') {
        channels = bd.getUint16(pos + 10, Endian.little);
        bits = bd.getUint16(pos + 22, Endian.little);
      }
      if (id == 'data') {
        final start = pos + 8;
        final end = math.min(bytes.length, start + size);
        if (bits != 16) return null;
        final frames = (end - start) ~/ (2 * channels);
        final out = Float64List(frames);
        for (var i = 0; i < frames; i++) {
          out[i] = bd.getInt16(start + i * 2 * channels, Endian.little) / 32768.0;
        }
        return out;
      }
      pos += 8 + size + (size.isOdd ? 1 : 0);
    }
    return null;
  }

  /// Rough noise check for the quality gate: share of clipped samples and overall level.
  static ({bool tooQuiet, bool clipped}) quality(Float64List x) {
    var peak = 0.0, clip = 0;
    for (final v in x) {
      final a = v.abs();
      if (a > peak) peak = a;
      if (a > 0.99) clip++;
    }
    return (tooQuiet: peak < 0.02, clipped: x.isNotEmpty && clip / x.length > 0.02);
  }
}
