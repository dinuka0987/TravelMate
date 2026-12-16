import '../../plans/presentation/expedition_surfaces.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../plans/data/plans_repository.dart';
import '../data/packing_repository.dart';
import '../data/packing_sharing.dart';
import '../domain/packing_list.dart';

Future<void> editPackingList(
  BuildContext context, {
  required PackingList list,
}) => Navigator.push<void>(
  context,
  MaterialPageRoute(builder: (_) => _ListEditor(list: list)),
);
Future<void> editPackingItem(
  BuildContext context,
  String listId, {
  PackingItem? item,
  String? ownerUid,
}) => Navigator.push<void>(
  context,
  MaterialPageRoute(
    builder: (_) => _ItemEditor(listId: listId, item: item, ownerUid: ownerUid),
  ),
);

class _ListEditor extends ConsumerStatefulWidget {
  const _ListEditor({required this.list});
  final PackingList list;
  @override
  ConsumerState<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends ConsumerState<_ListEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.list.title);
  late String planId = widget.list.planId;
  String? error;
  bool busy = false;
  @override
  void dispose() {
    title.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || busy) return;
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
      final repository = ref.read(packingRepositoryProvider);
      if (widget.list.memberUids.isNotEmpty) {
        await ref.read(packingSharingProvider).send('update', {
          'listId': widget.list.id,
          'title': title.text,
          'planId': planId,
        });
      } else {
        await repository.saveList(
          uid,
          PackingList(
            id: widget.list.id,
            title: title.text,
            participants: widget.list.memberUids.length + 1,
            planId: planId,
          ),
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(plansProvider);
    final available = plans.asData?.value ?? [];
    return PopScope(
      canPop: !busy,
      child: AtlasPage(
        appBar: AtlasAppBar(
          title: const Text('Edit packing list'),
          leading: IconButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            tooltip: 'Back',
            icon: const AppIcon(AppIcons.arrow_back),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ExpeditionNote(
                    icon: AppIcons.backpack_outlined,
                    title: 'List setup',
                    copy: 'Give the list a name and connect it to a trip.',
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: title,
                    enabled: !busy,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'List name'),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Enter a list name.'
                        : null,
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: planId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Travel plan'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('No linked plan'),
                      ),
                      for (final plan in available)
                        DropdownMenuItem(
                          value: plan.id,
                          child: Text(
                            plan.title,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (planId.isNotEmpty &&
                          !available.any((p) => p.id == planId))
                        DropdownMenuItem(
                          value: planId,
                          child: const Text('Previously linked plan'),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() => planId = v ?? ''),
                  ),
                  if (plans.hasError)
                    TextButton(
                      onPressed: () => ref.invalidate(plansProvider),
                      child: const Text('Retry travel plans'),
                    ),
                  const SizedBox(height: 24),
                  if (error != null)
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  FilledButton(
                    onPressed: busy ? null : save,
                    child: Text(busy ? 'Saving…' : 'Save list'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemEditor extends ConsumerStatefulWidget {
  const _ItemEditor({required this.listId, this.item, this.ownerUid});
  final String listId;
  final PackingItem? item;
  final String? ownerUid;
  @override
  ConsumerState<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends ConsumerState<_ItemEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.item?.name ?? '');
  late final quantity = TextEditingController(
    text: PackingItem.amount(widget.item?.quantity ?? 1),
  );
  late String category = widget.item?.category ?? 'Other';
  late QuantityMode mode = widget.item?.mode ?? QuantityMode.shared;
  String? id, error;
  bool busy = false;
  @override
  void dispose() {
    name.dispose();
    quantity.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (!form.currentState!.validate() || busy) return;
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
      final repository = ref.read(packingRepositoryProvider);
      id ??= widget.item?.id ?? repository.newItemId(uid, widget.listId);
      await repository.saveItem(
        widget.ownerUid ?? uid,
        widget.listId,
        PackingItem(
          id: id!,
          name: name.text,
          category: category,
          quantity: double.parse(quantity.text.trim()),
          mode: mode,
          unit: widget.item?.unit ?? 'items',
          notes: widget.item?.notes ?? '',
        ),
        isNew: widget.item == null,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: AtlasPage(
      appBar: AtlasAppBar(
        title: Text(
          widget.item == null ? 'Add packing item' : 'Edit packing item',
        ),
        leading: IconButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          tooltip: 'Back',
          icon: const AppIcon(AppIcons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ExpeditionNote(
                  icon: AppIcons.check_circle_outline,
                  title: 'Item details',
                  copy: 'Decide what to bring and how much the group needs.',
                ),
                const SizedBox(height: 18),
                TextFormField(
                  controller: name,
                  enabled: !busy,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Item name'),
                  validator: (v) => v == null || v.trim().isEmpty
                      ? 'Enter an item name.'
                      : null,
                ),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    for (final value in PackingItem.categories)
                      DropdownMenuItem(value: value, child: Text(value)),
                  ],
                  onChanged: busy ? null : (v) => setState(() => category = v!),
                ),
                const SizedBox(height: 16),
                const SectionLabel('Amounts'),
                DropdownButtonFormField<QuantityMode>(
                  initialValue: mode,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Quantity calculation',
                  ),
                  items: [
                    for (final value in QuantityMode.values)
                      DropdownMenuItem(value: value, child: Text(value.label)),
                  ],
                  onChanged: busy ? null : (v) => setState(() => mode = v!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: quantity,
                  enabled: !busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: mode == QuantityMode.capacity
                        ? 'People per item'
                        : 'Quantity',
                  ),
                  validator: (v) {
                    final n = double.tryParse(v?.trim() ?? '');
                    if (n == null || !n.isFinite || n < .01 || n > 10000) {
                      return 'Enter a quantity from 0.01 to 10,000.';
                    }
                    return mode == QuantityMode.capacity &&
                            (n < 1 || n != n.roundToDouble())
                        ? 'Enter a whole number of people.'
                        : null;
                  },
                ),
                const SizedBox(height: 16),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Text(busy ? 'Saving…' : 'Save item'),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
