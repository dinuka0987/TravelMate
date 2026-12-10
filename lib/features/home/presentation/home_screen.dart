import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    return ListView(
      key: const Key('home_scroll'),
      padding: const EdgeInsets.symmetric(vertical: 20),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Semantics(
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
                        width: 64,
                        height: 64,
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
                                errorBuilder: (context, error, stack) =>
                                    fallback,
                              )
                            : fallback,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      uid == null ? 'Welcome' : 'Welcome back',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    if (profile?.email.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        profile!.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            key: const Key('home_place_search'),
            controller: _search,
            textInputAction: TextInputAction.search,
            onChanged: _searchChanged,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            decoration: InputDecoration(
              labelText: 'Search all places',
              hintText: 'Name, area, or category',
              prefixIcon: const AppIcon(AppIcons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
              ),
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
          ),
        ),
        const SizedBox(height: 20),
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
                    onSelected: (_) => setState(() => _category = entry.key),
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
              child: Text('Browsing sample places'),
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
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.bold),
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
      final width = math.min(340.0, constraints.maxWidth * 0.82);
      final textScale = MediaQuery.textScalerOf(context).scale(1);
      return SizedBox(
        height: width * 9 / 16 + 140 * math.max(1.0, textScale),
        child: ListView.separated(
          key: carouselKey,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: places.length,
          separatorBuilder: (context, index) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            final place = places[index];
            return SizedBox(
              width: width,
              child: Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => openPlace(context, place),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: placePhoto(place),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              placeCategories[normalizeCategory(
                                place.category,
                              )]!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              place.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              place.location,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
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
