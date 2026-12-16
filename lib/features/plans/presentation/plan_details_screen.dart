import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/swipe_action_card.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../data/plans_repository.dart';
import '../domain/travel_plan.dart';
import 'plan_editor.dart';
import 'expedition_surfaces.dart';
import '../../packing/presentation/packing_friends_screen.dart';
import '../../packing/data/packing_repository.dart';
import '../../packing/domain/packing_list.dart';

class PlanDetailsScreen extends ConsumerStatefulWidget {
  const PlanDetailsScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<PlanDetailsScreen> createState() => _PlanDetailsScreenState();
}

class _PlanDetailsScreenState extends ConsumerState<PlanDetailsScreen> {
  static final _coordinateAddress = RegExp(
    r'^\s*[+-]?\d+(?:\.\d+)?\s*,\s*[+-]?\d+(?:\.\d+)?\s*$',
  );
  bool _busy = false;
  String get _uid =>
      ref.read(currentUidProvider) ??
      (throw const FormatException('Please sign in again.'));
  PlansRepository get _repository => ref.read(plansRepositoryProvider);
  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openStopMap(TripStop stop, {bool edit = false}) => context.go(
    Uri(
      path: '/map',
      queryParameters: {
        'stopPlan': widget.id,
        'stop': stop.id,
        if (edit) 'editStop': 'true',
      },
    ).toString(),
  );

  Future<void> _deleteStop(TripStop stop) async {
    if (_busy) return;
    if (await _confirm(
          'Delete stop?',
          'Remove “${stop.name}” from this trip?',
        ) &&
        mounted) {
      await _run(() => _repository.removeStop(_uid, widget.id, stop.id));
    }
  }

