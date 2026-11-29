import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/gps/gps_service.dart';
import '../../../core/gps/trail_stats.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/rust/analysis/geo.dart';
import '../../../core/router/nav.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';
import '../application/explore_controller.dart';
import '../data/explore_api.dart';
import 'difficulty_badge.dart';
import 'explore_map.dart';

/// Map and list of trails other people shared near you.
class ExploreView extends ConsumerStatefulWidget {
  const ExploreView({super.key});

  @override
  ConsumerState<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends ConsumerState<ExploreView> {
  LatLng? _me;
  bool _locationFailed = false;
  SearchCenter? _mapCenter;

  @override
  void initState() {
    super.initState();
    // First visit: search around the user. Later visits keep the previous results.
    if (ref.read(exploreProvider).center == null) Future.microtask(_useMyLocation);
  }

  Future<void> _useMyLocation() async {
    setState(() => _locationFailed = false);
    try {
      await GpsService.ensurePermission();
      final p = await GpsService.currentPosition();
      if (!mounted) return;
      setState(() => _me = LatLng(p.latitude, p.longitude));
      ref.read(exploreProvider.notifier).search(SearchCenter(p.latitude, p.longitude));
    } catch (_) {
      if (mounted) setState(() => _locationFailed = true);
    }
  }

  void _searchHere() {
    final center = _mapCenter;
    if (center != null) ref.read(exploreProvider.notifier).search(center);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final state = ref.watch(exploreProvider);
    final controller = ref.read(exploreProvider.notifier);

    return PageColumn(
      gap: 16,
      children: [
        LargeTitle(t('explore.title'), subtitle: t('explore.subtitle')),
        _MapSection(
          t: t,
          results: state.results,
          selectedId: state.selectedId,
          me: _me,
          onSelect: controller.select,
          onCenter: (lat, lon) => _mapCenter = SearchCenter(lat, lon),
          onMyLocation: _useMyLocation,
          onSearchHere: _searchHere,
        ),
        if (_locationFailed) _MutedText(t('explore.locationDenied')),
        _FiltersPanel(t: t, filters: state.filters, onChanged: controller.setFilters),
        if (state.loading) _MutedText(t('explore.searching')),
        if (!state.loading && state.error != null) _SearchError(t: t, error: state.error!),
        if (!state.loading && state.error == null && state.searched && state.results.isEmpty)
          Panel(child: _MutedText(t('explore.empty'))),
        if (!state.loading && state.results.isNotEmpty)
          Text(
            t('explore.results', {'n': state.results.length}),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        for (final r in state.results)
          _TrailResultCard(
            t: t,
            trail: r,
            selected: r.eventId == state.selectedId,
            onTap: () => context.goTo(Routes.exploreTrail(r.eventId)),
            onFocused: () => controller.select(r.eventId),
          ),
      ],
    );
  }
}

/// The map of results with the "my location" and "search here" buttons on top.
class _MapSection extends StatelessWidget {
  const _MapSection({
    required this.t,
    required this.results,
    required this.selectedId,
    required this.me,
    required this.onSelect,
    required this.onCenter,
    required this.onMyLocation,
    required this.onSearchHere,
  });

  final TFunction t;
  final List<SharedTrail> results;
  final String? selectedId;
  final LatLng? me;
  final ValueChanged<String?> onSelect;
  final void Function(double lat, double lon) onCenter;
  final VoidCallback onMyLocation;
  final VoidCallback onSearchHere;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: (MediaQuery.of(context).size.height * 0.4).clamp(256, 480),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: ExploreMap(
                results: results,
                selectedId: selectedId,
                me: me,
                onSelect: onSelect,
                onCenter: onCenter,
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _MapButton(label: t('explore.myLocation'), onPressed: onMyLocation, filled: false),
                  _MapButton(label: t('explore.searchHere'), onPressed: onSearchHere, filled: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.label, required this.onPressed, required this.filled});

  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: filled ? c.brand : c.surface,
      elevation: 2,
      shape: StadiumBorder(side: filled ? BorderSide.none : BorderSide(color: c.lineStrong)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: filled ? Colors.white : c.ink),
          ),
        ),
      ),
    );
  }
}

/// Radius, length, activity and difficulty filters.
class _FiltersPanel extends StatelessWidget {
  const _FiltersPanel({required this.t, required this.filters, required this.onChanged});

  final TFunction t;
  final ExploreFilters filters;
  final ValueChanged<ExploreFilters> onChanged;

  void _toggleDifficulty(Difficulty d) => onChanged(
    filters.copyWith(
      difficulty: filters.difficulty.contains(d)
          ? [
              for (final x in filters.difficulty)
                if (x != d) x,
            ]
          : [...filters.difficulty, d],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final f = filters;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChipRow<int>(
            label: t('explore.within'),
            options: [
              for (final n in radiiKm) (n, t('explore.km', {'n': n})),
            ],
            selected: [f.radiusKm],
            onToggle: (n) => onChanged(f.copyWith(radiusKm: n)),
          ),
          const SizedBox(height: 12),
          ChipRow<LengthFilter>(
            label: t('explore.length'),
            options: [for (final l in LengthFilter.values) (l, t(l.labelKey))],
            selected: [f.length],
            onToggle: (l) => onChanged(f.copyWith(length: l)),
          ),
          const SizedBox(height: 12),
          ChipRow<Activity?>(
            label: t('explore.activity'),
            options: [
              (null, t('explore.activityAll')),
              (Activity.foot, t('activity.foot')),
              (Activity.bike, t('activity.bike')),
            ],
            selected: [f.activity],
            onToggle: (a) => onChanged(f.copyWith(activity: () => a)),
          ),
          const SizedBox(height: 12),
          ChipRow<Difficulty>(
            label: t('explore.difficulty'),
            options: [for (final d in Difficulty.values) (d, t('difficulty.${d.name}'))],
            selected: f.difficulty,
            onToggle: _toggleDifficulty,
          ),
        ],
      ),
    );
  }
}

/// A failed search, with a shortcut to the relay settings.
class _SearchError extends StatelessWidget {
  const _SearchError({required this.t, required this.error});

  final TFunction t;
  final String error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.warnTint, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('explore.error', {'error': error}), style: TextStyle(fontSize: 14, color: c.warnInk)),
          TextButton(
            onPressed: () => context.goTo(Routes.nostrSettings),
            child: Text(t('explore.relaySettings')),
          ),
        ],
      ),
    );
  }
}

/// One shared trail in the results list; highlighted when selected on the map.
class _TrailResultCard extends StatelessWidget {
  const _TrailResultCard({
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

class _MutedText extends StatelessWidget {
  const _MutedText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: 14, color: context.colors.muted));
}
