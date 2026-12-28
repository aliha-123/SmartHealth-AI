import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// One gradient-boosted tree model trained in Python (xgboost) and exported to JSON by
/// `ml/xgb_export.py`. Runs fully offline on the phone.
///
/// Besides the prediction it returns the contribution of every input (tree path attribution,
/// the same numbers as xgboost `pred_contribs(approx=True)`), which the app shows as
/// "the top reasons for your result".
class TreeModel {
  TreeModel._(this.name, this.description, this.features, this.objective, this.baseMargin,
      this._trees, this.thresholds, this.quantiles, this.validation);

  final String name;
  final String description;
  final List<String> features;
  final String objective;
  final double baseMargin;
  final List<_Tree> _trees;
  final Map<String, double> thresholds;
  final List<double> quantiles;
  final Map<String, dynamic> validation;

  bool get isClassifier => objective.startsWith('binary');

  static Future<TreeModel> load(String name) async {
    // bytes + utf8 instead of loadString: loadString moves big files to a background isolate,
    // which is slow (and can stall) in browsers
    final data = await rootBundle.load('assets/models/$name.json');
    final raw = utf8.decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return TreeModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  factory TreeModel.fromJson(Map<String, dynamic> j) {
    final trees = (j['trees'] as List).map((t) => _Tree.fromJson(t as Map<String, dynamic>)).toList();
    final thr = <String, double>{};
    (j['thresholds'] as Map? ?? {}).forEach((k, v) => thr[k as String] = (v as num).toDouble());
    return TreeModel._(
      j['name'] as String,
      (j['description'] ?? '') as String,
      (j['features'] as List).cast<String>(),
      (j['objective'] ?? 'binary:logistic') as String,
      (j['base_margin'] as num).toDouble(),
      trees,
      thr,
      ((j['population_quantiles'] as List?) ?? const []).map((e) => (e as num).toDouble()).toList(),
      (j['validation'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }

  static final Float32List _f32 = Float32List(1);
  static double _toF32(double v) {
    _f32[0] = v;
    return _f32[0];
  }

  /// [inputs] maps feature name -> value; a missing key or null means "not known" (no device reading).
  ModelOutput predict(Map<String, double?> inputs) {
    final x = List<double>.generate(features.length, (i) {
      final v = inputs[features[i]];
      return v == null || v.isNaN ? double.nan : _toF32(v);
    });
    var margin = baseMargin;
    var bias = baseMargin;
    final contrib = List<double>.filled(features.length, 0);
    for (final t in _trees) {
      var node = 0;
      bias += t.value[0];
      while (t.feature[node] >= 0) {
        final f = t.feature[node];
        final v = x[f];
        final next = v.isNaN ? t.missing[node] : (v < t.threshold[node] ? t.left[node] : t.right[node]);
        contrib[f] += t.value[next] - t.value[node];
        node = next;
      }
      margin += t.value[node];
    }
    final value = isClassifier ? 1 / (1 + math.exp(-margin)) : margin;
    final c = <String, double>{};
    for (var i = 0; i < features.length; i++) {
      c[features[i]] = contrib[i];
    }
    return ModelOutput(value: value, margin: margin, bias: bias, contributions: c, model: this);
  }

  /// 0..100: share of the training population with a lower predicted risk.
  int percentile(double p) {
    if (quantiles.isEmpty) return (p * 100).round().clamp(0, 100);
    var lo = 0;
    while (lo < quantiles.length && quantiles[lo] < p) {
      lo++;
    }
    return (lo * 100 / (quantiles.length - 1)).round().clamp(0, 100);
  }
}

class ModelOutput {
  ModelOutput({required this.value, required this.margin, required this.bias, required this.contributions, required this.model});

  /// Probability (classifier) or predicted value (regression).
  final double value;
  final double margin;
  final double bias;
  final Map<String, double> contributions;
  final TreeModel model;

  int get percentile => model.percentile(value);

  /// Features sorted by how much they pushed the result up (positive) or down (negative).
  List<MapEntry<String, double>> topReasons({int n = 3, bool onlyIncreasing = false}) {
    final list = contributions.entries.where((e) => e.value.abs() > 1e-4 && (!onlyIncreasing || e.value > 0)).toList()
      ..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    return list.take(n).toList();
  }
}

class _Tree {
  _Tree(this.feature, this.threshold, this.left, this.right, this.missing, this.value);
  final Int32List feature;
  final Float32List threshold;
  final Int32List left;
  final Int32List right;
  final Int32List missing;
  final Float64List value;

  factory _Tree.fromJson(Map<String, dynamic> j) {
    Int32List ints(String k) => Int32List.fromList((j[k] as List).map((e) => (e as num).toInt()).toList());
    return _Tree(
      ints('f'),
      Float32List.fromList((j['t'] as List).map((e) => (e as num).toDouble()).toList()),
      ints('l'),
      ints('r'),
      ints('m'),
      Float64List.fromList((j['v'] as List).map((e) => (e as num).toDouble()).toList()),
    );
  }
}

/// Loads every model once and keeps it in memory.
class ModelRegistry {
  ModelRegistry._();
  static final ModelRegistry instance = ModelRegistry._();

  static const names = [
    'diabetes_future',
    'diabetes_now',
    'hypertension',
    'anemia_cbc',
    'anemia_eyelid',
    'jaundice_bili',
    'jaundice_treat',
    'resp_cough',
    'resp_breath',
    'resp_lung',
  ];

  final Map<String, TreeModel> _models = {};
  bool get loaded => _models.length == names.length;

  /// Loads all models at the same time (much faster on the web, where each is a separate download).
  Future<void> loadAll() async {
    await Future.wait([
      for (final n in names)
        if (_models[n] == null)
          TreeModel.load(n).then((m) => _models[n] = m),
    ]);
  }

  TreeModel operator [](String name) {
    final m = _models[name];
    if (m == null) throw StateError('Model $name not loaded');
    return m;
  }

  /// For tests: register a model directly.
  void register(TreeModel m) => _models[m.name] = m;
}
