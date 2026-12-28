import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Colour features for the photo modules. Mirrors `ml/color_features.py` step by step,
/// so the phone computes the same numbers the models were trained on.
class ColorFeatures {
  static ({List<double> r, List<double> g, List<double> b, List<double> yy, List<double> xx}) _sample(img.Image im) {
    final w = im.width, h = im.height;
    final step = math.max(1, math.sqrt(w * h / 20000.0).floor());
    final r = <double>[], g = <double>[], b = <double>[], yy = <double>[], xx = <double>[];
    for (var y = 0; y < h; y += step) {
      for (var x = 0; x < w; x += step) {
        final p = im.getPixel(x, y);
        r.add(p.r.toDouble());
        g.add(p.g.toDouble());
        b.add(p.b.toDouble());
        yy.add(y / h);
        xx.add(x / w);
      }
    }
    return (r: r, g: g, b: b, yy: yy, xx: xx);
  }

  static double _lin(double c) {
    c = c / 255.0;
    return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  }

  static double _f(double t) => t > 0.008856 ? math.pow(t, 1.0 / 3.0).toDouble() : 7.787 * t + 16.0 / 116.0;

  /// sRGB 0..255 -> CIE L*a*b* (D65).
  static (double, double, double) srgbToLab(double r, double g, double b) {
    final rr = _lin(r), gg = _lin(g), bb = _lin(b);
    final x = (0.4124 * rr + 0.3576 * gg + 0.1805 * bb) / 0.95047;
    final y = (0.2126 * rr + 0.7152 * gg + 0.0722 * bb) / 1.0;
    final z = (0.0193 * rr + 0.1192 * gg + 0.9505 * bb) / 1.08883;
    final fx = _f(x), fy = _f(y), fz = _f(z);
    return (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz));
  }

  /// Python round(): halves go to the even number.
  static int _roundHalfEven(double v) {
    final f = v.floorToDouble();
    final diff = v - f;
    if (diff > 0.5) return f.toInt() + 1;
    if (diff < 0.5) return f.toInt();
    return f.toInt().isEven ? f.toInt() : f.toInt() + 1;
  }

  static double q(List<double> x, double p) {
    if (x.isEmpty) return 0.0;
    final s = [...x]..sort();
    return s[_roundHalfEven(p / 100.0 * (s.length - 1))];
  }

  static double median(List<double> x) {
    if (x.isEmpty) return 0.0;
    final s = [...x]..sort();
    final n = s.length;
    return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2.0;
  }

  static double _mean(Iterable<double> x) {
    var s = 0.0, n = 0;
    for (final v in x) {
      s += v;
      n++;
    }
    return n == 0 ? 0.0 : s / n;
  }

  /// Eyelid (conjunctiva) features. Returns null when too few tissue pixels are found.
  static Map<String, double>? eyelid(img.Image im) {
    final s = _sample(im);
    final rs = <double>[], gs = <double>[], bs = <double>[], mxs = <double>[], mns = <double>[];
    for (var i = 0; i < s.r.length; i++) {
      final r = s.r[i], g = s.g[i], b = s.b[i];
      final mx = math.max(math.max(r, g), b), mn = math.min(math.min(r, g), b);
      if (mx > 40 && r >= g && r >= b && mx < 252) {
        rs.add(r);
        gs.add(g);
        bs.add(b);
        mxs.add(mx);
        mns.add(mn);
      }
    }
    if (rs.length < 30) return null;
    final ls = <double>[], as_ = <double>[], bls = <double>[];
    var ery = 0.0, rc = 0.0, gc = 0.0, sat = 0.0, pale = 0;
    for (var i = 0; i < rs.length; i++) {
      final (l, a, bb) = srgbToLab(rs[i], gs[i], bs[i]);
      ls.add(l);
      as_.add(a);
      bls.add(bb);
      final sum = rs[i] + gs[i] + bs[i] + 1e-6;
      ery += (math.log(rs[i] + 1) - math.log(gs[i] + 1)) / math.ln10;
      rc += rs[i] / sum;
      gc += gs[i] / sum;
      sat += mxs[i] > 0 ? (mxs[i] - mns[i]) / math.max(mxs[i], 1e-6) : 0;
      if (a < 20) pale++;
    }
    final n = rs.length.toDouble();
    final lMed = q(ls, 50), aMed = q(as_, 50);
    return {
      'L_med': lMed,
      'a_med': aMed,
      'b_med': q(bls, 50),
      'a_p25': q(as_, 25),
      'a_p75': q(as_, 75),
      'L_p75': q(ls, 75),
      'erythema': ery / n,
      'r_chroma': rc / n,
      'g_chroma': gc / n,
      'sat_mean': sat / n,
      'pale_frac': pale / n,
      'a_over_L': aMed / math.max(lMed, 1.0),
    };
  }

  /// Newborn skin on the colour card: centre window = skin, outer ring = white/grey reference.
  /// Adult eye-white yellowness (beta colour check, no trained model).
  /// Finds the whitish pixels of the eye white in the centre of the photo and compares their
  /// yellowness (Lab b*) with the brightest highlights, which carry the colour of the room light.
  /// Returns null if not enough eye white is visible.
  static Map<String, double>? eyeWhite(img.Image im) {
    final s = _sample(im);
    final lab = <(double, double, double)>[];
    for (var i = 0; i < s.r.length; i++) {
      final y = s.yy[i], x = s.xx[i];
      if (y < 0.2 || y > 0.8 || x < 0.1 || x > 0.9) continue;
      lab.add(srgbToLab(s.r[i], s.g[i], s.b[i]));
    }
    if (lab.length < 50) return null;
    final ls = lab.map((e) => e.$1).toList();
    final hi = q(ls, 0.98);
    // white reference: the brightest pixels (light colour)
    final ref = lab.where((e) => e.$1 >= hi).map((e) => e.$3).toList();
    // eye white: light, not red (skin and blood vessels are red), below the highlights
    final white = lab.where((e) => e.$1 > 55 && e.$1 < hi && e.$2 < 8).toList();
    if (white.length < lab.length * 0.03 || ref.isEmpty) return null;
    final bWhite = median(white.map((e) => e.$3).toList());
    final bRef = median(ref);
    final yellow = bWhite - bRef;
    final index = ((yellow - 4) / 14).clamp(0.0, 1.0);
    return {'eye_b': bWhite, 'ref_b': bRef, 'eye_yellow_delta': yellow, 'eye_yellow': index, 'eye_white_share': white.length / lab.length};
  }

  static Map<String, double> jaundice(img.Image im) {
    final s = _sample(im);
    final cr = <double>[], cg = <double>[], cb = <double>[];
    final gr = <double>[], gg = <double>[], gb = <double>[], glum = <double>[];
    for (var i = 0; i < s.r.length; i++) {
      final y = s.yy[i], x = s.xx[i];
      final r = s.r[i], g = s.g[i], b = s.b[i];
      if (y >= 0.35 && y <= 0.65 && x >= 0.35 && x <= 0.65) {
        cr.add(r);
        cg.add(g);
        cb.add(b);
      }
      final ring = y < 0.15 || y > 0.85 || x < 0.15 || x > 0.85;
      final mx = math.max(math.max(r, g), b), mn = math.min(math.min(r, g), b);
      final sat = (mx - mn) / math.max(mx, 1e-6);
      if (ring && sat < 0.12 && mx > 120) {
        gr.add(r);
        gg.add(g);
        gb.add(b);
        glum.add(0.299 * r + 0.587 * g + 0.114 * b);
      }
    }
    var refFound = 1.0;
    double rw, gw, bw;
    if (gr.length >= 30) {
      final cut = q(glum, 90);
      final selR = <double>[], selG = <double>[], selB = <double>[];
      for (var i = 0; i < gr.length; i++) {
        if (glum[i] >= cut) {
          selR.add(gr[i]);
          selG.add(gg[i]);
          selB.add(gb[i]);
        }
      }
      rw = _mean(selR);
      gw = _mean(selG);
      bw = _mean(selB);
    } else {
      rw = gw = bw = 255.0;
      refFound = 0.0;
    }
    final sr = median(cr), sg = median(cg), sb = median(cb);
    final br = math.min(255.0, sr / rw * 235.0), bgc = math.min(255.0, sg / gw * 235.0), bbc = math.min(255.0, sb / bw * 235.0);
    final (l, a, bLab) = srgbToLab(br, bgc, bbc);
    final (_, _, bRaw) = srgbToLab(sr, sg, sb);
    final sum = br + bgc + bbc + 1e-6;
    return {
      'skin_L': l,
      'skin_a': a,
      'skin_b': bLab,
      'skin_r': br / sum,
      'skin_g': bgc / sum,
      'skin_bl': bbc / sum,
      'skin_cb': 128 - 0.168736 * br - 0.331264 * bgc + 0.5 * bbc,
      'skin_cr': 128 + 0.5 * br - 0.418688 * bgc - 0.081312 * bbc,
      'raw_b': bRaw,
      'b_minus_a': bLab - a,
      'ref_found': refFound,
    };
  }

  /// Photo quality gate (B6): too dark, too bright or too blurry photos are rejected before the model runs.
  static PhotoQuality quality(img.Image im) {
    final g = img.grayscale(img.copyResize(im, width: 160));
    var sum = 0.0, n = 0;
    for (final p in g) {
      sum += p.r;
      n++;
    }
    final mean = sum / n;
    // variance of a simple Laplacian = sharpness
    var lapSum = 0.0, lapSq = 0.0, m = 0;
    for (var y = 1; y < g.height - 1; y++) {
      for (var x = 1; x < g.width - 1; x++) {
        final c = g.getPixel(x, y).r.toDouble();
        final lap = 4 * c -
            g.getPixel(x - 1, y).r -
            g.getPixel(x + 1, y).r -
            g.getPixel(x, y - 1).r -
            g.getPixel(x, y + 1).r;
        lapSum += lap;
        lapSq += lap * lap;
        m++;
      }
    }
    final lapVar = lapSq / m - math.pow(lapSum / m, 2);
    return PhotoQuality(brightness: mean, sharpness: lapVar.toDouble());
  }
}

class PhotoQuality {
  PhotoQuality({required this.brightness, required this.sharpness});
  final double brightness;
  final double sharpness;
  bool get tooDark => brightness < 45;
  bool get tooBright => brightness > 235;
  bool get blurry => sharpness < 25;
  bool get ok => !tooDark && !tooBright && !blurry;
}
