import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;

import '../../../core/theme/app_colors.dart';
import '../../plans/domain/travel_plan.dart';
import '../data/native_map_place.dart';

final googleMapsEnabledProvider = Provider(
  (ref) =>
      const bool.fromEnvironment('GOOGLE_MAPS_ENABLED') &&
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS),
);

// Google Maps' hue-only default markers cannot reproduce exact brand colors.
final _pinIcons = Future.wait([
  _paintPin(AppColors.evergreen),
  _paintPin(AppColors.terracotta),
]);

Future<google.BitmapDescriptor> _paintPin(Color fill) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(3);
  final pin = Path()
    ..moveTo(13, 35)
    ..cubicTo(10, 29, 2, 23, 2, 13)
    ..cubicTo(2, 7, 7, 2, 13, 2)
    ..cubicTo(19, 2, 24, 7, 24, 13)
    ..cubicTo(24, 23, 16, 29, 13, 35)
    ..close();
  canvas.drawPath(pin, Paint()..color = fill);
  canvas.drawPath(
    pin,
    Paint()
      ..color = AppColors.white
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke,
  );
  canvas.drawCircle(const Offset(13, 13), 4, Paint()..color = AppColors.white);
  final picture = recorder.endRecording();
  try {
    final image = await picture.toImage(78, 108);
    try {
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png != null) {
        return google.BitmapDescriptor.bytes(
          png.buffer.asUint8List(),
          width: 26,
          height: 36,
        );
      }
    } finally {
      image.dispose();
    }
  } catch (_) {
    // Keep a visible pin if the map platform cannot rasterize the bitmap.
  } finally {
    picture.dispose();
  }
  return _pinFallback(fill);
}

google.BitmapDescriptor _pinFallback(Color color) =>
    google.BitmapDescriptor.defaultMarkerWithHue(HSLColor.fromColor(color).hue);

class TravelMapPin {
  const TravelMapPin(this.id, this.stop, {this.onTap, this.selected = false});
  final String id;
  final TripStop stop;
  final VoidCallback? onTap;
  final bool selected;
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
  Widget build(BuildContext context) => FutureBuilder(
    future: _pinIcons,
    builder: (context, snapshot) => _map(context, snapshot.data),
  );

  Widget _map(
    BuildContext context,
    List<google.BitmapDescriptor>? icons,
  ) => Listener(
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
            icon:
                icons?[pin.selected ? 1 : 0] ??
                _pinFallback(
                  pin.selected ? AppColors.terracotta : AppColors.evergreen,
                ),
            onTap: pin.onTap,
          ),
      },
      polylines: {
        if (widget.geometry.length >= 2)
          google.Polyline(
            polylineId: const google.PolylineId('driving-route'),
            color: AppColors.evergreen,
            width: 5,
            points: widget.geometry
                .map((p) => google.LatLng(p.latitude, p.longitude))
                .toList(),
          ),
      },
    ),
  );
}
