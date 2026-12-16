import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/account_gate.dart';
import '../../../core/widgets/storage_photo.dart';
import '../../saved/data/travel_repository.dart';
import '../../saved/presentation/travel_list.dart';
import '../../settings/presentation/settings_screen.dart';
import '../data/profile_repository.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Profile',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  ),
                  icon: const AppIcon(AppIcons.settings_outlined),
                  label: const Text('Settings'),
                ),
              ),
            ),
          ],
        ),
      ),
      const Expanded(child: AccountGate(child: _ProfileContent())),
    ],
  );
}

class _ProfileContent extends ConsumerWidget {
  const _ProfileContent();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(profileProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(friendlyError(error)),
                TextButton(
                  onPressed: () => ref.invalidate(profileProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (profile) {
            if (profile == null) {
              return Center(
                child: FilledButton(
                  onPressed: () async {
                    final user = ref.read(authProvider).currentUser;
                    try {
                      if (user != null) {
                        await ref
                            .read(profileRepositoryProvider)
                            .ensureProfile(user);
                      }
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(friendlyError(error))),
                        );
                      }
                    }
                  },
                  child: const Text('Finish creating profile'),
                ),
              );
            }
            final savedCount = ref.watch(savedIdsProvider);
            final visitedCount = ref.watch(visitedIdsProvider);
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 22,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 53,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surfaceContainerLow,
                          child: ClipOval(
                            child: SizedBox(
                              width: 100,
                              height: 100,
                              child: profile.photoPath.isNotEmpty
                                  ? StoragePhoto(
                                      path: profile.photoPath,
                                      label: 'Your profile photo',
                                    )
                                  : profile.googlePhotoUrl.isNotEmpty
                                  ? Image.network(
                                      profile.googlePhotoUrl,
                                      semanticLabel: 'Your profile photo',
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stack) =>
                                          const AppIcon(
                                            AppIcons.person,
                                            size: 72,
                                          ),
                                    )
                                  : const AppIcon(AppIcons.person, size: 72),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          profile.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => EditProfileScreen(profile: profile),
                    ),
                  ),
                  child: const Text('Edit profile'),
                ),
                const SectionLabel('Contact details'),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const AtlasIconTile(AppIcons.email_outlined),
                        title: const Text('Email'),
                        subtitle: Text(profile.email),
                      ),
                      ListTile(
                        leading: const AtlasIconTile(AppIcons.phone_outlined),
                        title: const Text('Mobile number'),
                        subtitle: Text(
                          profile.mobileNumber.isEmpty
                              ? 'Not added'
                              : profile.mobileNumber,
                        ),
                      ),
                    ],
                  ),
                ),
                const SectionLabel('Your places'),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final tiles = <Widget>[
                      ListTile(
                        leading: const AtlasIconTile(AppIcons.bookmark_border),
                        title: const Text('Saved places'),
                        subtitle: _count(savedCount),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => AtlasPage(
                              appBar: AtlasAppBar(
                                title: const Text('Saved places'),
                              ),
                              body: const TravelList(),
                            ),
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const AtlasIconTile(
                          AppIcons.check_circle_outline,
                        ),
                        title: const Text('Visited places'),
                        subtitle: _count(visitedCount),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (context) => AtlasPage(
                              appBar: AtlasAppBar(
                                title: const Text('Visited places'),
                              ),
                              body: const TravelList(visited: true),
                            ),
                          ),
                        ),
                      ),
                    ];
                    if (constraints.maxWidth < 320 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18) {
                      return Column(children: tiles);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final tile in tiles)
                          Expanded(child: Card(child: tile)),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        );
  }

  Widget _count(AsyncValue<Set<String>> data) => data.when(
    data: (ids) => Text('${ids.length} places'),
    loading: () => const Text('Loading…'),
    error: (error, stack) => const Text('Count unavailable'),
  );
}
