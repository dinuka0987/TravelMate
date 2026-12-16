import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';

import '../../places/data/places_repository.dart';
import '../../places/presentation/place_details.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  String _query = '';
  @override
  Widget build(BuildContext context) {
    final result = ref.watch(placesProvider);
    return Column(
      children: [
        AtlasPanel(
          radius: 0,
          padding: const EdgeInsets.all(16),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search places, areas, or categories',
              prefixIcon: AppIcon(AppIcons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: result.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => Center(
              child: TextButton(
                onPressed: () => ref.invalidate(placesProvider),
                child: const Text('Could not load places. Retry'),
              ),
            ),
            data: (places) {
              final filtered = places
                  .where(
                    (place) =>
                        '${place.name} ${place.location} ${place.category}'
                            .toLowerCase()
                            .contains(_query),
                  )
                  .toList();
              if (filtered.isEmpty) {
                return const Center(
                  child: Text('No matching places. Try another name or area.'),
                );
              }
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final place in filtered)
                    Card(
                      child: ListTile(
                        leading: SizedBox(
                          width: 72,
                          height: 56,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: placePhoto(place),
                          ),
                        ),
                        title: Text(place.name),
                        subtitle: Text(place.location),
                        onTap: () => openPlace(context, place),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
