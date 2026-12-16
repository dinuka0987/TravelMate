import 'expedition_surfaces.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/utils/friendly_error.dart';
import '../data/plans_repository.dart';
import '../domain/travel_plan.dart';

String planDate(BuildContext context, DateTime date) =>
    '${MaterialLocalizations.of(context).formatMediumDate(date)} · ${TimeOfDay.fromDateTime(date).format(context)}';

class PlanEditor extends ConsumerStatefulWidget {
  const PlanEditor({super.key, required this.uid, this.plan});
  final String uid;
  final TravelPlan? plan;
  @override
  ConsumerState<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends ConsumerState<PlanEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.plan?.title ?? '');
  late DateTime _departure = widget.plan?.departure ?? DateTime.now();
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _date() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _departure,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      switchToInputEntryModeIcon: const AppIcon(AppIcons.edit_outlined),
      switchToCalendarEntryModeIcon: const AppIcon(
        AppIcons.calendar_today_outlined,
      ),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departure),
      switchToInputEntryModeIcon: const AppIcon(AppIcons.edit_outlined),
      switchToTimerEntryModeIcon: const AppIcon(AppIcons.schedule),
    );
    if (time != null && mounted) {
      setState(
        () => _departure = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = ref.read(plansRepositoryProvider);
      final plan = widget.plan;
      final String id;
      if (plan == null) {
        id = await repository.create(widget.uid, _title.text, _departure, '');
      } else {
        await repository.updateDetails(
          widget.uid,
          plan.id,
          _title.text,
          _departure,
          plan.notes,
        );
        id = plan.id;
      }
      if (mounted) Navigator.pop(context, id);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AtlasPage(
    appBar: AtlasAppBar(
      title: Text(
        widget.plan == null ? 'Create travel plan' : 'Edit travel plan',
      ),
    ),
    body: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ExpeditionNote(
              icon: AppIcons.event_note_outlined,
              title: 'Trip essentials',
              copy:
                  'Set the departure before you start building the itinerary.',
            ),
            const SizedBox(height: 18),
            TextFormField(
              key: const Key('plan_title'),
              controller: _title,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Plan name',
                hintText: 'Weekend in the hill country',
              ),
              textCapitalization: TextCapitalization.sentences,
              maxLength: 80,
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a plan name.'
                  : null,
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _date,
              icon: const AppIcon(AppIcons.calendar_today_outlined),
              label: Text('Departure: ${planDate(context, _departure)}'),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Saving…' : 'Save plan'),
            ),
          ],
        ),
      ),
    ),
  );
}
