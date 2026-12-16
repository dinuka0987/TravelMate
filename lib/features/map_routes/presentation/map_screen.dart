import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/external_links.dart';
import '../../../core/services/backend_providers.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../places/data/places_repository.dart';
import '../../places/domain/place.dart';
import '../../places/presentation/place_details.dart';
import '../../plans/data/trip_services.dart';
import '../../plans/data/plans_repository.dart';
import '../../plans/domain/travel_plan.dart';
import '../data/device_location.dart';
import '../data/recent_searches.dart';
import 'location_picker.dart';
import 'google_travel_map.dart';
import 'plan_picker.dart';
import 'map_surfaces.dart';
import 'add_map_stop_screen.dart';
import '../../weather/presentation/weather_card.dart';

// Tests can render the real controls and map without making tile requests.
final mapTilesEnabledProvider = Provider((ref) => true);

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({
    super.key,
    this.initialPlace,
    this.placeId,
    this.targetPlanId,
    this.stopPlanId,
    this.stopId,
    this.editStop = false,
  });
  final Place? initialPlace;
  final String? placeId;
  final String? targetPlanId;
  final String? stopPlanId, stopId;
  final bool editStop;
  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final controller = MapController();
  final searchQuery = TextEditingController();
  List<LocationResult> searchResults = [];
  bool searchOpen = false, searching = false;
  bool destinationDetailsExpanded = false;
  String? searchError;
  int searchRequest = 0;
  Timer? searchDebounce, searchCooldown;
  bool searchInFlight = false, coolingDown = false, queuedSearch = false;
  String activeSearchQuery = '';
  int activeSearchVersion = 0;
  MapSpot? destination;
  TripStop? origin;
  DrivingEstimate? route;
  bool routing = false, locating = false, tileFailed = false;
  String? error;
  int revision = 0;
  int tileGeneration = 0;
  int locationRequest = 0;
  RoutePoint? googleFocus;
  int destinationRequest = 0;
  bool savingStop = false;
  @override
  void initState() {
    super.initState();
    if (widget.stopPlanId != null && widget.stopId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openRequestedStop());
    } else if (widget.initialPlace != null || widget.placeId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openRequestedPlace());
    }
  }

  @override
  void didUpdateWidget(covariant MapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stopPlanId != oldWidget.stopPlanId ||
        widget.stopId != oldWidget.stopId ||
        widget.editStop != oldWidget.editStop) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openRequestedStop());
    }
    if (widget.initialPlace != oldWidget.initialPlace ||
        widget.placeId != oldWidget.placeId) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openRequestedPlace());
    }
  }

  Future<void> openRequestedStop() async {
    if (!mounted) return;
    final request = ++destinationRequest;
    final planId = widget.stopPlanId, stopId = widget.stopId;
    if (planId == null || stopId == null) return;
    final version = revision, queryVersion = searchRequest;
    try {
      final plan = await ref.read(planProvider(planId).future);
      if (!mounted ||
          request != destinationRequest ||
          revision != version ||
          searchRequest != queryVersion) {
        return;
      }
      if (plan == null) {
        throw const FormatException('This travel plan is no longer available.');
      }
      final matches = plan.stops.where((s) => s.id == stopId);
      if (matches.isEmpty) {
        throw const FormatException(
          'This stop was removed. Return to the plan.',
        );
      }
      final stop = matches.first;
      if (stop.hasCoordinates) {
        select(MapSpot(stop));
      } else {
        final text = '${stop.name}, ${stop.address}';
        searchQuery.text = text.length > 160 ? text.substring(0, 160) : text;
        searchChanged(searchQuery.text);
      }
    } catch (e) {
      if (mounted &&
          request == destinationRequest &&
          revision == version &&
          searchRequest == queryVersion) {
        setState(() => error = friendlyError(e));
      }
    }
  }

  Future<void> saveStopLocation() async {
    final spot = destination,
        planId = widget.stopPlanId,
        stopId = widget.stopId;
    if (savingStop || spot == null || planId == null || stopId == null) return;
    final uid = ref.read(currentUidProvider);
    if (uid == null) {
      setState(() => error = 'Please sign in again.');
      return;
    }
    setState(() {
      savingStop = true;
      error = null;
    });
    try {
      await ref
          .read(plansRepositoryProvider)
          .replaceStopLocation(uid, planId, stopId, spot.stop);
      if (mounted) context.go('/plans/${Uri.encodeComponent(planId)}');
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => savingStop = false);
    }
  }

  Future<void> openRequestedPlace() async {
    if (!mounted) return;
    final request = ++destinationRequest;
    final selectionVersion = revision, queryVersion = searchRequest;
    var place = widget.initialPlace;
    final id = widget.placeId;
    if (place == null && (id == null || id.isEmpty)) return;
    try {
      if (place == null) {
        final catalogue = await ref.read(searchablePlacesProvider.future);
        for (final candidate in catalogue) {
          if (candidate.id == id) {
            place = candidate;
            break;
          }
        }
      }
      if (!mounted ||
          request != destinationRequest ||
          revision != selectionVersion ||
          searchRequest != queryVersion) {
        return;
      }
      if (place == null) {
        throw const FormatException('This place is no longer available.');
      }
      final spot = MapSpot.fromPlace(place);
      if (spot.stop.hasCoordinates) {
        select(spot);
      } else {
        final text = '${place.name}, ${place.location}';
        searchQuery.text = text.length > 160 ? text.substring(0, 160) : text;
        searchChanged(searchQuery.text);
      }
    } catch (e) {
      if (mounted &&
          request == destinationRequest &&
          revision == selectionVersion &&
          searchRequest == queryVersion) {
        setState(() => error = friendlyError(e));
      }
    }
  }

  @override
  void dispose() {
    searchDebounce?.cancel();
    searchCooldown?.cancel();
    searchQuery.dispose();
    controller.dispose();
    super.dispose();
  }

  LatLng point(TripStop stop) => LatLng(stop.latitude!, stop.longitude!);
  void moveMap(TripStop stop) {
    if (ref.read(googleMapsEnabledProvider)) {
      setState(() => googleFocus = RoutePoint(stop.latitude!, stop.longitude!));
    } else {
      controller.move(point(stop), 13);
    }
  }

  void select(MapSpot spot) {
    if (!spot.stop.hasCoordinates) return;
    searchDebounce?.cancel();
    queuedSearch = false;
    setState(() {
      revision++;
      destination = spot;
      destinationDetailsExpanded = false;
      route = null;
      routing = false;
      error = null;
      searchRequest++;
      searchOpen = false;
      searching = false;
      searchError = null;
      searchResults = [];
      searchQuery.text = spot.stop.name;
    });
    FocusScope.of(context).unfocus();
    moveMap(spot.stop);
    // History persistence must not prevent selecting a map location.
    unawaited(
      ref
          .read(recentSearchesProvider.notifier)
          .remember(spot.stop)
          .catchError((_) {}),
    );
  }

  void selectMapPoint(RoutePoint point) {
    if (!point.latitude.isFinite ||
        !point.longitude.isFinite ||
        point.latitude.abs() > 90 ||
        point.longitude.abs() > 180) {
      return;
    }
    // Reuse full catalogue details when a tap is close to a known place.
    Place? nearest;
    var nearestMeters = 75.0;
    for (final place
        in ref.read(searchablePlacesProvider).asData?.value ?? <Place>[]) {
      final stop = MapSpot.fromPlace(place).stop;
      if (!stop.hasCoordinates) continue;
      final meters = const Distance().as(
        LengthUnit.Meter,
        LatLng(point.latitude, point.longitude),
        LatLng(stop.latitude!, stop.longitude!),
      );
      if (meters < nearestMeters) {
        nearest = place;
        nearestMeters = meters;
      }
    }
    select(
      nearest != null
          ? MapSpot.fromPlace(nearest)
          : MapSpot(
              TripStop(
                id: 'map-pin',
                name: 'Dropped pin',
                address:
                    '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                latitude: point.latitude,
                longitude: point.longitude,
              ),
            ),
    );
  }

  Future<void> clearRecentSearches() async {
    try {
      await ref.read(recentSearchesProvider.notifier).clear();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not clear recent searches. Please retry.'),
          ),
        );
      }
    }
  }

  void searchChanged(String value) {
    searchDebounce?.cancel();
    queuedSearch = false;
    final query = value.trim();
    final canSuggest = query.length >= 3 && query.length <= 160;
    setState(() {
      searchRequest++;
      searchOpen = true;
      searching = canSuggest;
      searchResults = [];
      searchError = null;
    });
    if (canSuggest) {
      searchDebounce = Timer(
        const Duration(milliseconds: 650),
        () => searchLocations(automatic: true),
      );
    }
  }

  Future<void> searchLocations({bool automatic = false}) async {
    searchDebounce?.cancel();
    if (!automatic) FocusScope.of(context).unfocus();
    // Serialize lookups and leave room for the backend's provider cooldown.
    // While one lookup runs, retain only the latest requested text.
    if (searchInFlight || coolingDown) {
      if (searchInFlight &&
          searchRequest == activeSearchVersion &&
          searchQuery.text.trim().toLowerCase() == activeSearchQuery) {
        return;
      }
      queuedSearch = true;
      setState(() {
        searchOpen = true;
        searching = true;
      });
      return;
    }
    queuedSearch = false;
    searchInFlight = true;
    final version = ++searchRequest;
    activeSearchVersion = version;
    final query = searchQuery.text;
    activeSearchQuery = query.trim().toLowerCase();
    setState(() {
      searchOpen = true;
      searching = true;
      searchError = null;
      searchResults = [];
    });
    try {
      final results = await ref.read(tripServicesProvider).findLocations(query);
      if (mounted && version == searchRequest) {
        setState(() {
          searchResults = results;
          searchError = results.isEmpty ? 'No map locations found.' : null;
        });
      }
    } catch (e) {
      if (mounted && version == searchRequest) {
        setState(() => searchError = friendlyError(e));
      }
    } finally {
      searchInFlight = false;
      if (mounted) {
        coolingDown = true;
        searchCooldown?.cancel();
        searchCooldown = Timer(const Duration(milliseconds: 1200), () {
          coolingDown = false;
          if (mounted && queuedSearch && searchOpen) {
            searchLocations(automatic: true);
          }
        });
      }
      if (mounted && version == searchRequest) {
        setState(() => searching = false);
      }
    }
  }

  void clearSearch() {
    searchDebounce?.cancel();
    queuedSearch = false;
    FocusScope.of(context).unfocus();
    setState(() {
      searchRequest++;
      revision++;
      searchQuery.clear();
      searchResults = [];
      searchOpen = false;
      searching = false;
      searchError = null;
      destination = null;
      destinationDetailsExpanded = false;
      route = null;
      routing = false;
      error = null;
    });
  }

  void dismissSearch() {
    if (!searchOpen) return;
    searchDebounce?.cancel();
    queuedSearch = false;
    FocusScope.of(context).unfocus();
    setState(() {
      searchRequest++;
      searchOpen = false;
      searching = false;
    });
  }

  Future<void> choose({bool startingPoint = false}) async {
    final spot = await pickMapLocation(
      context,
      startingPoint ? 'Starting point' : 'Find a destination',
    );
    if (!mounted || spot == null) return;
    if (startingPoint) {
      setState(() {
        revision++;
        locationRequest++;
        locating = false;
        origin = spot.stop;
        route = null;
        routing = false;
        error = null;
      });
      moveMap(spot.stop);
    } else {
      select(spot);
    }
  }

  Future<void> locate() async {
    final version = ++locationRequest;
    revision++;
    setState(() {
      locating = true;
      routing = false;
      route = null;
      error = null;
    });
    try {
      final stop = await ref.read(deviceLocationProvider).current();
      if (!mounted || version != locationRequest) return;
      setState(() => origin = stop);
      moveMap(stop);
    } catch (e) {
      if (mounted && version == locationRequest) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && version == locationRequest) {
        setState(() => locating = false);
      }
    }
  }

  Future<void> calculate() async {
    if (origin == null || destination == null) return;
    final version = ++revision;
    final plan = TravelPlan(
      id: 'map-preview',
      title: '',
      departure: DateTime.now(),
      stops: [origin!, destination!.stop],
    );
    setState(() {
      routing = true;
      error = null;
      route = null;
    });
    try {
      final result = await ref.read(tripServicesProvider).estimate(plan);
      if (!mounted || version != revision) return;
      if (result.geometry.length < 2) {
        throw const FormatException(
          'The route map could not be loaded. Please retry.',
        );
      }
      setState(() => route = result);
      if (!ref.read(googleMapsEnabledProvider)) {
        controller.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds.fromPoints(
              result.geometry
                  .map((p) => LatLng(p.latitude, p.longitude))
                  .toList(),
            ),
            padding: const EdgeInsets.all(40),
            maxZoom: 16,
          ),
        );
      }
    } catch (e) {
      if (mounted && version == revision) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && version == revision) setState(() => routing = false);
    }
  }

  Future<void> openLink(Uri uri) async {
    try {
      if (!await ref.read(externalLinksProvider).open(uri)) {
        throw const FormatException(
          'Unable to open the map. Please try again.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    }
  }

  Future<void> addToPlan() async {
    final spot = destination;
    if (spot == null) return;
    final result = await Navigator.push<AddedMapStop>(
      context,
      MaterialPageRoute(
        builder: (_) => AddMapStopScreen(
          location: spot.stop,
          initialPlanId: widget.targetPlanId,
        ),
      ),
    );
    if (!mounted || result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Added to ${result.planTitle}'),
        persist: false,
        duration: const Duration(seconds: 3),
        action: SnackBarAction(
          label: 'View plan',
          onPressed: () =>
              context.go('/plans/${Uri.encodeComponent(result.planId)}'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _buildMapPage);

  Widget _buildMapPage(BuildContext context, BoxConstraints viewport) {
    final catalogue = ref.watch(searchablePlacesProvider);
    final places = catalogue.asData?.value ?? <Place>[];
    final color = Theme.of(context).colorScheme;
    final selected = destination;
    final google = ref.watch(googleMapsEnabledProvider);
    final query = searchQuery.text.trim().toLowerCase();
    final recents =
        ref.watch(recentSearchesProvider).asData?.value ?? <TripStop>[];
    final matchingRecents = recents
        .where((s) => '${s.name} ${s.address}'.toLowerCase().contains(query))
        .toList();
    final recentKeys = matchingRecents.map(recentLocationKey).toSet();
    final matchingPlaces = places
        .where(
          (p) =>
              query.isNotEmpty &&
              MapSpot.fromPlace(p).stop.hasCoordinates &&
              '${p.name} ${p.location} ${p.category}'.toLowerCase().contains(
                query,
              ),
        )
        .toList();
    final theme = Theme.of(context);
    final compact = viewport.maxHeight < 570;
    final showDestination =
        selected != null &&
        !searchOpen &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    // Bound the details against the space the shell actually gives the page,
    // not screen height (which includes system and navigation bars).
    final destinationHeight =
        viewport.maxHeight *
        (destinationDetailsExpanded ? .54 : (compact ? .32 : .28));
    return AbsorbPointer(
      absorbing: savingStop,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Semantics(
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const MapKicker('THE TRAVELMATE ATLAS'),
                        Text(
                          'Explore the map',
                          style: theme.textTheme.headlineMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 6, 2, 4),
              child: Row(
                children: [
                  Expanded(
                    child: SearchBar(
                      key: const Key('map_search'),
                      controller: searchQuery,
                      elevation: const WidgetStatePropertyAll(0),
                      constraints: const BoxConstraints(minHeight: 48),
                      backgroundColor: WidgetStatePropertyAll(
                        color.surfaceContainerLowest,
                      ),
                      side: WidgetStatePropertyAll(
                        BorderSide(color: color.outlineVariant),
                      ),
                      hintText: 'Search places or addresses',
                      leading: IconButton(
                        tooltip: 'Search map',
                        onPressed: searchInFlight ? null : searchLocations,
                        icon: const AppIcon(AppIcons.search),
                      ),
                      onTap: () => searchChanged(searchQuery.text),
                      onChanged: searchChanged,
                      onSubmitted: (_) => searchLocations(),
                      trailing: [
                        if (searchQuery.text.isNotEmpty)
                          IconButton(
                            tooltip: 'Clear search',
                            onPressed: clearSearch,
                            icon: const AppIcon(AppIcons.close),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: mapLagoon,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.square(48),
                    ),
                    tooltip: 'My location',
                    onPressed: locating ? null : locate,
                    icon: locating
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const AppIcon(AppIcons.radio_button_checked),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Flexible(
                  child: OutlinedButton.icon(
                    onPressed: widget.stopPlanId == null
                        ? () => chooseTravelPlan(context)
                        : () => context.go(
                            '/plans/${Uri.encodeComponent(widget.stopPlanId!)}',
                          ),
                    icon: const AppIcon(AppIcons.route_outlined, size: 18),
                    label: Text(
                      widget.stopPlanId == null
                          ? 'Choose travel plan'
                          : 'Back to plan',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (catalogue.isLoading || routing || savingStop)
              const LinearProgressIndicator(),
            if (catalogue.hasError)
              TextButton(
                onPressed: () => ref.invalidate(searchablePlacesProvider),
                child: const Text('Retry TravelMate places'),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: Text(error!, style: TextStyle(color: color.error)),
              ),
            Expanded(
              child: ClipRRect(
                key: const ValueKey('map_canvas'),
                borderRadius: BorderRadius.circular(26),
                child: ColoredBox(
                  color: color.surfaceContainerHigh,
                  child: LayoutBuilder(
                    builder: (context, constraints) => Stack(
                      children: [
                        if (google)
                          GoogleTravelMap(
                            onTap: selectMapPoint,
                            onPlaceTap: (stop) => select(MapSpot(stop)),
                            focus: googleFocus,
                            geometry: route?.geometry ?? const [],
                            pins: [
                              if (selected != null)
                                TravelMapPin(
                                  'destination',
                                  selected.stop,
                                  selected: true,
                                ),
                              if (origin != null)
                                TravelMapPin('origin', origin!),
                            ],
                            onLongPress: selectMapPoint,
                          ),
                        if (!google)
                          FlutterMap(
                            mapController: controller,
                            options: MapOptions(
                              initialCenter: const LatLng(7.2, 80.7),
                              initialZoom: 7,
                              minZoom: 2,
                              maxZoom: 19,
                              onTap: (_, p) => selectMapPoint(
                                RoutePoint(p.latitude, p.longitude),
                              ),
                              onLongPress: (_, p) => selectMapPoint(
                                RoutePoint(p.latitude, p.longitude),
                              ),
                            ),
                            children: [
                              if (ref.watch(mapTilesEnabledProvider))
                                TileLayer(
                                  key: ValueKey(tileGeneration),
                                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName:
                                      'com.example.travelmate',
                                  maxNativeZoom: 19,
                                  errorTileCallback: (_, _, _) {
                                    if (!tileFailed) {
                                      WidgetsBinding.instance
                                          .addPostFrameCallback((_) {
                                            if (mounted) {
                                              setState(() => tileFailed = true);
                                            }
                                          });
                                    }
                                  },
                                ),
                              if (route != null)
                                PolylineLayer(
                                  polylines: [
                                    Polyline(
                                      points: route!.geometry
                                          .map(
                                            (p) =>
                                                LatLng(p.latitude, p.longitude),
                                          )
                                          .toList(),
                                      color: AppColors.evergreen,
                                      strokeWidth: 5,
                                    ),
                                  ],
                                ),
                              MarkerLayer(
                                markers: [
                                  if (selected != null)
                                    Marker(
                                      point: point(selected.stop),
                                      width: 48,
                                      height: 48,
                                      child: AppIcon(
                                        AppIcons.add_location_alt_outlined,
                                        color: AppColors.terracotta,
                                        size: 38,
                                        semanticLabel: selected.stop.name,
                                      ),
                                    ),
                                  if (origin != null)
                                    Marker(
                                      point: point(origin!),
                                      width: 32,
                                      height: 32,
                                      child: AppIcon(
                                        AppIcons.radio_button_checked,
                                        color: AppColors.evergreen,
                                        semanticLabel:
                                            'Starting point: ${origin!.name}',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        if (!google)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: MapGlass(
                              radius: 25,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Zoom in',
                                    onPressed: () => controller.move(
                                      controller.camera.center,
                                      (controller.camera.zoom + 1).clamp(2, 19),
                                    ),
                                    icon: const AppIcon(AppIcons.add),
                                  ),
                                  SizedBox(
                                    width: 26,
                                    child: Divider(
                                      height: 1,
                                      color: color.outlineVariant,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Zoom out',
                                    onPressed: () => controller.move(
                                      controller.camera.center,
                                      (controller.camera.zoom - 1).clamp(2, 19),
                                    ),
                                    icon: const AppIcon(AppIcons.expand_more),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (tileFailed && !google)
                          Positioned(
                            top: 8,
                            left: 8,
                            right: 70,
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: TextButton(
                                  onPressed: () => setState(() {
                                    tileGeneration++;
                                    tileFailed = false;
                                  }),
                                  child: const Text(
                                    'Map tiles unavailable. Check connection.',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (google && route != null)
                          Positioned(
                            top: 4,
                            left: 4,
                            child: Material(
                              color: color.surfaceContainerLow,
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Text(
                                  'Route: OSRM / OpenStreetMap',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                          ),
                        if (!google)
                          Positioned(
                            bottom: 5,
                            right: 6,
                            child: Material(
                              color: color.surfaceContainerLow.withValues(
                                alpha: .94,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () => openLink(
                                  Uri.parse(
                                    'https://www.openstreetmap.org/copyright',
                                  ),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 4,
                                  ),
                                  child: Text(
                                    '© OpenStreetMap contributors',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (searchOpen &&
                            (query.isNotEmpty ||
                                matchingRecents.isNotEmpty ||
                                searching ||
                                searchError != null))
                          Positioned(
                            top: 8,
                            left: 12,
                            right: 12,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: (constraints.maxHeight - 16).clamp(
                                  0,
                                  MediaQuery.sizeOf(context).height * .35,
                                ),
                              ),
                              child: Material(
                                elevation: 6,
                                color: color.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(16),
                                clipBehavior: Clip.antiAlias,
                                child: ListView(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  children: [
                                    if (searching)
                                      const LinearProgressIndicator(),
                                    if (matchingRecents.isNotEmpty)
                                      ListTile(
                                        title: const Text('Recent searches'),
                                        trailing: TextButton(
                                          onPressed: clearRecentSearches,
                                          child: const Text('Clear history'),
                                        ),
                                      ),
                                    for (final stop in matchingRecents)
                                      ListTile(
                                        leading: const AppIcon(
                                          AppIcons.schedule,
                                        ),
                                        title: Text(stop.name),
                                        subtitle: Text(stop.address),
                                        onTap: () {
                                          Place? place;
                                          for (final candidate in places) {
                                            if (stop.placeId.isNotEmpty &&
                                                candidate.id == stop.placeId) {
                                              place = candidate;
                                              break;
                                            }
                                          }
                                          select(
                                            place == null
                                                ? MapSpot(stop)
                                                : MapSpot.fromPlace(place),
                                          );
                                        },
                                      ),
                                    if (searchError != null)
                                      ListTile(title: Text(searchError!)),
                                    for (final place in matchingPlaces)
                                      if (!recentKeys.contains(
                                        recentLocationKey(
                                          MapSpot.fromPlace(place).stop,
                                        ),
                                      ))
                                        ListTile(
                                          leading: const AppIcon(
                                            AppIcons.add_location_alt_outlined,
                                          ),
                                          title: Text(place.name),
                                          subtitle: Text(place.location),
                                          onTap: () =>
                                              select(MapSpot.fromPlace(place)),
                                        ),
                                    for (final result in searchResults)
                                      if (!recentKeys.contains(
                                        recentLocationKey(
                                          TripStop(
                                            id: '',
                                            name: result.name,
                                            latitude: result.latitude,
                                            longitude: result.longitude,
                                          ),
                                        ),
                                      ))
                                        ListTile(
                                          leading: const AppIcon(
                                            AppIcons.map_outlined,
                                          ),
                                          title: Text(result.name),
                                          subtitle: Text(result.address),
                                          onTap: () => select(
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
                                        query.isNotEmpty &&
                                        !catalogue.isLoading &&
                                        !catalogue.hasError &&
                                        searchError == null &&
                                        searchResults.isEmpty &&
                                        matchingRecents.isEmpty &&
                                        matchingPlaces.isEmpty)
                                      const ListTile(
                                        title: Text(
                                          'No matching TravelMate places',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (showDestination) const SizedBox(height: 6),
            if (showDestination)
              Material(
                key: const ValueKey('map_destination_panel'),
                color: color.surfaceContainerLow,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(24)),
                ),
                clipBehavior: Clip.antiAlias,
                elevation: 2,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: destinationHeight),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 12, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const MapPinTile(
                                AppIcons.add_location_alt_outlined,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const MapKicker('SELECTED DESTINATION'),
                                    Text(
                                      selected.stop.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleLarge,
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: destinationDetailsExpanded
                                    ? 'Show more map'
                                    : 'Expand destination details',
                                isSelected: destinationDetailsExpanded,
                                onPressed: () => setState(
                                  () => destinationDetailsExpanded =
                                      !destinationDetailsExpanded,
                                ),
                                icon: const AppIcon(AppIcons.expand_less),
                                selectedIcon: const AppIcon(
                                  AppIcons.expand_more,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Clear destination',
                                onPressed: clearSearch,
                                icon: const AppIcon(AppIcons.close),
                              ),
                            ],
                          ),
                          TextButton.icon(
                            onPressed: () => choose(startingPoint: true),
                            icon: const AppIcon(AppIcons.route_outlined),
                            label: Text(
                              origin == null
                                  ? 'Choose starting point'
                                  : 'From: ${origin!.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              FilledButton.icon(
                                onPressed: widget.editStop
                                    ? (savingStop ? null : saveStopLocation)
                                    : addToPlan,
                                icon: const AppIcon(
                                  AppIcons.add_location_alt_outlined,
                                ),
                                label: Text(
                                  widget.editStop
                                      ? 'Save location'
                                      : 'Add to plan',
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: origin == null || routing || locating
                                    ? null
                                    : calculate,
                                icon: const AppIcon(AppIcons.route_outlined),
                                label: const Text('Show route'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => openLink(
                                  stopDirections(selected.stop, origin: origin),
                                ),
                                icon: const AppIcon(
                                  AppIcons.directions_outlined,
                                ),
                                label: const Text('Navigate'),
                              ),
                              if (selected.place != null)
                                TextButton(
                                  onPressed: () =>
                                      openPlace(context, selected.place!),
                                  child: const Text('Place details'),
                                ),
                              if (selected.place == null)
                                TextButton(
                                  onPressed: () => openLink(
                                    Uri.https(
                                      'www.google.com',
                                      '/maps/search/',
                                      {
                                        'api': '1',
                                        'query': selected.stop.mapLocation,
                                      },
                                    ),
                                  ),
                                  child: const Text('View in Google Maps'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (route != null) ...[
                            Text(
                              '${tripDuration(route!.seconds)} · ${(route!.meters / 1000).toStringAsFixed(1)} km',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Text(
                              'Driving estimate · excludes live traffic',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                          if (selected.stop.address.isNotEmpty)
                            Text(
                              selected.stop.address,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          if (selected.place != null)
                            Text(selected.place!.category),
                          WeatherCard(
                            latitude: selected.stop.latitude!,
                            longitude: selected.stop.longitude!,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