  Widget _swipeBackground({required bool edit}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: edit ? colors.primaryContainer : colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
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

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
  @override
  Widget build(BuildContext context) => ref
      .watch(planProvider(widget.id))
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(friendlyError(error)),
              TextButton(
                onPressed: () => ref.invalidate(planProvider(widget.id)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (plan) {
          if (plan == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('This travel plan is no longer available.'),
                  TextButton(
                    onPressed: () => context.go('/plans'),
                    child: const Text('Back to plans'),
                  ),
                ],
              ),
            );
          }
          final linkedLists =
              ref
                  .watch(packingListsProvider)
                  .asData
                  ?.value
                  .where((list) => list.planId == plan.id && !list.deleting)
                  .toList() ??
              const <PackingList>[];
          final packingList =
              linkedLists.where((list) => list.followsPlan).firstOrNull ??
              linkedLists.firstOrNull;
          return ReorderableListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            buildDefaultDragHandles: false,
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
                          5 * Curves.easeInOut.transform(animation.value),
                    ),
                  ),
                  child: child!,
                ),
              );
            },
            onReorderItem: (oldIndex, newIndex) {
              if (_busy) return;
              if (newIndex == oldIndex) return;
              _run(
                () => _repository.moveStop(
                  _uid,
                  widget.id,
                  plan.stops[oldIndex].id,
                  newIndex - oldIndex,
                ),
              );
            },
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExpeditionHero(
                  title: plan.title,
                  kicker: 'TRIP OVERVIEW',
                  description:
                      'Departure: ${planDate(context, plan.departure)}',
                  photo: 'trip-tea-country-road.jpg',
                  leading: IconButton(
                    tooltip: 'All travel plans',
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x50ffffff),
                    ),
                    onPressed: () => context.go('/plans'),
                    icon: const AppIcon(AppIcons.arrow_back),
                  ),
                  bottom: ExpeditionProgress(
                    done: plan.visitedCount,
                    total: plan.stops.length,
                    label:
                        '${plan.visitedCount} of ${plan.stops.length} visited · ${plan.progress}',
                  ),
                  action: FilledButton(
                    onPressed: _busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => PackingFriendsScreen(
                                ownerUid: _uid,
                                listId: plan.id,
                                forPlan: true,
                              ),
                            ),
                          ),
                    child: const Text('Add Friends'),
                  ),
                ),
                if (plan.notes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(plan.notes),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: () => context.go(
                        Uri(
                          path: '/map',
                          queryParameters: {'plan': plan.id},
                        ).toString(),
                      ),
                      child: const Text('View route map'),
                    ),
                    if (packingList != null)
                      OutlinedButton(
                        onPressed: () => context.go(
                          '/packing/${Uri.encodeComponent(packingList.id)}',
                        ),
                        child: const Text('View packing list'),
                      ),
                    FilledButton(
                      onPressed:
                          _busy || plan.stops.length >= TravelPlan.maxStops
                          ? null
                          : () => context.go(
                              Uri(
                                path: '/map',
                                queryParameters: {'addTo': plan.id},
                              ).toString(),
                            ),
                      child: const Text('Add stop'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_busy) const LinearProgressIndicator(),
                if (plan.stops.isEmpty)
                  const ExpeditionNote(
                    icon: AppIcons.map_outlined,
                    title: 'No stops yet.',
                    copy: 'Add your first stop from the map.',
                  )
                else
                  Semantics(
                    header: true,
                    child: Text(
                      'Itinerary',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
              ],
            ),
            children: [
              for (var i = 0; i < plan.stops.length; i++)
                ReorderableDelayedDragStartListener(
                  key: ValueKey(plan.stops[i].id),
                  index: i,
                  enabled: !_busy,
                  child: _stopCard(plan, i),
                ),
            ],
          );
        },
      );
  Widget _stopCard(TravelPlan plan, int index) {
    final stop = plan.stops[index];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SwipeActionCard(
        dismissibleKey: Key('stop_swipe_${stop.id}'),
        enabled: !_busy,
        editBackground: _swipeBackground(edit: true),
        deleteBackground: _swipeBackground(edit: false),
        onEdit: () => _openStopMap(stop, edit: true),
        onDelete: () => _deleteStop(stop),
        child: Card(
          key: Key('stop_card_${stop.id}'),
          color: stop.visited
              ? Theme.of(context).colorScheme.primaryContainer
              : null,
          clipBehavior: Clip.antiAlias,
          margin: EdgeInsets.zero,
          child: Semantics(
            selected: stop.visited,
            customSemanticsActions: _busy
                ? null
                : {
                    const CustomSemanticsAction(label: 'Edit stop'): () =>
                        _openStopMap(stop, edit: true),
                    const CustomSemanticsAction(label: 'Delete stop'): () =>
                        _deleteStop(stop),
                    if (index > 0)
                      const CustomSemanticsAction(label: 'Move stop up'): () =>
                          _run(
                            () => _repository.moveStop(
                              _uid,
                              widget.id,
                              stop.id,
                              -1,
                            ),
                          ),
                    if (index < plan.stops.length - 1)
                      const CustomSemanticsAction(
                        label: 'Move stop down',
                      ): () => _run(
                        () => _repository.moveStop(_uid, widget.id, stop.id, 1),
                      ),
                  },
            child: InkWell(
              onTap: _busy
                  ? null
                  : () => _run(
                      () => _repository.markVisited(
                        _uid,
                        widget.id,
                        stop.id,
                        !stop.visited,
                      ),
                    ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (MediaQuery.textScalerOf(context).scale(14) <= 20) ...[
                      _StopStamp(index: index, visited: stop.visited),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            index == 0
                                ? 'Starting point'
                                : index == plan.stops.length - 1
                                ? 'End point'
                                : 'Stop ${index + 1}',
                            style: Theme.of(context).textTheme.labelLarge,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  stop.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                if (stop.address.isNotEmpty &&
                                    !_coordinateAddress.hasMatch(stop.address))
                                  Text(stop.address),
                              ],
                            ),
                          ),
                          if (stop.notes.isNotEmpty) Text(stop.notes),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton(
                      key: Key('stop_explore_${stop.id}'),
                      onPressed: _busy ? null : () => _openStopMap(stop),
                      child: const Text('Explore'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StopStamp extends StatelessWidget {
  const _StopStamp({required this.index, required this.visited});
  final int index;
  final bool visited;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: visited ? colors.primary : colors.tertiaryContainer,
        ),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: visited
              ? AppIcon(
                  AppIcons.check_circle,
                  size: 19,
                  color: colors.onPrimary,
                )
              : Text(
                  '${index + 1}'.padLeft(2, '0'),
                  style: TextStyle(
                    color: colors.onTertiaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}
