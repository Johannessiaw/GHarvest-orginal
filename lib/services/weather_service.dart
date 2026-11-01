import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// A single hourly forecast point.
class HourForecast {
  final String time;
  final double temperatureC;
  final double precipitationProbability; // 0..1
  final String weatherCode;

  const HourForecast({
    required this.time,
    required this.temperatureC,
    required this.precipitationProbability,
    required this.weatherCode,
  });
}

/// Current weather summary for a location.
class WeatherSummary {
  final String locationName;
  final double temperatureC;
  final double feelsLikeC;
  final double windSpeedKmh;
  final int humidity;
  final String weatherCode;
  final double rainChanceToday; // 0..1 aggregate chance of rain today
  final String description;
  final List<HourForecast> hourly;

  const WeatherSummary({
    required this.locationName,
    required this.temperatureC,
    required this.feelsLikeC,
    required this.windSpeedKmh,
    required this.humidity,
    required this.weatherCode,
    required this.rainChanceToday,
    required this.description,
    required this.hourly,
  });
}

/// Fetches live weather from the free Open-Meteo API (no API key required).
class WeatherService {
  WeatherService._();
  static final WeatherService instance = WeatherService._();

  static const String _base = 'https://api.open-meteo.com/v1/forecast';

  /// Fetches current + hourly weather for [location].
  Future<WeatherSummary?> fetchWeather(LatLng location) async {
    final url =
        '$_base?latitude=${location.latitude}&longitude=${location.longitude}'
        '&current=temperature_2m,relative_humidity_2m,apparent_temperature,'
        'weather_code,wind_speed_10m&hourly=temperature_2m,'
        'precipitation_probability,weather_code&timezone=auto'
        '&forecast_days=1';

    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final current = data['current'] as Map<String, dynamic>?;
      final hourly = data['hourly'] as Map<String, dynamic>?;
      if (current == null || hourly == null) return null;

      final temp = (current['temperature_2m'] as num?)?.toDouble() ?? 0;
      final feels =
          (current['apparent_temperature'] as num?)?.toDouble() ?? temp;
      final humidity = (current['relative_humidity_2m'] as num?)?.toInt() ?? 0;
      final wind = (current['wind_speed_10m'] as num?)?.toDouble() ?? 0;
      final code = (current['weather_code'] as num?)?.toInt() ?? 0;

      final times = (hourly['time'] as List<dynamic>? ?? []).cast<String>();
      final probs =
          (hourly['precipitation_probability'] as List<dynamic>? ?? [])
              .cast<num>();
      final hourlyCodes = (hourly['weather_code'] as List<dynamic>? ?? [])
          .cast<num>();
      final hourlyTemps = (hourly['temperature_2m'] as List<dynamic>? ?? [])
          .cast<num>();

      final List<HourForecast> hourForecasts = [];
      for (int i = 0; i < times.length && i < 24; i++) {
        final prob = i < probs.length ? probs[i].toDouble() : 0;
        final hTemp = i < hourlyTemps.length ? hourlyTemps[i].toDouble() : temp;
        final hCode = i < hourlyCodes.length ? hourlyCodes[i].toInt() : 0;
        hourForecasts.add(
          HourForecast(
            time: times[i],
            temperatureC: hTemp,
            precipitationProbability: (prob / 100).clamp(0, 1),
            weatherCode: _weatherSymbol(hCode),
          ),
        );
      }

      // Aggregate chance of rain today = max hourly probability.
      double maxProb = 0;
      for (final h in hourForecasts) {
        if (h.precipitationProbability > maxProb) {
          maxProb = h.precipitationProbability;
        }
      }

      return WeatherSummary(
        locationName: _locationLabel(location),
        temperatureC: temp,
        feelsLikeC: feels,
        windSpeedKmh: wind,
        humidity: humidity,
        weatherCode: _weatherSymbol(code),
        rainChanceToday: maxProb,
        description: _weatherDescription(code),
        hourly: hourForecasts,
      );
    } catch (_) {
      return null;
    }
  }

  String _locationLabel(LatLng loc) {
    // Approximate Ghanaian city labels by coordinates for a nicer UI.
    if (loc.latitude < 6.0 && loc.longitude > -0.3) return 'Accra';
    if (loc.latitude > 6.4 && loc.longitude < -1.5) return 'Kumasi';
    if (loc.latitude < 5.2 && loc.longitude < -1.5) return 'Takoradi';
    if (loc.latitude > 9.0) return 'Tamale';
    return 'Ghana';
  }

  String _weatherSymbol(int code) {
    if (code == 0) return '☀️';
    if (code == 1 || code == 2) return '🌤️';
    if (code == 3) return '☁️';
    if (code >= 45 && code <= 48) return '🌫️';
    if (code >= 51 && code <= 67) return '🌦️';
    if (code >= 71 && code <= 77) return '🌨️';
    if (code >= 80 && code <= 82) return '🌧️';
    if (code >= 95) return '⛈️';
    return '🌡️';
  }

  String _weatherDescription(int code) {
    if (code == 0) return 'Clear sky';
    if (code == 1 || code == 2) return 'Partly cloudy';
    if (code == 3) return 'Overcast';
    if (code >= 45 && code <= 48) return 'Foggy';
    if (code >= 51 && code <= 67) return 'Drizzle';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Rain showers';
    if (code >= 95) return 'Thunderstorm';
    return 'Unknown';
  }
}
