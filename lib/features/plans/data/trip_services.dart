import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/backend_providers.dart';
import '../domain/travel_plan.dart';

final tripServicesProvider = Provider((ref) {
  // Discard location and route caches when the signed-in account changes.
  ref.watch(currentUidProvider);
  final data = ref.watch(backendFeaturesProvider).asData?.value ?? {};
  final client = http.Client();
  ref.onDispose(client.close);
  return TripServices(
    client,
    Uri.tryParse(data['mediaBackendUrl'] as String? ?? ''),
    () async => ref.read(authProvider).currentUser?.getIdToken(),
  );
});

class LocationResult {
  const LocationResult(this.name, this.address, this.latitude, this.longitude);
  final String name, address;
  final double latitude, longitude;
}

class TripServices {
  TripServices(this.client, this.endpoint, this.token);
  final http.Client client;
  final Uri? endpoint;
  final Future<String?> Function() token;
  final _locations = <String, List<LocationResult>>{};
  final _routes = <String, DrivingEstimate>{};

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    if (endpoint?.scheme != 'https' ||
        endpoint!.host.isEmpty ||
        endpoint!.userInfo.isNotEmpty) {
      throw const FormatException(
        'Location services are connecting. Please try again shortly.',
      );
    }
    final idToken = await token();
    if (idToken == null) throw const FormatException('Please sign in again.');
    final response = await client
        .post(
          endpoint!.replace(path: path, query: null, fragment: null),
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 25));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw FormatException(
        data['error']?['message'] as String? ??
            'Location service unavailable. Try again.',
      );
    }
    return data;
  }

  Future<List<LocationResult>> findLocations(String query) async {
    final key = query.trim();
    if (key.length < 3 || key.length > 160) {
      throw const FormatException('Enter a location with 3–160 characters.');
    }
    final cacheKey = key.toLowerCase();
    if (_locations.containsKey(cacheKey)) return _locations[cacheKey]!;
    final data = await _post('/v1/plans/locations', {'query': key});
    final result = (data['locations'] as List)
        .map(
          (item) => LocationResult(
            item['name'] as String,
            item['address'] as String,
            (item['latitude'] as num).toDouble(),
            (item['longitude'] as num).toDouble(),
          ),
        )
        .toList();
    if (_locations.length >= 30) _locations.clear();
    return _locations[cacheKey] = result;
  }

  Future<DrivingEstimate> estimate(TravelPlan plan) async {
    if (plan.stops.length < 2) {
      throw const FormatException(
        'Add a starting point and at least one destination.',
      );
    }
    if (plan.stops.any((s) => !s.hasCoordinates)) {
      throw const FormatException(
        'Choose a map location or enter coordinates for every stop before calculating.',
      );
    }
    if (_routes.containsKey(plan.routeKey)) return _routes[plan.routeKey]!;
    final data = await _post('/v1/plans/route', {
      'coordinates': plan.stops.map((s) => [s.longitude, s.latitude]).toList(),
    });
    final legs = (data['legs'] as List)
        .map(
          (item) => DrivingLeg(
            (item['seconds'] as num).toDouble(),
            (item['meters'] as num).toDouble(),
          ),
        )
        .toList();
    if (legs.length != plan.stops.length - 1 ||
        legs.any(
          (l) =>
              !l.seconds.isFinite ||
              l.seconds < 0 ||
              !l.meters.isFinite ||
              l.meters < 0,
        )) {
      throw const FormatException(
        'The route could not be calculated. Please retry.',
      );
    }
    if (_routes.length >= 20) _routes.clear();
    final geometry = <RoutePoint>[];
    for (final point in data['geometry'] as List? ?? const []) {
      if (point is! List ||
          point.length != 2 ||
          point[0] is! num ||
          point[1] is! num ||
          !(point[0] as num).isFinite ||
          !(point[1] as num).isFinite ||
          (point[0] as num).abs() > 180 ||
          (point[1] as num).abs() > 90) {
        throw const FormatException(
          'The route map could not be loaded. Please retry.',
        );
      }
      geometry.add(
        RoutePoint((point[1] as num).toDouble(), (point[0] as num).toDouble()),
      );
    }
    if (geometry.length > 10000) {
      throw const FormatException(
        'The route map could not be loaded. Please retry.',
      );
    }
    return _routes[plan.routeKey] = DrivingEstimate(
      plan.routeKey,
      legs,
      geometry: geometry,
    );
  }
}
