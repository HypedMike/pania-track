import 'dart:math' as math;

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../trail/domain/gps_coordinate.dart';
import '../../trail/domain/trail.dart';
import '../domain/ai_review.dart';

// A fixed light palette: the picture is exported, and must look the same in light and dark mode.
const _paper = Color(0xFFFFFFFF);
const _ink = Color(0xFF162018);
const _muted = Color(0xFF5E6B62);
const _line = Color(0xFFE3E8E4);
const _brand = Color(0xFF1F6B45);
const _brandTint = Color(0xFFE5F1EA);
const _amber = Color(0xFFB45309);
const _amberTint = Color(0xFFFEF3E2);
const _red = Color(0xFFB3261E);

Color _scoreColor(num v) => v >= 70 ? _brand : (v >= 40 ? _amber : _red);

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
  const ReviewInfographic({super.key, required this.trail, required this.review});

  final Trail trail;
  final AiReview review;

  @override
  Widget build(BuildContext context) {
    final t = I18n.t;
    final stats = computeStats(trail.coordinates);
    final prob = review.successProbability;
    return Container(
      color: _paper,
      child: DefaultTextStyle(
        style: const TextStyle(color: _ink, fontSize: 14, height: 1.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: name, place, the track's outline and its numbers.
            Container(
              color: _brand,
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
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                            if (review.place != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  review.place!,
                                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(width: 96, height: 96, child: CustomPaint(painter: _TrackPainter(trail.coordinates))),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _HeaderStat(t('common.distance'), formatDistance(stats.distanceM)),
                      _HeaderStat(t('detail.gain'), formatElevation(stats.elevationGainM, signed: true)),
                      _HeaderStat(t('detail.highest'), formatElevation(stats.highestM)),
                      _HeaderStat(t('common.duration'), formatDuration(stats.durationMs)),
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
                    _SectionHeader(t('ai.info.successTitle')),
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
                              color: _scoreColor(prob),
                              height: 1,
                            ),
                          ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(t('ai.info.successForYou'), style: const TextStyle(color: _muted, fontSize: 13)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 150,
                      child: CustomPaint(
                        size: Size.infinite,
                        painter: _CurvePainter(review.successCurve, review.hikerLevel, prob, t('ai.info.you')),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(t('ai.info.successAxisX'), style: const TextStyle(color: _muted, fontSize: 12)),
                    ),
                  ],
                  if (review.bestDay != null || review.week.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(t('ai.info.bestTitle')),
                    const SizedBox(height: 8),
                    if (review.bestDay != null) _BestCard(review),
                    if (review.week.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _WeekStrip(review.week, review.bestDay),
                    ],
                  ],
                  if (review.waterLiters != null || review.gear.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(t('ai.info.gearTitle')),
                    const SizedBox(height: 8),
                    if (review.waterLiters != null)
                      _GearRow(
                        icon: Icons.water_drop_outlined,
                        title: t('ai.info.water', {'liters': review.waterLiters!.toStringAsFixed(1)}),
                        reason: '',
                        essential: true,
                      ),
                    for (final g in review.gear)
                      _GearRow(icon: _gearIcon(g.icon), title: g.item, reason: g.reason, essential: g.essential),
                  ],
                  if (review.tips.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _SectionHeader(t('ai.info.tipsTitle')),
                    const SizedBox(height: 6),
                    for (final tip in review.tips)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(Icons.lightbulb_outline, size: 16, color: _amber),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(tip)),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 18),
                  const Divider(height: 1, color: _line),
                  const SizedBox(height: 8),
                  Text(
                    t('ai.info.generated', {
                      'model': review.model.isEmpty ? 'Gemini' : review.model,
                      'date': DateFormat.yMMMd(I18n.locale).format(review.createdAt.toLocal()),
                    }),
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                  Text(t('ai.info.disclaimer'), style: const TextStyle(color: _muted, fontSize: 11)),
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
  const _HeaderStat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11)),
        Text(
          value,
          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8, color: _brand),
  );
}

class _BestCard extends StatelessWidget {
  const _BestCard(this.review);

  final AiReview review;

  @override
  Widget build(BuildContext context) {
    final day = DateTime.tryParse(review.bestDay!);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: _brandTint, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_available, color: _brand, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  day == null ? review.bestDay! : DateFormat.MMMEd(I18n.locale).format(day),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              if (review.bestStartTime != null) ...[
                const Icon(Icons.schedule, color: _brand, size: 22),
                const SizedBox(width: 4),
                Text(
                  review.bestStartTime!,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: _brand),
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

class _WeekStrip extends StatelessWidget {
  const _WeekStrip(this.week, this.bestDay);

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
                border: Border.all(color: d.date == bestDay ? _brand : _line, width: d.date == bestDay ? 2 : 1),
              ),
              child: Column(
                children: [
                  Text(
                    DateTime.tryParse(d.date) == null ? '' : DateFormat.E(I18n.locale).format(DateTime.parse(d.date)),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _muted),
                  ),
                  const SizedBox(height: 4),
                  Icon(d.weather == null ? Icons.remove : weatherIcon(d.weather!.code), size: 18, color: _ink),
                  Text(
                    d.weather == null ? '' : '${d.weather!.tMaxC.round()}°',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    d.weather == null ? '' : '${d.weather!.precipProbPct.round()}%',
                    style: const TextStyle(fontSize: 10, color: _muted),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: barMax,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        width: 14,
                        height: math.max(4, barMax * d.score / 100),
                        decoration: BoxDecoration(color: _scoreColor(d.score), borderRadius: BorderRadius.circular(4)),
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
  const _GearRow({required this.icon, required this.title, required this.reason, required this.essential});

  final IconData icon;
  final String title;
  final String reason;
  final bool essential;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: essential ? _amberTint : _paper,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: essential ? const Color(0xFFF3D3A0) : _line),
    ),
    child: Row(
      children: [
        Icon(icon, size: 22, color: essential ? _amber : _brand),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (reason.isNotEmpty) Text(reason, style: const TextStyle(fontSize: 12, color: _muted)),
            ],
          ),
        ),
        if (essential)
          Text(
            I18n.t('ai.info.essential'),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _amber),
          ),
      ],
    ),
  );
}

