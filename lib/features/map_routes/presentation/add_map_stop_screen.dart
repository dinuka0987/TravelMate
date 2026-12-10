import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../plans/data/plans_repository.dart';
import '../../plans/domain/travel_plan.dart';
import '../../plans/presentation/plan_editor.dart';

class AddedMapStop {
  const AddedMapStop(this.planId, this.planTitle);
  final String planId, planTitle;
}

class AddMapStopScreen extends ConsumerStatefulWidget {
  const AddMapStopScreen({
    super.key,
    required this.location,
    this.initialPlanId,
  });
  final TripStop location;
  final String? initialPlanId;
  @override
  ConsumerState<AddMapStopScreen> createState() => _AddMapStopScreenState();
}

class _AddMapStopScreenState extends ConsumerState<AddMapStopScreen> {
  final form = GlobalKey<FormState>();
  final stay = TextEditingController(text: '60');
  final notes = TextEditingController();
  String? selectedId, error, stopId;
  bool busy = false, stayEdited = false;
  bool initialStayApplied = false;
  @override
  void initState() {
    super.initState();
    selectedId = widget.initialPlanId;
    final id = selectedId;
    if (id != null) {
      ref.listenManual(planProvider(id), (_, next) {
        final plan = next.asData?.value;
        if (plan != null &&
            selectedId == id &&
            !initialStayApplied &&
            !stayEdited) {
          initialStayApplied = true;
          stay.text = plan.stops.isEmpty ? '0' : '60';
        }
      }, fireImmediately: true);
    }
  }

  @override
  void dispose() {
    stay.dispose();
    notes.dispose();
    super.dispose();
  }

  void select(TravelPlan plan) => setState(() {
    selectedId = plan.id;
    error = null;
    if (!stayEdited) stay.text = plan.stops.isEmpty ? '0' : '60';
  });

  Future<void> createPlan() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) {
      setState(() => error = 'Please sign in again.');
      return;
    }
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => PlanEditor(uid: uid)),
    );
    if (!mounted || id == null) return;
    setState(() {
      selectedId = id;
      error = null;
      if (!stayEdited) stay.text = '0';
    });
  }

  Future<void> save(TravelPlan plan) async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final uid = ref.read(currentUidProvider);
      if (uid == null) throw const FormatException('Please sign in again.');
      if (!widget.location.hasCoordinates) {
        throw const FormatException('Choose a location on the map first.');
      }
      if (plan.stops.length >= TravelPlan.maxStops) {
        throw const FormatException(
          'This plan already has 20 stops. Choose another plan.',
        );
      }
      final repository = ref.read(plansRepositoryProvider);
      // Keep the same ID across retries so a delayed response cannot add twice.
      stopId ??= repository.newStopId();
      final location = widget.location;
      await repository.saveStop(
        uid,
        plan.id,
        TripStop(
          id: stopId!,
          name: location.name,
          address: location.address,
          latitude: location.latitude,
          longitude: location.longitude,
          placeId: location.placeId,
          stayMinutes: int.parse(stay.text.trim()),
          notes: notes.text.trim(),
        ),
        isNew: true,
      );
      if (mounted) Navigator.pop(context, AddedMapStop(plan.id, plan.title));
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider);
    final selected = selectedId == null
        ? null
        : ref.watch(planProvider(selectedId!));
    final plan = selected?.asData?.value;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Add to plan')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.location.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                if (widget.location.address.isNotEmpty)
                  Text(widget.location.address),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: busy ? null : createPlan,
                  icon: const AppIcon(AppIcons.add),
                  label: const Text('New travel plan'),
                ),
                plans.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Column(
                    children: [
                      Text(friendlyError(e)),
                      TextButton(
                        onPressed: () => ref.invalidate(plansProvider),
                        child: const Text('Retry plans'),
                      ),
                    ],
                  ),
                  data: (items) => Column(
                    children: [
                      for (final item in items)
                        ListTile(
                          key: ValueKey('choose-plan-${item.id}'),
                          contentPadding: EdgeInsets.zero,
                          leading: AppIcon(
                            selectedId == item.id
                                ? AppIcons.radio_button_checked
                                : AppIcons.radio_button_off,
                          ),
                          title: Text(item.title),
                          subtitle: Text(
                            '${item.stops.length} stops${item.stops.length >= TravelPlan.maxStops ? ' · Full' : ''}',
                          ),
                          enabled:
                              !busy && item.stops.length < TravelPlan.maxStops,
                          selected: selectedId == item.id,
                          onTap: () => select(item),
                        ),
                    ],
                  ),
                ),
                if (selected?.isLoading == true)
                  const LinearProgressIndicator(),
                if (selected?.hasError == true)
                  TextButton(
                    onPressed: () => ref.invalidate(planProvider(selectedId!)),
                    child: const Text('Retry selected plan'),
                  ),
                if (selectedId != null &&
                    selected?.hasValue == true &&
                    plan == null)
                  const Text('This plan was deleted. Choose another plan.'),
                if (plan != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Selected: ${plan.title}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('map-stop-stay'),
                    controller: stay,
                    enabled: !busy,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Visit time (minutes)',
                    ),
                    onChanged: (_) => stayEdited = true,
                    validator: (value) {
                      final number = int.tryParse(value?.trim() ?? '');
                      return number == null || number < 0 || number > 10080
                          ? 'Enter 0–10080 minutes.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const Key('map-stop-notes'),
                    controller: notes,
                    enabled: !busy,
                    maxLength: 1000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Stop notes',
                    ),
                  ),
                  if (plan.stops.length >= TravelPlan.maxStops)
                    const Text(
                      'This plan already has 20 stops. Choose another plan.',
                    ),
                ],
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      busy ||
                          plan == null ||
                          plan.stops.length >= TravelPlan.maxStops
                      ? null
                      : () => save(plan),
                  icon: const AppIcon(AppIcons.add_location_alt_outlined),
                  label: Text(
                    busy
                        ? 'Adding…'
                        : plan?.stops.isEmpty == true
                        ? 'Add as starting point'
                        : 'Add stop',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
