import '../../plans/presentation/expedition_surfaces.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/mobile_number.dart';
import '../../../core/services/backend_providers.dart';
import '../../../core/widgets/app_icon.dart';
import '../data/packing_sharing.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/presentation/phone_discovery_screen.dart';
import '../data/phone_contacts.dart';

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
  final phones = TextEditingController();
  final selectedContacts = <String, String>{};
  final form = GlobalKey<FormState>();
  bool picking = false;
  bool busy = false;
  String? error;
  String? result;
  int total = 0, completed = 0;
  @override
  void dispose() {
    phones.dispose();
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

  Future<void> chooseContact() async {
    if (busy || picking) return;
    setState(() {
      picking = true;
      error = null;
      result = null;
    });
    try {
      final contact = await pickPhoneContact();
      if (!mounted || contact == null) return;
      final number = normalizeMobileNumber(contact.number);
      if (number == null) {
        throw const FormatException(
          'This contact needs a mobile number with a country code.',
        );
      }
      if (selectedContacts.length >= 20 &&
          !selectedContacts.containsKey(number)) {
        throw const FormatException('Add up to 20 friends at a time.');
      }
      setState(() => selectedContacts[number] = contact.name);
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  List<String> phoneEntries(String value) => value
      .split(RegExp(r'[,;\r\n]+'))
      .map((number) => number.trim())
      .where((number) => number.isNotEmpty)
      .toList();

  String? validatePhones(String? value) {
    final entries = phoneEntries(value ?? '');
    final numbers = entries.map(normalizeMobileNumber).toSet();
    if (numbers.contains(null)) return 'Check the numbers and country codes.';
    final all = {...numbers, ...selectedContacts.keys};
    if (all.isEmpty) return 'Choose a contact or enter a mobile number.';
    if (all.length > 20) return 'Add up to 20 friends at a time.';
    return null;
  }

  Future<void> addFriends() async {
    if (busy ||
        picking ||
        !ref.read(phoneSharingEnabledProvider) ||
        ref.read(verifiedMobileProvider).asData?.value == null ||
        !form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    final pending = {
      ...selectedContacts.keys,
      ...phoneEntries(phones.text)
          .map((number) => normalizeMobileNumber(number)!),
    };
    setState(() {
      busy = true;
      error = null;
      result = null;
      total = pending.length;
      completed = 0;
    });
    final failed = <String>[];
    final messages = <String>[];
    for (final contact in pending) {
      try {
        await ref.read(packingSharingProvider).send('share', {
          widget.forPlan ? 'planId' : 'listId': widget.listId,
          'phoneNumber': contact,
        }, plan: widget.forPlan);
      } catch (e) {
        failed.add(contact);
        final name = selectedContacts[contact];
        messages.add(
          '${name == null || name.isEmpty ? contact : name}: ${friendlyError(e)}',
        );
      }
      if (!mounted) return;
      setState(() => completed++);
    }
    if (!mounted) return;
    final added = pending.length - failed.length;
    setState(() {
      selectedContacts.removeWhere((number, _) => !failed.contains(number));
      phones.text = failed
          .where((number) => !selectedContacts.containsKey(number))
          .join(', ');
      busy = false;
      total = 0;
      error = messages.isEmpty ? null : messages.join('\n');
      result = added == 0
          ? null
          : 'Added $added friend${added == 1 ? '' : 's'}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final phoneEnabled = ref.watch(phoneSharingEnabledProvider);
    final verified = phoneEnabled ? ref.watch(verifiedMobileProvider) : null;
    final canAdd = verified?.asData?.value != null;
    final hasContactPicker =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return PopScope(
      canPop: !busy,
      child: AtlasPage(
        appBar: AtlasAppBar(
          title: const Text('Friends'),
          leading: IconButton(
            tooltip: 'Back',
            onPressed: busy ? null : () => Navigator.pop(context),
            icon: const AppIcon(AppIcons.arrow_back),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExpeditionNote(
                icon: AppIcons.people_outline,
                title: widget.forPlan
                    ? 'Share this trip'
                    : 'Share this checklist',
                copy: widget.forPlan
                    ? 'Friends get read-only access to this itinerary. Your phone numbers stay private.'
                    : 'Friends can edit packing items and view the linked itinerary. Your phone numbers stay private.',
              ),
              const SizedBox(height: 16),
              if (phoneEnabled && !canAdd && verified?.isLoading != true) ...[
                const Text(
                  'Verify your own mobile number before adding friends.',
                ),
                const SizedBox(height: 8),
                if (supportsMobileVerification)
                  FilledButton.tonalIcon(
                    icon: const AppIcon(AppIcons.phone_outlined),
                    label: const Text('Verify my mobile'),
                    onPressed: () {
                      final number =
                          ref
                              .read(profileProvider)
                              .asData
                              ?.value
                              ?.mobileNumber ??
                          '';
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PhoneDiscoveryScreen(
                            uid: widget.ownerUid,
                            number: number,
                            returnOnVerified: true,
                          ),
                        ),
                      );
                    },
                  )
                else
                  const Text('Verify your number on Android, iOS or the web.'),
                const SizedBox(height: 12),
              ],
              if (hasContactPicker)
                FilledButton.tonalIcon(
                  onPressed: busy || picking || !canAdd ? null : chooseContact,
                  icon: const AppIcon(AppIcons.phone_outlined),
                  label: const Text('Choose from contacts'),
                ),
              for (final contact in selectedContacts.entries)
                ListTile(
                  key: ValueKey(contact.key),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    contact.value.isEmpty ? contact.key : contact.value,
                  ),
                  subtitle: contact.value.isEmpty ? null : Text(contact.key),
                  trailing: IconButton(
                    tooltip: 'Remove selected contact',
                    onPressed: busy || picking
                        ? null
                        : () => setState(
                            () => selectedContacts.remove(contact.key),
                          ),
                    icon: const AppIcon(AppIcons.close),
                  ),
                ),
              if (!phoneEnabled)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: const Text(
                    'Adding friends by mobile number is unavailable until phone verification is enabled.',
                  ),
                ),
              Form(
                key: form,
                child: TextFormField(
                  controller: phones,
                  enabled: !busy && !picking && canAdd,
                  keyboardType: TextInputType.multiline,
                  minLines: 1,
                  maxLines: 4,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Friends’ mobile numbers',
                    hintText: '+94 77 123 4567',
                    helperText: 'Separate numbers with commas or new lines.',
                    helperMaxLines: 2,
                  ),
                  validator: validatePhones,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy || picking || !canAdd ? null : addFriends,
                icon: const AppIcon(AppIcons.person_outline),
                label: Text(
                  busy
                      ? (total > 0
                            ? 'Adding $completed of $total…'
                            : 'Updating…')
                      : 'Add Friends',
                ),
              ),
              if (error != null || result != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      (error ?? result)!,
                      style: TextStyle(
                        color: error == null
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  widget.forPlan
                      ? 'Friends must verify their number and turn on mobile discovery. They’ll find your trip under Plans → Shared with you. Up to 20 friends.'
                      : 'Use a registered, verified account. Friends can edit packing items and view the linked travel plan. Up to 20 friends.',
                ),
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
                        SectionLabel(
                          'Friends on this trip (${members.length})',
                        ),
                        if (members.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('No friends added yet.'),
                          ),
                        for (final member in members)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const AtlasIconTile(
                              AppIcons.person_outline,
                            ),
                            key: ValueKey(member['uid']),
                            title: Text(
                              (member['displayName'] as String? ?? '')
                                      .trim()
                                      .isEmpty
                                  ? 'Traveler'
                                  : member['displayName'] as String,
                            ),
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
              const SizedBox(height: 16),
              const SizedBox(height: 18),
            ],
          ),
        ),
      ),
    );
  }
}
