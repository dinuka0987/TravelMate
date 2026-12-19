import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_icon.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/widgets/storage_photo.dart';
import '../../places/data/places_repository.dart';
import '../../places/domain/place.dart';
import '../../places/domain/place_categories.dart';
import '../../places/presentation/place_details.dart';
import '../../profile/data/profile_repository.dart';
import '../../saved/data/travel_repository.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _category = 'All';
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _searchChanged(String value) => setState(() {
    final query = value.trim().toLowerCase();
    if (_query.isEmpty && query.isNotEmpty) _category = 'All';
    _query = query;
  });
  static const _icons = <String, AppIconData>{
    'Hotel': AppIcons.hotel_outlined,
    'Mountain': AppIcons.landscape_outlined,
    'River': AppIcons.waves,
    'Beach': AppIcons.beach_access_outlined,
    'Waterfall': AppIcons.water,
    'Nature': AppIcons.forest_outlined,
    'Historic': AppIcons.account_balance_outlined,
    'Temple': AppIcons.temple_buddhist_outlined,
    'Park': AppIcons.park_outlined,
    'Adventure': AppIcons.hiking,
    'City': AppIcons.location_city,
    'Food': AppIcons.restaurant,
    'Other': AppIcons.explore_outlined,
  };

  List<Place> _filter(List<Place> places) => _category == 'All'
      ? places
      : places
            .where((place) => normalizeCategory(place.category) == _category)
            .toList();

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    final profile = ref.watch(profileProvider).asData?.value;
    final name = profile?.name.trim().isNotEmpty == true
        ? profile!.name.trim()
        : uid == null
        ? 'Guest'
        : 'Traveler';
    final colors = Theme.of(context).colorScheme;
    final recommended = ref.watch(placesProvider);
    final favorites = uid == null ? null : ref.watch(savedPlacesProvider);
    final searchResults = _query.isEmpty
        ? null
        : ref.watch(searchablePlacesProvider);
    final fallback = Center(
      child: Text(
        name.characters.first.toUpperCase(),
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    );
    final searchField = TextField(
      key: const Key('home_place_search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: _searchChanged,
      onSubmitted: (_) => FocusScope.of(context).unfocus(),
      decoration: InputDecoration(
        hintText: 'Search all places',
        filled: true,
        fillColor: colors.surfaceContainerLow,
        prefixIcon: const AppIcon(AppIcons.search),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _search.clear();
                  _searchChanged('');
                  FocusScope.of(context).unfocus();
                },
                icon: const AppIcon(AppIcons.close),
              ),
      ),
    );
    final avatar = Semantics(
      button: true,
      label: 'View your profile',
      child: Tooltip(
        message: 'View profile',
        child: Material(
          color: colors.primaryContainer,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.go('/profile'),
            child: SizedBox(
              width: 48,
              height: 48,
              child: profile?.photoPath.isNotEmpty == true
                  ? StoragePhoto(
                      path: profile!.photoPath,
                      label: 'Your profile photo',
                    )
                  : profile?.googlePhotoUrl.isNotEmpty == true
                  ? Image.network(
                      profile!.googlePhotoUrl,
                      semanticLabel: 'Your profile photo',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stack) => fallback,
                    )
                  : fallback,
            ),
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          key: const Key('home_scroll'),
          padding: EdgeInsets.only(
            top: 8,
            bottom: 20 + MediaQuery.paddingOf(context).bottom,
          ),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            _DiscoveryHero(
              avatar: avatar,
              welcome: uid == null ? 'Welcome' : 'Welcome back',
              name: name,
              search: searchField,
              onMap: () => context.go('/map'),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: _category == 'All',
                      onSelected: (_) => setState(() => _category = 'All'),
                    ),
                  ),
                  for (final entry in placeCategories.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: AppIcon(_icons[entry.key], size: 18),
                        label: Text(entry.value),
                        selected: _category == entry.key,
                        onSelected: (_) =>
                            setState(() => _category = entry.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (searchResults != null) ...[
              const _SectionTitle('Search Results'),
              const SizedBox(height: 14),
              searchResults.when(
                loading: () => const _RowLoading(),
                error: (error, stack) => _RowMessage(
                  'Search could not load. Check your connection.',
                  action: 'Retry',
                  onAction: () => ref.invalidate(searchablePlacesProvider),
                ),
                data: (places) {
                  final matches = _filter(places).where((place) {
                    final text =
                        '${place.name} ${place.location} ${place.category} ${placeCategories[normalizeCategory(place.category)] ?? ''}'
                            .toLowerCase();
                    return _query.split(RegExp(r'\s+')).every(text.contains);
                  }).toList();
                  return matches.isEmpty
                      ? const _RowMessage('No matching places.')
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                              child: Text(
                                '${matches.length} ${matches.length == 1 ? 'place' : 'places'} found',
                              ),
                            ),
                            _PlaceRow(
                              places: matches,
                              carouselKey: const Key('search_carousel'),
                            ),
                          ],
                        );
                },
              ),
            ] else ...[
              const _SectionTitle('Recommended Places'),
              const SizedBox(height: 14),
              if (!ref.watch(backendReadyProvider))
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text('Browsing the offline Sri Lanka guide'),
                ),
              recommended.when(
                loading: () => const _RowLoading(),
                error: (error, stack) => _RowMessage(
                  'Places could not load. Check your connection.',
                  action: 'Retry',
                  onAction: () => ref.invalidate(placesProvider),
                ),
                data: (places) => _filter(places).isEmpty
                    ? _RowMessage(
                        _category == 'All'
                            ? 'No places yet.'
                            : 'No ${placeCategories[_category]!.toLowerCase()} available yet.',
                      )
                    : _PlaceRow(
                        places: _filter(places),
                        carouselKey: const Key('place_carousel'),
                      ),
              ),
              const SizedBox(height: 28),
              const _SectionTitle('Favorite Places'),
              const SizedBox(height: 14),
              if (uid == null)
                _RowMessage(
                  'Sign-in required.',
                  action: 'Go to Profile',
                  onAction: () => context.go('/profile'),
                )
              else
                favorites!.when(
                  loading: () => const _RowLoading(),
                  error: (error, stack) => _RowMessage(
                    'Your favorites could not load.',
                    action: 'Retry',
                    onAction: () => ref.invalidate(savedPlacesProvider),
                  ),
                  data: (places) => _filter(places).isEmpty
                      ? _RowMessage(
                          places.isEmpty
                              ? 'No favorite places yet.'
                              : 'No favorites in this category.',
                        )
                      : _PlaceRow(
                          places: _filter(places),
                          carouselKey: const Key('favorite_carousel'),
                        ),
                ),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}

