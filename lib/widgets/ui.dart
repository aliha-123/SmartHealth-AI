import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/data/app_state.dart';
import '../core/data/models.dart';
import '../core/l10n/l10n.dart';
import '../core/services/tts_service.dart';
import '../core/theme/app_theme.dart';

/// Shared UI kit. Every screen is built from these pieces so the app looks and behaves the same everywhere.

const gap4 = SizedBox(height: 4, width: 4);
const gap8 = SizedBox(height: 8, width: 8);
const gap12 = SizedBox(height: 12, width: 12);
const gap16 = SizedBox(height: 16, width: 16);
const gap24 = SizedBox(height: 24, width: 24);

extension Ctx on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get cs => Theme.of(this).colorScheme;
  TextTheme get tt => Theme.of(this).textTheme;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  double get width => MediaQuery.sizeOf(this).width;
  bool get isWide => MediaQuery.sizeOf(this).width >= 900;
  bool get isTablet => MediaQuery.sizeOf(this).width >= 600;
  AppState get app => read<AppState>();
}

/// Page scaffold with a max content width, so tablets/desktop look like a dashboard, not a stretched phone.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children, this.padding, this.maxWidth = 1100, this.controller});
  final List<Widget> children;
  final EdgeInsets? padding;
  final double maxWidth;
  final ScrollController? controller;
  @override
  Widget build(BuildContext context) {
    final hp = context.isTablet ? 28.0 : 18.0;
    return ListView(
      controller: controller,
      padding: padding ?? EdgeInsets.fromLTRB(hp, 8, hp, 120),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(18), this.color, this.gradient, this.border});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final Color? color;
  final Gradient? gradient;
  final Color? border;
  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(AppTheme.radius);
    return Container(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? context.cs.surface) : null,
        gradient: gradient,
        borderRadius: r,
        border: Border.all(color: border ?? context.cs.outline.withValues(alpha: gradient == null ? 0.7 : 0)),
        boxShadow: context.isDark || gradient != null
            ? null
            : [BoxShadow(color: AppColors.navy.withValues(alpha: 0.045), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.subtitle});
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.titleLarge),
              if (subtitle != null) Text(subtitle!, style: context.tt.bodySmall),
            ]),
          ),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Round icon in a soft coloured circle.
class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.color, this.size = 46});
  final IconData icon;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.withValues(alpha: context.isDark ? 0.22 : 0.12), borderRadius: BorderRadius.circular(size * 0.34)),
      child: Icon(icon, color: c, size: size * 0.52),
    );
  }
}

class TriagePill extends StatelessWidget {
  const TriagePill(this.triage, {super.key, this.big = false});
  final Triage triage;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.triage(triage);
    final label = context.tr('triage_${triage.name}');
    return Container(
      padding: EdgeInsets.symmetric(horizontal: big ? 14 : 10, vertical: big ? 6 : 3),
      decoration: BoxDecoration(color: AppColors.triageBg(triage, context.theme.brightness), borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: (big ? context.tt.labelLarge : context.tt.labelMedium)?.copyWith(color: c, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class ConfidenceChip extends StatelessWidget {
  const ConfidenceChip(this.c, {super.key});
  final Confidence c;
  @override
  Widget build(BuildContext context) {
    final bars = c.index + 1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: context.cs.surfaceContainer, borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var k = 0; k < 3; k++)
          Container(
            width: 4,
            height: 6.0 + k * 4,
            margin: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
              color: k < bars ? context.cs.primary : context.cs.outline,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        const SizedBox(width: 6),
        Text(context.tr('conf_${c.name}'), style: context.tt.labelMedium?.copyWith(color: context.cs.onSurface)),
      ]),
    );
  }
}

/// Animated semicircle gauge 0..100 coloured by triage.
class ScoreGauge extends StatelessWidget {
  const ScoreGauge({super.key, required this.score, required this.triage, this.size = 220, this.label});
  final int score;
  final Triage triage;
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: score.toDouble()),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size * 0.62,
        child: CustomPaint(
          painter: _GaugePainter(v / 100, AppColors.triage(triage), context.cs.surfaceContainerHigh),
          child: Align(
            alignment: const Alignment(0, 0.75),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('${v.round()}',
                  style: TextStyle(fontFamily: 'Poppins', fontSize: size * 0.24, fontWeight: FontWeight.w700, color: context.cs.onSurface, height: 1)),
              Text(label ?? context.tr('risk_score_of_100'), style: context.tt.labelMedium),
            ]),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.v, this.color, this.track);
  final double v;
  final Color color;
  final Color track;
  @override
  void paint(Canvas canvas, Size s) {
    final stroke = s.width * 0.085;
    final rect = Rect.fromCircle(center: Offset(s.width / 2, s.height * 0.95), radius: s.width / 2 - stroke);
    final base = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, base);
    final fg = Paint()
      ..shader = SweepGradient(
        startAngle: math.pi,
        endAngle: 2 * math.pi,
        colors: [color.withValues(alpha: 0.55), color],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi * v.clamp(0.0, 1.0), false, fg);
  }

  @override
  bool shouldRepaint(_GaugePainter o) => o.v != v || o.color != color;
}

