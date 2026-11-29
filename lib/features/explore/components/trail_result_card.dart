import 'package:material_ui/material_ui.dart';

import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';
import '../data/explore_api.dart';
import '../presentation/difficulty_badge.dart';

/// One shared trail in the results list; highlighted when selected on the map.
class TrailResultCard extends StatelessWidget {
  const TrailResultCard({
    super.key,
    required this.t,
    required this.trail,
    required this.selected,
    required this.onTap,
    required this.onFocused,
  });

  final TFunction t;
  final SharedTrail trail;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onFocused;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final r = trail;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      onFocusChange: (focused) {
        if (focused) onFocused();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? c.brandFg : c.line, width: selected ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              '${formatDistance(r.distanceM)} · ${t('explore.away', {'n': r.awayKm.toStringAsFixed(1)})} · '
              '${r.authorName != null ? t('explore.by', {'name': r.authorName}) : t('explore.anonymous')}',
              style: TextStyle(fontSize: 13, color: c.muted),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                DifficultyBadge(r.difficulty, t: t),
                const SizedBox(width: 8),
                Pill(t('activity.${r.activity.name}')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
