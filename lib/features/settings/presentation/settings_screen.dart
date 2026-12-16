import '../../../core/widgets/atlas_surfaces.dart';

import 'package:flutter/material.dart';

import '../../map_routes/data/recent_searches.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/services/external_links.dart';
import '../../../core/utils/friendly_error.dart';
import '../../auth/data/auth_repository.dart';
import '../../onboarding/presentation/app_guide_screen.dart';
import '../data/settings_repository.dart';
import '../data/theme_controller.dart';
import 'photo_credits_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _busy = false;
  Future<void> _mapLink(String url) async {
    try {
      if (!await ref.read(externalLinksProvider).open(Uri.parse(url)) &&
          mounted) {
        _message('Could not open this link.');
      }
    } catch (_) {
      if (mounted) _message('Could not open this link.');
    }
  }

  void _message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));

  Future<void> _appearance() async {
    final mode = ref.read(themeProvider);
    final selected = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Appearance'),
        children: [
          for (final option in ThemeMode.values)
            ListTile(
              title: Text(switch (option) {
                ThemeMode.system => 'Use device theme',
                ThemeMode.light => 'Light',
                ThemeMode.dark => 'Dark',
              }),
              selected: mode == option,
              leading: AppIcon(
                mode == option
                    ? AppIcons.radio_button_checked
                    : AppIcons.radio_button_off,
              ),
              onTap: () => Navigator.pop(dialogContext, option),
            ),
        ],
      ),
    );
    if (selected == null || !mounted) return;
    try {
      await ref.read(themeProvider.notifier).setMode(selected);
    } catch (_) {
      if (mounted) {
        _message('Theme changed, but could not be saved on this device.');
      }
    }
  }

  Future<void> _feedback() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) {
      _message('Sign in from Profile to send feedback.');
      return;
    }
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send feedback'),
        content: TextField(
          controller: controller,
          maxLength: 2000,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'What could we improve? Do not include passwords or sensitive information.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    // The dialog route may still be animating; dispose after its transition.
    Future<void>.delayed(const Duration(seconds: 1), controller.dispose);
    if (message == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(settingsRepositoryProvider).feedback(uid, message);
      if (mounted) _message('Thank you. Your feedback has been sent.');
    } catch (error) {
      if (mounted) _message(friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAccount() async {
    if (!ref.read(serverFeaturesReadyProvider)) {
      _message(
        'Account deletion requires the server setup to finish. Contact the app owner if you need your data removed now.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'Your profile, avatar, saved places, visited history, and feedback will be deleted. Published community places will remain without your ownership record. You will be asked to sign in again to confirm.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signIn(reauthenticate: true);
      await ref.read(recentSearchesProvider.notifier).clear();
      await ref.read(settingsRepositoryProvider).deleteAccount();
      await ref.read(authRepositoryProvider).signOut();
      if (mounted) {
        _message('Your account has been deleted.');
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) _message(friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    return PopScope(
      canPop: !_busy,
      child: AtlasPage(
        appBar: AtlasAppBar(title: const Text('Settings')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_busy) const LinearProgressIndicator(),
            AtlasPanel(
              radius: 26,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR TRAVELMATE',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: const Color(0xffe5fd62),
                      letterSpacing: 1.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Make it yours',
                    style: TextStyle(
                      fontFamily: 'Instrument Serif',
                      fontSize: 38,
                      height: 1,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Appearance, help, and account controls.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: const Color(0xffe5ece8)),
                  ),
                ],
              ),
            ),
            const SectionLabel('Preferences'),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.palette_outlined),
              title: const Text('Appearance'),
              onTap: _busy ? null : _appearance,
            ),
            const SectionLabel('Help and information'),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.help_outline),
              title: const Text('App guide'),
              onTap: _busy
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (context) => const AppGuideScreen(),
                      ),
                    ),
            ),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.feedback_outlined),
              title: const Text('Send feedback'),
              onTap: _busy ? null : _feedback,
            ),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.info_outline),
              title: const Text('About TravelMate'),
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'TravelMate',
                applicationVersion: '1.0.0',
                applicationIcon: const AppIcon(
                  AppIcons.travel_explore,
                  size: 48,
                ),
                children: const [
                  Text(
                    'Discover travel places, save favorites, and remember your adventures. Bundled photo attribution is available in Settings → Photo credits.',
                  ),
                ],
              ),
            ),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.photo_library_outlined),
              title: const Text('Photo credits'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const PhotoCreditsScreen(),
                ),
              ),
            ),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.map_outlined),
              title: const Text('Map credits'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Map credits'),
                  scrollable: true,
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '© OpenStreetMap contributors · OSRM / FOSSGIS',
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () =>
                            _mapLink('https://www.openstreetmap.org/copyright'),
                        child: const Text('OpenStreetMap credits'),
                      ),
                      TextButton(
                        onPressed: () =>
                            _mapLink('https://www.openstreetmap.org/fixthemap'),
                        child: const Text('Report a map issue'),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
            _SettingsRow(
              leading: const AtlasIconTile(AppIcons.privacy_tip_outlined),
              title: const Text('Your data and privacy'),
              onTap: () => showDialog<void>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Your data'),
                  content: const SingleChildScrollView(
                    child: Text(
                      'Email and password or Google can be used to sign in. Passwords are managed by Firebase Authentication and are not stored in your profile. Your name, email, optional mobile number, saved places, visited history, travel plans, and packing lists (participant counts, items and notes) are stored privately in Firebase. Custom profile photos are protected Cloudinary images, loaded through our signed-in photo service. Uploading a profile photo sends the image to that service and Cloudinary. Google account photos are loaded from Google. Sharing a travel plan grants view-only access to selected verified TravelMate accounts. Direct plan shares and packing-list shares have separate access controls. Sharing a packing list grants selected verified TravelMate accounts permission to edit its packing data and view its linked travel plan. You can choose a phone number from your contacts or enter one. TravelMate uses the number you submit to find a verified account that has enabled mobile discovery. Saved contact names stay on your device. Trip owners see the TravelMate names of added friends. Friends see the name of the owner. Removing a friend revokes further server access. Location lookup sends your search text to Photon; driving estimates send stop coordinates to the OSRM/FOSSGIS routing service. These services do not receive your account identity, plan titles, notes, or visited markers. The map requests visible tiles from OpenStreetMap, which receives your IP address and viewed map area. My location requests a foreground device position only when tapped; calculating a route shares that position with the routing service. Map previews are not stored in your profile. Current weather requests send selected coordinates to Open-Meteo, which also receives your network IP address; no account identity or private plan notes are sent. Your last 10 selected map locations are remembered on this device separately for each account. You can remove them using Clear history in Map search. Opening navigation shares the selected coordinates with your Maps application. Place submissions and their photos are public after publishing, while contributor ownership stays private. Feedback is visible to app administrators. You can delete your account from Settings. A formal privacy policy and support contact must be supplied by the app owner before public release.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ),
            if (uid != null) ...[
              const SectionLabel('Account'),
              _SettingsRow(
                leading: const AtlasIconTile(AppIcons.logout),
                title: const Text('Sign out'),
                onTap: _busy
                    ? null
                    : () async {
                        try {
                          await ref.read(authRepositoryProvider).signOut();
                          if (context.mounted) Navigator.pop(context);
                        } catch (error) {
                          if (mounted) _message(friendlyError(error));
                        }
                      },
              ),
              _SettingsRow(
                leading: AppIcon(
                  AppIcons.delete_outline,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: const Text('Delete account'),
                onTap: _busy ? null : _deleteAccount,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.leading, required this.title, this.onTap});
  final Widget leading;
  final Widget title;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        leading: leading,
        title: title,
        trailing: onTap == null
            ? null
            : AppIcon(
                AppIcons.chevron_right,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        onTap: onTap,
      ),
      const Divider(height: 1, indent: 62, endIndent: 10),
    ],
  );
}
