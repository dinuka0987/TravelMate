import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/features/map_routes/data/native_map_place.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> send(int mapId, Object? data) async {
    final reply = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          'travelmate/map_poi/$mapId',
          const StandardMethodCodec().encodeMethodCall(
            MethodCall('selected', data),
          ),
          (_) => reply.complete(),
        );
    await reply.future;
  }

  test(
    'native POI preserves the displayed name and exact location per map',
    () async {
      final selected = <TripStop>[];
      final other = <TripStop>[];
      final receiver = NativeMapPlace(41, selected.add);
      final otherReceiver = NativeMapPlace(42, other.add);
      addTearDown(receiver.dispose);
      addTearDown(otherReceiver.dispose);
      await send(41, {
        'name': 'BambaraganOya Waterfall',
        'latitude': 7.30723,
        'longitude': 80.84320,
      });
      expect(selected.single.name, 'BambaraganOya Waterfall');
      expect(selected.single.latitude, 7.30723);
      expect(selected.single.longitude, 80.84320);
      expect(other, isEmpty);
      receiver.dispose();
      await send(41, {'name': 'Late event', 'latitude': 7, 'longitude': 80});
      expect(selected, hasLength(1));
    },
  );

  test(
    'invalid native coordinates or missing labels cannot replace selection',
    () async {
      final selected = <TripStop>[];
      final receiver = NativeMapPlace(43, selected.add);
      addTearDown(receiver.dispose);
      for (final data in [
        null,
        {'name': '', 'latitude': 7, 'longitude': 80},
        {'name': 'Invalid', 'latitude': 100, 'longitude': 80},
        {'name': 'Invalid', 'latitude': double.nan, 'longitude': 80},
      ]) {
        await send(43, data);
      }
      expect(selected, isEmpty);
    },
  );
}