/// Horizontal bars for the "why" explanation (B2).
class ReasonBars extends StatelessWidget {
  const ReasonBars({super.key, required this.reasons, this.max = 3});
  final List<Reason> reasons;
  final int max;
  @override
  Widget build(BuildContext context) {
    final list = reasons.take(max).toList();
    if (list.isEmpty) return Text(context.tr('no_reasons'), style: context.tt.bodySmall);
    final top = list.map((e) => e.impact).reduce(math.max);
    return Column(children: [
      for (final r in list)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Icon(r.increases ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                color: r.increases ? AppColors.red : AppColors.green, size: 20),
            gap8,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(context.tr(r.key), style: context.tt.titleSmall)),
                  if (r.value != null) Text(r.value!, style: context.tt.labelMedium),
                ]),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: top == 0 ? 0 : r.impact / top),
                    duration: const Duration(milliseconds: 700),
                    builder: (_, v, __) => LinearProgressIndicator(
                      value: v,
                      minHeight: 8,
                      backgroundColor: context.cs.surfaceContainerHigh,
                      color: r.increases ? AppColors.red.withValues(alpha: 0.8) : AppColors.green.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

/// Big picture tile for low-literacy questions (F7). Tapping speaks the label when voice guide is on.
class PictureOption extends StatelessWidget {
  const PictureOption({super.key, required this.icon, required this.label, required this.selected, required this.onTap, this.color, this.sub});
  final IconData icon;
  final String label;
  final String? sub;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected ? c.withValues(alpha: context.isDark ? 0.25 : 0.10) : context.cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: selected ? c : context.cs.outline, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            HapticFeedback.selectionClick();
            if (context.read<AppState>().voiceGuide && !selected) TtsService.instance.speak(label, context.lang);
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(clipBehavior: Clip.none, children: [
                IconBubble(icon, color: c, size: 52),
                if (selected)
                  Positioned(
                    right: -6,
                    top: -6,
                    child: CircleAvatar(radius: 11, backgroundColor: c, child: const Icon(Icons.check, size: 14, color: Colors.white)),
                  ),
              ]),
              gap8,
              Text(label, textAlign: TextAlign.center, style: context.tt.titleSmall, maxLines: 3),
              if (sub != null) Text(sub!, textAlign: TextAlign.center, style: context.tt.bodySmall, maxLines: 2),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of picture options.
class OptionGrid extends StatelessWidget {
  const OptionGrid({super.key, required this.children, this.minTile = 150});
  final List<Widget> children;
  final double minTile;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final cols = math.max(2, (c.maxWidth / minTile).floor());
        final w = (c.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });
}

/// Speaker button that reads a text aloud in the current language (F2/F6 voice support).
class SpeakButton extends StatelessWidget {
  const SpeakButton(this.text, {super.key, this.small = false});
  final String text;
  final bool small;
  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
        tooltip: context.tr('listen'),
        iconSize: small ? 18 : 22,
        onPressed: () => TtsService.instance.speak(text, context.lang),
        icon: const Icon(Icons.volume_up_rounded),
      );
}

