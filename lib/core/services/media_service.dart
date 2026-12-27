import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Camera, photo decoding, on-device text recognition (OCR) and audio recording.
class MediaService {
  MediaService._();
  static final MediaService instance = MediaService._();
  final _picker = ImagePicker();

  /// Takes (or picks) a photo and decodes it. Large photos are reduced to 1200 px to keep things fast.
  Future<({XFile file, img.Image image, Uint8List bytes})?> photo({bool camera = true}) async {
    try {
      final f = await _picker.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 1600, imageQuality: 95);
      if (f == null) return null;
      final bytes = await f.readAsBytes();
      final decoded = await compute(_decode, bytes);
      if (decoded == null) return null;
      return (file: f, image: decoded, bytes: bytes);
    } catch (_) {
      return null;
    }
  }

  static img.Image? _decode(Uint8List b) {
    var im = img.decodeImage(b);
    if (im == null) return null;
    im = img.bakeOrientation(im);
    if (im.width > 1200 || im.height > 1200) {
      im = im.width >= im.height ? img.copyResize(im, width: 1200) : img.copyResize(im, height: 1200);
    }
    return im;
  }

  /// Crops a relative rectangle (0..1) - used for the on-screen guide boxes.
  static img.Image cropRel(img.Image im, double x, double y, double w, double h) => img.copyCrop(im,
      x: (im.width * x).round(), y: (im.height * y).round(), width: (im.width * w).round(), height: (im.height * h).round());

  bool get ocrSupported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// Reads all text on a photo (meter screen A8, lab report C10). Runs on the phone, no internet.
  Future<String?> ocr(XFile file) async {
    if (!ocrSupported) return null;
    final rec = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final r = await rec.processImage(InputImage.fromFilePath(file.path));
      return r.text;
    } catch (_) {
      return null;
    } finally {
      await rec.close();
    }
  }

  /// Finds numbers in OCR text.
  static List<double> numbersIn(String text) =>
      RegExp(r'\d+(?:[.,]\d+)?').allMatches(text).map((m) => double.tryParse(m.group(0)!.replaceAll(',', '.'))).whereType<double>().toList();

  /// Picks the most likely glucose value from a meter screen photo (40-600 mg/dL, or 2.2-33 mmol/L).
  static double? glucoseFromText(String text) {
    final nums = numbersIn(text);
    final mg = nums.where((n) => n >= 40 && n <= 600 && n == n.roundToDouble()).toList();
    if (mg.isNotEmpty) return mg.reduce((a, b) => a > b ? a : b);
    final mmol = nums.where((n) => n >= 2.2 && n <= 33 && n != n.roundToDouble()).toList();
    if (mmol.isNotEmpty) return mmol.first * 18.0;
    return null;
  }

  /// Picks systolic / diastolic / pulse from a BP monitor screen photo.
  static ({double sys, double dia, double? pulse})? bpFromText(String text) {
    final nums = numbersIn(text).where((n) => n == n.roundToDouble() && n >= 35 && n <= 260).toList();
    if (nums.length < 2) return null;
    final sorted = [...nums]..sort((a, b) => b.compareTo(a));
    final sys = sorted.first;
    final rest = nums.where((n) => n != sys).toList();
    final dia = rest.firstWhere((n) => n >= 40 && n < sys - 10, orElse: () => sorted[1]);
    final pulse = rest.where((n) => n != dia).cast<double?>().firstWhere((n) => n! >= 40 && n <= 180, orElse: () => null);
    return (sys: sys, dia: dia, pulse: pulse);
  }

  /// Finds CBC values in a lab report (C10). Looks for each test name and the first number after it.
  static Map<String, double> cbcFromText(String text) {
    final out = <String, double>{};
    final lines = text.toLowerCase().split('\n');
    final keys = {
      'hb': [RegExp(r'\b(hb|hgb|haemoglobin|hemoglobin)\b')],
      'rbc': [RegExp(r'\b(rbc|red blood cell|r\.b\.c)')],
      'pcv': [RegExp(r'\b(pcv|hct|haematocrit|hematocrit)\b')],
      'mcv': [RegExp(r'\bmcv\b')],
      'mch': [RegExp(r'\bmch\b(?!c)')],
      'mchc': [RegExp(r'\bmchc\b')],
    };
    final ranges = {'hb': (3.0, 22.0), 'rbc': (1.0, 8.0), 'pcv': (10.0, 70.0), 'mcv': (50.0, 130.0), 'mch': (10.0, 45.0), 'mchc': (20.0, 45.0)};
    for (var i = 0; i < lines.length; i++) {
      for (final e in keys.entries) {
        if (out.containsKey(e.key)) continue;
        if (e.value.any((r) => r.hasMatch(lines[i]))) {
          final candidates = [...numbersIn(lines[i]), if (i + 1 < lines.length) ...numbersIn(lines[i + 1])];
          final (lo, hi) = ranges[e.key]!;
          for (final n in candidates) {
            if (n >= lo && n <= hi) {
              out[e.key] = n;
              break;
            }
          }
        }
      }
    }
    return out;
  }

  // ------------------------------------------------------------------ audio
  final AudioRecorder _rec = AudioRecorder();

  /// Records [seconds] of 16 kHz mono 16-bit WAV and returns the bytes (cough / breathing / lung sounds).
  Future<Uint8List?> recordWav(int seconds, {void Function(double level)? onLevel}) async {
    try {
      if (!await _rec.hasPermission()) return null;
      String path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path = '${dir.path}/rec_${DateTime.now().millisecondsSinceEpoch}.wav';
      }
      await _rec.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: path);
      StreamSubscription<Amplitude>? sub;
      if (onLevel != null) {
        sub = _rec.onAmplitudeChanged(const Duration(milliseconds: 120)).listen((a) => onLevel(((a.current + 60) / 60).clamp(0.0, 1.0)));
      }
      await Future<void>.delayed(Duration(seconds: seconds));
      final out = await _rec.stop();
      await sub?.cancel();
      if (out == null) return null;
      return await XFile(out).readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// Live loudness stream for the night cough counter (I3). Nothing is saved: only peaks are counted.
  Future<Stream<double>?> loudnessStream() async {
    try {
      if (!await _rec.hasPermission()) return null;
      final stream = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
      return stream.map((chunk) {
        final bd = ByteData.sublistView(chunk);
        var peak = 0;
        for (var i = 0; i + 1 < chunk.length; i += 2) {
          final v = bd.getInt16(i, Endian.little).abs();
          if (v > peak) peak = v;
        }
        return peak / 32768.0;
      });
    } catch (_) {
      return null;
    }
  }

  Future<void> stopStream() async {
    try {
      await _rec.stop();
    } catch (_) {}
  }

  /// Voice diary note (D8): records until [stop] is called; returns the file path.
  Future<bool> startVoiceNote(String path) async {
    try {
      if (!await _rec.hasPermission()) return false;
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<String?> stop() async {
    try {
      return await _rec.stop();
    } catch (_) {
      return null;
    }
  }
}
