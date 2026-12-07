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

/// How steep the trail is, as numbers: the model judges difficulty far better from grades than
/// from total gain alone. Null when the track has no altitude to measure.
///
/// The track is resampled every 100 m and the altitude smoothed, because GPS altitude jitters by
/// a few metres and would otherwise invent steep sections.
Map<String, Object?>? gradeProfile(Trail trail) {
  const stepM = 100.0;
  final pts = trail.coordinates;
  if (pts.length < 2) return null;
  final dist = <double>[0];
  for (var i = 1; i < pts.length; i++) {
    dist.add(dist.last + haversine(pts[i - 1], pts[i]));
  }
  final known = [
    for (var i = 0; i < pts.length; i++)
      if (pts[i].altitude != null) (dist[i], pts[i].altitude!),
  ];
  final total = dist.last;
  if (known.length < 2 || total < stepM * 3) return null;

  // Altitude at each multiple of 100 m, interpolated between the recorded points.
  final raw = <double>[];
  var j = 0;
  for (var d = 0.0; d <= total; d += stepM) {
    while (j < known.length - 2 && known[j + 1].$1 < d) {
      j++;
    }
    final a = known[j];
    final b = known[j + 1];
    final span = b.$1 - a.$1;
    final t = span <= 0 ? 0.0 : ((d - a.$1) / span).clamp(0.0, 1.0);
    raw.add(a.$2 + (b.$2 - a.$2) * t);
  }
  if (raw.length < 4) return null;
  // Moving average over three samples (two at the ends).
  final alt = [
    for (var i = 0; i < raw.length; i++)
      () {
        final lo = i == 0 ? 0 : i - 1;
        final hi = i == raw.length - 1 ? raw.length : i + 2;
        return raw.sublist(lo, hi).reduce((a, b) => a + b) / (hi - lo);
      }(),
  ];

  var gentle = 0, moderate = 0, steep = 0, verySteep = 0, upSteps = 0;
  var upSum = 0.0, maxUp = 0.0, maxDown = 0.0;
  for (var i = 1; i < alt.length; i++) {
    final g = (alt[i] - alt[i - 1]) / stepM * 100;
    final a = g.abs();
    if (a < 8) {
      gentle++;
    } else if (a < 15) {
      moderate++;
    } else if (a < 25) {
      steep++;
    } else {
      verySteep++;
    }
    if (g > 1) {
      upSum += g;
      upSteps++;
    }
  }
  // The steepest stretch that lasts at least 300 m.
  for (var i = 3; i < alt.length; i++) {
    final g = (alt[i] - alt[i - 3]) / (stepM * 3) * 100;
    if (g > maxUp) maxUp = g;
    if (g < maxDown) maxDown = g;
  }
  final steps = alt.length - 1;
  int pct(int n) => (n * 100 / steps).round();
  final km = total / 1000;
  final gain = computeStats(pts).elevationGainM ?? 0;
  // Naismith's rule for walking (5 km/h plus 1 h per 600 m up); a rougher guess for a bike.
  final hours = trail.activity.name == 'bike' ? km / 14 + gain / 800 : km / 5 + gain / 600;
  return {
    'gainPerKm': (gain / km).round(),
    'averageClimbGradePercent': upSteps == 0 ? 0 : double.parse((upSum / upSteps).toStringAsFixed(1)),
    'steepestSustainedUphillPercent': double.parse(maxUp.toStringAsFixed(1)),
    'steepestSustainedDownhillPercent': double.parse(maxDown.toStringAsFixed(1)),
    'shareOfDistancePercent': {
      'gentleUnder8': pct(gentle),
      'moderate8to15': pct(moderate),
      'steep15to25': pct(steep),
      'verySteepOver25': pct(verySteep),
    },
    'estimatedMovingTimeMin': (hours * 60).round(),
  };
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
      'gradeProfile': gradeProfile(trail),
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
You are an experienced, level-headed mountain guide reviewing a trail for one specific person.
Use ONLY the data below and your general knowledge of the area (climate, terrain, season, hazards).
If you are not sure of a local fact, leave it out instead of inventing it.

HOW TO JUDGE DIFFICULTY (be calibrated, not dramatic):
- Judge from the numbers: distance, gain per km, the share of the route in each steepness band and the
  steepest sustained stretch (trail.gradeProfile). Rough scale for gain per km: under 40 m flat, 40-80
  rolling, 80-120 moderate, 120-180 demanding, over 180 very demanding. Sustained grades under 15% are
  ordinary walking, 15-25% is steep but still a walk, over 25% is very steep. A long, gentle route is
  tiring, not dangerous.
- "activity" is how the person travels: "foot" is hiking or running, "bike" is cycling (there, grades over
  12% mean pushing the bike, and long descents need good brakes).
- The data does NOT say what the surface or path type is. Take it from the description, the waypoints and the
  place. If they say nothing, assume an ordinary marked path or track suited to the activity. Do NOT assume
  scrambling, exposure, glaciers, snow, ice or technical terrain unless the description, the altitude and the
  season clearly point to it.
- hikerStats is evidence of what the person can do: compare this trail's distance and gain with their
  average, longest and biggest climb. Someone who has already done trails as long and as steep as this one
  completes it comfortably (90% or more).
- Use the whole range of probabilities. Go below 20% only for a route that is truly out of reach or unsafe
  for that level, and never give 0 or 100.
- Keep the tone calm and practical. No alarming words ("dangerous", "extreme", "deadly") unless the data
  really supports them. Say plainly when the trail is easy or moderate. Do not pad with generic warnings.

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
  "week": array with one object per day in forecast: {"date": "YYYY-MM-DD", "score": number 0-100 (how good the day is for this hike: dry, mild, calm days score 80+, showers or wind 40-70, below 30 only for storms, heavy rain, ice or extreme heat),"note": string of at most 12 words},
  "waterLiters": number, litres of water to carry for this hiker,
  "gear": array of 3-8 objects {"item": string, "reason": string of at most 14 words, "essential": boolean, "icon": one of ${gearIcons.join(', ')}}. Mark "essential" only for what the person really cannot do without on this trail. Include crampons or microspikes only if snow or ice is likely (cold forecast AND high altitude or a winter date), rain protection only if rain is in the forecast, sun protection only if relevant, warm layers when the temperatures call for them; an easy trail needs a short list,
  "tips": array of 2-5 short strings: useful, specific advice (water sources, escape points, permits, timing of the descent, how to pace the steepest section, ...); skip generic warnings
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
