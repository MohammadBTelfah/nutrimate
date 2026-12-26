import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/validation/validators.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/form_widgets.dart';
import '../../../shared/widgets/tag_input_field.dart';
import '../../profile/domain/health_profile.dart';
import '../../profile/presentation/profile_controller.dart';
import '../../profile/presentation/profile_labels.dart';

/// Collects the health profile. Used for first-run onboarding and for editing.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.initial});
  final HealthProfile? initial;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _forms = List.generate(3, (_) => GlobalKey<FormState>());
  int _step = 0;
  bool _busy = false;
  String? _error;

  late final _name = TextEditingController(text: widget.initial?.fullName);
  late final _height = TextEditingController(text: _num(widget.initial?.heightCm));
  late final _weight = TextEditingController(text: _num(widget.initial?.weightKg));
  late final _target = TextEditingController(text: _num(widget.initial?.targetWeightKg));
  late DateTime? _dob = widget.initial?.dateOfBirth;
  late Gender? _gender = widget.initial?.gender;
  late ActivityLevel? _activity = widget.initial?.activityLevel;
  late Goal _goal = widget.initial?.goal ?? Goal.maintain;
  late List<String> _prefs = [...?widget.initial?.dietaryPreferences];
  late List<String> _allergies = [...?widget.initial?.allergies];
  late List<String> _intolerances = [...?widget.initial?.intolerances];
  late List<String> _conditions = [...?widget.initial?.medicalConditions];
  late ClockTime? _sleep = widget.initial?.sleepTime;
  late ClockTime? _wake = widget.initial?.wakeTime;

  static String? _num(double? v) =>
      v == null ? null : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  @override
  void dispose() {
    for (final c in [_name, _height, _weight, _target]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _validateStep(int i) => _forms[i].currentState?.validate() ?? false;

  void _next() {
    if (!_validateStep(_step)) return;
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _submit();
    }
  }

  Future<void> _submit() async {
    final t = AppLocalizations.of(context);
    final profile = HealthProfile(
      fullName: _name.text.trim(),
      dateOfBirth: _dob!,
      gender: _gender!,
      heightCm: parseNumber(_height.text)!,
      weightKg: parseNumber(_weight.text)!,
      targetWeightKg: parseNumber(_target.text)!,
      activityLevel: _activity!,
      goal: _goal,
      dietaryPreferences: _prefs,
      allergies: _allergies,
      intolerances: _intolerances,
      medicalConditions: _conditions,
      sleepTime: _sleep!,
      wakeTime: _wake!,
    );
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(profileControllerProvider.notifier).save(profile);
      // First run: router redirects to /home. Edit mode: go back.
      if (mounted && widget.initial != null) context.go('/home');
    } catch (e) {
      if (mounted) setState(() => _error = failureMessage(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 30, 1, 1),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 16, now.month, now.day),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
    );
    if (picked != null) setState(() => _dob = picked);
  }

  Future<void> _pickTime(bool sleep) async {
    final current = sleep ? _sleep : _wake;
    final picked = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay(hour: current.hour, minute: current.minute)
          : TimeOfDay(hour: sleep ? 23 : 7, minute: 0),
    );
    if (picked == null) return;
    setState(() {
      final v = ClockTime(picked.hour, picked.minute);
      sleep ? _sleep = v : _wake = v;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final v = Validators(t);
    final isEdit = widget.initial != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? t.editProfile : t.onboardingTitle),
        automaticallyImplyLeading: isEdit,
        actions: const [LanguageToggle()],
      ),
      body: SafeArea(
        child: Stepper(
          currentStep: _step,
          onStepTapped: (i) {
            if (i < _step || _validateStep(_step)) setState(() => _step = i);
          },
          onStepContinue: _busy ? null : _next,
          onStepCancel: _step == 0 ? null : () => setState(() => _step--),
          controlsBuilder: (context, details) => Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (details.stepIndex == 2) FormError(_error),
                SubmitButton(
                  key: Key('step${details.stepIndex}Next'),
                  label: details.stepIndex == 2 ? (isEdit ? t.save : t.finish) : t.next,
                  busy: _busy,
                  onPressed: _next,
                ),
                if (details.stepIndex > 0)
                  TextButton(onPressed: details.onStepCancel, child: Text(t.back)),
              ],
            ),
          ),
          steps: [
            Step(
              title: Text(t.stepPersonal),
              isActive: _step >= 0,
              state: _step > 0 ? StepState.complete : StepState.indexed,
              content: Form(
                key: _forms[0],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('fullName'),
                      controller: _name,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(labelText: t.fullName, counterText: ''),
                      validator: v.required,
                    ),
                    gap16,
                    FormField<DateTime>(
                      initialValue: _dob,
                      validator: (_) => _dob == null ? t.errRequired : null,
                      builder: (field) => InkWell(
                        key: const Key('dob'),
                        onTap: () async {
                          await _pickDob();
                          field.didChange(_dob);
                        },
                        child: InputDecorator(
                          decoration: InputDecoration(labelText: t.dateOfBirth, errorText: field.errorText),
                          child: Text(_dob == null ? t.selectDate : DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).format(_dob!)),
                        ),
                      ),
                    ),
                    gap16,
                    FormField<Gender>(
                      initialValue: _gender,
                      validator: (_) => _gender == null ? t.errRequired : null,
                      builder: (field) => InputDecorator(
                        decoration: InputDecoration(
                          labelText: t.gender,
                          helperText: t.genderHint,
                          errorText: field.errorText,
                          border: InputBorder.none,
                        ),
                        child: SegmentedButton<Gender>(
                          emptySelectionAllowed: true,
                          segments: [
                            for (final g in Gender.values)
                              ButtonSegment(value: g, label: Text(t.genderLabel(g))),
                          ],
                          selected: {?_gender},
                          onSelectionChanged: (s) {
                            setState(() => _gender = s.firstOrNull);
                            field.didChange(_gender);
                          },
                        ),
                      ),
                    ),
                    gap16,
                    _numberField(const Key('height'), _height, t.heightCm, v.numberIn(100, 250)),
                    gap16,
                    _numberField(const Key('weight'), _weight, t.weightKg, v.numberIn(30, 300)),
                    gap16,
                    _numberField(const Key('target'), _target, t.targetWeightKg, v.numberIn(30, 300)),
                    gap16,
                    DropdownButtonFormField<ActivityLevel>(
                      key: const Key('activity'),
                      initialValue: _activity,
                      isExpanded: true,
                      decoration: InputDecoration(labelText: t.activityLevel),
                      items: [
                        for (final a in ActivityLevel.values)
                          DropdownMenuItem(value: a, child: Text(t.activityLabel(a), overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (a) => setState(() => _activity = a),
                      validator: (a) => a == null ? t.errRequired : null,
                    ),
                  ],
                ),
              ),
            ),
            Step(
              title: Text(t.stepNutrition),
              isActive: _step >= 1,
              state: _step > 1 ? StepState.complete : StepState.indexed,
              content: Form(
                key: _forms[1],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(t.goal, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 8),
                    SegmentedButton<Goal>(
                      segments: [
                        for (final g in Goal.values) ButtonSegment(value: g, label: Text(t.goalLabel(g))),
                      ],
                      selected: {_goal},
                      onSelectionChanged: (s) => setState(() => _goal = s.first),
                    ),
                    const SizedBox(height: 24),
                    TagInputField(label: t.dietaryPreferences, values: _prefs, onChanged: (l) => setState(() => _prefs = l)),
                    gap16,
                    TagInputField(label: t.allergies, values: _allergies, onChanged: (l) => setState(() => _allergies = l)),
                    gap16,
                    TagInputField(label: t.intolerances, values: _intolerances, onChanged: (l) => setState(() => _intolerances = l)),
                    gap16,
                    TagInputField(
                      label: '${t.medicalConditions} (${t.optional})',
                      helper: t.medicalNote,
                      values: _conditions,
                      onChanged: (l) => setState(() => _conditions = l),
                    ),
                  ],
                ),
              ),
            ),
            Step(
              title: Text(t.stepRoutine),
              isActive: _step >= 2,
              content: Form(
                key: _forms[2],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _timeField(const Key('sleep'), t.sleepTime, _sleep, () => _pickTime(true), t),
                    gap16,
                    _timeField(const Key('wake'), t.wakeTime, _wake, () => _pickTime(false), t),
                    const SizedBox(height: 24),
                    Text(t.estimatesDisclaimer, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _numberField(Key key, TextEditingController c, String label, String? Function(String?) validator) =>
      TextFormField(
        key: key,
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label),
        validator: validator,
      );

  Widget _timeField(Key key, String label, ClockTime? value, Future<void> Function() pick, AppLocalizations t) =>
      FormField<ClockTime>(
        validator: (_) => value == null ? t.errRequired : null,
        builder: (field) => InkWell(
          key: key,
          onTap: () async {
            await pick();
            field.didChange(value);
            field.validate();
          },
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, errorText: field.errorText),
            child: Text(
              value == null
                  ? t.selectTime
                  : TimeOfDay(hour: value.hour, minute: value.minute).format(context),
            ),
          ),
        ),
      );
}
