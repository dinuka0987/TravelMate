import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/services/external_links.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/app_icon.dart';
import '../../plans/data/plans_repository.dart';
import '../../plans/domain/travel_plan.dart';
import '../data/plan_route_provider.dart';
import 'google_travel_map.dart';
import 'map_screen.dart' show mapTilesEnabledProvider;
import 'plan_picker.dart';
import 'map_surfaces.dart';
import '../../packing/data/packing_sharing.dart';
import '../../../core/services/backend_providers.dart';

class PlanRouteScreen extends ConsumerWidget {
  const PlanRouteScreen({
    super.key,
    required this.id,
    this.ownerUid,
    this.backPath,
  });
  final String id;
  final String? ownerUid, backPath;
  Future<void> leave(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave shared plan?'),
        content: const Text(
          'Direct access will be removed. Access through shared packing lists is managed separately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(packingSharingProvider).send('remove', {
        'ownerUid': ownerUid,
        'planId': id,
        'friendUid': ref.read(currentUidProvider),
      }, plan: true);
      if (context.mounted) context.go('/plans');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(
        ownerUid == null
            ? planProvider(id)
            : sharedPlanProvider((ownerUid: ownerUid!, planId: id)),
      )
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ownerUid == null ? friendlyError(e) : 'Shared plan unavailable. Check your connection or ask the owner to restore access.',
              ),
              TextButton(
                onPressed: () => ownerUid == null
                    ? ref.invalidate(planProvider(id))
                    : ref.invalidate(
                        sharedPlanProvider((ownerUid: ownerUid!, planId: id)),
                      ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
        data: (plan) {
          if (plan == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('This travel plan is no longer available.'),
                  TextButton(
                    onPressed: () => context.go(backPath ?? '/map'),
                    child: const Text('Back to map'),
                  ),
                ],
              ),
            );
          }
          final state = ref.watch(
            ownerUid == null
                ? planRouteProvider(id)
                : sharedPlanRouteProvider((ownerUid: ownerUid!, planId: id)),
          );
          final estimate = state.asData?.value.routeKey == plan.routeKey
              ? state.asData?.value
              : null;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: 'Back to map',
                        onPressed: () => context.go(backPath ?? '/map'),
                        icon: const AppIcon(AppIcons.arrow_back),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const MapKicker('TRIP ROUTE'),
                              Text(
                                plan.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (ownerUid == null)
                        IconButton.filledTonal(
                          tooltip: 'Choose travel plan',
                          onPressed: () => chooseTravelPlan(context),
                          icon: const AppIcon(AppIcons.route_outlined),
                        ),
                    ],
                  ),
                ),
                if (state.isLoading) const LinearProgressIndicator(),
                if (state.hasError)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(child: Text(friendlyError(state.error!))),
                        TextButton(
                          onPressed: () => ownerUid == null
                              ? ref.invalidate(planRouteProvider(id))
                              : ref.invalidate(
                                  sharedPlanRouteProvider((
                                    ownerUid: ownerUid!,
                                    planId: id,
                                  )),
                                ),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: ColoredBox(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      child: _PlanRouteCanvas(plan: plan, estimate: estimate),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .29,
                  ),
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (ownerUid != null) ...[
                            const Text('Shared travel plan · View only'),
                            Text(
                              'Departure: ${MaterialLocalizations.of(context).formatFullDate(plan.departure)} ${TimeOfDay.fromDateTime(plan.departure).format(context)}',
                            ),
                            if (plan.notes.isNotEmpty) Text(plan.notes),
                          ],
                          if (estimate != null)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: mapLagoon,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const MapKicker(
                                      'ROUTE ESTIMATE',
                                      onDark: true,
                                    ),
                                    Text(
                                      '${tripDuration(estimate.seconds)} · ${(estimate.meters / 1000).toStringAsFixed(1)} km',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(color: Colors.white),
                                    ),
                                    const Text(
                                      'Driving estimate · excludes live traffic',
                                      style: TextStyle(color: Colors.white70),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const Padding(
                            padding: EdgeInsets.only(top: 10, bottom: 5),
                            child: MapKicker('YOUR STOPS'),
                          ),
                          if (plan.stops.isEmpty) const Text('No stops yet.'),
                          for (
                            var index = 0;
                            index < plan.stops.length;
                            index++
                          )
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MapStopNumber(index),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${index + 1}. ${plan.stops[index].name}${index == 0
                                              ? ' · Start'
                                              : index == plan.stops.length - 1
                                              ? ' · Destination'
                                              : ''}',
                                        ),
                                        if (ownerUid != null) ...[
                                          if (plan
                                              .stops[index]
                                              .address
                                              .isNotEmpty)
                                            Text(plan.stops[index].address),
                                          Text(
                                            'Visit: ${plan.stops[index].stayMinutes} min · ${plan.stops[index].visited ? 'Visited' : 'Not visited'}',
                                          ),
                                          if (plan
                                              .stops[index]
                                              .notes
                                              .isNotEmpty)
                                            Text(plan.stops[index].notes),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (ownerUid == null || backPath == '/plans')
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: SizedBox(
                      width: double.infinity,
                      child: ownerUid != null
                          ? OutlinedButton.icon(
                              onPressed: () => leave(context, ref),
                              icon: const AppIcon(AppIcons.logout),
                              label: const Text('Leave plan'),
                            )
                          : FilledButton.icon(
                              onPressed: () => context.go(
                                '/plans/${Uri.encodeComponent(id)}',
                              ),
                              icon: const AppIcon(AppIcons.edit_outlined),
                              label: const Text('Edit travel plan'),
                            ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
}

class _PlanRouteCanvas extends ConsumerStatefulWidget {
  const _PlanRouteCanvas({required this.plan, required this.estimate});
  final TravelPlan plan;
  final DrivingEstimate? estimate;
  @override
  ConsumerState<_PlanRouteCanvas> createState() => _PlanRouteCanvasState();
}

class _PlanRouteCanvasState extends ConsumerState<_PlanRouteCanvas> {
  final controller = MapController();
  bool ready = false;
  bool tileError = false;
  int tileVersion = 0;
  List<LatLng> get points => [
    for (final stop in widget.plan.stops)
      if (stop.hasCoordinates) LatLng(stop.latitude!, stop.longitude!),
    for (final p in widget.estimate?.geometry ?? <RoutePoint>[])
      LatLng(p.latitude, p.longitude),
  ];
  void fit() {
    if (!ready || !mounted) return;
    final routePoints = points;
    if (routePoints.isEmpty) return;
    controller.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(routePoints),
        padding: const EdgeInsets.all(36),
        maxZoom: 15,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant _PlanRouteCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan.routeKey != widget.plan.routeKey ||
        oldWidget.estimate != widget.estimate) {
      WidgetsBinding.instance.addPostFrameCallback((_) => fit());
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> credits() async {
    try {
      if (!await ref
          .read(externalLinksProvider)
          .open(Uri.parse('https://www.openstreetmap.org/copyright'))) {
        throw const FormatException('Could not open map credits.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stops = widget.plan.stops;
    final color = Theme.of(context).colorScheme;
    final google = ref.watch(googleMapsEnabledProvider);
    final line = widget.estimate?.geometry ?? <RoutePoint>[];
    return Stack(
      children: [
        if (google)
          GoogleTravelMap(
            fitAllPins: true,
            pins: [
              for (var i = 0; i < stops.length; i++)
                if (stops[i].hasCoordinates)
                  TravelMapPin(
                    'stop-$i',
                    stops[i],
                    selected: stops.length > 1 && i == stops.length - 1,
                  ),
            ],
            geometry: line.isNotEmpty ? line : const [],
          ),
        if (!google)
          FlutterMap(
            mapController: controller,
            options: MapOptions(
              initialCenter: const LatLng(7.2, 80.7),
              initialZoom: 7,
              maxZoom: 19,
              onMapReady: () {
                ready = true;
                fit();
              },
            ),
            children: [
              if (ref.watch(mapTilesEnabledProvider))
                TileLayer(
                  key: ValueKey(tileVersion),
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.travelmate',
                  maxNativeZoom: 19,
                  errorTileCallback: (_, _, _) {
                    if (!tileError) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) setState(() => tileError = true);
                      });
                    }
                  },
                ),
              if (line.length >= 2)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: line
                          .map((p) => LatLng(p.latitude, p.longitude))
                          .toList(),
                      color: AppColors.evergreen,
                      strokeWidth: 5,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (var i = 0; i < stops.length; i++)
                    if (stops[i].hasCoordinates)
                      Marker(
                        point: LatLng(stops[i].latitude!, stops[i].longitude!),
                        width: 44,
                        height: 44,
                        child: Tooltip(
                          message: '${i + 1}. ${stops[i].name}',
                          child: CircleAvatar(
                            backgroundColor:
                                stops.length > 1 && i == stops.length - 1
                                ? AppColors.terracotta
                                : AppColors.evergreen,
                            foregroundColor: AppColors.white,
                            child: Text('${i + 1}'),
                          ),
                        ),
                      ),
                ],
              ),
            ],
          ),
        if (!google)
          Positioned(
            bottom: 5,
            right: 6,
            child: Material(
              color: color.surfaceContainerLow.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: credits,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ),
          ),
        if (google && line.isNotEmpty)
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
        if (tileError && !google)
          Positioned(
            top: 8,
            left: 8,
            child: Card(
              child: TextButton(
                onPressed: () => setState(() {
                  tileError = false;
                  tileVersion++;
                }),
                child: const Text('Retry map tiles'),
              ),
            ),
          ),
      ],
    );
  }
}