class MetricTile extends StatelessWidget {
  const MetricTile({super.key, required this.icon, required this.label, required this.value, this.unit, this.color, this.onTap, this.sub});
  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String? sub;
  final Color? color;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [IconBubble(icon, color: color, size: 36), const Spacer()]),
          gap8,
          Text(label, style: context.tt.labelMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(value, style: const TextStyle(fontFamily: 'Poppins', fontSize: 22, fontWeight: FontWeight.w700)),
            if (unit != null) ...[const SizedBox(width: 4), Text(unit!, style: context.tt.labelSmall)],
          ]),
          if (sub != null) Text(sub!, style: context.tt.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? body;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: Column(children: [
          IconBubble(icon, size: 72),
          gap16,
          Text(title, style: context.tt.titleMedium, textAlign: TextAlign.center),
          if (body != null) ...[gap8, Text(body!, style: context.tt.bodySmall, textAlign: TextAlign.center)],
          if (action != null) ...[gap16, FilledButton(onPressed: onAction, child: Text(action!))],
        ]),
      );
}

/// Labeled number input with unit.
class NumberField extends StatelessWidget {
  const NumberField({super.key, required this.label, required this.controller, this.unit, this.hint, this.decimal = true, this.onChanged, this.icon});
  final String label;
  final TextEditingController controller;
  final String? unit;
  final String? hint;
  final bool decimal;
  final ValueChanged<String>? onChanged;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: TextInputType.numberWithOptions(decimal: decimal),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.]' : r'[0-9]'))],
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontFamily: 'Poppins', fontSize: 20, fontWeight: FontWeight.w600),
        decoration: InputDecoration(labelText: label, hintText: hint, suffixText: unit, prefixIcon: icon == null ? null : Icon(icon)),
      );
}

double? parseNum(String s) => double.tryParse(s.trim());

/// Step-by-step flow scaffold with a progress bar (used by every screening).
class StepFlow extends StatelessWidget {
  const StepFlow({
    super.key,
    required this.title,
    required this.step,
    required this.total,
    required this.child,
    required this.onNext,
    this.onBack,
    this.nextLabel,
    this.nextEnabled = true,
    this.color,
    this.secondary,
  });
  final String title;
  final int step;
  final int total;
  final Widget child;
  final VoidCallback onNext;
  final VoidCallback? onBack;
  final String? nextLabel;
  final bool nextEnabled;
  final Color? color;
  final Widget? secondary;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.of(context).maybePop()),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (step + 1) / total),
              duration: const Duration(milliseconds: 400),
              builder: (_, v, __) => ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: v, minHeight: 6, color: c, backgroundColor: context.cs.surfaceContainerHigh),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (w, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a), child: w),
              ),
              child: KeyedSubtree(key: ValueKey(step), child: child),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
            decoration: BoxDecoration(color: context.cs.surface, border: Border(top: BorderSide(color: context.cs.outline))),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Row(children: [
                  if (onBack != null && step > 0) ...[
                    OutlinedButton(onPressed: onBack, child: Text(context.tr('back'))),
                    gap12,
                  ],
                  if (secondary != null) ...[secondary!, gap12],
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: c),
                      onPressed: nextEnabled ? onNext : null,
                      child: Text(nextLabel ?? context.tr('next')),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Question header used inside steps: big title, plain explanation, and a speaker button.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.title, this.body, this.icon, this.color});
  final String title;
  final String? body;
  final IconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) ...[IconBubble(icon!, color: color, size: 50), gap12],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.tt.headlineSmall),
              if (body != null) ...[gap4, Text(body!, style: context.tt.bodyMedium?.copyWith(color: context.cs.onSurfaceVariant))],
            ]),
          ),
          SpeakButton('$title. ${body ?? ''}', small: true),
        ]),
      );
}

/// Info banner (tips, warnings, beta notes).
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.text, this.icon = Icons.info_outline_rounded, this.color});
  final String text;
  final IconData icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withValues(alpha: context.isDark ? 0.16 : 0.08), borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: c, size: 22),
        gap12,
        Expanded(child: Text(text, style: context.tt.bodyMedium)),
      ]),
    );
  }
}

/// Segmented choice (e.g. 7 / 30 / 90 days).
class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.values, required this.labels, required this.value, required this.onChanged});
  final List<T> values;
  final List<String> labels;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [for (var i = 0; i < values.length; i++) ButtonSegment(value: values[i], label: Text(labels[i]))],
        selected: {value},
        onSelectionChanged: (s) => onChanged(s.first),
      );
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg),
    backgroundColor: error ? AppColors.red : null,
  ));
}

