import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;

import '../../plans/domain/travel_plan.dart';
import '../data/native_map_place.dart';

final googleMapsEnabledProvider = Provider(
  (ref) =>
      const bool.fromEnvironment('GOOGLE_MAPS_ENABLED') &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS),
);

class TravelMapPin {
  const TravelMapPin(this.id, this.stop, {this.onTap, this.start = false});
  final String id;
  final TripStop stop;
  final VoidCallback? onTap;
  final bool start;
}

class GoogleTravelMap extends StatefulWidget {
  const GoogleTravelMap({
    super.key,
    required this.pins,
    this.geometry = const [],
    this.focus,
    this.onLongPress,
    this.onController,
    this.fitAllPins = false,
    this.onTap,
    this.onPlaceTap,
  });
  final List<TravelMapPin> pins;
  final List<RoutePoint> geometry;
  final RoutePoint? focus;
  final ValueChanged<RoutePoint>? onLongPress;
  final ValueChanged<google.GoogleMapController>? onController;
  final bool fitAllPins;
  final ValueChanged<RoutePoint>? onTap;
  final ValueChanged<TripStop>? onPlaceTap;
  @override
  State<GoogleTravelMap> createState() => _GoogleTravelMapState();
}

class _GoogleTravelMapState extends State<GoogleTravelMap> {
  google.GoogleMapController? controller;
  NativeMapPlace? nativePlaces;

  @override
  void dispose() {
    nativePlaces?.dispose();
    super.dispose();
  }

  Offset? pointerPosition;
  int pointerVersion = 0;

  // The SDK supplies only a place ID for a POI tap. Resolve the touched screen
  // position through its map projection without requiring the Places API.
  Future<void> selectPointOfInterest() async {
    final map = controller;
    final position = pointerPosition;
    final version = pointerVersion;
    if (map == null || position == null || widget.onTap == null) return;
    final scale = defaultTargetPlatform == TargetPlatform.android
        ? MediaQuery.devicePixelRatioOf(context)
        : 1.0;
    try {
      final point = await map.getLatLng(
        google.ScreenCoordinate(
          x: (position.dx * scale).round(),
          y: (position.dy * scale).round(),
        ),
      );
      if (!mounted || version != pointerVersion) return;
      widget.onTap?.call(RoutePoint(point.latitude, point.longitude));
    } catch (_) {
      // Ignore a platform callback after the map has been disposed.
    }
  }

  @override
  void didUpdateWidget(covariant GoogleTravelMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focus != widget.focus ||
        oldWidget.geometry != widget.geometry) {
      unawaited(updateCamera());
    }
  }

  Future<void> updateCamera() async {
    final map = controller;
    if (map == null) return;
    try {
      final points = [
        ...widget.geometry,
        if (widget.fitAllPins ||
            (widget.geometry.isEmpty && widget.focus == null))
          for (final p in widget.pins)
            RoutePoint(p.stop.latitude!, p.stop.longitude!),
      ];
      if (points.isNotEmpty) {
        var south = points.first.latitude, north = south;
        var west = points.first.longitude, east = west;
        for (final point in points) {
          if (point.latitude < south) south = point.latitude;
          if (point.latitude > north) north = point.latitude;
          if (point.longitude < west) west = point.longitude;
          if (point.longitude > east) east = point.longitude;
        }
        if (south == north && west == east) {
          await map.animateCamera(
            google.CameraUpdate.newLatLngZoom(google.LatLng(south, west), 14),
          );
        } else {
          await map.animateCamera(
            google.CameraUpdate.newLatLngBounds(
              google.LatLngBounds(
                southwest: google.LatLng(south, west),
                northeast: google.LatLng(north, east),
              ),
              40,
            ),
          );
        }
      } else if (widget.focus != null) {
        await map.animateCamera(
          google.CameraUpdate.newLatLngZoom(
            google.LatLng(widget.focus!.latitude, widget.focus!.longitude),
            13,
          ),
        );
      }
    } catch (_) {
      // A disposed platform map must not surface a late camera callback.
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) {
      pointerPosition = event.localPosition;
      pointerVersion++;
    },
    child: google.GoogleMap(
      initialCameraPosition: const google.CameraPosition(
        target: google.LatLng(7.2, 80.7),
        zoom: 7,
      ),
      onMapCreated: (map) {
        controller = map;
        nativePlaces?.dispose();
        if (defaultTargetPlatform == TargetPlatform.android &&
            widget.onPlaceTap != null) {
          nativePlaces = NativeMapPlace(map.mapId, (place) {
            if (mounted) widget.onPlaceTap?.call(place);
          });
        }
        widget.onController?.call(map);
        unawaited(updateCamera());
      },
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: true,
      onTap: (p) {
        pointerVersion++;
        widget.onTap?.call(RoutePoint(p.latitude, p.longitude));
      },
      onPointOfInterestTap: widget.onTap == null
          ? null
          : (_) {
              // Android receives the native name/position through our scoped
              // channel. Keep coordinate fallback for other implementations.
              if (defaultTargetPlatform != TargetPlatform.android ||
                  widget.onPlaceTap == null) {
                unawaited(selectPointOfInterest());
              }
            },
      onLongPress: (p) =>
          widget.onLongPress?.call(RoutePoint(p.latitude, p.longitude)),
      markers: {
        for (final pin in widget.pins)
          google.Marker(
            markerId: google.MarkerId(pin.id),
            position: google.LatLng(pin.stop.latitude!, pin.stop.longitude!),
            infoWindow: google.InfoWindow(
              title: pin.stop.name,
              snippet: pin.stop.address,
            ),
            icon: google.BitmapDescriptor.defaultMarkerWithHue(
              pin.start
                  ? google.BitmapDescriptor.hueAzure
                  : google.BitmapDescriptor.hueRed,
            ),
            onTap: pin.onTap,
          ),
      },
      polylines: {
        if (widget.geometry.length >= 2)
          google.Polyline(
            polylineId: const google.PolylineId('driving-route'),
            color: Theme.of(context).colorScheme.primary,
            width: 5,
            points: widget.geometry
                .map((p) => google.LatLng(p.latitude, p.longitude))
                .toList(),
          ),
      },
    ),
  );
}
