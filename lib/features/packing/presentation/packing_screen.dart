import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/account_gate.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../data/packing_repository.dart';
import '../data/packing_sharing.dart';
import '../domain/packing_list.dart';
import 'packing_editors.dart';
import 'packing_friends_screen.dart';
import '../../../core/widgets/swipe_action_card.dart';
import '../../plans/data/plans_repository.dart';
import '../../plans/presentation/plan_editor.dart';
import '../../plans/presentation/expedition_surfaces.dart';

class PackingScreen extends ConsumerStatefulWidget {
  const PackingScreen({super.key});
  @override
  ConsumerState<PackingScreen> createState() => _PackingScreenState();
}

class _PackingScreenState extends ConsumerState<PackingScreen> {
  final search = TextEditingController();
  String query = '';
  bool busy = false;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  bool matches(String text) =>
      query.isEmpty ||
      query.split(RegExp(r'\s+')).every(text.toLowerCase().contains);
  bool hasMatchingSharedList() {
    final shared = ref.watch(sharedPackingProvider).asData?.value ?? [];
    return shared.any((reference) {
      final list = ref
          .watch(
            sharedPackingListProvider((
              ownerUid: reference.ownerUid,
              listId: reference.listId,
            )),
          )
          .asData
          ?.value;
      return list != null && matches('${list.title} ${reference.ownerName}');
    });
  }

