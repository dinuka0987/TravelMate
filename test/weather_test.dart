import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/features/weather/data/weather_repository.dart';
import 'package:travelmate/features/weather/domain/current_weather.dart';
import 'package:travelmate/features/weather/presentation/weather_card.dart';

const ella = (latitude: 6.8667, longitude: 81.0466);
const mirissa = (latitude: 5.9458, longitude: 80.4597);
Map<String, Object?> response({Object? temperature = 25, Object? code = 63}) =>
    {
      'utc_offset_seconds': 19800,
      'timezone_abbreviation': 'GMT+5:30',
      'current_units': {'temperature_2m': '°C', 'wind_speed_10m': 'km/h'},
      'current': {
        'time': 1796032800,
        'temperature_2m': temperature,
        'apparent_temperature': 27,
        'relative_humidity_2m': 85,
        'wind_speed_10m': 12.5,
        'weather_code': code,
      },
    };
CurrentWeather sample(double value) => CurrentWeather(
  temperature: value,
  code: 63,
  validAt: DateTime.utc(2026, 11, 30, 10),
  utcOffsetSeconds: 19800,
  timezone: 'GMT+5:30',
  feelsLike: value + 2,
  humidity: 85,
  windSpeed: 12,
);

class ControlledWeather extends WeatherRepository {
  ControlledWeather()
    : super(MockClient((_) => throw StateError('Unexpected network request')));
  final requested = <WeatherLocation>[];
  final waiting = <Completer<CurrentWeather>>[];
  @override
  Future<CurrentWeather> current(WeatherLocation location) {
    requested.add(location);
    final pending = Completer<CurrentWeather>();
    waiting.add(pending);
    return pending.future;
  }
}

void main() {
  test('weather requests use selected coordinates and units without account or plan data', () async {
    final repo = WeatherRepository(
      MockClient((request) async {
        expect(request.url.host, 'api.open-meteo.com');
        expect(request.url.queryParameters['latitude'], '6.8667');
        expect(request.url.queryParameters['longitude'], '81.0466');
        expect(request.url.queryParameters['timeformat'], 'unixtime');
        expect(request.url.queryParameters['temperature_unit'], 'celsius');
        expect(request.url.queryParameters['wind_speed_unit'], 'kmh');
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(request.url.queryParameters.keys, isNot(contains('uid')));
        return http.Response(
          jsonEncode(response()),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    final data = await repo.current(ella);
    expect(data.temperature, 25);
    expect(data.description, 'Moderate rain');
    expect(data.humidity, 85);
    expect(data.windSpeed, 12.5);
    expect(
      data.destinationTime.difference(data.validAt),
      const Duration(hours: 5, minutes: 30),
    );
  });

  test('weather caches expire and concurrent requests for one location share a single call', () async {
    var clock = DateTime.utc(2026, 11, 30);
    var calls = 0;
    Completer<http.Response>? delayed = Completer<http.Response>();
    final repo = WeatherRepository(
      MockClient((request) async {
        calls++;
        return delayed == null
            ? http.Response(
                jsonEncode(response()),
                200,
                headers: {'content-type': 'application/json; charset=utf-8'},
              )
            : delayed.future;
      }),
      now: () => clock,
    );
    final first = repo.current(ella);
    final second = repo.current(ella);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    delayed.complete(
      http.Response(
        jsonEncode(response()),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      ),
    );
    await Future.wait([first, second]);
    delayed = null;
    clock = clock.add(const Duration(minutes: 14));
    await repo.current(ella);
    expect(calls, 1);
    clock = clock.add(const Duration(minutes: 2));
    await repo.current(ella);
    expect(calls, 2);
    await repo.current(mirissa);
    expect(calls, 3);
    repo.invalidate(ella);
    await repo.current(ella);
    expect(calls, 4);
  });

  test(
    'invalid coordinates and invalid responses cannot become fake weather',
    () async {
      var calls = 0;
      final repo = WeatherRepository(
        MockClient((_) async {
          calls++;
          return http.Response(jsonEncode(response(temperature: null)), 200);
        }),
      );
      await expectLater(
        repo.current((latitude: 91, longitude: 80)),
        throwsFormatException,
      );
      expect(calls, 0);
      await expectLater(repo.current(ella), throwsFormatException);
      await expectLater(repo.current(ella), throwsFormatException);
      expect(calls, 2);
    },
  );

  Widget app(ControlledWeather repo, WeatherLocation location) => ProviderScope(
    overrides: [weatherRepositoryProvider.overrideWithValue(repo)],
    child: MaterialApp(
      home: Scaffold(
        body: WeatherCard(
          latitude: location.latitude,
          longitude: location.longitude,
        ),
      ),
    ),
  );

  testWidgets(
    'switching locations shows only the new weather even when an older request finishes late',
    (tester) async {
      final repo = ControlledWeather();
      await tester.pumpWidget(app(repo, ella));
      await tester.pump();
      await tester.pumpWidget(app(repo, mirissa));
      await tester.pump();
      expect(repo.requested, [ella, mirissa]);
      repo.waiting.last.complete(sample(30));
      await tester.pumpAndSettle();
      expect(find.text('30°C · Moderate rain'), findsOneWidget);
      repo.waiting.first.complete(sample(18));
      await tester.pumpAndSettle();
      expect(find.text('18°C · Moderate rain'), findsNothing);
      expect(find.text('30°C · Moderate rain'), findsOneWidget);
      expect(find.text('Open-Meteo'), findsOneWidget);
      expect(find.text('Feels like 32°C'), findsOneWidget);
      expect(find.text('Humidity 85%'), findsOneWidget);
      expect(find.text('Wind 12 km/h'), findsOneWidget);
      expect(find.text('Current weather'), findsNothing);
      expect(find.textContaining('As of '), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'weather retries and refreshes automatically while visible without buttons',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final repo = ControlledWeather();
      await tester.pumpWidget(app(repo, ella));
      await tester.pump();
      repo.waiting.last.completeError(const FormatException('Unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('Weather unavailable'), findsOneWidget);
      expect(find.text('Refresh weather'), findsNothing);
      expect(find.text('Retry weather'), findsNothing);
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      repo.waiting.last.complete(sample(25));
      await tester.pumpAndSettle();
      expect(find.text('25°C · Moderate rain'), findsOneWidget);
      await tester.pump(const Duration(minutes: 15));
      await tester.pump();
      expect(repo.requested.length, 3);
      repo.waiting.last.complete(sample(26));
      await tester.pumpAndSettle();
      expect(find.text('26°C · Moderate rain'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
