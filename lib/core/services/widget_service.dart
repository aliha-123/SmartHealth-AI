import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

/// Home-screen widget (D5, Android): today's mission, last reading and streak without opening the app.
class WidgetService {
  static String? _last;

  static Future<void> update({required String mission, required String last, required String streak}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final key = '$mission|$last|$streak';
    if (key == _last) return;
    _last = key;
    try {
      await HomeWidget.saveWidgetData<String>('mission', mission);
      await HomeWidget.saveWidgetData<String>('last', last);
      await HomeWidget.saveWidgetData<String>('streak', streak);
      await HomeWidget.updateWidget(androidName: 'SmartHealthWidgetProvider');
    } catch (_) {}
  }
}
