import 'package:material_ui/material_ui.dart';
import 'package:pania/core/ui/Select.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/rust/analysis/geo.dart';
import '../../../core/ui/widgets.dart';
import '../application/explore_controller.dart';
import '../data/explore_api.dart';

/// Radius, length, activity and difficulty filters.
class FiltersPanel extends StatelessWidget {
  const FiltersPanel({super.key, required this.t, required this.filters, required this.onChanged});

  final TFunction t;
  final ExploreFilters filters;
  final ValueChanged<ExploreFilters> onChanged;

  @override
  Widget build(BuildContext context) {
    final f = filters;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Select<int>(
            optionName: t('explore.within'),
            options: {for (final n in radiiKm) n: t('explore.km', {'n': n})},
            optionValue: f.radiusKm,
            onChanged: (n) => onChanged(f.copyWith(radiusKm: n)),
          ),
          const SizedBox(height: 12),
          Select<LengthFilter>(
            optionName: t('explore.length'),
            options: {for (final l in LengthFilter.values) l: t(l.labelKey)},
            optionValue: f.length,
            onChanged: (l) => onChanged(f.copyWith(length: l)),
          ),
          const SizedBox(height: 12),
          Select<Activity?>(
            optionName: t('explore.activity'),
            options: {
              null: t('explore.activityAll'),
              Activity.foot: t('activity.foot'),
              Activity.bike: t('activity.bike'),
            },
            optionValue: f.activity,
            onChanged: (a) => onChanged(f.copyWith(activity: () => a)),
          ),
          const SizedBox(height: 12),
          // One difficulty at a time; null ("Any") is an empty filter.
          Select<Difficulty?>(
            optionName: t('explore.difficulty'),
            options: {
              null: t('explore.difficultyAny'),
              for (final d in Difficulty.values) d: t('difficulty.${d.name}'),
            },
            optionValue: f.difficulty.length == 1 ? f.difficulty.single : null,
            onChanged: (d) => onChanged(f.copyWith(difficulty: d == null ? [] : [d])),
          ),
        ],
      ),
    );
  }
}
