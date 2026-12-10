import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/backend_providers.dart';
import '../domain/current_weather.dart';

final weatherRepositoryProvider = Provider((ref) {
  ref.watch(currentUidProvider);
  final client = http.Client();
  ref.onDispose(client.close);
  return WeatherRepository(client);
});
final currentWeatherProvider = FutureProvider.autoDispose
    .family<CurrentWeather, WeatherLocation>(
      (ref, location) => ref.watch(weatherRepositoryProvider).current(location),
      retry: (_, _) => null,
    );

class WeatherRepository {
  WeatherRepository(this.client, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  static const refreshInterval = Duration(minutes: 15);
  final http.Client client;
  final DateTime Function() now;
  final _cache =
      <WeatherLocation, ({DateTime fetchedAt, CurrentWeather data})>{};
  final _inFlight = <WeatherLocation, Future<CurrentWeather>>{};

  void invalidate(WeatherLocation location) => _cache.remove(location);

  Future<CurrentWeather> current(WeatherLocation location) async {
    if (!location.latitude.isFinite ||
        !location.longitude.isFinite ||
        location.latitude.abs() > 90 ||
        location.longitude.abs() > 180) {
      throw const FormatException('Choose a valid location to view weather.');
    }
    final cached = _cache[location];
    if (cached != null &&
        now().difference(cached.fetchedAt) >= Duration.zero &&
        now().difference(cached.fetchedAt) < refreshInterval) {
      return cached.data;
    }
    if (_inFlight.containsKey(location)) return _inFlight[location]!;
    final request = _fetch(location);
    _inFlight[location] = request;
    try {
      final data = await request;
      if (_cache.length >= 32) _cache.clear();
      _cache[location] = (fetchedAt: now(), data: data);
      return data;
    } finally {
      _inFlight.remove(location);
    }
  }

  Future<CurrentWeather> _fetch(WeatherLocation location) async {
    try {
      final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': location.latitude.toString(),
        'longitude': location.longitude.toString(),
        'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m',
        'temperature_unit': 'celsius',
        'wind_speed_unit': 'kmh',
        'timezone': 'auto',
        'timeformat': 'unixtime',
      });
      // Weather receives only coordinates, never Firebase credentials or plan data.
      final response = await client
          .get(uri)
          .timeout(const Duration(seconds: 18));
      if (response.statusCode != 200 || response.body.length > 100000) {
        throw const FormatException('Weather is unavailable. Please retry.');
      }
      final data = jsonDecode(response.body);
      if (data is! Map || data['current'] is! Map) {
        throw const FormatException('Weather is unavailable. Please retry.');
      }
      final current = data['current'] as Map;
      double? number(String key) {
        final value = current[key];
        return value is num && value.isFinite ? value.toDouble() : null;
      }

      final temperature = number('temperature_2m'),
          time = number('time'),
          code = number('weather_code');
      final offset = data['utc_offset_seconds'];
      final units = data['current_units'];
      if (temperature == null ||
          time == null ||
          time < 0 ||
          time > 8640000000000 ||
          code == null ||
          code != code.roundToDouble() ||
          offset is! int ||
          offset.abs() > 86400 ||
          units is! Map ||
          units['temperature_2m'] != '°C' ||
          units['wind_speed_10m'] != 'km/h') {
        throw const FormatException('Weather is unavailable. Please retry.');
      }
      final humidity = number('relative_humidity_2m'),
          wind = number('wind_speed_10m');
      return CurrentWeather(
        temperature: temperature,
        code: code.toInt(),
        validAt: DateTime.fromMillisecondsSinceEpoch(
          (time * 1000).round(),
          isUtc: true,
        ),
        utcOffsetSeconds: offset,
        timezone: data['timezone_abbreviation'] is String
            ? data['timezone_abbreviation'] as String
            : 'Local time',
        feelsLike: number('apparent_temperature'),
        humidity: humidity != null && humidity >= 0 && humidity <= 100
            ? humidity
            : null,
        windSpeed: wind != null && wind >= 0 ? wind : null,
      );
    } catch (_) {
      throw const FormatException('Weather is unavailable. Please retry.');
    }
  }
}
