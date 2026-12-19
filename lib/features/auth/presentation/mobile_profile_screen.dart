import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/utils/mobile_number.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../profile/data/profile_repository.dart';
import '../data/auth_repository.dart';

class MobileProfileScreen extends ConsumerStatefulWidget {
  const MobileProfileScreen({super.key, required this.user});

  final User user;

  @override
  ConsumerState<MobileProfileScreen> createState() =>
      _MobileProfileScreenState();
}

class _MobileProfileScreenState extends ConsumerState<MobileProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _phone = TextEditingController(text: widget.user.phoneNumber);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .ensureProfile(
            widget.user,
            registrationMobileNumber: normalizeMobileNumber(_phone.text),
          );
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AtlasPage(
    appBar: AtlasAppBar(title: const Text('Complete your profile')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AtlasPanel(
          radius: 26,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppIcon(AppIcons.phone_outlined, color: Color(0xffe5fd62)),
              const SizedBox(height: 12),
              const Text(
                'Your mobile number',
                style: TextStyle(
                  color: Colors.white,
                  fontFamily: 'Instrument Serif',
                  fontSize: 37,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'A number is required for your account. It stays private. Verify it from Add Friends before sharing a trip.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: const Color(0xffe5ece8)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Form(
          key: _form,
          child: TextFormField(
            key: const Key('profile_required_mobile'),
            controller: _phone,
            enabled: !_saving,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '+94 77 123 4567',
            ),
            validator: (value) => normalizeMobileNumber(value ?? '') == null
                ? 'Enter a valid mobile number with country code.'
                : null,
            onFieldSubmitted: (_) => _save(),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save and continue'),
        ),
        TextButton(
          onPressed: _saving
              ? null
              : () => ref.read(authRepositoryProvider).signOut(),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
}
