import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/data/app_state.dart';
import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../core/services/tts_service.dart';
import '../../core/utils/insights.dart';

/// PDF reports (C4) in English + Urdu (or Hindko), and the voice-note summary (I6).
class ReportService {
  static pw.Font? _latin, _latinBold, _urdu, _urduBold;

  static Future<void> _fonts() async {
    _latin ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-Regular.ttf'));
    _latinBold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-SemiBold.ttf'));
    _urdu ??= pw.Font.ttf(await rootBundle.load('assets/pdf_fonts/NotoNaskhArabic-Regular.ttf'));
    _urduBold ??= pw.Font.ttf(await rootBundle.load('assets/pdf_fonts/NotoNaskhArabic-Bold.ttf'));
  }

  static const _teal = PdfColor.fromInt(0xFF0E7C86);
  static const _navy = PdfColor.fromInt(0xFF0B2545);
  static PdfColor _tri(Triage t) => switch (t) {
        Triage.green => const PdfColor.fromInt(0xFF1F7A45),
        Triage.yellow => const PdfColor.fromInt(0xFFB7791F),
        Triage.red => const PdfColor.fromInt(0xFFC53030),
      };

  /// Second language of the report: the user's own (Urdu or Hindko); English users get Urdu too.
  static String _second(String lang) => lang == 'hnd' ? 'hnd' : 'ur';

