import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/external_links.dart';
import '../data/weather_repository.dart';
import '../domain/current_weather.dart';

class WeatherCard extends ConsumerStatefulWidget {
  const WeatherCard({
    super.key,
    required this.latitude,
    required this.longitude,
  });
  final double latitude, longitude;
  @override
  ConsumerState<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends ConsumerState<WeatherCard>
    with WidgetsBindingObserver {
  Timer? refreshTimer;
  WeatherLocation get location =>
      (latitude: widget.latitude, longitude: widget.longitude);
  bool get visible =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      (ModalRoute.of(context)?.isCurrent ?? true);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    startTimer();
  }

  void startTimer() {
    refreshTimer?.cancel();
    refreshTimer = Timer.periodic(WeatherRepository.refreshInterval, (_) {
      if (visible) refresh(force: true);
    });
  }

  @override
  void didUpdateWidget(covariant WeatherCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.latitude != widget.latitude ||
        oldWidget.longitude != widget.longitude) {
      startTimer();
    }
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && visible) refresh();
  }

  void refresh({bool force = false}) {
    if (force) ref.read(weatherRepositoryProvider).invalidate(location);
    ref.invalidate(currentWeatherProvider(location));
  }

  Future<void> credits() async {
    try {
      if (!await ref
          .read(externalLinksProvider)
          .open(Uri.parse('https://open-meteo.com/'))) {
        throw const FormatException();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open weather credits.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(currentWeatherProvider(location));
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = dark ? AppColors.darkBrand : AppColors.information;
    return Card(
      color: dark ? AppColors.darkElevated : AppColors.informationBackground,
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            state.when(
              skipLoadingOnRefresh: false,
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
              error: (_, _) => const Text('Weather unavailable'),
              data: (weather) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${weather.temperature.round()}°C · ${weather.description}',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(color: tint),
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        if (weather.feelsLike != null)
                          Text('Feels like ${weather.feelsLike!.round()}°C'),
                        if (weather.humidity != null)
                          Text('Humidity ${weather.humidity!.round()}%'),
                        if (weather.windSpeed != null)
                          Text('Wind ${weather.windSpeed!.round()} km/h'),
                      ],
                    ),
                  ],
                );
              },
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                onTap: credits,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Text(
                    'Open-Meteo',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: tint),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
