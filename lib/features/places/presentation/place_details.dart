import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/services/external_links.dart';
import '../domain/place_categories.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/storage_photo.dart';
import '../../../core/widgets/cloudinary_photo.dart';
import '../../saved/data/travel_repository.dart';
import '../domain/place.dart';
import '../../weather/presentation/weather_card.dart';

Widget placePhoto(Place place, {int index = 0}) => place.imageUrls.isNotEmpty
    ? CloudinaryPhoto(url: place.imageUrls[index], label: place.name)
    : place.imagePaths.isNotEmpty
    ? StoragePhoto(path: place.imagePaths[index], label: place.name)
    : place.assetPhotos.isNotEmpty
    ? Image.asset(
        place.assetPhotos[index],
        fit: BoxFit.cover,
        semanticLabel: 'Photo of ${place.name}',
        errorBuilder: (_, _, _) =>
            const Center(child: AppIcon(AppIcons.broken_image_outlined)),
      )
    : const AppIcon(AppIcons.landscape_outlined);

void openPlace(BuildContext context, Place place) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: false,
  clipBehavior: Clip.antiAlias,
  useSafeArea: true,
  builder: (context) => FractionallySizedBox(
    heightFactor: 0.85,
    child: ScaffoldMessenger(
      child: Scaffold(
        body: SafeArea(top: false, child: PlaceDetails(place: place)),
      ),
    ),
  ),
);

class PlaceDetails extends ConsumerStatefulWidget {
  const PlaceDetails({super.key, required this.place});
  final Place place;
  @override
  ConsumerState<PlaceDetails> createState() => _PlaceDetailsState();
}

class _PlaceDetailsState extends ConsumerState<PlaceDetails> {
  bool _busy = false;
  void _getDirections() {
    final router = GoRouter.of(context);
    final place = widget.place;
    if (ModalRoute.of(context) is ModalBottomSheetRoute) Navigator.pop(context);
    router.go(
      Uri(
        path: '/map',
        queryParameters: {if (place.id.isNotEmpty) 'place': place.id},
      ).toString(),
      extra: place,
    );
  }

  Future<void> _openLink(Uri uri) async {
    try {
      final opened = await ref.read(externalLinksProvider).open(uri);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open the link. Please check that a browser or maps app is available.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open this link. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _toggle(bool visited, bool enabled) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in from Profile to save your places.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(travelRepositoryProvider)
          .set(uid, widget.place.id, visited: visited, enabled: enabled);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final website = httpsWebsite(place.websiteUrl);
    final booking = httpsWebsite(place.bookingUrl);
    final canBook =
        website != null && booking != null && sameWebsite(website, booking);
    final saved =
        ref.watch(savedIdsProvider).asData?.value.contains(place.id) ?? false;
    final visited =
        ref.watch(visitedIdsProvider).asData?.value.contains(place.id) ?? false;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final category =
        placeCategories[normalizeCategory(place.category)] ?? place.category;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (place.photoCount > 0)
            AspectRatio(
              aspectRatio: 1.8,
              child: place.photoCount > 1
                  ? PageView.builder(
                      key: const Key('place_photo_gallery'),
                      itemCount: place.photoCount,
                      itemBuilder: (context, index) =>
                          placePhoto(place, index: index),
                    )
                  : placePhoto(place),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  category,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(place.name, style: theme.textTheme.displaySmall),
                if (place.location.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        AppIcon(
                          AppIcons.add_location_alt_outlined,
                          size: 18,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            place.location,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (place.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      place.description,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _getDirections,
                  icon: const AppIcon(AppIcons.directions_outlined),
                  label: const Text('Get directions'),
                ),
                if (website != null || place.id.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (place.id.isNotEmpty) ...[
                          FilledButton.tonalIcon(
                            onPressed: _busy
                                ? null
                                : () => _toggle(false, !saved),
                            icon: AppIcon(
                              saved
                                  ? AppIcons.bookmark
                                  : AppIcons.bookmark_border,
                            ),
                            label: Text(saved ? 'Saved' : 'Save place'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _toggle(true, !visited),
                            icon: const AppIcon(AppIcons.check_circle_outline),
                            label: Text(
                              visited ? 'Visited' : 'Mark as visited',
                            ),
                          ),
                        ],
                        if (website != null)
                          OutlinedButton.icon(
                            onPressed: () => _openLink(website),
                            icon: const AppIcon(AppIcons.language),
                            label: const Text('Official website'),
                          ),
                        if (canBook)
                          FilledButton.tonalIcon(
                            onPressed: () => _openLink(booking),
                            icon: const AppIcon(
                              AppIcons.calendar_month_outlined,
                            ),
                            label: const Text('Book'),
                          ),
                      ],
                    ),
                  ),
                if (canBook)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Reservations open on ${booking.host}.'),
                  ),
                if (place.latitude != null &&
                    place.longitude != null &&
                    place.latitude!.isFinite &&
                    place.longitude!.isFinite &&
                    place.latitude!.abs() <= 90 &&
                    place.longitude!.abs() <= 180) ...[
                  const SizedBox(height: 12),
                  WeatherCard(
                    latitude: place.latitude!,
                    longitude: place.longitude!,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
