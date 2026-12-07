import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../trail/domain/gps_coordinate.dart';
import '../../trail/domain/trail.dart';
import '../domain/ai_review.dart';

/// Colours of the infographic. It follows the app's light or dark theme, and "Export PNG" photographs
/// what is on screen, so the picture matches the theme it was made in. Every text colour here has at
/// least 4.5:1 contrast on the surface it sits on (see the palette test).
class ReviewPalette {
  const ReviewPalette({
    required this.paper,
    required this.ink,
    required this.muted,
    required this.line,
    required this.header,
    required this.onHeader,
    required this.onHeaderMuted,
    required this.brand,
    required this.brandTint,
    required this.amber,
    required this.amberTint,
    required this.amberLine,
    required this.red,
  });

  /// The card's surface.
  final Color paper;
  final Color ink;
  final Color muted;
  final Color line;

  /// The band at the top, and the text on it.
  final Color header;
  final Color onHeader;
  final Color onHeaderMuted;

  /// Accent for headings, the curve and good scores; [brandTint] is its soft background.
  final Color brand;
  final Color brandTint;

  /// Essential gear and cautions.
  final Color amber;
  final Color amberTint;
  final Color amberLine;
  final Color red;

  static const light = ReviewPalette(
    paper: Color(0xFFFFFFFF),
    ink: Color(0xFF162018),
    muted: Color(0xFF5E6B62),
    line: Color(0xFFE3E8E4),
    header: Color(0xFF1F6B45),
    onHeader: Color(0xFFFFFFFF),
    onHeaderMuted: Color(0xFFD3E5DA),
    brand: Color(0xFF1F6B45),
    brandTint: Color(0xFFE5F1EA),
    amber: Color(0xFFB45309),
    amberTint: Color(0xFFFEF3E2),
    amberLine: Color(0xFFF3D3A0),
    red: Color(0xFFB3261E),
  );

  static const dark = ReviewPalette(
    paper: Color(0xFF18201C),
    ink: Color(0xFFE8EDE9),
    muted: Color(0xFF9AA59E),
    line: Color(0xFF2C3631),
    header: Color(0xFF153B29),
    onHeader: Color(0xFFFFFFFF),
    onHeaderMuted: Color(0xFFD3E5DA),
    brand: Color(0xFF4CC38A),
    brandTint: Color(0xFF1B3A2C),
    amber: Color(0xFFF0A24B),
    amberTint: Color(0xFF2E2314),
    amberLine: Color(0xFF5A4220),
    red: Color(0xFFFF8A80),
  );

  static ReviewPalette of(BuildContext context) => Theme.of(context).brightness == Brightness.dark ? dark : light;

  Color score(num v) => v >= 70 ? brand : (v >= 40 ? amber : red);
}

IconData _gearIcon(String name) => switch (name) {
  'water' => Icons.water_drop_outlined,
  'crampons' => Icons.ac_unit,
  'rain' => Icons.umbrella_outlined,
  'sun' => Icons.wb_sunny_outlined,
  'warm' => Icons.checkroom_outlined,
  'boots' => Icons.hiking,
  'poles' => Icons.height,
  'light' => Icons.flashlight_on_outlined,
  'food' => Icons.restaurant_outlined,
  'firstaid' => Icons.medical_services_outlined,
  'map' => Icons.map_outlined,
  'bag' => Icons.backpack_outlined,
  'wind' => Icons.air,
  _ => Icons.check_circle_outline,
};

/// WMO weather code to an icon.
IconData weatherIcon(int code) {
  if (code == 0) return Icons.wb_sunny_outlined;
  if (code <= 2) return Icons.wb_cloudy_outlined;
  if (code == 3 || code == 45 || code == 48) return Icons.cloud_outlined;
  if ((code >= 71 && code <= 77) || code == 85 || code == 86) return Icons.ac_unit;
  if (code >= 95) return Icons.flash_on;
  return Icons.umbrella_outlined;
}

/// The whole review as one picture: the trail's shape, the numbers, the chance of success, the best
/// day and time, the week, and what to bring. This widget is what "Export PNG" photographs.
class ReviewInfographic extends StatelessWidget {
  const ReviewInfographic({super.key, required this.trail, required this.review, this.now});

  final Trail trail;
  final AiReview review;