  Future<void> listAction(
    Future<void> Function(PackingRepository, String) change,
  ) async {
    final uid = ref.read(currentUidProvider);
    if (busy || uid == null) return;
    setState(() => busy = true);
    try {
      await change(ref.read(packingRepositoryProvider), uid);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> deleteList(PackingList list) async {
    if (busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete packing list?'),
        content: Text(
          'Delete "${list.title}" and all its items? This cannot be undone.',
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
      await listAction((r, uid) => r.deleteList(uid, list.id));
    }
  }

  Widget listBackground(bool edit) {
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

  Widget listCard(PackingList list) {
    void edit() {
      if (!list.followsPlan) {
        editPackingList(context, list: list);
        return;
      }
      listAction((_, uid) async {
        final plan = await ref.read(planProvider(list.planId).future);
        if (!mounted) return;
        if (plan == null) {
          throw const FormatException('This travel plan is unavailable.');
        }
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PlanEditor(uid: uid, plan: plan),
          ),
        );
      });
    }

    final enabled = !busy && !list.deleting;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: SwipeActionCard(
        dismissibleKey: Key('packing_list_swipe_${list.id}'),
        enabled: enabled,
        editBackground: listBackground(true),
        deleteBackground: listBackground(false),
        onEdit: edit,
        onDelete: list.followsPlan ? null : () => deleteList(list),
        child: Card(
          key: Key('packing_list_${list.id}'),
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            customSemanticsActions: !enabled
                ? null
                : {
                    const CustomSemanticsAction(label: 'Edit packing list'):
                        edit,
                    if (!list.followsPlan)
                      const CustomSemanticsAction(
                        label: 'Delete packing list',
                      ): () =>
                          deleteList(list),
                  },
            child: ListTile(
              leading: const AtlasIconTile(AppIcons.backpack_outlined),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 9,
              ),
              title: Text(
                list.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              trailing: const AppIcon(AppIcons.chevron_right, size: 18),
              subtitle: Text(
                list.deleting
                    ? 'Deletion incomplete \u00b7 tap to finish'
                    : list.participantLabel,
              ),
              onTap: busy
                  ? null
                  : () =>
                        context.go('/packing/${Uri.encodeComponent(list.id)}'),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AccountGate(
    child: CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ExpeditionHero(
                  title: 'Packing',
                  kicker: 'THE FIELD KIT',
                  description:
                      'Check what is packed, what is left, and who is coming.',
                  photo: 'packing-knuckles-camp.jpg',
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('packing_search'),
                  controller: search,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) =>
                      setState(() => query = value.trim().toLowerCase()),
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  decoration: InputDecoration(
                    labelText: 'Search packing lists',
                    hintText: 'List name or friend',
                    prefixIcon: const AppIcon(AppIcons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    suffixIcon: search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear packing search',
                            icon: const AppIcon(AppIcons.close),
                            onPressed: () {
                              search.clear();
                              setState(() => query = '');
                              FocusScope.of(context).unfocus();
                            },
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ref
            .watch(packingListsProvider)
            .when(
              loading: () => const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => SliverToBoxAdapter(
                child: Column(
                  children: [
                    Text(friendlyError(e)),
                    TextButton(
                      onPressed: () => ref.invalidate(packingListsProvider),
                      child: const Text('Retry lists'),
                    ),
                  ],
                ),
              ),
              data: (lists) {
                final filtered = lists
                    .where((list) => matches(list.title))
                    .toList();
                if (filtered.isEmpty && hasMatchingSharedList()) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                if (filtered.isEmpty) {
                  return SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: ExpeditionNote(
                        icon: AppIcons.backpack_outlined,
                        title: lists.isEmpty && query.isEmpty
                            ? 'Create a travel plan to start a packing list.'
                            : 'No matching packing lists.',
                        copy: lists.isEmpty && query.isEmpty
                            ? 'Your checklist will follow its trip automatically.'
                            : 'Try searching for another list name or friend.',
                      ),
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverReorderableList(
                    itemCount: filtered.length,
                    onReorderItem: (oldIndex, newIndex) {
                      if (busy ||
                          lists.any((l) => l.deleting) ||
                          oldIndex == newIndex) {
                        return;
                      }
                      final reordered = [...filtered];
                      reordered.insert(newIndex, reordered.removeAt(oldIndex));
                      final visible = filtered.map((l) => l.id).toSet();
                      var next = 0;
                      final ordered = [
                        for (final list in lists)
                          visible.contains(list.id) ? reordered[next++] : list,
                      ];
                      listAction((r, uid) => r.reorderLists(uid, ordered));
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
                          key: ValueKey(filtered[i].id),
                          index: i,
                          enabled: !busy && !lists.any((l) => l.deleting),
                          child: listCard(filtered[i]),
                        ),
                  ),
                );
              },
            ),
        ref
            .watch(sharedPackingProvider)
            .when(
              loading: () =>
                  const SliverToBoxAdapter(child: LinearProgressIndicator()),
              error: (e, _) => SliverToBoxAdapter(
                child: TextButton(
                  onPressed: () => ref.invalidate(sharedPackingProvider),
                  child: const Text('Retry shared lists'),
                ),
              ),
              data: (shared) {
                final visible = shared.where((reference) {
                  final state = ref.watch(
                    sharedPackingListProvider((
                      ownerUid: reference.ownerUid,
                      listId: reference.listId,
                    )),
                  );
                  final list = state.asData?.value;
                  return list == null ||
                      matches('${list.title} ${reference.ownerName}');
                }).toList();
                if (visible.isEmpty) {
                  return const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        'Shared with you',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      for (final reference in visible)
                        Consumer(
                          builder: (context, ref, _) {
                            final state = ref.watch(
                              sharedPackingListProvider((
                                ownerUid: reference.ownerUid,
                                listId: reference.listId,
                              )),
                            );
                            return ListTile(
                              title: Text(
                                state.asData?.value?.title ??
                                    (state.hasError
                                        ? 'Shared list unavailable'
                                        : 'Loading shared list…'),
                              ),
                              subtitle: Text(
                                reference.ownerName.isEmpty
                                    ? 'Shared packing list'
                                    : 'Shared by ${reference.ownerName}',
                              ),
                              trailing: const AppIcon(AppIcons.chevron_right),
                              onTap: () => context.go(
                                '/shared-packing/${Uri.encodeComponent(reference.ownerUid)}/${Uri.encodeComponent(reference.listId)}',
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
        const SliverToBoxAdapter(child: SizedBox(height: 16)),
      ],
    ),
  );
}

class PackingDetailsScreen extends ConsumerStatefulWidget {
  const PackingDetailsScreen({super.key, required this.id, this.ownerUid});
  final String id;
  final String? ownerUid;
  @override
  ConsumerState<PackingDetailsScreen> createState() =>
      _PackingDetailsScreenState();
}

class _PackingDetailsScreenState extends ConsumerState<PackingDetailsScreen> {
  String get ownerUid => widget.ownerUid ?? ref.read(currentUidProvider) ?? '';
  bool get isOwner => ownerUid == ref.read(currentUidProvider);
  bool busy = false;
  String? error;
  String category = 'All';
  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> action(
    Future<void> Function(PackingRepository, String) change, {
    bool deleted = false,
  }) async {
    if (busy) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null) {
      setState(() => error = 'Please sign in again.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await change(ref.read(packingRepositoryProvider), ownerUid);
      if (mounted && deleted) context.go('/packing');
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AccountGate(
    child: ref
        .watch(
          widget.ownerUid == null
              ? packingListProvider(widget.id)
              : sharedPackingListProvider((
                  ownerUid: ownerUid,
                  listId: widget.id,
                )),
        )
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.ownerUid == null ? friendlyError(e) : 'Shared list unavailable. Check your connection or ask the owner to restore access.',
                ),
                TextButton(
                  onPressed: () => widget.ownerUid == null
                      ? ref.invalidate(packingListProvider(widget.id))
                      : ref.invalidate(
                          sharedPackingListProvider((
                            ownerUid: ownerUid,
                            listId: widget.id,
                          )),
                        ),
                  child: const Text('Retry list'),
                ),
              ],
            ),
          ),
          data: (list) => list == null
              ? Center(
                  child: TextButton(
                    onPressed: () => context.go('/packing'),
                    child: const Text(
                      'List no longer available · Back to Packing',
                    ),
                  ),
                )
              : content(list),
        ),
  );
  Future<void> deleteItem(PackingList list, PackingItem item) async {
    if (busy || list.deleting) return;
    if (await confirm('Delete item?', 'Remove ${item.name} from this list?') &&
        mounted) {
      await action((r, uid) => r.deleteItem(uid, list.id, item.id));
    }
  }

  Widget swipeBackground(bool edit) {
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

  Widget itemCard(PackingList list, PackingItem item) {
    final packed = item.isPacked(list.participants);
    final disabled = busy || list.deleting;
    void edit() =>
        editPackingItem(context, list.id, item: item, ownerUid: ownerUid);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SwipeActionCard(
        dismissibleKey: Key('packing_swipe_${item.id}'),
        enabled: !disabled,
        editBackground: swipeBackground(true),
        deleteBackground: swipeBackground(false),
        onEdit: edit,
        onDelete: () => deleteItem(list, item),
        child: Card(
          key: Key('packing_item_${item.id}'),
          margin: EdgeInsets.zero,
          color: packed ? Theme.of(context).colorScheme.primaryContainer : null,
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            selected: packed,
            customSemanticsActions: disabled
                ? null
                : {
                    const CustomSemanticsAction(label: 'Edit item'): edit,
                    const CustomSemanticsAction(label: 'Delete item'): () =>
                        deleteItem(list, item),
                  },
            child: InkWell(
              onTap: disabled
                  ? null
                  : () => action(
                      (r, uid) => r.markPacked(
                        uid,
                        list.id,
                        item.id,
                        list.participants,
                        !packed,
                      ),
                    ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(item.totalLabel(list.participants)),
                    Text(
                      '${item.category} · ${item.calculationLabel}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (item.notes.isNotEmpty) Text(item.notes),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget content(PackingList list) {
    final data = ref.watch(
      widget.ownerUid == null
          ? packingItemsProvider(widget.id)
          : sharedPackingItemsProvider((ownerUid: ownerUid, listId: widget.id)),
    );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: ExpeditionHero(
                  title: list.title,
                  kicker: 'PACKING CHECKLIST',
                  description: list.participantLabel,
                  photo: 'packing-horton-hikers.jpg',
                  leading: IconButton(
                    tooltip: 'Back to Packing',
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x50ffffff),
                    ),
                    onPressed: busy ? null : () => context.go('/packing'),
                    icon: const AppIcon(AppIcons.arrow_back),
                  ),
                  action: isOwner
                      ? FilledButton(
                          onPressed: busy || list.deleting
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => PackingFriendsScreen(
                                      ownerUid: ownerUid,
                                      listId: list.id,
                                    ),
                                  ),
                                ),
                          child: const Text('Add Friends'),
                        )
                      : null,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 8,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (list.planId.isNotEmpty)
                      TextButton(
                        onPressed: () => context.go(
                          isOwner
                              ? '/plans/${Uri.encodeComponent(list.planId)}'
                              : '/shared-plan/${Uri.encodeComponent(ownerUid)}/${Uri.encodeComponent(list.id)}/${Uri.encodeComponent(list.planId)}',
                        ),
                        child: const Text('View travel plan'),
                      ),
                    FilledButton.icon(
                      onPressed: busy || list.deleting
                          ? null
                          : () => editPackingItem(
                              context,
                              list.id,
                              ownerUid: ownerUid,
                            ),
                      icon: const AppIcon(AppIcons.add),
                      label: const Text('Add item'),
                    ),
                    if (!isOwner)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                final leave = await showDialog<bool>(
                                  context: context,
                                  builder: (c) => AlertDialog(
                                    title: const Text('Leave shared list?'),
                                    content: const Text(
                                      'Your access to this list and its linked plan will be removed.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(c, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(c, true),
                                        child: const Text('Leave'),
                                      ),
                                    ],
                                  ),
                                );
                                if (leave != true || !mounted) return;
                                await action(
                                  (_, uid) => ref
                                      .read(packingSharingProvider)
                                      .send('remove', {
                                        'ownerUid': ownerUid,
                                        'listId': list.id,
                                        'friendUid': ref.read(
                                          currentUidProvider,
                                        ),
                                      }),
                                  deleted: true,
                                );
                              },
                        child: const Text('Leave list'),
                      ),
                  ],
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              if (list.deleting)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? AppColors.darkElevated
                              : AppColors.warningBackground,
                          border: Border(
                            bottom: BorderSide(
                              color:
                                  Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? AppColors.darkAccent
                                  : AppColors.warning,
                            ),
                          ),
                        ),
                        child: Text(
                          busy ? 'Deleting list…' : 'Deletion incomplete.',
                        ),
                      ),
                      if (isOwner)
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => action(
                                  (r, uid) => r.deleteList(uid, list.id),
                                  deleted: true,
                                ),
                          child: const Text('Finish deleting list'),
                        ),
                    ],
                  ),
                ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...data.when<List<Widget>>(
          loading: () => const [
            SliverToBoxAdapter(
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (e, _) => [
            SliverToBoxAdapter(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(friendlyError(e)),
                    TextButton(
                      onPressed: () => widget.ownerUid == null
                          ? ref.invalidate(packingItemsProvider(widget.id))
                          : ref.invalidate(
                              sharedPackingItemsProvider((
                                ownerUid: ownerUid,
                                listId: widget.id,
                              )),
                            ),
                      child: const Text('Retry items'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          data: (items) {
            final ordered = list.orderedItems(items);
            final shown = ordered
                .where((i) => category == 'All' || i.category == category)
                .toList();
            final count = items
                .where((i) => i.isPacked(list.participants))
                .length;
            return [
              PinnedHeaderSliver(
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final progress = Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: TripProgress(
                          done: count,
                          total: items.length,
                          label: '$count of ${items.length} packed',
                        ),
                      );
                      final filters = SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            for (final value in [
                              'All',
                              ...PackingItem.categories,
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(value),
                                  selected: category == value,
                                  onSelected: (_) =>
                                      setState(() => category = value),
                                ),
                              ),
                          ],
                        ),
                      );
                      if (constraints.maxWidth >= 650) {
                        return Row(
                          children: [
                            SizedBox(width: 205, child: progress),
                            Expanded(child: filters),
                          ],
                        );
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [progress, filters],
                        ),
                      );
                    },
                  ),
                ),
              ),
              if (shown.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No items in this category.'),
                  ),
                ),
              SliverReorderableList(
                itemCount: shown.length,
                onReorderItem: (oldIndex, newIndex) {
                  if (busy || list.deleting || oldIndex == newIndex) return;
                  final reordered = [...shown];
                  reordered.insert(newIndex, reordered.removeAt(oldIndex));
                  final visibleIds = shown.map((item) => item.id).toSet();
                  var nextVisible = 0;
                  final ids = [
                    for (final item in ordered)
                      visibleIds.contains(item.id)
                          ? reordered[nextVisible++].id
                          : item.id,
                  ];
                  action((r, uid) => r.reorderItems(uid, list.id, ids));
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
                              5 * Curves.easeInOut.transform(animation.value),
                        ),
                      ),
                      child: child!,
                    ),
                  );
                },
                itemBuilder: (context, i) =>
                    ReorderableDelayedDragStartListener(
                      key: ValueKey(shown[i].id),
                      index: i,
                      enabled: !busy && !list.deleting,
                      child: itemCard(list, shown[i]),
                    ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
            ];
          },
        ),
      ],
    );
  }
}
