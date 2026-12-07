import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pania/core/ai/gemini.dart';
import 'package:pania/core/ai/gemini_key.dart';
import 'package:pania/core/database/database.dart';
import 'package:pania/core/gps/trail_stats.dart';
import 'package:pania/core/i18n/i18n.dart';
import 'package:pania/core/rust/analysis/geo.dart' show Activity;
import 'package:pania/core/settings/settings.dart';
import 'package:pania/core/theme/app_theme.dart';
import 'package:pania/core/weather/open_meteo.dart';
import 'package:pania/features/review/data/review_repository.dart';
import 'package:pania/features/review/domain/ai_review.dart';
import 'package:pania/features/review/domain/review_prompt.dart';
import 'package:pania/features/review/application/review_controller.dart';
import 'package:pania/features/review/presentation/ai_overview_button.dart';
import 'package:pania/features/review/presentation/ai_review_section.dart';
import 'package:pania/features/review/presentation/ai_score_badge.dart';
import 'package:pania/features/review/presentation/review_infographic.dart';
import 'package:pania/features/stats/domain/stats_summary.dart';
import 'package:pania/features/trail/domain/gps_coordinate.dart';
import 'package:pania/features/trail/domain/trail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Trail makeTrail({String id = 't1'}) => Trail(
  id: id,
  name: 'Monte Prova',
  description: 'A steady climb',
  source: TrailSource.recorded,
  activity: Activity.foot,
  createdAt: DateTime(2026, 6, 1),
  coordinates: [
    for (var i = 0; i < 40; i++)
      GpsCoordinate(
        latitude: 46 + i * 0.001,
        longitude: 11 + (i % 7) * 0.0005,
        altitude: 1000.0 + i * 15,
        timestamp: DateTime.utc(2026, 6, 1, 8).add(Duration(minutes: i * 3)),
      ),
  ],
  waypoints: const [],
);

const goodJson = {
  'summary': 'Demanding but doable.',
  'hikerLevel': 60,
  'successCurve': [
    {'level': 0, 'probability': 10},
    {'level': 20, 'probability': 25},
    {'level': 40, 'probability': 50},
    {'level': 60, 'probability': 75},
    {'level': 80, 'probability': 90},
    {'level': 100, 'probability': 97},
  ],
  'bestDay': '2026-12-09',
  'bestStartTime': '7:30',
  'bestWindowReason': 'Dry morning, rain after 15:00.',
  'week': [
    {'date': '2026-12-08', 'score': 40, 'note': 'Windy'},
    {'date': '2026-12-09', 'score': 90, 'note': 'Clear'},
  ],
  'waterLiters': 2.5,
  'gear': [
    {'item': 'Crampons', 'reason': 'Ice above 1800 m', 'essential': true, 'icon': 'crampons'},
    {'item': 'Mystery', 'reason': '', 'essential': false, 'icon': 'not-an-icon'},
  ],
  'tips': ['Start early', ''],
};

DayForecast day(String date, {int code = 0}) => DayForecast(
  date: date,
  code: code,
  tMaxC: 8,
  tMinC: -2,
  precipMm: 0,
  precipProbPct: 10,
  gustKmh: 20,
  sunrise: '07:40',
  sunset: '16:30',
);

