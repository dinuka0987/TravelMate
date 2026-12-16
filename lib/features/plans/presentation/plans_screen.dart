import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../core/widgets/swipe_action_card.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/account_gate.dart';
import '../data/plans_repository.dart';
import '../domain/travel_plan.dart';
import 'plan_editor.dart';
import '../../packing/data/packing_sharing.dart';

class PlansScreen extends ConsumerStatefulWidget {
  const PlansScreen({super.key});
  @override
  ConsumerState<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends ConsumerState<PlansScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _busy = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(TravelPlan plan) {
    final text = [
      plan.title,
      plan.notes,
      for (final stop in plan.stops)
        '${stop.name} ${stop.address} ${stop.notes}',
    ].join(' ').toLowerCase();
    return _query.isEmpty || _query.split(RegExp(r'\s+')).every(text.contains);
  }

  Future<void> _create(BuildContext context) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => PlanEditor(uid: uid)),
    );
    if (id != null && context.mounted) context.go('/plans/$id');
  }

  Future<void> _run(
    Future<void> Function(PlansRepository, String) change,
  ) async {
    final uid = ref.read(currentUidProvider);
    if (_busy || uid == null) return;
    setState(() => _busy = true);
    try {
      await change(ref.read(plansRepositoryProvider), uid);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _edit(TravelPlan plan) {
    final uid = ref.read(currentUidProvider);
    if (_busy || uid == null) return;
    Navigator.push(
      context,
      MaterialPageRoute<String>(
        builder: (_) => PlanEditor(uid: uid, plan: plan),
      ),
    );
  }

  Future<void> _delete(TravelPlan plan) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete travel plan?'),
        content: Text(
          'Delete "${plan.title}" and all its stops? Its packing list will stay in Packing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _run((r, uid) => r.delete(uid, plan.id));
    }
  }

  Widget _background(bool edit) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: edit ? colors.primaryContainer : colors.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: edit ? Alignment.centerLeft : Alignment.centerRight,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(
            edit ? AppIcons.edit_outlined : AppIcons.delete_outline,
            color: edit ? colors.onPrimaryContainer : colors.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Text(
            edit ? 'Edit' : 'Delete',
            style: TextStyle(
              color: edit ? colors.onPrimaryContainer : colors.onErrorContainer,
            ),
          ),
        ],
      ),
    );
  }

  Widget _planCard(TravelPlan plan) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: SwipeActionCard(
      dismissibleKey: Key('plan_swipe_${plan.id}'),
      enabled: !_busy,
      editBackground: _background(true),
      deleteBackground: _background(false),
      onEdit: () => _edit(plan),
      onDelete: () => _delete(plan),
      child: Card(
        key: Key('plan_card_${plan.id}'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          customSemanticsActions: _busy
              ? null
              : {
                  const CustomSemanticsAction(label: 'Edit plan'): () =>
                      _edit(plan),
                  const CustomSemanticsAction(label: 'Delete plan'): () =>
                      _delete(plan),
                },
          child: InkWell(
            onTap: _busy ? null : () => context.go('/plans/${plan.id}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const AtlasIconTile(AppIcons.event_note_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          plan.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(planDate(context, plan.departure)),
                        const SizedBox(height: 8),
                        TripProgress(
                          done: plan.visitedCount,
                          total: plan.stops.length,
                          label:
                              '${plan.stops.length} stops · ${plan.visitedCount} visited · ${plan.progress}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AccountGate(
    child: CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final title = Text(
                      'Travel Plans',
                      style: Theme.of(context).textTheme.headlineMedium,
                    );
                    final action = FilledButton.icon(
                      onPressed: () => _create(context),
                      icon: const AppIcon(AppIcons.add),
                      label: const Text('New travel plan'),
                    );
                    if (constraints.maxWidth < 300 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          title,
                          const SizedBox(height: 10),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: action,
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: title),
                        const SizedBox(width: 8),
                        action,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('plan_search'),
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: InputDecoration(
                    labelText: 'Search travel plans',
                    hintText: 'Plan name, location, or notes',
                    prefixIcon: const AppIcon(AppIcons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear plan search',
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                              FocusScope.of(context).unfocus();
                            },
                            icon: const AppIcon(AppIcons.close),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ref
            .watch(plansProvider)
            .when(
              loading: () => const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => SliverToBoxAdapter(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(friendlyError(error)),
                      TextButton(
                        onPressed: () => ref.invalidate(plansProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (plans) {
                final matches = plans.where(_matches).toList();
                return matches.isEmpty
                    ? SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              plans.isEmpty
                                  ? 'No travel plans yet.'
                                  : 'No matching travel plans.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      )
                    : SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverReorderableList(
                          itemCount: matches.length,
                          onReorderItem: (oldIndex, newIndex) {
                            if (_busy || oldIndex == newIndex) return;
                            final reordered = [...matches];
                            reordered.insert(
                              newIndex,
                              reordered.removeAt(oldIndex),
                            );
                            final visible = matches.map((p) => p.id).toSet();
                            var next = 0;
                            final ids = [
                              for (final plan in plans)
                                visible.contains(plan.id)
                                    ? reordered[next++].id
                                    : plan.id,
                            ];
                            _run((r, uid) => r.reorderPlans(uid, ids));
                          },
                          proxyDecorator: (child, index, animation) {
                            final theme = Theme.of(context);
                            return AnimatedBuilder(
                              animation: animation,
                              child: child,
                              builder: (context, child) => Theme(
                                data: theme.copyWith(
                                  cardTheme: theme.cardTheme.copyWith(
                                    elevation:
                                        (theme.cardTheme.elevation ?? 1) +
                                        5 *
                                            Curves.easeInOut.transform(
                                              animation.value,
                                            ),
                                  ),
                                ),
                                child: child!,
                              ),
                            );
                          },
                          itemBuilder: (context, i) =>
                              ReorderableDelayedDragStartListener(
                                key: ValueKey(matches[i].id),
                                index: i,
                                enabled: !_busy,
                                child: _planCard(matches[i]),
                              ),
                        ),
                      );
              },
            ),
        ref
            .watch(sharedPlansProvider)
            .when(
              loading: () =>
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
              error: (e, _) => SliverToBoxAdapter(
                child: TextButton(
                  onPressed: () => ref.invalidate(sharedPlansProvider),
                  child: const Text('Retry shared plans'),
                ),
              ),
              data: (shared) => shared.isEmpty
                  ? const SliverToBoxAdapter(child: SizedBox.shrink())
                  : SliverPadding(
                      padding: const EdgeInsets.all(16),
                      sliver: SliverList.list(
                        children: [
                          Text(
                            'Shared with you',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          for (final reference in shared)
                            Consumer(
                              builder: (context, ref, _) {
                                final state = ref.watch(
                                  sharedPlanProvider((
                                    ownerUid: reference.ownerUid,
                                    planId: reference.planId,
                                  )),
                                );
                                final plan = state.asData?.value;
                                if (plan != null && !_matches(plan)) {
                                  return const SizedBox.shrink();
                                }
                                return Card(
                                  child: ListTile(
                                    title: Text(
                                      plan?.title ??
                                          (state.hasError
                                              ? 'Shared plan unavailable'
                                              : 'Loading shared plan…'),
                                    ),
                                    subtitle: Text(
                                      reference.ownerName.isEmpty
                                          ? 'Shared travel plan'
                                          : 'Shared by ${reference.ownerName}',
                                    ),
                                    trailing: const AppIcon(
                                      AppIcons.chevron_right,
                                    ),
                                    onTap: () => context.go(
                                      '/shared-travel-plan/${Uri.encodeComponent(reference.ownerUid)}/${Uri.encodeComponent(reference.planId)}',
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
            ),
      ],
    ),
  );
}
