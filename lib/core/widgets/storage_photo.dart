import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_icon.dart';

import '../services/backend_providers.dart';
import '../services/avatar_uploads.dart';

final photoBytesProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, path) {
      // Also depend on the account: private avatar data must never cross sessions.
      final uid = ref.watch(currentUidProvider);
      if (AvatarUploads.photoPathPattern.hasMatch(path)) {
        if (uid == null) return null;
        final service = ref.watch(avatarUploadsProvider);
        if (service == null) {
          throw const FormatException('Photo service unavailable.');
        }
        return service.read(path);
      }
      return ref.watch(storageProvider).ref(path).getData(5 * 1024 * 1024);
    });

class StoragePhoto extends ConsumerWidget {
  const StoragePhoto({super.key, required this.path, required this.label});
  final String path;
  final String label;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(photoBytesProvider(path))
      .when(
        data: (bytes) => bytes == null
            ? const AppIcon(AppIcons.broken_image_outlined)
            : Image.memory(bytes, fit: BoxFit.cover, semanticLabel: label),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) =>
            const Center(child: AppIcon(AppIcons.broken_image_outlined)),
      );
}
