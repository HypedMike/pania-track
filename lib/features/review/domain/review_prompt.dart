import 'dart:convert';

import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/weather/open_meteo.dart';
import '../../stats/domain/stats_summary.dart';
import '../../trail/domain/trail.dart';
import 'ai_review.dart' show gearIcons;

/// Points of the elevation profile sent to the model: enough to show the shape of the climb,
/// without sending the whole track.
const int _profileSamples = 24;

/// (kilometres from the start, altitude in metres) at evenly spaced distances along the trail.
List<(double, double)> elevationSamples(Trail trail, {int count = _profileSamples}) {
  final pts = trail.coordinates;
  if (pts.length < 2) return const [];
  final cumulative = <double>[0];
  for (var i = 1; i < pts.length; i++) {
    cumulative.add(cumulative.last + haversine(pts[i - 1], pts[i]));
  }
  final total = cumulative.last;
  if (total <= 0) return const [];
  final samples = <(double, double)>[];
  var j = 0;
  for (var k = 0; k < count; k++) {
    final target = total * k / (count - 1);
    while (j < pts.length - 1 && cumulative[j] < target) {
      j++;
    }
    // Nearest recorded altitude at or after the target distance.
    var idx = j;
    while (idx < pts.length && pts[idx].altitude == null) {
      idx++;
    }
    final alt = idx < pts.length ? pts[idx].altitude : null;
    if (alt != null) samples.add((target / 1000, alt));
  }
  return samples;
}

/// The person's own history, as numbers the model can judge their level from.
Map<String, Object?> userStatsJson(List<TrailEntry> entries, DateTime now) {
  final all = summarize(entries);
  int since(int days) => entries.where((e) => e.date != null && now.difference(e.date!).inDays < days).length;
  return {
    'trailsDone': all.count,
    'totalKm': double.parse((all.distanceM / 1000).toStringAsFixed(1)),
    'averageKm': double.parse((all.avgDistanceM / 1000).toStringAsFixed(1)),
    'averageGainM': all.avgGainM?.round(),
    'averageSpeedKmh': all.avgSpeedKmh == null ? null : double.parse(all.avgSpeedKmh!.toStringAsFixed(1)),
    'longestKm': all.records.longest == null
        ? null
        : double.parse((all.records.longest!.stats.distanceM / 1000).toStringAsFixed(1)),
    'biggestClimbM': all.records.climb?.stats.elevationGainM?.round(),
    'highestPointM': all.records.highest?.stats.highestM?.round(),
    'trailsLast30Days': since(30),
    'trailsLast90Days': since(90),
    'trailsLast365Days': since(365),
  };
}

