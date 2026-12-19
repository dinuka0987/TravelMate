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

enum _DestinationAction { add, origin, route, navigate, details }

class _MapScreenState extends ConsumerState<MapScreen> {
  final controller = MapController();
  final searchQuery = TextEditingController();
  List<LocationResult> searchResults = [];
  bool searchOpen = false, searching = false;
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

  String? get routeSummary {
    final estimate = route;
    if (estimate == null) return null;
    return '${tripDuration(estimate.seconds)} · '
        '${(estimate.meters / 1000).toStringAsFixed(1)} km';
  }

  Future<void> showDestinationActions(MapSpot spot) async {
    FocusScope.of(context).unfocus();
    final action = await showModalBottomSheet<_DestinationAction>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .66,
        maxWidth: 560,
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const ValueKey('map_destination_actions'),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const MapPinTile(AppIcons.add_location_alt_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const MapKicker('DESTINATION ACTIONS'),
                          Semantics(
                            header: true,
                            child: Text(
                              spot.stop.name,
                              style: Theme.of(sheetContext)
                                  .textTheme
                                  .titleLarge,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close destination actions',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const AppIcon(AppIcons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton.icon(
                      onPressed: savingStop
                          ? null
                          : () => Navigator.pop(
                              sheetContext,
                              _DestinationAction.add,
                            ),
                      icon: const AppIcon(AppIcons.add_location_alt_outlined),
                      label: Text(
                        widget.editStop ? 'Save location' : 'Add to plan',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        _DestinationAction.navigate,
                      ),
                      icon: const AppIcon(AppIcons.directions_outlined),
                      label: const Text('Navigate'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        _DestinationAction.details,
                      ),
                      child: Text(
                        spot.place == null
                            ? 'View in Google Maps'
                            : 'Place details',
                      ),
                    ),
                  ],
                ),
                const Divider(),
                TextButton.icon(
                  onPressed: () =>
                      Navigator.pop(sheetContext, _DestinationAction.origin),
                  icon: const AppIcon(AppIcons.route_outlined),
                  label: Text(
                    origin == null
                        ? 'Choose starting point'
                        : 'From: ${origin!.name}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: origin == null || routing || locating
                      ? null
                      : () => Navigator.pop(
                          sheetContext,
                          _DestinationAction.route,
                        ),
                  icon: const AppIcon(AppIcons.route_outlined),
                  label: const Text('Show route'),
                ),
                const SizedBox(height: 8),
                if (routeSummary case final summary?) ...[
                  Text(summary),
                  const Text('Driving estimate · excludes live traffic'),
                ],
                if (spot.stop.address.isNotEmpty) Text(spot.stop.address),
                if (spot.place case final place?) Text(place.category),
                WeatherCard(
                  latitude: spot.stop.latitude!,
                  longitude: spot.stop.longitude!,
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || action == null || !identical(destination, spot)) return;
    switch (action) {
      case _DestinationAction.add:
        if (widget.editStop) {
          await saveStopLocation();
        } else {
          await addToPlan();
        }
      case _DestinationAction.origin:
        await choose(startingPoint: true);
      case _DestinationAction.route:
        await calculate();
      case _DestinationAction.navigate:
        await openLink(stopDirections(spot.stop, origin: origin));
      case _DestinationAction.details:
        final place = spot.place;
        if (place != null) {
          openPlace(context, place);
        } else {
          await openLink(
            Uri.https('www.google.com', '/maps/search/', {
              'api': '1',
              'query': spot.stop.mapLocation,
            }),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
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
    final showDestination =
        selected != null &&
        !searchOpen &&
        MediaQuery.viewInsetsOf(context).bottom == 0;
    final summary = routeSummary;
    return AbsorbPointer(
      absorbing: savingStop,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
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
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                    ),
                    tooltip: widget.stopPlanId == null
                        ? 'Choose travel plan'
                        : 'Back to plan',
                    onPressed: widget.stopPlanId == null
                        ? () => chooseTravelPlan(context)
                        : () => context.go(
                            '/plans/${Uri.encodeComponent(widget.stopPlanId!)}',
                          ),
                    icon: AppIcon(
                      widget.stopPlanId == null
                          ? AppIcons.route_outlined
                          : AppIcons.arrow_back,
                    ),
                  ),
                ],
              ),
            ),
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
            if (showDestination) ...[
              const SizedBox(height: 6),
              Material(
                key: const ValueKey('map_destination_panel'),
                color: color.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: BorderSide(color: color.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: 'Destination actions',
                        child: InkWell(
                          onTap: () => showDestinationActions(selected),
                          child: Padding(
                            padding: const EdgeInsetsDirectional.fromSTEB(
                              10,
                              6,
                              2,
                              6,
                            ),
                            child: Row(
                              children: [
                                const MapPinTile(
                                  AppIcons.add_location_alt_outlined,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        selected.stop.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(
                                        summary ?? 'Destination actions',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              color: color.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const AppIcon(AppIcons.expand_less, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Clear destination',
                      onPressed: clearSearch,
                      icon: const AppIcon(AppIcons.close),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
