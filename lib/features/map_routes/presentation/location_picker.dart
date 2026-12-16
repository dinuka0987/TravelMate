import 'package:flutter/material.dart';

import 'map_surfaces.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/atlas_surfaces.dart';
import '../../places/data/places_repository.dart';
import '../../places/domain/place.dart';
import '../../plans/data/trip_services.dart';
import '../../plans/domain/travel_plan.dart';

class MapSpot {
  const MapSpot(this.stop, {this.place});
  final TripStop stop;
  final Place? place;
  factory MapSpot.fromPlace(Place place) => MapSpot(
    TripStop(
      id: place.id,
      name: place.name,
      address: place.location,
      latitude: place.latitude,
      longitude: place.longitude,
      placeId: place.id,
    ),
    place: place,
  );
}

Future<MapSpot?> pickMapLocation(BuildContext context, String title) =>
    showModalBottomSheet<MapSpot>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .85,
        child: _LocationPicker(title),
      ),
    );

class _LocationPicker extends ConsumerStatefulWidget {
  const _LocationPicker(this.title);
  final String title;
  @override
  ConsumerState<_LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<_LocationPicker> {
  final query = TextEditingController();
  List<LocationResult> results = [];
  bool searching = false;
  String? error;
  int request = 0;
  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final version = ++request;
    FocusScope.of(context).unfocus();
    setState(() {
      searching = true;
      error = null;
      results = [];
    });
    try {
      final found = await ref
          .read(tripServicesProvider)
          .findLocations(query.text);
      if (mounted && version == request) {
        setState(() {
          results = found;
          error = found.isEmpty ? 'No map locations found.' : null;
        });
      }
    } catch (e) {
      if (mounted && version == request) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && version == request) setState(() => searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = ref.watch(searchablePlacesProvider);
    final key = query.text.trim().toLowerCase();
    final places = (catalogue.asData?.value ?? <Place>[])
        .where(
          (p) =>
              MapSpot.fromPlace(p).stop.hasCoordinates &&
              '${p.name} ${p.location} ${p.category}'.toLowerCase().contains(
                key,
              ),
        )
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const MapPinTile(AppIcons.add_location_alt_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const MapKicker('MAP LOCATION'),
                      Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) {
              if (!searching) search();
            },
            onChanged: (_) => setState(() {
              request++;
              results = [];
              error = null;
              searching = false;
            }),
            decoration: InputDecoration(
              labelText: 'Search places or addresses',
              suffixIcon: IconButton(
                tooltip: 'Search map',
                onPressed: searching ? null : search,
                icon: const AppIcon(AppIcons.search),
              ),
            ),
          ),
          if (searching) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(error!),
            ),
          Expanded(
            child: ListView(
              children: [
                if (catalogue.isLoading) const LinearProgressIndicator(),
                if (catalogue.hasError)
                  TextButton(
                    onPressed: () => ref.invalidate(searchablePlacesProvider),
                    child: const Text('Retry TravelMate places'),
                  ),
                if (places.isNotEmpty) const SectionLabel('TravelMate places'),
                for (final place in places)
                  ListTile(
                    leading: const AppIcon(AppIcons.add_location_alt_outlined),
                    title: Text(place.name),
                    subtitle: Text(place.location),
                    onTap: () =>
                        Navigator.pop(context, MapSpot.fromPlace(place)),
                  ),
                if (results.isNotEmpty) const SectionLabel('Map results'),
                for (final result in results)
                  ListTile(
                    leading: const AppIcon(AppIcons.map_outlined),
                    title: Text(result.name),
                    subtitle: Text(result.address),
                    onTap: () => Navigator.pop(
                      context,
                      MapSpot(
                        TripStop(
                          id: 'search-result',
                          name: result.name,
                          address: result.address,
                          latitude: result.latitude,
                          longitude: result.longitude,
                        ),
                      ),
                    ),
                  ),
                if (!searching &&
                    key.isNotEmpty &&
                    places.isEmpty &&
                    results.isEmpty &&
                    error == null)
                  const ListTile(title: Text('No matching TravelMate places')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
