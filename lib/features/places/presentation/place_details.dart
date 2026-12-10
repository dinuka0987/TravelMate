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
      )
    : const AppIcon(AppIcons.landscape_outlined);

void openPlace(BuildContext context, Place place) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: false,
  clipBehavior: Clip.antiAlias,
  useSafeArea: true,
  builder: (context) => FractionallySizedBox(
    heightFactor: 0.85,
    child: PlaceDetails(place: place),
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
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: place.photoCount > 1
                ? PageView.builder(
                    key: const Key('place_photo_gallery'),
                    scrollDirection: Axis.horizontal,
                    itemCount: place.photoCount,
                    itemBuilder: (context, index) =>
                        placePhoto(place, index: index),
                  )
                : placePhoto(place),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(place.location),
                const SizedBox(height: 8),
                Text(
                  placeCategories[normalizeCategory(place.category)] ??
                      place.category,
                ),
                const SizedBox(height: 16),
                Text(
                  place.description,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    FilledButton.icon(
                      onPressed: _getDirections,
                      icon: const AppIcon(AppIcons.directions_outlined),
                      label: const Text('Get directions'),
                    ),
                    if (website != null)
                      OutlinedButton.icon(
                        onPressed: () => _openLink(website),
                        icon: const AppIcon(AppIcons.language),
                        label: const Text('Official website'),
                      ),
                    if (canBook)
                      FilledButton.icon(
                        onPressed: () => _openLink(booking),
                        icon: const AppIcon(AppIcons.calendar_month_outlined),
                        label: const Text('Book'),
                      ),
                  ],
                ),
                if (canBook)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Reservations open on ${booking.host}.'),
                  ),
                if (place.id.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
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
                          icon: AppIcon(
                            visited
                                ? AppIcons.check_circle
                                : AppIcons.check_circle_outline,
                          ),
                          label: Text(visited ? 'Visited' : 'Mark as visited'),
                        ),
                      ],
                    ),
                  ),
                if (place.latitude != null &&
                    place.longitude != null &&
                    place.latitude!.isFinite &&
                    place.longitude!.isFinite &&
                    place.latitude!.abs() <= 90 &&
                    place.longitude!.abs() <= 180)
                  WeatherCard(
                    latitude: place.latitude!,
                    longitude: place.longitude!,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
