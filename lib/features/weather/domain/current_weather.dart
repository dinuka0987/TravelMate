typedef WeatherLocation = ({double latitude, double longitude});

class CurrentWeather {
  const CurrentWeather({
    required this.temperature,
    required this.code,
    required this.validAt,
    required this.utcOffsetSeconds,
    required this.timezone,
    this.feelsLike,
    this.humidity,
    this.windSpeed,
  });
  final double temperature;
  final double? feelsLike, humidity, windSpeed;
  final int code, utcOffsetSeconds;
  final DateTime validAt;
  final String timezone;
  DateTime get destinationTime =>
      validAt.add(Duration(seconds: utcOffsetSeconds));
  // Open-Meteo's WMO weather-code descriptions: https://open-meteo.com/en/docs
  String get description => switch (code) {
    0 => 'Clear sky',
    1 => 'Mainly clear',
    2 => 'Partly cloudy',
    3 => 'Overcast',
    45 => 'Fog',
    48 => 'Rime fog',
    51 => 'Light drizzle',
    53 => 'Moderate drizzle',
    55 => 'Dense drizzle',
    56 || 57 => 'Freezing drizzle',
    61 => 'Light rain',
    63 => 'Moderate rain',
    65 => 'Heavy rain',
    66 || 67 => 'Freezing rain',
    71 => 'Light snow',
    73 => 'Moderate snow',
    75 => 'Heavy snow',
    77 => 'Snow grains',
    80 => 'Light rain showers',
    81 => 'Moderate rain showers',
    82 => 'Heavy rain showers',
    85 || 86 => 'Snow showers',
    95 => 'Thunderstorm',
    97 => 'Heavy thunderstorm',
    96 || 99 => 'Thunderstorm with hail',
    _ => 'Conditions unavailable',
  };
}
