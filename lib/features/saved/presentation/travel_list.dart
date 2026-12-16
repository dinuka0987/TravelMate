import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/account_gate.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../places/presentation/destination_row.dart';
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
    final theme = Theme.of(context);
    final icon = visited
        ? AppIcons.check_circle_outline
        : AppIcons.bookmark_border;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        AtlasPanel(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MY COLLECTION',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.citron,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Semantics(
                header: true,
                child: Text(
                  visited ? 'Visited places' : 'Saved places',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...data.when(
          loading: () => const <Widget>[
            LinearProgressIndicator(semanticsLabel: 'Loading places'),
          ],
          error: (error, stack) => <Widget>[
            DestinationStatus(
              icon: AppIcons.info_outline,
              title: 'Could not load places',
              description: friendlyError(error),
              action: TextButton(
                onPressed: () => ref.invalidate(provider),
                child: const Text('Retry'),
              ),
            ),
          ],
          data: (places) => places.isEmpty
              ? <Widget>[
                  DestinationStatus(
                    icon: icon,
                    title: visited
                        ? 'No visited places yet.'
                        : 'No saved places yet.',
                    description: visited
                        ? 'Mark a place as visited to keep a record of your travels.'
                        : 'Save a destination from its details to keep it handy.',
                  ),
                ]
              : <Widget>[
                  SectionLabel(
                    '${places.length} ${places.length == 1 ? 'place' : 'places'}',
                  ),
                  for (final place in places)
                    DestinationRow(
                      cardKey: ValueKey('travel_place_${place.id}'),
                      place: place,
                    ),
                ],
        ),
      ],
    );
  }
}
