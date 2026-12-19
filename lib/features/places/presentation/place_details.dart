import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/constants/bundled_photos.dart';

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
        semanticLabel:
            bundledPhotoNames[place.assetPhotos[index]] ??
            'Photo of ${place.name}',
        errorBuilder: (_, _, _) =>
            const Center(child: AppIcon(AppIcons.broken_image_outlined)),
      )
    : const AppIcon(AppIcons.landscape_outlined);

void openPlace(BuildContext context, Place place) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: false,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
  ),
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
    final showCollection = place.id.isNotEmpty;
    final hasWeather =
        place.latitude != null &&
        place.longitude != null &&
        place.latitude!.isFinite &&
        place.longitude!.isFinite &&
        place.latitude!.abs() <= 90 &&
        place.longitude!.abs() <= 180;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DestinationHero(
            key: ObjectKey(place),
            place: place,
            category: category,
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (place.description.isNotEmpty) ...[
                      Text(
                        place.description,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.citron,
                        foregroundColor: AppColors.lagoonInk,
                        minimumSize: const Size(0, 52),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _getDirections,
                      icon: const AppIcon(AppIcons.directions_outlined),
                      label: const Text('Get directions'),
                    ),
                    if (showCollection) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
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
                            icon: AppIcon(
                              visited
                                  ? AppIcons.check_circle
                                  : AppIcons.check_circle_outline,
                            ),
                            label: Text(
                              visited ? 'Visited' : 'Mark as visited',
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (website != null) ...[
                      const SizedBox(height: 14),
                      _DestinationLinks(
                        website: website,
                        booking: canBook ? booking : null,
                        onOpen: _openLink,
                      ),
                    ],
                    if (hasWeather) ...[
                      const SizedBox(height: 14),
                      WeatherCard(
                        latitude: place.latitude!,
                        longitude: place.longitude!,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DestinationHero extends StatefulWidget {
  const _DestinationHero({
    super.key,
    required this.place,
    required this.category,
  });
  final Place place;
  final String category;

  @override
  State<_DestinationHero> createState() => _DestinationHeroState();
}

class _DestinationHeroState extends State<_DestinationHero> {
  final _photos = PageController();
  int _index = 0;

  @override
  void dispose() {
    _photos.dispose();
    super.dispose();
  }

  void _showPhoto(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _photos.jumpToPage(index);
    } else {
      _photos.animateToPage(
        index,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final category = widget.category;
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context);
    final hasPhoto = place.photoCount > 0;
    final foreground = Colors.white;
    final heading = theme.textTheme.displaySmall?.copyWith(
      color: foreground,
      fontFamily: 'Instrument Serif',
      height: 1.03,
    );
    return ColoredBox(
      color: AppColors.evergreen,
      child: Stack(
        children: [
          if (hasPhoto)
            Positioned.fill(
              child: place.photoCount > 1
                  ? PageView.builder(
                      key: const Key('place_photo_gallery'),
                      controller: _photos,
                      onPageChanged: (value) => setState(() => _index = value),
                      itemCount: place.photoCount,
                      itemBuilder: (context, index) =>
                          placePhoto(place, index: index),
                    )
                  : placePhoto(place),
            ),
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x1109232c),
                      Color(0xbb09232c),
                      Color(0xf209232c),
                    ],
                    stops: [0.12, 0.68, 1],
                  ),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: hasPhoto
                    ? (MediaQuery.sizeOf(context).width * .65)
                          .clamp(214, 340)
                          .toDouble()
                    : 130,
              ),
              child: Align(
                alignment: Alignment.bottomLeft,
                heightFactor: 1,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(24, hasPhoto ? 70 : 20, 24, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xe609232c),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: const Color(0x44ffffff)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 5,
                            horizontal: 10,
                          ),
                          child: Text(
                            category,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: AppColors.citron,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .4,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Semantics(
                        header: true,
                        child: Text(place.name, style: heading),
                      ),
                      if (place.location.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            AppIcon(
                              AppIcons.add_location_alt_outlined,
                              size: scale.scale(16).clamp(16, 24).toDouble(),
                              color: foreground,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                place.location,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: foreground,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (place.photoCount > 1)
            PositionedDirectional(
              top: 12,
              end: 14,
              child: Material(
                color: const Color(0xe609232c),
                borderRadius: BorderRadius.circular(28),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      color: Colors.white,
                      disabledColor: Colors.white38,
                      tooltip: 'Previous photo',
                      onPressed: _index == 0
                          ? null
                          : () => _showPhoto(_index - 1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Semantics(
                      liveRegion: true,
                      label: 'Photo ${_index + 1} of ${place.photoCount}',
                      excludeSemantics: true,
                      child: Text(
                        '${_index + 1}/${place.photoCount}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    IconButton(
                      color: Colors.white,
                      disabledColor: Colors.white38,
                      tooltip: 'Next photo',
                      onPressed: _index == place.photoCount - 1
                          ? null
                          : () => _showPhoto(_index + 1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DestinationLinks extends StatelessWidget {
  const _DestinationLinks({
    required this.website,
    required this.booking,
    required this.onOpen,
  });
  final Uri website;
  final Uri? booking;
  final ValueChanged<Uri> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final booking = this.booking;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Plan your visit',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (booking != null)
              Text(
                'Reservations open on ${booking.host}.',
                style: theme.textTheme.bodySmall,
              ),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                TextButton.icon(
                  onPressed: () => onOpen(website),
                  icon: const AppIcon(AppIcons.language),
                  label: const Text('Official website'),
                ),
                if (booking != null)
                  TextButton.icon(
                    onPressed: () => onOpen(booking),
                    icon: const AppIcon(AppIcons.calendar_month_outlined),
                    label: const Text('Book'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