AiReview sampleReview() => AiReview.fromGeminiText(
  jsonEncode(goodJson),
  model: 'gemini-test',
  now: DateTime(2026, 12, 7, 9),
  place: 'Trento, Italy',
  forecast: [day('2026-12-08', code: 3), day('2026-12-09')],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  I18n.language = AppLanguage.en;
  setUpAll(() async => initializeDateFormatting());

  group('AiReview', () {
    test('reads an answer, cleans odd values and attaches the forecast', () {
      final r = sampleReview();
      expect(r.successCurve, hasLength(6));
      expect(r.bestStartTime, '07:30');
      expect(r.gear[1].icon, 'other');
      expect(r.tips, ['Start early']);
      expect(r.week.first.weather!.code, 3);
      expect(r.place, 'Trento, Italy');
      expect(r.model, 'gemini-test');
      expect(r.successProbability, closeTo(75, 0.001));
    });

    test('reads the probability between two points of the curve', () {
      final curve = sampleReview().successCurve;
      expect(AiReview.probabilityAt(curve, 50), closeTo(62.5, 0.001));
      expect(AiReview.probabilityAt(curve, -5), 10);
      expect(AiReview.probabilityAt(curve, 100), 97);
      expect(AiReview.probabilityAt(const [], 50), isNull);
    });

    test('clamps numbers and drops a bad date or time', () {
      final r = AiReview.fromJson({
        'summary': 'x',
        'hikerLevel': 250,
        'bestDay': 'tomorrow',
        'bestStartTime': '25:99',
        'waterLiters': -1,
        'successCurve': [
          {'level': 100, 'probability': 500},
          {'level': 0, 'probability': -5},
        ],
      });
      expect(r.hikerLevel, 100);
      expect(r.bestDay, isNull);
      expect(r.bestStartTime, isNull);
      expect(r.waterLiters, isNull);
      expect(r.successCurve.first.level, 0);
      expect(r.successCurve.first.probability, 0);
      expect(r.successCurve.last.probability, 100);
    });

    test('a Markdown fence around the JSON is tolerated; prose is an error', () {
      final fenced = '```json\n${jsonEncode(goodJson)}\n```';
      expect(AiReview.fromGeminiText(fenced, model: 'm').summary, 'Demanding but doable.');
      expect(() => AiReview.fromGeminiText('Sure! Here is the review', model: 'm'), throwsException);
      expect(() => AiReview.fromGeminiText('{}', model: 'm'), throwsException);
    });

    test('survives being stored and read back', () {
      final r = sampleReview();
      final back = AiReview.fromJson((jsonDecode(jsonEncode(r.toJson())) as Map).cast<String, Object?>());
      expect(back.summary, r.summary);
      expect(back.week.last.score, 90);
      expect(back.week.first.weather!.tMinC, -2);
      expect(back.createdAt.toUtc(), r.createdAt.toUtc());
      expect(back.place, 'Trento, Italy');
    });
  });

  group('prompt', () {
    test('has the trail, the place, the stats, the forecast and the language', () {
      final trail = makeTrail();
      final history = toEntries([makeTrail(id: 'old')]);
      final prompt = buildReviewPrompt(
        trail: trail,
        stats: computeStats(trail.coordinates),
        history: history,
        forecast: [day('2026-12-08')],
        now: DateTime(2026, 12, 7),
        language: AppLanguage.it,
        place: 'Trento, Italy',
      );
      expect(prompt, contains('Monte Prova'));
      expect(prompt, contains('Trento, Italy'));
      expect(prompt, contains('"trailsDone": 1'));
      expect(prompt, contains('2026-12-08'));
      expect(prompt, contains('"sunrise": "07:40"'));
      expect(prompt, contains('Write every string value in Italian'));
      expect(prompt, contains('"today": "2026-12-07"'));
    });

    test('describes the steepness and tells the model to stay calibrated', () {
      // makeTrail climbs 15 m every ~111 m: a steady 13-14% slope the whole way.
      final g = gradeProfile(makeTrail())!;
      expect(g['steepestSustainedUphillPercent'] as double, closeTo(13.5, 1.5));
      expect((g['shareOfDistancePercent']! as Map)['moderate8to15'], greaterThan(80));
      expect(g['estimatedMovingTimeMin'], greaterThan(0));

      final trail = makeTrail();
      final prompt = buildReviewPrompt(
        trail: trail,
        stats: computeStats(trail.coordinates),
        history: const [],
        forecast: const [],
        now: DateTime(2026, 12, 7),
        language: AppLanguage.en,
      );
      expect(prompt, contains('"gradeProfile"'));
      expect(prompt, contains('steepestSustainedUphillPercent'));
      expect(prompt, contains('calibrated, not dramatic'));
      expect(prompt, contains('does NOT say what the surface or path type is'));
    });

    test('no grade profile without altitude or length', () {
      final flat = makeTrail().copyWith(
        coordinates: [
          for (final c in makeTrail().coordinates)
            GpsCoordinate(latitude: c.latitude, longitude: c.longitude, timestamp: c.timestamp),
        ],
      );
      expect(gradeProfile(flat), isNull);
      expect(gradeProfile(makeTrail().copyWith(coordinates: makeTrail().coordinates.take(2).toList())), isNull);
    });

    test('samples the elevation profile along the distance', () {
      final samples = elevationSamples(makeTrail());
      expect(samples, hasLength(24));
      expect(samples.first.$1, 0);
      expect(samples.first.$2, 1000);
      expect(samples.last.$2, closeTo(1000 + 39 * 15, 1));
      expect(samples.map((s) => s.$1).toList(), orderedEquals([...samples.map((s) => s.$1)]..sort()));
    });
  });

  group('Gemini client', () {
    test('sends the key in a header, not the URL, and returns the answer text', () async {
      late http.Request seen;
      final client = MockClient((req) async {
        seen = req;
        return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': '{"summary":"ok"}'},
                  ],
                },
              },
            ],
          }),
          200,
        );
      });
      final text = await generateGeminiJson(apiKey: 'SECRET', model: 'gemini-x', prompt: 'hi', client: client);
      expect(text, '{"summary":"ok"}');
      expect(seen.url.toString(), isNot(contains('SECRET')));
      expect(seen.headers['x-goog-api-key'], 'SECRET');
      expect(seen.url.path, endsWith('/models/gemini-x:generateContent'));
      final body = jsonDecode(seen.body) as Map;
      expect((body['generationConfig'] as Map)['responseMimeType'], 'application/json');
    });

    test('reports the status and Google\'s message', () async {
      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'error': {'code': 400, 'message': 'API key not valid.'},
          }),
          400,
        ),
      );
      await expectLater(
        generateGeminiJson(apiKey: 'k', model: 'm', prompt: 'p', client: client),
        throwsA(predicate((e) => '$e'.contains('400') && '$e'.contains('API key not valid.'))),
      );
    });

    test('says so when Gemini blocks the request or the network fails', () async {
      final blocked = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'promptFeedback': {'blockReason': 'SAFETY'},
          }),
          200,
        ),
      );
      await expectLater(
        generateGeminiJson(apiKey: 'k', model: 'm', prompt: 'p', client: blocked),
        throwsA(predicate((e) => '$e'.contains('SAFETY'))),
      );
      final offline = MockClient((_) async => throw const SocketException('down'));
      await expectLater(
        generateGeminiJson(apiKey: 'k', model: 'm', prompt: 'p', client: offline),
        throwsA(predicate((e) => '$e'.contains('Could not reach Gemini'))),
      );
    });

    test('refuses a model name that would change the URL', () async {
      expect(isValidModelName('gemini-2.5-flash'), isTrue);
      expect(isValidModelName('../x'), isFalse);
      expect(isValidModelName('a b'), isFalse);
      expect(isValidModelName(''), isFalse);
      await expectLater(
        generateGeminiJson(
          apiKey: 'k',
          model: 'a/b',
          prompt: 'p',
          client: MockClient((_) async => http.Response('', 200)),
        ),
        throwsException,
      );
    });
  });

  group('ReviewRepository', () {
    test('keeps one review per trail, replaces it, and deletes it with the trail', () async {
      final db = await databaseFactory.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          singleInstance: false,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        ),
      );
      await migrateDatabase(db, (p) => File(p).readAsString());
      await db.insert('trails', {'id': 't1', 'name': 'Monte Prova'});
      final repo = ReviewRepository(() async => db);
      expect(await repo.get('t1'), isNull);
      await repo.save('t1', sampleReview());
      expect((await repo.get('t1'))!.bestDay, '2026-12-09');
      await repo.save('t1', sampleReview().copyWith(model: 'second'));
      expect((await db.query('trail_ai_reviews')).length, 1);
      expect((await repo.get('t1'))!.model, 'second');
      await db.delete('trails', where: 'id = ?', whereArgs: ['t1']);
      expect(await repo.get('t1'), isNull);
    });
  });

  group('ReviewPalette', () {
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final (name, p) in [('light', ReviewPalette.light), ('dark', ReviewPalette.dark)]) {
      test('every text colour reads on its background in the $name palette', () {
        final pairs = <String, double>{
          'ink on paper': contrast(p.ink, p.paper),
          'muted on paper': contrast(p.muted, p.paper),
          'brand on paper': contrast(p.brand, p.paper),
          'amber on paper': contrast(p.amber, p.paper),
          'red on paper': contrast(p.red, p.paper),
          'on header': contrast(p.onHeader, p.header),
          'on header muted': contrast(p.onHeaderMuted, p.header),
          'ink on brand tint': contrast(p.ink, p.brandTint),
          'brand on brand tint': contrast(p.brand, p.brandTint),
          'ink on amber tint': contrast(p.ink, p.amberTint),
          'muted on amber tint': contrast(p.muted, p.amberTint),
          'amber on amber tint': contrast(p.amber, p.amberTint),
        };
        pairs.forEach((what, ratio) => expect(ratio, greaterThanOrEqualTo(4.5), reason: '$what is $ratio'));
      });
    }

    test('the dark palette is dark and the light one is light', () {
      expect(ReviewPalette.dark.paper.computeLuminance(), lessThan(0.05));
      expect(ReviewPalette.light.paper.computeLuminance(), greaterThan(0.9));
    });
  });

  group('screens', () {
    Future<ProviderContainer> container({required bool enabled, String? key}) async {
      SharedPreferences.setMockInitialValues({'pania.language': 'en', 'pania.aiEnabled': enabled});
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          geminiKeyProvider.overrideWith(() => _FakeKey(key)),
        ],
      );
    }

    test('the feature is available only when it is on AND a key is saved', () async {
      for (final (enabled, key, expected) in [
        (true, 'abc', true),
        (true, null, false),
        (true, '', false),
        (false, 'abc', false),
      ]) {
        final c = await container(enabled: enabled, key: key);
        await c.read(geminiKeyProvider.future);
        expect(c.read(aiReviewAvailableProvider), expected, reason: '$enabled/$key');
        c.dispose();
      }
    });

    testWidgets('the review section is hidden while the feature is off and shows the button when on', (tester) async {
      Widget app(ProviderContainer c) => UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(child: AiReviewSection(trail: makeTrail())),
          ),
        ),
      );
      final off = await container(enabled: false, key: 'abc');
      await tester.pumpWidget(app(off));
      await tester.pump();
      expect(find.text('Review with AI'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));

      final on = await container(enabled: true, key: 'abc');
      await on.read(geminiKeyProvider.future);
      await tester.pumpWidget(app(on));
      await tester.pump();
      await tester.pump();

      expect(find.text('Review with AI'), findsOneWidget);

      // Let the auto-dispose timers of the providers run before the test ends.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      off.dispose();
      on.dispose();
    });

    testWidgets('the infographic draws without overflow and exports as a PNG', (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: RepaintBoundary(
                key: key,
                child: ReviewInfographic(trail: makeTrail(), review: sampleReview()),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Monte Prova'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('07:30'), findsOneWidget);
      expect(find.text('Crampons'), findsOneWidget);
      expect(find.text('2.5 L of water'), findsOneWidget);

      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final bytes = await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      });
      // PNG signature.
      expect(bytes!.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
      expect(bytes.length, greaterThan(5000));
    });

    testWidgets('the infographic draws in the dark theme, on a dark surface', (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: SingleChildScrollView(
              child: ReviewInfographic(trail: makeTrail(), review: sampleReview()),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      final surface = tester.widget<Container>(find.byType(Container).first);
      expect(surface.color, ReviewPalette.dark.paper);
      expect(find.text('Monte Prova'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
    });
  });

  group('week', () {
    test('is over only after its last day', () {
      final r = sampleReview(); // days 2026-12-08 and 2026-12-09
      expect(r.isWeekOver(DateTime(2026, 12, 7)), isFalse);
      expect(r.isWeekOver(DateTime(2026, 12, 9, 23, 59)), isFalse);
      expect(r.isWeekOver(DateTime(2026, 12, 10)), isTrue);
      expect(
        r.withWeek(bestDay: null, bestStartTime: null, bestWindowReason: '', week: const []).isWeekOver(DateTime(2030)),
        isFalse,
      );
    });

    test('a week-only answer replaces just the week and keeps the rest', () {
      final r = sampleReview();
      final answer = jsonEncode({
        'bestDay': '2026-12-12',
        'bestStartTime': '8:00',
        'bestWindowReason': 'Dry and calm.',
        'week': [
          {'date': '2026-12-11', 'score': 70, 'note': 'Cloudy'},
          {'date': '2026-12-12', 'score': 95, 'note': 'Clear'},
        ],
      });
      final next = r.withWeekFromGeminiText('```json\n$answer\n```', forecast: [day('2026-12-12', code: 3)]);
      expect(next.bestDay, '2026-12-12');
      expect(next.bestStartTime, '08:00');
      expect(next.week.map((d) => d.date), ['2026-12-11', '2026-12-12']);
      expect(next.week.last.weather!.code, 3);
      expect(next.week.first.weather, isNull);
      expect(next.summary, r.summary);
      expect(next.successCurve.length, r.successCurve.length);
      expect(next.gear.length, r.gear.length);
      expect(next.createdAt, r.createdAt);
      expect(next.isWeekOver(DateTime(2026, 12, 13)), isTrue);
      expect(() => r.withWeekFromGeminiText('{"bestDay":"2026-12-12"}'), throwsException);
      expect(() => r.withWeekFromGeminiText('nope'), throwsException);
    });

    test('the week prompt carries the forecast and no review text', () {
      final trail = makeTrail();
      final prompt = buildWeekPrompt(
        trail: trail,
        stats: computeStats(trail.coordinates),
        forecast: [day('2026-12-12')],
        now: DateTime(2026, 12, 11),
        language: AppLanguage.it,
        place: 'Trento, Italy',
      );
      expect(prompt, contains('2026-12-12'));
      expect(prompt, contains('"today": "2026-12-11"'));
      expect(prompt, contains('Write every string value in Italian'));
      expect(prompt, isNot(contains('successCurve')));
    });

    testWidgets('the infographic flags an over week and dims it; a current week has no banner', (tester) async {
      tester.view.physicalSize = const Size(1080, 4000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      Future<void> show(DateTime now) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ReviewInfographic(trail: makeTrail(), review: sampleReview(), now: now),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }

      await show(DateTime(2026, 12, 9));
      expect(find.textContaining('Outdated'), findsNothing);
      await show(DateTime(2026, 12, 20));
      expect(find.textContaining('Outdated'), findsOneWidget);
    });
  });

  group('previews', () {
    Future<ProviderContainer> container({AiReview? review, bool enabled = true}) async {
      SharedPreferences.setMockInitialValues({'pania.language': 'en', 'pania.aiEnabled': enabled});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          geminiKeyProvider.overrideWith(() => _FakeKey('abc')),
          storedReviewProvider('t1').overrideWith((ref) async => review),
        ],
      );
      await c.read(geminiKeyProvider.future);
      return c;
    }

    Future<void> pumpIn(WidgetTester tester, ProviderContainer c, Widget child) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(body: child),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    Future<void> done(WidgetTester tester, ProviderContainer c) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
      c.dispose();
    }

    testWidgets('the Overview button shows the chance of success only once a review exists', (tester) async {
      final without = await container();
      await pumpIn(tester, without, AiOverviewButton(trail: makeTrail()));
      expect(find.text('Overview'), findsOneWidget);
      expect(find.textContaining('chance of success'), findsNothing);
      await done(tester, without);

      final withReview = await container(review: sampleReview());
      await pumpIn(tester, withReview, AiOverviewButton(trail: makeTrail()));
      expect(find.text('75% chance of success'), findsOneWidget);
      await done(tester, withReview);

      final off = await container(review: sampleReview(), enabled: false);
      await pumpIn(tester, off, AiOverviewButton(trail: makeTrail()));
      expect(find.text('Overview'), findsNothing);
      await done(tester, off);
    });

    testWidgets('the list badge shows the percentage, and nothing without a review', (tester) async {
      final withReview = await container(review: sampleReview());
      await pumpIn(tester, withReview, const AiScoreBadge(trailId: 't1'));
      expect(find.text('75%'), findsOneWidget);
      await done(tester, withReview);

      final without = await container();
      await pumpIn(tester, without, const AiScoreBadge(trailId: 't1'));
      expect(find.text('75%'), findsNothing);
      expect(find.byIcon(Icons.auto_awesome), findsNothing);
      await done(tester, without);
    });

    testWidgets('the overview offers to refresh the week on its own', (tester) async {
      final c = await container(review: sampleReview());
      await pumpIn(tester, c, SingleChildScrollView(child: AiReviewSection(trail: makeTrail())));
      expect(find.text('Refresh the week'), findsOneWidget);
      expect(find.text('Re-elaborate'), findsOneWidget);
      await done(tester, c);
    });
  });
}

class _FakeKey extends GeminiKeyController {
  _FakeKey(this._key);
  final String? _key;

  @override
  Future<String?> build() async => _key == null || _key.isEmpty ? null : _key;
}
