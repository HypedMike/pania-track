import 'dart:convert';

import 'package:http/http.dart' as http;

/// Hourly forecast from Open-Meteo (https://open-meteo.com), a free weather API that needs no key.
/// Only a latitude and longitude are sent, nothing that identifies the person.
const String _endpoint = 'https://api.open-meteo.com/v1/forecast';

class HourForecast {
  const HourForecast({
    required this.time,
    required this.temperatureC,
    required this.precipProbPct,
    required this.precipMm,
    required this.code,
    required this.gustKmh,
  });

  /// Start of the hour, in milliseconds since the epoch.
  final int time;
  final double temperatureC;

  /// Chance of precipitation, 0–100.
  final double precipProbPct;

  /// Expected precipitation during the hour, in mm.
  final double precipMm;

  /// WMO weather code.
  final int code;
  final double gustKmh;
}

Future<List<HourForecast>> fetchForecast(double latitude, double longitude, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final uri = Uri.parse(_endpoint).replace(
      queryParameters: {
        'latitude': latitude.toStringAsFixed(3),
        'longitude': longitude.toStringAsFixed(3),
        'hourly': 'temperature_2m,precipitation_probability,precipitation,weather_code,wind_gusts_10m',
        'wind_speed_unit': 'kmh',
        'forecast_days': '2',
        // GMT, so the hourly timestamps below are UTC and need no time zone handling.
        'timezone': 'GMT',
      },
    );
    final response = await c.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw Exception('Weather service answered ${response.statusCode}');
    final hourly = (jsonDecode(response.body) as Map<String, Object?>)['hourly'] as Map<String, Object?>?;
    if (hourly == null) throw Exception('Weather service sent no forecast');
    final times = (hourly['time'] as List).cast<String>();
    double at(String key, int i) => ((hourly[key] as List)[i] as num?)?.toDouble() ?? 0;
    return [
      for (var i = 0; i < times.length; i++)
        HourForecast(
          time: DateTime.parse('${times[i]}:00Z').millisecondsSinceEpoch,
          temperatureC: at('temperature_2m', i),
          precipProbPct: at('precipitation_probability', i),
          precipMm: at('precipitation', i),
          code: at('weather_code', i).round(),
          gustKmh: at('wind_gusts_10m', i),
        ),
    ];
  } finally {
    if (client == null) c.close();
  }
}

/// One day of the week ahead, in the local time of the place.
class DayForecast {
  const DayForecast({
    required this.date,
    required this.code,
    required this.tMaxC,
    required this.tMinC,
    required this.precipMm,
    required this.precipProbPct,
    required this.gustKmh,
    this.amRainPct,
    this.pmRainPct,
    this.sunrise,
    this.sunset,
  });

  /// "YYYY-MM-DD".
  final String date;

  /// WMO weather code.
  final int code;
  final double tMaxC;
  final double tMinC;
  final double precipMm;
  final double precipProbPct;
  final double gustKmh;

  /// Highest chance of rain between 06:00 and 12:00, and between 12:00 and 18:00.
  final double? amRainPct;
  final double? pmRainPct;

  /// "HH:MM", local.
  final String? sunrise;
  final String? sunset;

  Map<String, Object?> toJson() => {
    'date': date,
    'code': code,
    'tMaxC': tMaxC,
    'tMinC': tMinC,
    'precipMm': precipMm,
    'precipProbPct': precipProbPct,
    'gustKmh': gustKmh,
    'amRainPct': ?amRainPct,
    'pmRainPct': ?pmRainPct,
    'sunrise': ?sunrise,
    'sunset': ?sunset,
  };

  factory DayForecast.fromJson(Map<String, Object?> json) => DayForecast(
    date: json['date'] as String,
    code: (json['code'] as num?)?.round() ?? 0,
    tMaxC: (json['tMaxC'] as num?)?.toDouble() ?? 0,
    tMinC: (json['tMinC'] as num?)?.toDouble() ?? 0,
    precipMm: (json['precipMm'] as num?)?.toDouble() ?? 0,
    precipProbPct: (json['precipProbPct'] as num?)?.toDouble() ?? 0,
    gustKmh: (json['gustKmh'] as num?)?.toDouble() ?? 0,
    amRainPct: (json['amRainPct'] as num?)?.toDouble(),
    pmRainPct: (json['pmRainPct'] as num?)?.toDouble(),
    sunrise: json['sunrise'] as String?,
    sunset: json['sunset'] as String?,
  );
}

/// "HH:MM" from Open-Meteo's "YYYY-MM-DDTHH:MM".
String? _clock(Object? iso) => iso is String && iso.length >= 16 ? iso.substring(11, 16) : null;

/// The next seven days: daily numbers, plus the chance of rain in the morning and the afternoon,
/// to pick a start time. Times are local to the coordinates (`timezone=auto`).
Future<List<DayForecast>> fetchWeekForecast(double latitude, double longitude, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final uri = Uri.parse(_endpoint).replace(
      queryParameters: {
        'latitude': latitude.toStringAsFixed(3),
        'longitude': longitude.toStringAsFixed(3),
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,'
            'precipitation_probability_max,wind_gusts_10m_max,sunrise,sunset',
        'hourly': 'precipitation_probability',
        'wind_speed_unit': 'kmh',
        'forecast_days': '7',
        'timezone': 'auto',
      },
    );
    final response = await c.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw Exception('Weather service answered ${response.statusCode}');
    final json = jsonDecode(response.body) as Map<String, Object?>;
    final daily = json['daily'] as Map<String, Object?>?;
    if (daily == null) throw Exception('Weather service sent no forecast');
    final hourly = json['hourly'] as Map<String, Object?>?;

    // Highest rain chance per day and half-day, from the hourly list.
    final hourTimes = (hourly?['time'] as List?)?.cast<String>() ?? const <String>[];
    final hourProb = (hourly?['precipitation_probability'] as List?) ?? const [];
    double? peak(String date, int fromHour, int toHour) {
      double? best;
      for (var i = 0; i < hourTimes.length && i < hourProb.length; i++) {
        final t = hourTimes[i];
        if (!t.startsWith(date) || t.length < 13) continue;
        final hour = int.tryParse(t.substring(11, 13));
        final p = hourProb[i] as num?;
        if (hour == null || p == null || hour < fromHour || hour >= toHour) continue;
        if (best == null || p > best) best = p.toDouble();
      }
      return best;
    }

    final dates = (daily['time'] as List).cast<String>();
    double at(String key, int i) => ((daily[key] as List?)?[i] as num?)?.toDouble() ?? 0;
    return [
      for (var i = 0; i < dates.length; i++)
        DayForecast(
          date: dates[i],
          code: at('weather_code', i).round(),
          tMaxC: at('temperature_2m_max', i),
          tMinC: at('temperature_2m_min', i),
          precipMm: at('precipitation_sum', i),
          precipProbPct: at('precipitation_probability_max', i),
          gustKmh: at('wind_gusts_10m_max', i),
          amRainPct: peak(dates[i], 6, 12),
          pmRainPct: peak(dates[i], 12, 18),
          sunrise: _clock((daily['sunrise'] as List?)?[i]),
          sunset: _clock((daily['sunset'] as List?)?[i]),
        ),
    ];
  } finally {
    if (client == null) c.close();
  }
}
