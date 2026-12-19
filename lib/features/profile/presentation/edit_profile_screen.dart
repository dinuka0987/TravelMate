import '../../../core/widgets/atlas_surfaces.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/services/avatar_uploads.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/storage_photo.dart';
import '../data/profile_repository.dart';
import '../domain/user_profile.dart';
import 'phone_discovery_screen.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key, required this.profile});
  final UserProfile profile;
  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final _name = TextEditingController(text: widget.profile.name);
  late final _mobile = TextEditingController(text: widget.profile.mobileNumber);
  Uint8List? _avatar;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 600,
        maxHeight: 600,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      imageContentType(bytes);
      if (bytes.length > 5 * 1024 * 1024) {
        throw const FormatException('Choose a photo smaller than 5 MB.');
      }
      if (mounted) setState(() => _avatar = bytes);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    }
  }

  Future<void> _save() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(profileRepositoryProvider)
          .update(uid, _name.text, _mobile.text, avatar: _avatar);
      ref.invalidate(photoBytesProvider('users/$uid/avatars/avatar'));
      if (widget.profile.photoPath.isNotEmpty) {
        ref.invalidate(photoBytesProvider(widget.profile.photoPath));
      }
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _photo() {
    final fallback = const Center(child: AppIcon(AppIcons.person, size: 72));
    if (_avatar != null) return Image.memory(_avatar!, fit: BoxFit.cover);
    if (widget.profile.photoPath.isNotEmpty) {
      return StoragePhoto(
        path: widget.profile.photoPath,
        label: 'Your profile photo',
      );
    }
    if (widget.profile.googlePhotoUrl.isNotEmpty) {
      return Image.network(
        widget.profile.googlePhotoUrl,
        semanticLabel: 'Your profile photo',
        fit: BoxFit.cover,
        errorBuilder: (_, error, stack) => fallback,
      );
    }
    return fallback;
  }

  Widget _contactRow(AppIconData icon, String label, Widget value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        AppIcon(icon, size: 24),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 4),
              value,
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final uploadsReady =
        ref.watch(avatarUploadsReadyProvider) ||
        ref.watch(serverFeaturesReadyProvider);
    final valueStyle = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return PopScope(
      canPop: !_busy,
      child: AtlasPage(
        appBar: AtlasAppBar(title: const Text('Edit profile')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AtlasPanel(
                child: Row(
                  children: [
                    SizedBox(
                      width: 100,
                      height: 100,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned.fill(child: ClipOval(child: _photo())),
                          Positioned(
                            right: -8,
                            bottom: -8,
                            child: IconButton.filledTonal(
                              key: const Key('edit_profile_photo'),
                              tooltip: uploadsReady
                                  ? 'Change profile photo'
                                  : 'Photo uploads unavailable',
                              onPressed: _busy || !uploadsReady ? null : _pick,
                              icon: const AppIcon(
                                AppIcons.photo_camera_outlined,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 19),
                    Expanded(
                      child: Text(
                        'Your traveler card',
                        style: const TextStyle(
                          fontFamily: 'Instrument Serif',
                          height: 1.03,
                          fontSize: 32,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SectionLabel('Personal details'),
              TextField(
                key: const Key('edit_profile_name'),
                controller: _name,
                enabled: !_busy,
                maxLength: 80,
                textAlign: TextAlign.center,
                textCapitalization: TextCapitalization.words,
                style: Theme.of(context).textTheme.headlineSmall,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: AppIcon(AppIcons.person_outline),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 16),
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    _contactRow(
                      AppIcons.email_outlined,
                      'Email',
                      Text(widget.profile.email, style: valueStyle),
                    ),
                    const Divider(height: 1, indent: 56, endIndent: 16),
                    _contactRow(
                      AppIcons.phone_outlined,
                      'Mobile number',
                      Semantics(
                        label: 'Mobile number',
                        child: TextField(
                          key: const Key('edit_profile_mobile'),
                          controller: _mobile,
                          enabled: !_busy,
                          readOnly:
                              ref.watch(phoneSharingEnabledProvider) &&
                              ref.watch(verifiedMobileProvider).asData?.value !=
                                  null,
                          maxLength: 20,
                          style: valueStyle,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            hintText: 'Not added',
                            filled: false,
                            enabledBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            counterText: '',
                            border: InputBorder.none,
                            focusedBorder: UnderlineInputBorder(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (supportsMobileVerification &&
                  ref.watch(phoneSharingEnabledProvider))
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final uid = ref.read(currentUidProvider);
                          if (uid == null) return;
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => PhoneDiscoveryScreen(
                                uid: uid,
                                number: _mobile.text,
                              ),
                            ),
                          );
                          if (!mounted) return;
                          final verified = ref
                              .read(verifiedMobileProvider)
                              .asData
                              ?.value;
                          if (verified != null)
                            setState(() => _mobile.text = verified);
                        },
                  child: const Text('Mobile verification & discovery'),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving\u2026' : 'Save profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