  /// The current time, for deciding whether the week is over. Defaults to the clock.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final t = I18n.t;
    final p = ReviewPalette.of(context);
    final stats = computeStats(trail.coordinates);
    final prob = review.successProbability;
    final outdated = review.isWeekOver(now ?? DateTime.now());
    return Container(
      color: p.paper,
      child: DefaultTextStyle(
        style: TextStyle(color: p.ink, fontSize: 14, height: 1.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: name, place, the track's outline and its numbers.
            Container(
              color: p.header,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trail.name,
                              style: TextStyle(
                                color: p.onHeader,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                            if (review.place != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(review.place!, style: TextStyle(color: p.onHeaderMuted, fontSize: 13)),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(width: 96, height: 96, child: CustomPaint(painter: _TrackPainter(trail.coordinates, p))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _HeaderStat(p, t('common.distance'), formatDistance(stats.distanceM)),
                      _HeaderStat(p, t('detail.gain'), formatElevation(stats.elevationGainM, signed: true)),
                      _HeaderStat(p, t('detail.highest'), formatElevation(stats.highestM)),
                      _HeaderStat(p, t('common.duration'), formatDuration(stats.durationMs)),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (review.summary.isNotEmpty) Text(review.summary),
                  if (review.successCurve.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _SectionHeader(p, t('ai.info.successTitle')),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (prob != null)
                          Text(
                            '${prob.round()}%',
                            style: TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              color: p.score(prob),
                              height: 1,
                            ),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t('ai.info.successForYou'), style: TextStyle(color: p.muted, fontSize: 13)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 150,
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _CurvePainter(review.successCurve, review.hikerLevel, prob, t('ai.info.you'), p),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(t('ai.info.successAxisX'), style: TextStyle(color: p.muted, fontSize: 12)),
                    ),
                  ],
                  if (review.bestDay != null || review.week.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(p, t('ai.info.bestTitle')),
                    const SizedBox(height: 8),
                    if (outdated) ...[_OutdatedBanner(p, t('ai.info.weekOutdated')), const SizedBox(height: 10)],
                    Opacity(
                      opacity: outdated ? 0.5 : 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (review.bestDay != null) _BestCard(p, review),
                          if (review.week.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            _WeekStrip(p, review.week, review.bestDay),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (review.waterLiters != null || review.gear.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(p, t('ai.info.gearTitle')),
                    const SizedBox(height: 8),
                    if (review.waterLiters != null)
                      _GearRow(
                        p,
                        icon: Icons.water_drop_outlined,
                        title: t('ai.info.water', {'liters': review.waterLiters!.toStringAsFixed(1)}),
                        reason: '',
                        essential: true,
                      ),
                    for (final g in review.gear)
                      _GearRow(p, icon: _gearIcon(g.icon), title: g.item, reason: g.reason, essential: g.essential),
                  ],
                  if (review.tips.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(p, t('ai.info.tipsTitle')),
                    const SizedBox(height: 6),
                    for (final tip in review.tips)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(Icons.lightbulb_outline, size: 16, color: p.amber),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(tip)),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 18),
                  Divider(height: 1, color: p.line),
                  const SizedBox(height: 8),
                  Text(
                    t('ai.info.generated', {
                      'model': review.model.isEmpty ? 'Gemini' : review.model,
                      'date': DateFormat.yMMMd(I18n.locale).format(review.createdAt.toLocal()),
                    }),
                    style: TextStyle(color: p.muted, fontSize: 11),
                  ),
                  Text(t('ai.info.disclaimer'), style: TextStyle(color: p.muted, fontSize: 11)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  const _HeaderStat(this.p, this.label, this.value);

  final ReviewPalette p;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: p.onHeaderMuted, fontSize: 11)),
        Text(
          value,
          style: TextStyle(color: p.onHeader, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.p, this.text);

  final ReviewPalette p;
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: p.brand),
  );
}

class _BestCard extends StatelessWidget {
  const _BestCard(this.p, this.review);

  final ReviewPalette p;
  final AiReview review;

  @override
  Widget build(BuildContext context) {
    final day = DateTime.tryParse(review.bestDay!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.brandTint, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_available, color: p.brand, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  day == null ? review.bestDay! : DateFormat.MMMEd(I18n.locale).format(day),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              if (review.bestStartTime != null) ...[
                Icon(Icons.schedule, color: p.brand, size: 22),
                const SizedBox(width: 4),
                Text(
                  review.bestStartTime!,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.brand),
                ),
              ],
            ],
          ),
          if (review.bestWindowReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(review.bestWindowReason, style: const TextStyle(fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

/// "This week is over": shown above the week strip once every day of it is in the past.
class _OutdatedBanner extends StatelessWidget {
  const _OutdatedBanner(this.p, this.text);

  final ReviewPalette p;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.amberTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.amberLine),
      ),
      child: Row(
        children: [
          Icon(Icons.history, size: 18, color: p.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: p.amber, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  const _WeekStrip(this.p, this.week, this.bestDay);

  final ReviewPalette p;
  final List<WeekDay> week;
  final String? bestDay;

  @override
  Widget build(BuildContext context) {
    const barMax = 64.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final d in week)
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: d.date == bestDay ? p.brand : p.line, width: d.date == bestDay ? 2 : 1),
              ),
              child: Column(
                children: [
                  Text(
                    DateTime.tryParse(d.date) == null ? '' : DateFormat.E(I18n.locale).format(DateTime.parse(d.date)),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: p.muted),
                  ),
                  const SizedBox(height: 4),
                  Icon(d.weather == null ? Icons.remove : weatherIcon(d.weather!.code), size: 18, color: p.ink),
                  Text(
                    d.weather == null ? '' : '${d.weather!.tMaxC.round()}°',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    d.weather == null ? '' : '${d.weather!.precipProbPct.round()}%',
                    style: TextStyle(fontSize: 10, color: p.muted),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: barMax,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: 14,
                        height: math.max(4, barMax * d.score / 100),
                        decoration: BoxDecoration(color: p.score(d.score), borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${d.score}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _GearRow extends StatelessWidget {
  const _GearRow(this.p, {required this.icon, required this.title, required this.reason, required this.essential});

  final ReviewPalette p;
  final IconData icon;
  final String title;
  final String reason;
  final bool essential;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: essential ? p.amberTint : p.paper,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: essential ? p.amberLine : p.line),
    ),
    child: Row(
      children: [
        Icon(icon, size: 22, color: essential ? p.amber : p.brand),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (reason.isNotEmpty) Text(reason, style: TextStyle(fontSize: 12, color: p.muted)),
            ],
          ),
        ),
        if (essential)
          Text(
            I18n.t('ai.info.essential'),
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: p.amber),
          ),
      ],
    ),
  );
}

/// The outline of the trail, drawn without a map so it looks the same offline and in the export.
class _TrackPainter extends CustomPainter {
  _TrackPainter(this.coords, this.p);

  final List<GpsCoordinate> coords;
  final ReviewPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    if (coords.length < 2) return;
    final step = math.max(1, coords.length ~/ 400);
    final pts = [for (var i = 0; i < coords.length; i += step) coords[i], coords.last];
    final midLat = pts.map((c) => c.latitude).reduce((a, b) => a + b) / pts.length;
    final k = math.cos(midLat * math.pi / 180);
    final xs = [for (final c in pts) c.longitude * k];
    final ys = [for (final c in pts) -c.latitude];
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    final w = math.max(maxX - minX, 1e-9), h = math.max(maxY - minY, 1e-9);
    const pad = 8.0;
    final scale = math.min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final dx = (size.width - w * scale) / 2, dy = (size.height - h * scale) / 2;
    Offset at(int i) => Offset(dx + (xs[i] - minX) * scale, dy + (ys[i] - minY) * scale);

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < pts.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = p.onHeader
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(0), 4, Paint()..color = const Color(0xFF8BE3A8));
    canvas.drawCircle(at(pts.length - 1), 4, Paint()..color = const Color(0xFFFFB4AB));
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.coords != coords || old.p != p;
}

/// Chance of success against the hiker's level, with a marker where this hiker stands.
class _CurvePainter extends CustomPainter {
  _CurvePainter(this.curve, this.level, this.probability, this.youLabel, this.p);

  final ReviewPalette p;
  final List<SuccessPoint> curve;
  final double level;
  final double? probability;
  final String youLabel;

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    required Color color,
    double size = 10,
    bool bold = false,
    bool centered = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, centered ? Offset(at.dx - tp.width / 2, at.dy) : at);
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 30.0, bottom = 6.0, top = 14.0;
    final plot = Rect.fromLTRB(left, top, size.width - 8, size.height - bottom);
    Offset pt(double lvl, double p) => Offset(plot.left + plot.width * lvl / 100, plot.bottom - plot.height * p / 100);

    final grid = Paint()
      ..color = p.line
      ..strokeWidth = 1;
    for (final pr in [0.0, 50.0, 100.0]) {
      canvas.drawLine(pt(0, pr), pt(100, pr), grid);
      _label(canvas, '${pr.round()}%', Offset(0, pt(0, pr).dy - 6), color: p.muted);
    }

    final line = Path()
      ..moveTo(pt(curve.first.level, curve.first.probability).dx, pt(curve.first.level, curve.first.probability).dy);
    for (final c in curve.skip(1)) {
      final o = pt(c.level, c.probability);
      line.lineTo(o.dx, o.dy);
    }
    final area = Path.from(line)
      ..lineTo(pt(curve.last.level, 0).dx, plot.bottom)
      ..lineTo(pt(curve.first.level, 0).dx, plot.bottom)
      ..close();
    canvas.drawPath(area, Paint()..color = p.brandTint);
    canvas.drawPath(
      line,
      Paint()
        ..color = p.brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final prob = probability;
    if (prob != null) {
      final m = pt(level, prob);
      canvas.drawLine(
        Offset(m.dx, m.dy),
        Offset(m.dx, plot.bottom),
        Paint()
          ..color = p.ink
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(m, 7, Paint()..color = p.paper);
      canvas.drawCircle(m, 5, Paint()..color = p.score(prob));
      final labelX = m.dx.clamp(plot.left + 14, plot.right - 14).toDouble();
      _label(
        canvas,
        youLabel,
        Offset(labelX, math.max(0, m.dy - 22)),
        color: p.ink,
        size: 11,
        bold: true,
        centered: true,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.curve != curve ||
      old.level != level ||
      old.probability != probability ||
      old.youLabel != youLabel ||
      old.p != p;
}
