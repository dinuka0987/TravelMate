import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../places/data/places_repository.dart';
import '../../places/presentation/destination_row.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(placesProvider);
    final theme = Theme.of(context);
    final title = theme.textTheme.displaySmall?.copyWith(color: Colors.white);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: AtlasPanel(
            radius: 30,
            padding: const EdgeInsets.fromLTRB(17, 16, 17, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text('Find your next stop', style: title),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Search places, areas, or categories',
                    prefixIcon: const AppIcon(AppIcons.search),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => setState(() {
                              _controller.clear();
                              _query = '';
                            }),
                            icon: const AppIcon(AppIcons.close),
                          ),
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: result.when(
            loading: () => const Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: LinearProgressIndicator(
                  semanticsLabel: 'Loading places',
                ),
              ),
            ),
            error: (error, stack) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DestinationStatus(
                  icon: AppIcons.info_outline,
                  title: 'Could not load places',
                  description: 'Check your connection and try again.',
                  action: TextButton(
                    onPressed: () => ref.invalidate(placesProvider),
                    child: const Text('Could not load places. Retry'),
                  ),
                ),
              ],
            ),
            data: (places) {
              final filtered = places.where((place) {
                return '${place.name} ${place.location} ${place.category}'
                    .toLowerCase()
                    .contains(_query);
              }).toList();
              return ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: filtered.isEmpty
                    ? const [
                        DestinationStatus(
                          icon: AppIcons.search,
                          title:
                              'No matching places. Try another name or area.',
                          description: 'You can also search by a category, like beaches or parks.',
                        ),
                      ]
                    : [
                        SectionLabel(
                          _query.isEmpty
                              ? 'All destinations'
                              : '${filtered.length} ${filtered.length == 1 ? 'result' : 'results'}',
                        ),
                        for (final place in filtered)
                          DestinationRow(place: place),
                      ],
              );
            },
          ),
        ),
      ],
    );
  }
}