  static pw.Widget _bi(String lang, String key, {Map<String, Object?>? args, double size = 10.5, bool bold = false, PdfColor? color}) {
    final en = L10n.tr('en', key, args), ur = L10n.tr(_second(lang), key, args);
    return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      pw.Text(en, style: pw.TextStyle(font: bold ? _latinBold : _latin, fontSize: size, color: color)),
      pw.Text(ur, textDirection: pw.TextDirection.rtl, textAlign: pw.TextAlign.right, style: pw.TextStyle(font: bold ? _urduBold : _urdu, fontSize: size + 1, color: color)),
    ]);
  }

  static pw.Widget _header(Profile? p, String title) => pw.Container(
        padding: const pw.EdgeInsets.all(14),
        decoration: const pw.BoxDecoration(color: _navy, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
        child: pw.Row(children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('SmartHealth AI', style: pw.TextStyle(font: _latinBold, fontSize: 18, color: PdfColors.white)),
              pw.Text(title, style: pw.TextStyle(font: _latin, fontSize: 11, color: PdfColors.white)),
            ]),
          ),
          if (p != null)
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Text(p.name, style: pw.TextStyle(font: p.name.codeUnits.any((c) => c > 0x600) ? _urduBold : _latinBold, fontSize: 13, color: PdfColors.white), textDirection: p.name.codeUnits.any((c) => c > 0x600) ? pw.TextDirection.rtl : pw.TextDirection.ltr),
              pw.Text('${p.age}y • ${p.sexMale ? 'M' : 'F'}${p.bmi == null ? '' : ' • BMI ${p.bmi!.toStringAsFixed(1)}'}', style: pw.TextStyle(font: _latin, fontSize: 10, color: PdfColors.white)),
              pw.Text(fmtDate(DateTime.now()), style: pw.TextStyle(font: _latin, fontSize: 10, color: PdfColors.white)),
            ]),
        ]),
      );

  static pw.Widget _resultBlock(String lang, ScreeningResult r) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 12),
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
          pw.Row(children: [
            pw.Expanded(child: _bi(lang, 'mod_${r.module.name}', size: 13, bold: true, color: _teal)),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: pw.BoxDecoration(color: _tri(r.triage), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12))),
              child: pw.Text('${r.score}/100  ${L10n.tr('en', 'triage_${r.triage.name}')}', style: pw.TextStyle(font: _latinBold, fontSize: 10, color: PdfColors.white)),
            ),
          ]),
          pw.SizedBox(height: 4),
          pw.Text('${fmtDate(r.time)} ${fmtTime(r.time)} • ${L10n.tr('en', 'conf_${r.confidence.name}')}', style: pw.TextStyle(font: _latin, fontSize: 9, color: PdfColors.grey700)),
          pw.SizedBox(height: 6),
          _bi(lang, r.headline, size: 12, bold: true),
          pw.SizedBox(height: 4),
          _bi(lang, 'action_${r.triage.name}', color: _tri(r.triage)),
          if (r.reasons.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            _bi(lang, 'why_this_result', bold: true),
            for (final rs in r.reasons.take(4))
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3),
                child: pw.Row(children: [
                  pw.Text(rs.increases ? '▲ ' : '▼ ', style: pw.TextStyle(font: _latin, color: rs.increases ? PdfColors.red : PdfColors.green)),
                  pw.Expanded(child: _bi(lang, rs.key, size: 9.5)),
                  if (rs.value != null) pw.Text(rs.value!, style: pw.TextStyle(font: _latin, fontSize: 9.5)),
                ]),
              ),
          ],
          if (r.advice.isNotEmpty) ...[
            pw.SizedBox(height: 8),
            _bi(lang, 'what_to_do', bold: true),
            for (final a in r.advice.take(5)) pw.Padding(padding: const pw.EdgeInsets.only(top: 3), child: _bi(lang, a, size: 9.5)),
          ],
        ]),
      );

  /// Simple bar chart of the last readings of one type, drawn natively in the PDF.
  static pw.Widget _chart(String title, List<Reading> rs, PdfColor color) {
    if (rs.length < 2) return pw.SizedBox();
    final last = rs.length > 30 ? rs.sublist(rs.length - 30) : rs;
    final maxV = last.map((r) => r.value).reduce((a, b) => a > b ? a : b);
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 12),
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text(title, style: pw.TextStyle(font: _latinBold, fontSize: 11)),
        pw.SizedBox(height: 6),
        pw.SizedBox(
          height: 70,
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            for (final r in last)
              pw.Expanded(child: pw.Container(margin: const pw.EdgeInsets.symmetric(horizontal: 1), height: 70 * r.value / maxV, color: color)),
          ]),
        ),
        pw.Text('${fmtDate(last.first.time)} – ${fmtDate(last.last.time)} • last: ${last.last.value.round()}${last.last.value2 == null ? '' : '/${last.last.value2!.round()}'}',
            style: pw.TextStyle(font: _latin, fontSize: 8.5, color: PdfColors.grey700)),
      ]),
    );
  }

  static pw.Widget _footer(String lang) => pw.Column(children: [
        pw.Divider(color: PdfColors.grey400),
        _bi(lang, 'disclaimer_short', size: 8.5, color: PdfColors.grey700),
      ]);

  static Future<Uint8List> buildResult(String lang, ScreeningResult r, Profile? p) async {
    await _fonts();
    final doc = pw.Document(title: 'SmartHealth AI report');
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (_) => _footer(lang),
      build: (_) => [_header(p, L10n.tr('en', 'screening_report')), _resultBlock(lang, r)],
    ));
    return doc.save();
  }

  /// Full report: every module's latest result, trend charts, medicines.
  static Future<Uint8List> buildFull(String lang, AppState s) async {
    await _fonts();
    final p = s.activeProfile;
    final latest = Module.values.map((m) => s.lastResult(m)).whereType<ScreeningResult>().toList();
    final meds = s.medicines.where((m) => m.profileId == s.activeProfileId).toList();
    final doc = pw.Document(title: 'SmartHealth AI full report');
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (_) => _footer(lang),
      build: (_) => [
        _header(p, L10n.tr('en', 'full_report')),
        for (final r in latest) _resultBlock(lang, r),
        _chart('Fasting sugar (mg/dL)', s.readingsOf('glucose', days: 90).where((r) => r.tag == 'fasting').toList(), const PdfColor.fromInt(0xFF6C4CD8)),
        _chart('Blood pressure - systolic (mmHg)', s.readingsOf('bp', days: 90), const PdfColor.fromInt(0xFFE0565B)),
        _chart('Steps per day', s.readingsOf('steps', days: 90), const PdfColor.fromInt(0xFF1F7A45)),
        if (meds.isNotEmpty) ...[
          pw.SizedBox(height: 12),
          _bi(lang, 'medicines', bold: true),
          for (final m in meds) pw.Text('• ${m.name}${m.genericName.isEmpty ? '' : ' (${m.genericName})'} ${m.dose}', style: pw.TextStyle(font: _latin, fontSize: 10)),
        ],
      ],
    ));
    return doc.save();
  }

  static Future<void> shareResultPdf(BuildContext context, ScreeningResult r) async {
    final s = context.read<AppState>();
    final bytes = await buildResult(context.lang, r, s.profileById(r.profileId));
    await Printing.sharePdf(bytes: bytes, filename: 'SmartHealth_${r.module.name}_${fmtDate(r.time).replaceAll('/', '-')}.pdf');
  }

  static Future<void> shareFullPdf(BuildContext context) async {
    final bytes = await buildFull(context.lang, context.read<AppState>());
    await Printing.sharePdf(bytes: bytes, filename: 'SmartHealth_report.pdf');
  }

  static String voiceText(BuildContext context, ScreeningResult r) {
    final p = context.read<AppState>().profileById(r.profileId);
    return [
      context.tr('voice_intro', {'name': p?.name ?? ''}),
      '${context.tr(moduleLabel(r.module))}: ${context.tr(r.headline)}.',
      '${context.tr('score')} ${r.score}.',
      context.tr('action_${r.triage.name}'),
      ...r.advice.take(2).map(context.tr),
    ].join(' ');
  }

  static String moduleLabel(Module m) => 'mod_${m.name}';

  /// 30-second voice summary to forward to family on WhatsApp (I6).
  static Future<void> shareVoiceNote(BuildContext context, ScreeningResult r) async {
    final text = voiceText(context, r);
    if (!kIsWeb) {
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/SmartHealth_${r.module.name}.wav';
      final ok = await TtsService.instance.synthesizeToFile(text, context.mounted ? context.lang : 'ur', path);
      if (ok) {
        // give the engine a moment to finish writing the file
        for (var i = 0; i < 20 && !(await File(path).exists()); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        if (await File(path).exists()) {
          await SharePlus.instance.share(ShareParams(files: [XFile(path)], text: text));
          return;
        }
      }
    }
    await SharePlus.instance.share(ShareParams(text: text));
  }
}