/// The text sent to Gemini. It asks for one JSON object of a fixed shape (see `AiReview.fromJson`).
String buildReviewPrompt({
  required Trail trail,
  required TrailStats stats,
  required List<TrailEntry> history,
  required List<DayForecast> forecast,
  required DateTime now,
  required AppLanguage language,
  String? place,
}) {
  final start = trail.coordinates.first;
  final data = <String, Object?>{
    'today':
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    'trail': {
      'name': trail.name,
      if (trail.description.isNotEmpty) 'description': trail.description,
      'activity': trail.activity.name,
      'distanceKm': double.parse((stats.distanceM / 1000).toStringAsFixed(2)),
      'elevationGainM': stats.elevationGainM?.round(),
      'highestM': stats.highestM?.round(),
      'lowestM': stats.lowestM?.round(),
      'recordedDurationMin': stats.durationMs == null ? null : (stats.durationMs! / 60000).round(),
      'waypoints': [for (final w in trail.waypoints.take(12)) w.name],
      'startLatitude': double.parse(start.latitude.toStringAsFixed(3)),
      'startLongitude': double.parse(start.longitude.toStringAsFixed(3)),
      'elevationProfile': [
        for (final (km, alt) in elevationSamples(trail)) {'km': double.parse(km.toStringAsFixed(2)), 'm': alt.round()},
      ],
    },
    'place': place,
    'hikerStats': userStatsJson(history, now),
    'forecast': [for (final d in forecast) d.toJson()],
  };

  final languageName = language == AppLanguage.it ? 'Italian' : 'English';
  final hasForecast = forecast.isNotEmpty;
  return '''
You are an experienced mountain guide reviewing a hiking trail for one specific hiker.
Use ONLY the data below and your general knowledge of the area (climate, terrain, season, hazards).
If you are not sure of a local fact, leave it out instead of inventing it.

DATA (JSON):
${const JsonEncoder.withIndent(' ').convert(data)}

Answer with ONE JSON object and nothing else, with exactly these keys:
{
  "summary": string, 2-3 sentences: how demanding this trail is for THIS hiker and why,
  "hikerLevel": number 0-100, where this hiker stands in experience and endurance for this kind of trail, judged from hikerStats (0 = never hiked, 100 = very experienced and fit),
  "successCurve": array of exactly 6 objects {"level": 0, 20, 40, 60, 80, 100, "probability": number 0-100}, the chance that a hiker of that level completes THIS trail safely,
  "bestDay": "YYYY-MM-DD", the best day to start among the days in forecast${hasForecast ? '' : ' (no forecast is available: use null)'},
  "bestStartTime": "HH:MM" 24-hour local time, the best time to start that day (consider sunrise and sunset, the expected duration, and when rain is likely),
  "bestWindowReason": string, one or two sentences explaining the day and time,
  "week": array with one object per day in forecast: {"date": "YYYY-MM-DD", "score": number 0-100 (how good the day is for this hike), "note": string of at most 12 words},
  "waterLiters": number, litres of water to carry for this hiker,
  "gear": array of 4-8 objects {"item": string, "reason": string of at most 14 words, "essential": boolean, "icon": one of ${gearIcons.join(', ')}}. Include crampons or microspikes only if snow or ice is plausible, rain protection only if rain is plausible, sun protection only if relevant, and water protection and warm layers when the weather calls for them,
  "tips": array of 2-5 short strings: other useful advice you can think of (hazards, water sources, escape points, permits, wildlife, timing of the descent, ...)
}

Write every string value in $languageName. Keep numbers realistic and consistent with each other
(the curve should rise with level). Do not add keys.
''';
}

/// A shorter prompt that only redoes the week: best day and time and the day-by-day scores. Used
/// by "Refresh the week", so the rest of the review (summary, curve, gear) is left as it is.
String buildWeekPrompt({
  required Trail trail,
  required TrailStats stats,
  required List<DayForecast> forecast,
  required DateTime now,
  required AppLanguage language,
  String? place,
}) {
  String two(int n) => n.toString().padLeft(2, '0');
  final start = trail.coordinates.first;
  final data = <String, Object?>{
    'today': '${now.year.toString().padLeft(4, '0')}-${two(now.month)}-${two(now.day)}',
    'trail': {
      'name': trail.name,
      'activity': trail.activity.name,
      'distanceKm': double.parse((stats.distanceM / 1000).toStringAsFixed(2)),
      'elevationGainM': stats.elevationGainM?.round(),
      'highestM': stats.highestM?.round(),
      'recordedDurationMin': stats.durationMs == null ? null : (stats.durationMs! / 60000).round(),
      'startLatitude': double.parse(start.latitude.toStringAsFixed(3)),
      'startLongitude': double.parse(start.longitude.toStringAsFixed(3)),
    },
    'place': place,
    'forecast': [for (final d in forecast) d.toJson()],
  };
  final languageName = language == AppLanguage.it ? 'Italian' : 'English';
  return '''
You are an experienced, level-headed mountain guide. Pick the best day and time this week to start the trail below.
Use ONLY the data below. Be calibrated, not dramatic: dry, mild, calm days score 80+, showers or wind
40-70, and only storms, heavy rain, ice or extreme heat go below 30.

DATA (JSON):
${const JsonEncoder.withIndent(' ').convert(data)}

Answer with ONE JSON object and nothing else, with exactly these keys:
{
  "bestDay": "YYYY-MM-DD", the best day to start among the days in forecast,
  "bestStartTime": "HH:MM" 24-hour local time, the best time to start that day (consider sunrise and sunset, the expected duration, and when rain is likely),
  "bestWindowReason": string, one or two sentences explaining the day and time,
  "week": array with one object per day in forecast: {"date": "YYYY-MM-DD", "score": number 0-100 (how good the day is for this hike), "note": string of at most 12 words}
}

Write every string value in $languageName. Do not add keys.
''';
}
