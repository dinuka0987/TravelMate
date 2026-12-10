import 'package:flutter/services.dart';

import '../../plans/domain/travel_plan.dart';

/// Receives native map labels without a separate Places network request.
class NativeMapPlace {
  NativeMapPlace(int mapId, void Function(TripStop) onSelected)
    : channel = MethodChannel('travelmate/map_poi/$mapId') {
    channel.setMethodCallHandler((call) async {
      if (call.method != 'selected') return;
      final data = call.arguments;
      if (data is! Map) return;
      final name = data['name'],
          lat = data['latitude'],
          lng = data['longitude'];
      if (name is! String ||
          name.trim().isEmpty ||
          name.length > 500 ||
          lat is! num ||
          lng is! num ||
          !lat.isFinite ||
          !lng.isFinite ||
          lat.abs() > 90 ||
          lng.abs() > 180) {
        return;
      }
      onSelected(
        TripStop(
          id: 'map-pin',
          name: name.trim(),
          address: '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
          latitude: lat.toDouble(),
          longitude: lng.toDouble(),
        ),
      );
    });
  }
  final MethodChannel channel;
  void dispose() => channel.setMethodCallHandler(null);
}
