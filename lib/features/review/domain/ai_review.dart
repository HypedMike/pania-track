import 'dart:convert';
import 'dart:math' as math;

import '../../../core/i18n/i18n.dart';
import '../../../core/weather/open_meteo.dart';

/// One point of the success curve: how likely a hiker of [level] is to finish.
class SuccessPoint {
  const SuccessPoint({required this.level, required this.probability});

  /// Experience and endurance of the hiker, 0 (beginner) to 100 (very experienced and fit).
  final double level;

  /// Chance of completing the trail safely, 0–100.
  final double probability;
}

/// What to bring. [icon] is one of [gearIcons]; anything else shows a generic icon.
class GearItem {
  const GearItem({required this.item, required this.reason, required this.essential, required this.icon});

  final String item;
  final String reason;
  final bool essential;
  final String icon;
}

const List<String> gearIcons = [
  'water',
  'crampons',
  'rain',
  'sun',
  'warm',
  'boots',
  'poles',
  'light',
  'food',
  'firstaid',
  'map',
  'bag',
  'wind',
  'other',
];

/// How good one day of the week is for this hike, with the forecast it is based on.
class WeekDay {
  const WeekDay({required this.date, required this.score, required this.note, this.weather});

  /// "YYYY-MM-DD".
  final String date;

  /// 0 (stay home) to 100 (perfect).
  final int score;
  final String note;
  final DayForecast? weather;

  WeekDay withWeather(DayForecast? w) => WeekDay(date: date, score: score, note: note, weather: w);
}

class AiReview {
  const AiReview({
    required this.summary,
    required this.hikerLevel,
    required this.successCurve,
    required this.bestDay,
    required this.bestStartTime,
    required this.bestWindowReason,
    required this.week,
    required this.waterLiters,
    required this.gear,
    required this.tips,
    required this.createdAt,
    required this.model,
    this.place,
  });

  final String summary;

  /// Where the person sits on the curve's x axis, 0–100, estimated from their own stats.
  final double hikerLevel;
  final List<SuccessPoint> successCurve;

  /// "YYYY-MM-DD" and "HH:MM", or null when there is no good moment this week.
  final String? bestDay;
  final String? bestStartTime;
  final String bestWindowReason;
  final List<WeekDay> week;
  final double? waterLiters;
  final List<GearItem> gear;
  final List<String> tips;
  final DateTime createdAt;
  final String model;

  /// Where the trail is, as Photon described it. Null when the lookup failed.
  final String? place;

  /// Chance of success for a hiker at [level], read off the curve with straight lines between points.
  static double? probabilityAt(List<SuccessPoint> curve, double level) {
    if (curve.isEmpty) return null;
    if (level <= curve.first.level) return curve.first.probability;
    for (var i = 1; i < curve.length; i++) {
      final a = curve[i - 1];
      final b = curve[i];
      if (level <= b.level) {
        final span = b.level - a.level;
        if (span <= 0) return b.probability;
        return a.probability + (b.probability - a.probability) * (level - a.level) / span;
      }
    }
    return curve.last.probability;
  }

  /// The person's own chance of success.
  double? get successProbability => probabilityAt(successCurve, hikerLevel);

  AiReview copyWith({List<WeekDay>? week, DateTime? createdAt, String? model, String? place}) => AiReview(
    summary: summary,
    hikerLevel: hikerLevel,
    successCurve: successCurve,
    bestDay: bestDay,
    bestStartTime: bestStartTime,
    bestWindowReason: bestWindowReason,
    week: week ?? this.week,
    waterLiters: waterLiters,
    gear: gear,
    tips: tips,
    createdAt: createdAt ?? this.createdAt,
    model: model ?? this.model,
    place: place ?? this.place,
  );

  Map<String, Object?> toJson() => {
    'summary': summary,
    'hikerLevel': hikerLevel,
    'successCurve': [
      for (final p in successCurve) {'level': p.level, 'probability': p.probability},
    ],
    'bestDay': bestDay,
    'bestStartTime': bestStartTime,
    'bestWindowReason': bestWindowReason,
    'week': [
      for (final d in week)
        {'date': d.date, 'score': d.score, 'note': d.note, if (d.weather != null) 'weather': d.weather!.toJson()},
    ],
    'waterLiters': waterLiters,
    'gear': [
      for (final g in gear) {'item': g.item, 'reason': g.reason, 'essential': g.essential, 'icon': g.icon},
    ],
    'tips': tips,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'model': model,
    'place': place,
  };

