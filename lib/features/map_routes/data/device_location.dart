import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../plans/domain/travel_plan.dart';

final deviceLocationProvider = Provider((ref) => DeviceLocation());

class DeviceLocation {
  Future<TripStop> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const FormatException(
        'Turn on location services or choose a starting point.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const FormatException(
        'Location access is unavailable. Choose a starting point instead.',
      );
    }
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
    return TripStop(
      id: 'current-location',
      name: 'My location',
      latitude: position.latitude,
      longitude: position.longitude,
      stayMinutes: 0,
    );
  }
}
