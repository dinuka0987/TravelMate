import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/account_gate.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../places/domain/place.dart';
import '../../places/presentation/place_details.dart';
import '../data/travel_repository.dart';

class TravelList extends ConsumerWidget {
  const TravelList({super.key, this.visited = false});
  final bool visited;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      AccountGate(child: _TravelContent(visited: visited));
}

class _TravelContent extends ConsumerWidget {
  const _TravelContent({required this.visited});
  final bool visited;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = visited ? visitedPlacesProvider : savedPlacesProvider;
    final data = ref.watch(provider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(friendlyError(error)),
            TextButton(
              onPressed: () => ref.invalidate(provider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (places) => places.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  visited ? 'No visited places yet.' : 'No saved places yet.',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionLabel(
                  '${places.length} ${places.length == 1 ? 'place' : 'places'}',
                ),
                const SizedBox(height: 16),
                for (final Place place in places)
                  Card(
                    key: ValueKey('travel_place_${place.id}'),
                    margin: const EdgeInsets.symmetric(vertical: 5),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => openPlace(context, place),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 88),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(width: 100, child: placePhoto(place)),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        place.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(place.location),
                                      Text(
                                        place.category,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
