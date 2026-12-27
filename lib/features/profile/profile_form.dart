import 'package:flutter/material.dart';

import '../../core/data/models.dart';
import '../../core/l10n/l10n.dart';
import '../../widgets/ui.dart';

/// Profile form used in onboarding and in Family (G1). Big inputs, picture choices, few required fields.
class ProfileForm extends StatefulWidget {
  const ProfileForm({super.key, this.initial, this.relation = 'self', this.baby = false});
  final Profile? initial;
  final String relation;
  final bool baby;
  @override
  State<ProfileForm> createState() => ProfileFormState();
}

class ProfileFormState extends State<ProfileForm> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _age = TextEditingController(text: widget.initial == null ? '' : '${widget.initial!.age}');
  late final _height = TextEditingController(text: widget.initial?.heightCm?.toStringAsFixed(0) ?? '');
  late final _weight = TextEditingController(text: widget.initial?.weightKg?.toStringAsFixed(0) ?? '');
  late final _waist = TextEditingController(text: widget.initial?.waistCm?.toStringAsFixed(0) ?? '');
  late final _ga = TextEditingController(text: widget.initial?.gestationWeeks?.toStringAsFixed(0) ?? '');
  late final _bw = TextEditingController(text: widget.initial?.birthWeightG?.toStringAsFixed(0) ?? '');
  late bool _male = widget.initial?.sexMale ?? true;
  late int _family = widget.initial?.familyDiabetes ?? 0;
  late bool _famHtn = widget.initial?.familyHypertension ?? false;
  late bool _smoker = widget.initial?.smoker ?? false;
  late int _activity = widget.initial?.activity ?? 1;
  late bool _pregnant = widget.initial?.pregnant ?? false;
  late String _relation = widget.initial?.relation ?? widget.relation;
  late bool _baby = widget.initial?.isBaby ?? widget.baby;
  late DateTime? _birthDate = widget.initial?.birthDate;
  String? _error;

  /// Returns the profile, or null (and shows the error) when required fields are missing.
  Profile? build_() {
    final age = int.tryParse(_age.text.trim());
    if (_name.text.trim().isEmpty || (!_baby && (age == null || age < 1 || age > 110)) || (_baby && _birthDate == null)) {
      setState(() => _error = context.tr('profile_required'));
      return null;
    }
    final now = DateTime.now();
    return Profile(
      id: widget.initial?.id ?? newId(),
      name: _name.text.trim(),
      birthYear: _baby ? _birthDate!.year : now.year - age!,
      sexMale: _male,
      heightCm: parseNum(_height.text),
      weightKg: parseNum(_weight.text),
      waistCm: parseNum(_waist.text),
      relation: _relation,
      familyDiabetes: _family,
      familyHypertension: _famHtn,
      smoker: _smoker,
      activity: _activity,
      pregnant: !_male && _pregnant,
      isBaby: _baby,
      birthDate: _birthDate,
      gestationWeeks: parseNum(_ga.text),
      birthWeightG: parseNum(_bw.text),
      bloodGroup: widget.initial?.bloodGroup,
      allergies: widget.initial?.allergies ?? '',
      conditions: widget.initial?.conditions ?? const [],
      medicinesNote: widget.initial?.medicinesNote ?? '',
      avatarColor: widget.initial?.avatarColor ?? now.millisecond % 6,
    );
  }

  Widget _choice<T>(String label, List<(T, String, IconData)> opts, T value, ValueChanged<T> set) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(bottom: 8, top: 14), child: Text(label, style: context.tt.titleSmall)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in opts)
            ChoiceChip(
              avatar: Icon(o.$3, size: 18),
              label: Text(context.tr(o.$2)),
              selected: value == o.$1,
              onSelected: (_) => setState(() => set(o.$1)),
            ),
        ]),
      ]);

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.relation != 'self' || widget.initial?.relation != null && widget.initial!.relation != 'self')
        _choice<String>(context.tr('relation'), [
          ('self', 'rel_self', Icons.person_rounded),
          ('parent', 'rel_parent', Icons.elderly_rounded),
          ('spouse', 'rel_spouse', Icons.favorite_rounded),
          ('child', 'rel_child', Icons.child_care_rounded),
          ('other', 'rel_other', Icons.people_rounded),
        ], _relation, (v) => _relation = v),
      if (widget.relation != 'self')
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _baby,
          onChanged: (v) => setState(() => _baby = v),
          title: Text(context.tr('is_newborn')),
          secondary: const Icon(Icons.child_friendly_rounded),
        ),
      gap8,
      TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('name'), prefixIcon: const Icon(Icons.person_outline))),
      gap12,
      if (!_baby)
        NumberField(label: context.tr('age_years'), controller: _age, decimal: false, icon: Icons.cake_outlined)
      else
        OutlinedButton.icon(
          icon: const Icon(Icons.event_rounded),
          label: Text(_birthDate == null ? context.tr('birth_date') : '${_birthDate!.day}/${_birthDate!.month}/${_birthDate!.year}'),
          onPressed: () async {
            final d = await showDatePicker(
                context: context, firstDate: DateTime.now().subtract(const Duration(days: 60)), lastDate: DateTime.now(), initialDate: DateTime.now());
            if (d != null) setState(() => _birthDate = d);
          },
        ),
      _choice<bool>(context.tr('sex'), [(true, 'male', Icons.male_rounded), (false, 'female', Icons.female_rounded)], _male, (v) => _male = v),
      if (_baby) ...[
        gap12,
        Row(children: [
          Expanded(child: NumberField(label: context.tr('gestation_weeks'), controller: _ga, decimal: false)),
          gap12,
          Expanded(child: NumberField(label: context.tr('birth_weight_g'), controller: _bw, decimal: false)),
        ]),
      ] else ...[
        gap12,
        Row(children: [
          Expanded(child: NumberField(label: context.tr('height'), controller: _height, unit: 'cm', decimal: false)),
          gap12,
          Expanded(child: NumberField(label: context.tr('weight'), controller: _weight, unit: 'kg')),
        ]),
        gap12,
        NumberField(label: context.tr('waist_optional'), controller: _waist, unit: 'cm', hint: context.tr('waist_hint')),
        _choice<int>(context.tr('family_diabetes_q'), [
          (0, 'fam_none', Icons.close_rounded),
          (1, 'fam_one', Icons.person_rounded),
          (2, 'fam_both', Icons.people_rounded),
        ], _family, (v) => _family = v),
        _choice<int>(context.tr('activity_q'), [
          (0, 'act_low', Icons.weekend_rounded),
          (1, 'act_some', Icons.directions_walk_rounded),
          (2, 'act_high', Icons.directions_run_rounded),
        ], _activity, (v) => _activity = v),
        gap8,
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _famHtn,
            onChanged: (v) => setState(() => _famHtn = v),
            title: Text(context.tr('family_bp_q')),
            secondary: const Icon(Icons.favorite_border_rounded)),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _smoker,
            onChanged: (v) => setState(() => _smoker = v),
            title: Text(context.tr('smoker_q')),
            secondary: const Icon(Icons.smoking_rooms_rounded)),
        if (!_male)
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _pregnant,
              onChanged: (v) => setState(() => _pregnant = v),
              title: Text(context.tr('pregnant_q')),
              secondary: const Icon(Icons.pregnant_woman_rounded)),
      ],
      if (_error != null) ...[gap12, InfoBanner(text: _error!, icon: Icons.error_outline, color: Theme.of(context).colorScheme.error)],
    ]);
  }
}
