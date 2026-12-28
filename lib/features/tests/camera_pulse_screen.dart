import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/ui.dart';

/// Camera pulse check: the fingertip covers the back camera with the flashlight on. Each heartbeat
/// changes how much light passes through the finger (PPG). The heart on screen beats with every
/// detected beat. Heart rate only - the app does NOT estimate blood pressure from the camera,
/// because guidelines (ESH 2021, AHA/ACC 2025) do not recommend cuffless BP for diagnosis.
class CameraPulseScreen extends StatefulWidget {
  const CameraPulseScreen({super.key});
  @override
  State<CameraPulseScreen> createState() => _CameraPulseScreenState();
}

class _CameraPulseScreenState extends State<CameraPulseScreen> with TickerProviderStateMixin {
  static const _measureSeconds = 30;
  CameraController? _cam;
  String? _error;
  bool _running = false;
  bool _finger = false;
  final _t = <double>[];
  final _v = <double>[];
  final _beats = <double>[];
  DateTime? _start;
  double _elapsed = 0;
  int? _bpm;
  bool _irregular = false;
  bool _done = false;
  late final AnimationController _heart = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  Timer? _tick;

  @override
  void dispose() {
    _stop();
    _heart.dispose();
    super.dispose();
  }

  Future<void> _begin() async {
    if (kIsWeb) {
      setState(() => _error = 'pulse_phone_only');
      return;
    }
    try {
      final cams = await availableCameras();
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final c = CameraController(back, ResolutionPreset.low, enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
      await c.initialize();
      await c.setFlashMode(FlashMode.torch);
      _cam = c;
      _t.clear();
      _v.clear();
      _beats.clear();
      _bpm = null;
      _done = false;
      _irregular = false;
      _start = DateTime.now();
      await c.startImageStream(_onFrame);
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) => _update());
      setState(() {
        _running = true;
        _error = null;
      });
    } catch (_) {
      setState(() => _error = 'pulse_camera_error');
    }
  }

  Future<void> _stop() async {
    _tick?.cancel();
    final c = _cam;
    _cam = null;
    if (c != null) {
      try {
        await c.stopImageStream();
      } catch (_) {}
      try {
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      await c.dispose();
    }
    _running = false;
  }

  /// Average brightness (Y plane) of the centre of the frame.
  void _onFrame(CameraImage img) {
    final p = img.planes.first;
    final w = img.width, h = img.height, row = p.bytesPerRow;
    var sum = 0, n = 0;
    for (var y = h ~/ 4; y < h * 3 ~/ 4; y += 6) {
      for (var x = w ~/ 4; x < w * 3 ~/ 4; x += 6) {
        sum += p.bytes[y * row + x];
        n++;
      }
    }
    if (n == 0 || _start == null) return;
    final t = DateTime.now().difference(_start!).inMicroseconds / 1e6;
    _t.add(t);
    _v.add(sum / n);
  }

  void _update() {
    if (!mounted || !_running || _t.isEmpty) return;
    final now = _t.last;
    // finger check: a covered, lit camera gives a fairly bright and steady image
    final recent = [for (var i = 0; i < _t.length; i++) if (_t[i] > now - 1) _v[i]];
    final mean = recent.isEmpty ? 0.0 : recent.reduce((a, b) => a + b) / recent.length;
    final sd = _sd(recent);
    final finger = mean > 35 && sd < 20;
    final beats = _detectBeats();
    final newBeats = beats.where((b) => _beats.isEmpty || b > _beats.last + 0.2).toList();
    if (newBeats.isNotEmpty && finger) {
      _heart.forward(from: 0);
      HapticFeedback.lightImpact();
    }
    _beats
      ..clear()
      ..addAll(beats);
    final ints = <double>[for (var i = 1; i < beats.length; i++) beats[i] - beats[i - 1]];
    int? bpm;
    if (ints.length >= 4) {
      final last = ints.length > 10 ? ints.sublist(ints.length - 10) : ints;
      final med = _median(last);
      final b = 60 / med;
      if (b >= 40 && b <= 180) bpm = b.round();
      final m = last.reduce((a, b) => a + b) / last.length;
      _irregular = last.length >= 6 && _sd(last) / m > 0.15;
    }
    setState(() {
      _finger = finger;
      _elapsed = now;
      if (finger) _bpm = bpm ?? _bpm;
    });
    if (now >= _measureSeconds) _finish();
  }

  /// Peak detection on the detrended, smoothed and inverted signal (more blood = darker = a beat).
  List<double> _detectBeats() {
    final n = _v.length;
    if (n < 60) return [];
    final from = _t.last - 12;
    final idx = [for (var i = 0; i < n; i++) if (_t[i] >= from) i];
    if (idx.length < 40) return [];
    final fps = idx.length / (_t[idx.last] - _t[idx.first] + 1e-6);
    final long = math.max(3, (fps * 0.9).round());
    final short = math.max(1, (fps * 0.12).round());
    final x = [for (final i in idx) _v[i]];
    final detr = List<double>.generate(x.length, (i) => -(x[i] - _avg(x, i, long)));
    final sm = List<double>.generate(detr.length, (i) => _avg(detr, i, short));
    final thr = 0.3 * _sd(sm);
    final win = math.max(2, (fps * 0.25).round());
    final out = <double>[];
    for (var i = win; i < sm.length - win; i++) {
      if (sm[i] <= thr) continue;
      var peak = true;
      for (var k = i - win; k <= i + win; k++) {
        if (sm[k] > sm[i]) {
          peak = false;
          break;
        }
      }
      final t = _t[idx[i]];
      if (peak && (out.isEmpty || t - out.last > 0.33)) out.add(t);
    }
    return out;
  }

  static double _avg(List<double> x, int i, int half) {
    final a = math.max(0, i - half), b = math.min(x.length - 1, i + half);
    var s = 0.0;
    for (var k = a; k <= b; k++) {
      s += x[k];
    }
    return s / (b - a + 1);
  }

  static double _sd(List<double> x) {
    if (x.length < 2) return 0;
    final m = x.reduce((a, b) => a + b) / x.length;
    return math.sqrt(x.map((e) => (e - m) * (e - m)).reduce((a, b) => a + b) / (x.length - 1));
  }

  static double _median(List<double> x) {
    final s = [...x]..sort();
    return s.length.isOdd ? s[s.length ~/ 2] : (s[s.length ~/ 2 - 1] + s[s.length ~/ 2]) / 2;
  }

  Future<void> _finish() async {
    if (_done) return;
    _done = true;
    await _stop();
    if (!mounted) return;
    setState(() {});
    final s = context.read<AppState>();
    if (_bpm != null && s.activeProfileId != null) {
      await s.addReading(Reading(
        id: newId(),
        profileId: s.activeProfileId!,
        type: 'pulse',
        value: _bpm!.toDouble(),
        time: DateTime.now(),
        source: DataSource.device,
        note: 'camera',
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_elapsed / _measureSeconds).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('pulse_title'))),
      body: PageBody(maxWidth: 640, children: [
        gap16,
        Center(
          child: SizedBox(
            width: 230,
            height: 230,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: _running ? progress : (_done ? 1 : 0),
                  strokeWidth: 8,
                  color: AppColors.red,
                  backgroundColor: context.cs.surfaceContainerHigh,
                ),
              ),
              AnimatedBuilder(
                animation: _heart,
                builder: (_, __) {
                  // quick "lub-dub" scale on every detected beat
                  final v = _heart.value;
                  final scale = 1 + 0.22 * math.sin(v * math.pi) * (1 - v * 0.4);
                  return Transform.scale(
                    scale: scale,
                    child: Icon(Icons.favorite_rounded, size: 120, color: _finger || _done ? AppColors.red : context.cs.outline),
                  );
                },
              ),
              Positioned(
                bottom: 52,
                child: Text(_bpm == null ? '--' : '$_bpm',
                    style: const TextStyle(fontFamily: 'Poppins', fontSize: 30, fontWeight: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ),
        ),
        gap8,
        Text(context.tr('pulse_bpm'), style: context.tt.titleMedium, textAlign: TextAlign.center),
        gap16,
        if (_running) ...[
          SizedBox(height: 70, child: CustomPaint(painter: _WavePainter(_t, _v, AppColors.red))),
          gap8,
          InfoBanner(
            text: context.tr(_finger ? 'pulse_keep_still' : 'pulse_place_finger'),
            icon: _finger ? Icons.check_circle_outline : Icons.touch_app_rounded,
            color: _finger ? AppColors.green : AppColors.amber,
          ),
        ],
        if (_error != null) InfoBanner(text: context.tr(_error!), icon: Icons.report_problem_outlined, color: AppColors.amber),
        if (_done && _bpm != null) ...[
          AppCard(
            child: Column(children: [
              Text(context.tr('pulse_result', {'n': _bpm}), style: context.tt.titleLarge, textAlign: TextAlign.center),
              gap8,
              Text(context.tr(_bpm! < 50 ? 'pulse_low' : (_bpm! > 100 ? 'pulse_high' : 'pulse_normal')), textAlign: TextAlign.center),
              if (_irregular) ...[gap8, InfoBanner(text: context.tr('pulse_irregular'), icon: Icons.monitor_heart_outlined, color: AppColors.amber)],
            ]),
          ),
        ],
        if (_done && _bpm == null) InfoBanner(text: context.tr('pulse_failed'), icon: Icons.report_problem_outlined, color: AppColors.amber),
        gap16,
        if (!_running)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red, minimumSize: const Size.fromHeight(54)),
            onPressed: _begin,
            icon: const Icon(Icons.flashlight_on_rounded),
            label: Text(context.tr(_done ? 'pulse_again' : 'pulse_start')),
          ),
        gap16,
        InfoBanner(text: context.tr('pulse_howto'), icon: Icons.info_outline_rounded),
        gap8,
        InfoBanner(text: context.tr('pulse_no_bp'), icon: Icons.verified_user_outlined),
      ]),
    );
  }
}

/// The live pulse wave of the last 5 seconds.
class _WavePainter extends CustomPainter {
  _WavePainter(this.t, this.v, this.color);
  final List<double> t;
  final List<double> v;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    if (t.length < 10) return;
    final end = t.last, start = end - 5;
    final pts = <Offset>[];
    var lo = double.infinity, hi = -double.infinity;
    for (var i = 0; i < t.length; i++) {
      if (t[i] < start) continue;
      lo = math.min(lo, v[i]);
      hi = math.max(hi, v[i]);
    }
    if (hi - lo < 1e-3) return;
    for (var i = 0; i < t.length; i++) {
      if (t[i] < start) continue;
      // inverted: a beat (darker) points up
      pts.add(Offset((t[i] - start) / 5 * s.width, (v[i] - lo) / (hi - lo) * s.height));
    }
    final path = Path()..addPolygon(pts, false);
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
