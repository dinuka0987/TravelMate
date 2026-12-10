import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';

const start = TripStop(
  id: 'start',
  name: 'Colombo',
  latitude: 6.9,
  longitude: 79.8,
  stayMinutes: 0,
);
const ella = TripStop(
  id: 'ella',
  name: 'Ella',
  latitude: 6.86,
  longitude: 81.04,
  stayMinutes: 60,
);
const beach = TripStop(
  id: 'beach',
  name: 'Mirissa',
  latitude: 5.94,
  longitude: 80.45,
  stayMinutes: 30,
);
void main() {
  test(
    'malformed route coordinates are rejected instead of drawing a wrong line',
    () async {
      for (final geometry in [
        [
          [79.8, 6.9],
          [181, 6.86],
        ],
        [
          [79.8, 6.9],
          ['wrong', 6.86],
        ],
        [
          [79.8, 6.9],
          [81.04],
        ],
      ]) {
        final service = TripServices(
          MockClient(
            (_) async => http.Response(
              jsonEncode({
                'legs': [
                  {'seconds': 60, 'meters': 1000},
                ],
                'geometry': geometry,
              }),
              200,
            ),
          ),
          Uri.parse('https://backend.example.com'),
          () async => 'token',
        );
        await expectLater(
          service.estimate(
            TravelPlan(
              id: 'map',
              title: '',
              departure: DateTime.now(),
              stops: [start, ella],
            ),
          ),
          throwsFormatException,
        );
      }
    },
  );
  test('route estimates use ordered coordinates, keep Firebase tokens on our backend, and cache unchanged routes', () async {
    var requests = 0;
    final services = TripServices(
      MockClient((request) async {
        requests++;
        expect(request.url.host, 'backend.example.com');
        expect(request.headers['Authorization'], 'Bearer private-token');
        expect(jsonDecode(request.body), {
          'coordinates': [
            [79.8, 6.9],
            [81.04, 6.86],
            [80.45, 5.94],
          ],
        });
        expect(request.body, isNot(contains('Colombo')));
        return http.Response(
          jsonEncode({
            'geometry': [
              [79.8, 6.9],
              [81.04, 6.86],
              [80.45, 5.94],
            ],
            'legs': [
              {'seconds': 3600, 'meters': 50000},
              {'seconds': 7200, 'meters': 100000},
            ],
          }),
          200,
        );
      }),
      Uri.parse('https://backend.example.com'),
      () async => 'private-token',
    );
    final plan = TravelPlan(
      id: 'trip',
      title: 'Private trip',
      departure: DateTime(2026, 11, 21, 23),
      stops: [start, ella, beach],
    );
    final estimate = await services.estimate(plan);
    expect(estimate.seconds, 10800);
    expect(estimate.geometry.first.latitude, 6.9);
    expect(estimate.geometry.last.longitude, 80.45);
    expect(estimate.arrivals(plan), [
      DateTime(2026, 11, 21, 23),
      DateTime(2026, 11, 22),
      DateTime(2026, 11, 22, 3),
    ]);
    await services.estimate(
      TravelPlan(
        id: plan.id,
        title: 'Renamed',
        departure: plan.departure,
        stops: [start.withVisited(true), ella, beach],
      ),
    );
    expect(requests, 1);
    final reordered = TravelPlan(
      id: plan.id,
      title: plan.title,
      departure: plan.departure,
      stops: [start, beach, ella],
    );
    expect(() => estimate.arrivals(reordered), throwsFormatException);
  });
  test(
    'location lookup is explicit, cached, and returns usable map coordinates',
    () async {
      var requests = 0;
      final service = TripServices(
        MockClient((request) async {
          requests++;
          expect(request.url.path, '/v1/plans/locations');
          expect(jsonDecode(request.body), {'query': 'Ella'});
          return http.Response(
            jsonEncode({
              'locations': [
                {
                  'name': 'Ella',
                  'address': 'Badulla',
                  'latitude': 6.86,
                  'longitude': 81.04,
                },
              ],
            }),
            200,
          );
        }),
        Uri.parse('https://backend.example.com'),
        () async => 'token',
      );
      final result = await service.findLocations(' Ella ');
      expect(result.single.name, 'Ella');
      expect(result.single.longitude, 81.04);
      await service.findLocations('Ella');
      await service.findLocations('eLLa');
      expect(requests, 1);
      await expectLater(service.findLocations('x'), throwsFormatException);
    },
  );
  test('missing coordinates, incomplete routes and rate limits never become fake ETAs', () async {
    final service = TripServices(
      MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'message': 'Wait a moment and try again.'},
          }),
          429,
        ),
      ),
      Uri.parse('https://backend.example.com'),
      () async => 'token',
    );
    await expectLater(
      service.estimate(
        TravelPlan(
          id: 'p',
          title: 'Trip',
          departure: DateTime.now(),
          stops: [
            start,
            const TripStop(id: 'x', name: 'Unknown'),
          ],
        ),
      ),
      throwsFormatException,
    );
    await expectLater(
      service.findLocations('Colombo'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Wait a moment'),
        ),
      ),
    );
    final invalid = TripServices(
      MockClient((_) async => http.Response('{"legs":[]}', 200)),
      Uri.parse('https://backend.example.com'),
      () async => 'token',
    );
    await expectLater(
      invalid.estimate(
        TravelPlan(
          id: 'p',
          title: 'Trip',
          departure: DateTime.now(),
          stops: [start, ella],
        ),
      ),
      throwsFormatException,
    );
  });
  test(
    'navigation preserves destination and time formatting is rounded up',
    () {
      expect(stopDirections(ella).queryParameters['destination'], '6.86,81.04');
      expect(
        stopDirections(ella, origin: start).queryParameters['origin'],
        '6.9,79.8',
      );
      expect(
        stopDirections(
          const TripStop(id: 'x', name: 'River & Falls', address: 'Sri Lanka'),
        ).queryParameters['destination'],
        'River & Falls, Sri Lanka',
      );
      expect(tripDuration(3661), '1 hr 2 min');
      expect(tripDuration(0), '0 min');
    },
  );
}
