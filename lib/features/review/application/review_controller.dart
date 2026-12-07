import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/gemini.dart';
import '../../../core/ai/gemini_key.dart';
import '../../../core/database/providers.dart';
import '../../../core/geocoding/photon.dart';
import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/settings/settings.dart';
import '../../../core/weather/open_meteo.dart';
import '../../stats/domain/stats_summary.dart';
import '../../trail/application/trail_controller.dart';
import '../../trail/domain/trail.dart';
import '../data/review_repository.dart';
import '../domain/ai_review.dart';
import '../domain/review_prompt.dart';

final reviewRepositoryProvider = Provider<ReviewRepository>((ref) => ReviewRepository(ref.watch(databaseProvider)));

/// The review saved on the device for a trail, or null.
final storedReviewProvider = FutureProvider.autoDispose.family<AiReview?, String>((ref, trailId) async {
  try {
    return await ref.read(reviewRepositoryProvider).get(trailId);
  } catch (_) {
    return null;
  }
});

/// A review being made, or the reason the last attempt failed.
class ReviewJob {
  const ReviewJob({this.loading = false, this.error, this.weekOnly = false});

  final bool loading;
  final String? error;

  /// True when only the week part is being redone ("Refresh the week").
  final bool weekOnly;
}

/// Makes reviews. Lives for the whole app, so a review keeps going if the person leaves the page.
class ReviewController extends Notifier<Map<String, ReviewJob>> {
  @override
  Map<String, ReviewJob> build() => const {};

  void _set(String id, ReviewJob? job) {
    final next = {...state};
    if (job == null) {
      next.remove(id);
    } else {
      next[id] = job;
    }
    state = next;
  }

  /// Asks Gemini for a review of [trail], saves it, and replaces any earlier one.
  Future<void> generate(Trail trail) async {
    if (state[trail.id]?.loading == true) return;
    if (trail.coordinates.length < 2) return;
    _set(trail.id, const ReviewJob(loading: true));
    try {
      final key = await ref.read(geminiKeyProvider.future);
      if (key == null || key.isEmpty) throw Exception(I18n.t('ai.error.noKey'));
      final settings = ref.read(settingsProvider);
      final start = trail.coordinates.first;

      // Place and weather are extras: the review is still worth having without them.
      final extras = await Future.wait<Object?>([
        describePlace(start.latitude, start.longitude, language: settings.language),
        fetchWeekForecast(
          start.latitude,
          start.longitude,
        ).then<Object?>((f) => f).catchError((Object _) => <DayForecast>[]),
      ]);
      final place = extras[0] as String?;
      final forecast = extras[1] as List<DayForecast>;

      final trails = ref.read(trailsProvider).value ?? const <Trail>[];
      final now = DateTime.now();
      final prompt = buildReviewPrompt(
        trail: trail,
        stats: computeStats(trail.coordinates),
        history: toEntries(trails),
        forecast: forecast,
        now: now,
        language: settings.language,
        place: place,
      );
      final text = await generateGeminiJson(apiKey: key, model: settings.aiModel, prompt: prompt);
      final review = AiReview.fromGeminiText(text, model: settings.aiModel, now: now, place: place, forecast: forecast);
      await ref.read(reviewRepositoryProvider).save(trail.id, review);
      ref.invalidate(storedReviewProvider(trail.id));
      _set(trail.id, null);
    } catch (e) {
      _set(trail.id, ReviewJob(error: '$e'.replaceFirst('Exception: ', '')));
    }
  }

  /// Redoes only the week of the saved review: loads a fresh forecast, asks Gemini for the best day
  /// and time, and keeps the rest of the review (summary, curve, gear, tips) as it was.
  Future<void> refreshWeek(Trail trail) async {
    if (state[trail.id]?.loading == true) return;
    if (trail.coordinates.length < 2) return;
    _set(trail.id, const ReviewJob(loading: true, weekOnly: true));
    try {
      final saved = await ref.read(reviewRepositoryProvider).get(trail.id);
      if (saved == null) throw Exception(I18n.t('ai.error.format'));
      final key = await ref.read(geminiKeyProvider.future);
      if (key == null || key.isEmpty) throw Exception(I18n.t('ai.error.noKey'));
      final settings = ref.read(settingsProvider);
      final start = trail.coordinates.first;
      List<DayForecast> forecast;
      try {
        forecast = await fetchWeekForecast(start.latitude, start.longitude);
      } catch (_) {
        forecast = const [];
      }
      if (forecast.isEmpty) throw Exception(I18n.t('ai.error.noForecast'));

      final prompt = buildWeekPrompt(
        trail: trail,
        stats: computeStats(trail.coordinates),
        forecast: forecast,
        now: DateTime.now(),
        language: settings.language,
        place: saved.place,
      );
      final text = await generateGeminiJson(apiKey: key, model: settings.aiModel, prompt: prompt);
      await ref.read(reviewRepositoryProvider).save(trail.id, saved.withWeekFromGeminiText(text, forecast: forecast));
      ref.invalidate(storedReviewProvider(trail.id));
      _set(trail.id, null);
    } catch (e) {
      _set(trail.id, ReviewJob(error: '$e'.replaceFirst('Exception: ', ''), weekOnly: true));
    }
  }
}

final reviewControllerProvider = NotifierProvider<ReviewController, Map<String, ReviewJob>>(ReviewController.new);
