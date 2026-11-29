import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/gps/gps_service.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/router/nav.dart';
import '../../../core/router/routes.dart';
import '../../../core/ui/widgets.dart';
import '../application/explore_controller.dart';
import '../components/filters_panel.dart';
import '../components/map_section.dart';
import '../components/muted_text.dart';
import '../components/search_error.dart';
import '../components/trail_result_card.dart';
import 'explore_full_screen_map.dart';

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

  /// Finds the user and searches around them. Returns null when the position is not available.
  Future<LatLng?> _useMyLocation() async {
    setState(() => _locationFailed = false);
    try {
      await GpsService.ensurePermission();
      final p = await GpsService.currentPosition();
      if (!mounted) return null;
      final me = LatLng(p.latitude, p.longitude);
      setState(() => _me = me);
      ref.read(exploreProvider.notifier).search(SearchCenter(p.latitude, p.longitude));
      return me;
    } catch (_) {
      if (mounted) setState(() => _locationFailed = true);
      return null;
    }
  }

  void _openFullScreen() => showExploreFullScreenMap(
    context,
    me: _me,
    onMyLocation: _useMyLocation,
    onOpenTrail: (id) => context.goTo(Routes.exploreTrail(id)),
  );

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
        MapSection(
          t: t,
          results: state.results,
          selectedId: state.selectedId,
          me: _me,
          onSelect: controller.select,
          onCenter: (lat, lon) => _mapCenter = SearchCenter(lat, lon),
          onMyLocation: _useMyLocation,
          onSearchHere: _searchHere,
          onToggleExpanded: _openFullScreen,
        ),
        if (_locationFailed) MutedText(t('explore.locationDenied')),
        FiltersPanel(t: t, filters: state.filters, onChanged: controller.setFilters),
        if (state.loading) MutedText(t('explore.searching')),
        if (!state.loading && state.error != null) SearchError(t: t, error: state.error!),
        if (!state.loading && state.error == null && state.searched && state.results.isEmpty)
          Panel(child: MutedText(t('explore.empty'))),
        if (!state.loading && state.results.isNotEmpty)
          Text(
            t('explore.results', {'n': state.results.length}),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        for (final r in state.results)
          TrailResultCard(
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