Future<bool> confirm(BuildContext context, String title, String body, {String? ok}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok ?? c.tr('ok'))),
      ],
    ),
  );
  return r ?? false;
}

String moduleIconLabel(Module m) => 'mod_${m.name}';

IconData moduleIcon(Module m) => switch (m) {
      Module.diabetes => Icons.water_drop_rounded,
      Module.bp => Icons.favorite_rounded,
      Module.anemia => Icons.bloodtype_rounded,
      Module.jaundice => Icons.wb_sunny_rounded,
      Module.respiratory => Icons.air_rounded,
      Module.checkin => Icons.mood_rounded,
    };

/// "Dr. Sehat" friendly guide character (F8), drawn in code so it works offline at any size.
class DrSehat extends StatelessWidget {
  const DrSehat({super.key, this.size = 88, this.wave = false});
  final double size;
  final bool wave;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _DrPainter(context.isDark)));
}

class _DrPainter extends CustomPainter {
  _DrPainter(this.dark);
  final bool dark;
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final c = Offset(w / 2, w / 2);
    canvas.drawCircle(c, w / 2, Paint()..color = AppColors.teal.withValues(alpha: 0.14));
    // coat
    final coat = Path()
      ..moveTo(w * 0.18, w)
      ..quadraticBezierTo(w * 0.2, w * 0.66, w * 0.5, w * 0.64)
      ..quadraticBezierTo(w * 0.8, w * 0.66, w * 0.82, w)
      ..close();
    canvas.save();
    canvas.clipPath(Path()..addOval(Rect.fromCircle(center: c, radius: w / 2)));
    canvas.drawPath(coat, Paint()..color = Colors.white);
    canvas.drawPath(coat, Paint()
      ..color = AppColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.012);
    // stethoscope
    final st = Paint()
      ..color = AppColors.teal
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: Offset(w * 0.5, w * 0.72), width: w * 0.34, height: w * 0.22), 0.2, 2.7, false, st);
    canvas.drawCircle(Offset(w * 0.62, w * 0.86), w * 0.035, Paint()..color = AppColors.teal);
    canvas.restore();
    // face
    canvas.drawCircle(Offset(w * 0.5, w * 0.42), w * 0.2, Paint()..color = const Color(0xFFE8B98F));
    // hair / cap
    canvas.drawArc(Rect.fromCircle(center: Offset(w * 0.5, w * 0.40), radius: w * 0.205), math.pi, math.pi, true,
        Paint()..color = const Color(0xFF2D2A32));
    // eyes + smile
    final ink = Paint()..color = const Color(0xFF2D2A32);
    canvas.drawCircle(Offset(w * 0.43, w * 0.44), w * 0.022, ink);
    canvas.drawCircle(Offset(w * 0.57, w * 0.44), w * 0.022, ink);
    canvas.drawArc(Rect.fromCenter(center: Offset(w * 0.5, w * 0.49), width: w * 0.14, height: w * 0.09), 0.2, 2.7, false,
        Paint()
          ..color = const Color(0xFF8A3B2E)
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.018
          ..strokeCap = StrokeCap.round);
    // red cross badge
    final b = Offset(w * 0.33, w * 0.80);
    canvas.drawCircle(b, w * 0.06, Paint()..color = AppColors.red);
    final cr = Paint()..color = Colors.white;
    canvas.drawRect(Rect.fromCenter(center: b, width: w * 0.07, height: w * 0.022), cr);
    canvas.drawRect(Rect.fromCenter(center: b, width: w * 0.022, height: w * 0.07), cr);
  }

  @override
  bool shouldRepaint(_DrPainter o) => o.dark != dark;
}

/// Speech bubble from Dr. Sehat.
class GuideBubble extends StatelessWidget {
  const GuideBubble({super.key, required this.text, this.size = 64});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        DrSehat(size: size),
        gap8,
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.cs.primaryContainer,
              borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomRight: Radius.circular(18), bottomLeft: Radius.circular(4)),
            ),
            child: Row(children: [
              Expanded(child: Text(text, style: context.tt.bodyMedium?.copyWith(color: context.cs.onPrimaryContainer))),
              SpeakButton(text, small: true),
            ]),
          ),
        ),
      ]);
}