/// A destination cover rather than a generic dashboard header.
class _DiscoveryHero extends StatelessWidget {
  const _DiscoveryHero({
    required this.avatar,
    required this.welcome,
    required this.name,
    required this.search,
    required this.onMap,
  });

  final Widget avatar, search;
  final String welcome, name;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: ColoredBox(
          color: AppColors.evergreen,
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/images/mirissa-coast.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -.22),
                  excludeFromSemantics: true,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xb009232c),
                        Color(0x2609232c),
                        Color(0xcb09232c),
                        AppColors.lagoonInk,
                      ],
                      stops: [0, .38, .78, 1],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        avatar,
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                welcome,
                                style: text.labelMedium?.copyWith(
                                  color: AppColors.white,
                                ),
                              ),
                              Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleMedium?.copyWith(
                                  color: AppColors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Open destination map',
                          onPressed: onMap,
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(48),
                            backgroundColor: const Color(0x9909232c),
                            foregroundColor: AppColors.white,
                          ),
                          icon: const AppIcon(AppIcons.map_outlined),
                        ),
                      ],
                    ),
                    const SizedBox(height: 50),
                    Text(
                      'SRI LANKA  /  FIELD GUIDE',
                      style: text.labelSmall?.copyWith(
                        color: AppColors.citron,
                        letterSpacing: 2,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Semantics(
                      header: true,
                      child: Text(
                        'Somewhere new.',
                        style: text.displaySmall?.copyWith(
                          color: AppColors.white,
                          fontSize: 52,
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'From the hill country to the Indian Ocean',
                      style: text.bodyMedium?.copyWith(color: AppColors.white),
                    ),
                    const SizedBox(height: 16),
                    search,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Semantics(
      header: true,
      child: Row(
        children: [
          Container(
            width: 6,
            height: 18,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.tertiary,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
    ),
  );
}

class _RowMessage extends StatelessWidget {
  const _RowMessage(this.message, {this.action, this.onAction});
  final String message;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class _RowLoading extends StatelessWidget {
  const _RowLoading();
  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 100,
    child: Center(child: CircularProgressIndicator()),
  );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.places, required this.carouselKey});
  final List<Place> places;
  final Key carouselKey;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(218.0, constraints.maxWidth * .43);
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      return SizedBox(
        height: width + 35 * math.max(1.0, scale),
        child: ListView.separated(
          key: carouselKey,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: places.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final place = places[index];
            final theme = Theme.of(context);
            final colors = theme.colorScheme;
            return SizedBox(
              width: width,
              child: Material(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => openPlace(context, place),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      placePhoto(place),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x0009232c),
                              Color(0x1409232c),
                              Color(0xf209232c),
                            ],
                            stops: [0, .28, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 12,
                        left: 12,
                        right: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              placeCategories[normalizeCategory(
                                    place.category,
                                  )] ??
                                  place.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.citron,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              place.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: AppColors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              place.location,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
