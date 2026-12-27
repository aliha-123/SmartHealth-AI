import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/data/app_state.dart';
import '../../core/l10n/l10n.dart';
import '../../widgets/ui.dart';

/// Free care finder (H6): an offline list of public facilities for the pilot district. Facilities shipped
/// with the app are the main public hospitals; health workers and users add their own BHU / RHC and free
/// test days, which stay on the phone. Directions open the map app only when the user taps.
class CareFinderScreen extends StatefulWidget {
  const CareFinderScreen({super.key});
  @override
  State<CareFinderScreen> createState() => _CareFinderScreenState();
}

class _CareFinderScreenState extends State<CareFinderScreen> {
  static const builtIn = [
    {'name': 'DHQ Hospital Haripur', 'type': 'hospital', 'district': 'Haripur'},
    {'name': 'Ayub Teaching Hospital, Abbottabad', 'type': 'hospital', 'district': 'Abbottabad'},
    {'name': 'Lady Reading Hospital, Peshawar', 'type': 'hospital', 'district': 'Peshawar'},
    {'name': 'Pakistan Institute of Medical Sciences (PIMS), Islamabad', 'type': 'hospital', 'district': 'Islamabad'},
  ];
  String _q = '';

  List<Map<String, dynamic>> _custom(AppState s) =>
      ((jsonDecode(s.str('careCustom') ?? '[]') as List).cast<Map>()).map((e) => e.cast<String, dynamic>()).toList();

  Future<void> _add(AppState s) async {
    final name = TextEditingController(), note = TextEditingController();
    var type = 'bhu';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(c.tr('add_facility')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: c.tr('facility_name'))),
            gap12,
            DropdownButtonFormField<String>(
              initialValue: type,
              items: [for (final t in ['bhu', 'rhc', 'hospital', 'lab', 'camp']) DropdownMenuItem(value: t, child: Text(c.tr('fac_$t')))],
              onChanged: (v) => set(() => type = v!),
            ),
            gap12,
            TextField(controller: note, decoration: InputDecoration(labelText: c.tr('facility_note'), hintText: c.tr('facility_note_hint'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.tr('save'))),
          ],
        ),
      ),
    );
    if (ok == true && name.text.trim().isNotEmpty) {
      final list = _custom(s)..add({'name': name.text.trim(), 'type': type, 'note': note.text.trim()});
      s.setStr('careCustom', jsonEncode(list));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final all = [..._custom(s), ...builtIn].where((f) => _q.isEmpty || (f['name'] as String).toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('care_finder'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(s), icon: const Icon(Icons.add_location_alt_rounded), label: Text(context.tr('add_facility'))),
      body: PageBody(children: [
        TextField(onChanged: (v) => setState(() => _q = v), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('search'))),
        gap12,
        InfoBanner(text: context.tr('care_finder_note')),
        gap12,
        for (final f in all) ...[
          AppCard(
            child: Row(children: [
              IconBubble(f['type'] == 'hospital' ? Icons.local_hospital_rounded : Icons.health_and_safety_rounded),
              gap12,
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(f['name'] as String, style: context.tt.titleSmall),
                  Text([context.tr('fac_${f['type']}'), if (f['district'] != null) f['district'], if ((f['note'] ?? '') != '') f['note']].join(' • '), style: context.tt.bodySmall),
                ]),
              ),
              IconButton(
                tooltip: context.tr('directions'),
                icon: const Icon(Icons.directions_rounded),
                onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(f['name'] as String)}'), mode: LaunchMode.externalApplication),
              ),
            ]),
          ),
          gap8,
        ],
      ]),
    );
  }
}