/// The outline of the trail, drawn without a map so it looks the same offline and in the export.
class _TrackPainter extends CustomPainter {
  _TrackPainter(this.coords);

  final List<GpsCoordinate> coords;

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
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(at(0), 4, Paint()..color = const Color(0xFF8BE3A8));
    canvas.drawCircle(at(pts.length - 1), 4, Paint()..color = const Color(0xFFFFB4AB));
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.coords != coords;
}

/// Chance of success against the hiker's level, with a marker where this hiker stands.
class _CurvePainter extends CustomPainter {
  _CurvePainter(this.curve, this.level, this.probability, this.youLabel);

  final List<SuccessPoint> curve;
  final double level;
  final double? probability;
  final String youLabel;

  void _label(
    Canvas canvas,
    String text,
    Offset at, {
    Color color = _muted,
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
      ..color = _line
      ..strokeWidth = 1;
    for (final p in [0.0, 50.0, 100.0]) {
      canvas.drawLine(pt(0, p), pt(100, p), grid);
      _label(canvas, '${p.round()}%', Offset(0, pt(0, p).dy - 6));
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
    canvas.drawPath(area, Paint()..color = _brandTint);
    canvas.drawPath(
      line,
      Paint()
        ..color = _brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final p = probability;
    if (p != null) {
      final m = pt(level, p);
      canvas.drawLine(
        Offset(m.dx, m.dy),
        Offset(m.dx, plot.bottom),
        Paint()
          ..color = _ink
          ..strokeWidth = 1.5,
      );
      canvas.drawCircle(m, 7, Paint()..color = _paper);
      canvas.drawCircle(m, 5, Paint()..color = _scoreColor(p));
      final labelX = m.dx.clamp(plot.left + 14, plot.right - 14).toDouble();
      _label(
        canvas,
        youLabel,
        Offset(labelX, math.max(0, m.dy - 22)),
        color: _ink,
        size: 11,
        bold: true,
        centered: true,
      );
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.curve != curve || old.level != level || old.probability != probability || old.youLabel != youLabel;
}