  /// Reads either what Gemini sent or what [toJson] stored. Tolerant: a missing or odd field
  /// becomes an empty value rather than an error, but an answer with no content at all throws.
  factory AiReview.fromJson(Map<String, Object?> json) {
    double clampNum(Object? v, double lo, double hi, double fallback) =>
        v is num && v.isFinite ? math.min(hi, math.max(lo, v.toDouble())) : fallback;
    String text(Object? v) => v is String ? v.trim() : '';
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    final clock = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$');

    final curve = <SuccessPoint>[
      for (final p in (json['successCurve'] as List?) ?? const [])
        if (p is Map && p['level'] is num && p['probability'] is num)
          SuccessPoint(level: clampNum(p['level'], 0, 100, 0), probability: clampNum(p['probability'], 0, 100, 0)),
    ]..sort((a, b) => a.level.compareTo(b.level));

    final week = <WeekDay>[
      for (final d in (json['week'] as List?) ?? const [])
        if (d is Map && d['date'] is String && date.hasMatch(d['date'] as String))
          WeekDay(
            date: d['date'] as String,
            score: clampNum(d['score'], 0, 100, 0).round(),
            note: text(d['note']),
            weather: d['weather'] is Map ? DayForecast.fromJson((d['weather'] as Map).cast<String, Object?>()) : null,
          ),
    ];

    final gear = <GearItem>[
      for (final g in (json['gear'] as List?) ?? const [])
        if (g is Map && text(g['item']).isNotEmpty)
          GearItem(
            item: text(g['item']),
            reason: text(g['reason']),
            essential: g['essential'] == true,
            icon: gearIcons.contains(g['icon']) ? g['icon'] as String : 'other',
          ),
    ];

    final tips = [
      for (final t in (json['tips'] as List?) ?? const [])
        if (text(t).isNotEmpty) text(t),
    ];

    final bestDay = json['bestDay'];
    final bestTime = json['bestStartTime'];
    final water = json['waterLiters'];
    final summary = text(json['summary']);
    if (summary.isEmpty && curve.isEmpty && week.isEmpty && gear.isEmpty) {
      throw Exception(I18n.t('ai.error.format'));
    }
    return AiReview(
      summary: summary,
      hikerLevel: clampNum(json['hikerLevel'], 0, 100, 50),
      successCurve: curve.length >= 2 ? curve : const [],
      bestDay: bestDay is String && date.hasMatch(bestDay) ? bestDay : null,
      bestStartTime: bestTime is String && clock.hasMatch(bestTime) ? bestTime.padLeft(5, '0') : null,
      bestWindowReason: text(json['bestWindowReason']),
      week: week,
      waterLiters: water is num && water.isFinite && water > 0 ? math.min(12, water.toDouble()) : null,
      gear: gear,
      tips: tips,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      model: text(json['model']),
      place: json['place'] is String && (json['place'] as String).isNotEmpty ? json['place'] as String : null,
    );
  }

  /// Parses the text Gemini answered with. It should be JSON; a Markdown fence around it is tolerated.
  factory AiReview.fromGeminiText(
    String raw, {
    required String model,
    DateTime? now,
    String? place,
    List<DayForecast> forecast = const [],
  }) {
    var text = raw.trim();
    final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(text);
    if (fence != null) text = fence.group(1)!;
    Object? decoded;
    try {
      decoded = jsonDecode(text);
    } catch (_) {
      throw Exception(I18n.t('ai.error.format'));
    }
    if (decoded is! Map) throw Exception(I18n.t('ai.error.format'));
    final parsed = AiReview.fromJson(decoded.cast<String, Object?>());
    final byDate = {for (final f in forecast) f.date: f};
    return parsed.copyWith(
      week: [for (final d in parsed.week) d.withWeather(byDate[d.date])],
      createdAt: now ?? DateTime.now(),
      model: model,
      place: place,
    );
  }
}
