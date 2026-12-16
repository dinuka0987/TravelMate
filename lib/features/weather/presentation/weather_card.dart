import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';

import '../../../core/services/external_links.dart';
import '../../../core/widgets/app_icon.dart';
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
    final theme = Theme.of(context);
    const ivory = Color(0xfff6f7f2);
    const citron = Color(0xffe5fd62);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          colors: [AppColors.lagoonInk, AppColors.darkElevated],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppIcon(AppIcons.waves, color: citron, size: 17),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'LOCAL CONDITIONS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: citron,
                    letterSpacing: .9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          state.when(
            skipLoadingOnRefresh: false,
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(
                color: citron,
                backgroundColor: Color(0x44ffffff),
                semanticsLabel: 'Loading weather',
              ),
            ),
            error: (_, _) => Text(
              'Weather unavailable',
              style: theme.textTheme.bodyMedium?.copyWith(color: ivory),
            ),
            data: (weather) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${weather.temperature.round()}°C · ${weather.description}',
                  style: theme.textTheme.titleMedium?.copyWith(color: ivory),
                ),
                if (weather.feelsLike != null ||
                    weather.humidity != null ||
                    weather.windSpeed != null) ...[
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (weather.feelsLike != null)
                        _Reading('Feels like ${weather.feelsLike!.round()}°C'),
                      if (weather.humidity != null)
                        _Reading('Humidity ${weather.humidity!.round()}%'),
                      if (weather.windSpeed != null)
                        _Reading('Wind ${weather.windSpeed!.round()} km/h'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: credits,
              style: TextButton.styleFrom(foregroundColor: ivory),
              child: const Text('Open-Meteo'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading(this.reading);
  final String reading;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0x20ffffff),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: const Color(0x36ffffff)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Text(
        reading,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppColors.ivory),
      ),
    ),
  );
}
