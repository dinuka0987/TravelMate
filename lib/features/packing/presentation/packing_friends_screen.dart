import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../data/packing_sharing.dart';

class PackingFriendsScreen extends ConsumerStatefulWidget {
  const PackingFriendsScreen({
    super.key,
    required this.ownerUid,
    required this.listId,
    this.forPlan = false,
  });
  final String ownerUid, listId;
  final bool forPlan;
  @override
  ConsumerState<PackingFriendsScreen> createState() =>
      _PackingFriendsScreenState();
}

class _PackingFriendsScreenState extends ConsumerState<PackingFriendsScreen> {
  final email = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  String? result;
  int total = 0, completed = 0;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> change(String operation, Map<String, dynamic> fields) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      result = null;
    });
    try {
      await ref.read(packingSharingProvider).send(operation, {
        widget.forPlan ? 'planId' : 'listId': widget.listId,
        ...fields,
      }, plan: widget.forPlan);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<String> addresses(String value) => value
      .split(RegExp(r'[,;\s]+'))
      .where((address) => address.isNotEmpty)
      .map((address) => address.toLowerCase())
      .toSet()
      .toList();

  String? validateEmails(String? value) {
    final parsed = addresses(value ?? '');
    if (parsed.isEmpty) return 'Enter at least one email address.';
    if (parsed.length > 20) return 'Add up to 20 friends at a time.';
    if (parsed.any(
      (address) =>
          address.length > 254 ||
          !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address),
    )) {
      return 'Enter valid email addresses, separated by commas or new lines.';
    }
    return null;
  }

  Future<void> addFriends() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final pending = addresses(email.text);
    setState(() {
      busy = true;
      error = null;
      result = null;
      total = pending.length;
      completed = 0;
    });
    final failed = <String>[];
    final messages = <String>[];
    for (final address in pending) {
      try {
        await ref.read(packingSharingProvider).send('share', {
          widget.forPlan ? 'planId' : 'listId': widget.listId,
          'email': address,
        }, plan: widget.forPlan);
      } catch (e) {
        failed.add(address);
        messages.add('$address: ${friendlyError(e)}');
      }
      if (!mounted) return;
      setState(() => completed++);
    }
    if (!mounted) return;
    final added = pending.length - failed.length;
    setState(() {
      email.text = failed.join(', ');
      busy = false;
      total = 0;
      error = messages.isEmpty ? null : messages.join('\n');
      result = added == 0
          ? null
          : 'Added $added friend${added == 1 ? '' : 's'}.';
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Friends'),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: busy ? null : () => Navigator.pop(context),
          icon: const AppIcon(AppIcons.arrow_back),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Form(
            key: form,
            child: TextFormField(
              controller: email,
              enabled: !busy,
              keyboardType: TextInputType.multiline,
              minLines: 1,
              maxLines: 4,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Friends’ TravelMate emails',
                hintText: 'friend1@example.com, friend2@example.com',
                helperText: 'Separate emails with commas or new lines.',
                helperMaxLines: 2,
              ),
              validator: validateEmails,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: busy ? null : addFriends,
            icon: const AppIcon(AppIcons.person_outline),
            label: Text(
              busy
                  ? (total > 0 ? 'Adding $completed of $total…' : 'Updating…')
                  : 'Add Friends',
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              widget.forPlan
                  ? 'Registered, verified accounts · Plan viewing only · Up to 20 friends.'
                  : 'Use a registered, verified account. Friends can edit packing items and view the linked travel plan. Up to 20 friends.',
            ),
          ),
          if (result != null) Text(result!),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ref
              .watch(
                widget.forPlan
                    ? planMembersProvider((
                        ownerUid: widget.ownerUid,
                        planId: widget.listId,
                      ))
                    : packingMembersProvider((
                        ownerUid: widget.ownerUid,
                        listId: widget.listId,
                      )),
              )
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => TextButton(
                  onPressed: () => widget.forPlan
                      ? ref.invalidate(
                          planMembersProvider((
                            ownerUid: widget.ownerUid,
                            planId: widget.listId,
                          )),
                        )
                      : ref.invalidate(
                          packingMembersProvider((
                            ownerUid: widget.ownerUid,
                            listId: widget.listId,
                          )),
                        ),
                  child: const Text('Retry friends'),
                ),
                data: (members) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    Text(
                      'Friends on this trip (${members.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('No friends added yet.'),
                      ),
                    for (final member in members)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        key: ValueKey(member['uid']),
                        title: Text(
                          (member['displayName'] as String? ?? '')
                                  .trim()
                                  .isEmpty
                              ? member['email'] as String
                              : member['displayName'] as String,
                        ),
                        subtitle: Text(member['email'] as String),
                        trailing: IconButton(
                          tooltip: 'Remove friend',
                          icon: const AppIcon(AppIcons.close),
                          onPressed: busy
                              ? null
                              : () async {
                                  final confirmed = await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                      title: const Text('Remove friend?'),
                                      content: Text(
                                        widget.forPlan
                                            ? 'Direct access to this plan will be removed. Access through shared packing lists is managed separately.'
                                            : 'Their access to this packing list and its linked plan will be removed. Other shared lists keep their own access.',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, false),
                                          child: const Text('Cancel'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(c, true),
                                          child: const Text('Remove'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirmed == true) {
                                    await change('remove', {
                                      'ownerUid': widget.ownerUid,
                                      'friendUid': member['uid'],
                                    });
                                  }
                                },
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    ),
  );
}
