import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';
import '../application/explore_controller.dart';
import '../components/map_section.dart';
import '../components/trail_result_card.dart';

/// Opens the explore map over the whole screen, above the bottom navigation.
///
/// [onMyLocation] asks the explore screen for the user's position (and searches there); it
/// returns null when the position is not available. [onOpenTrail] opens a result once this
/// screen has closed.
Future<void> showExploreFullScreenMap(
  BuildContext context, {
  required LatLng? me,
  required Future<LatLng?> Function() onMyLocation,
  required ValueChanged<String> onOpenTrail,
}) async {
  final openId = await Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _ExploreFullScreenMap(me: me, onMyLocation: onMyLocation),
    ),
  );
  if (openId != null) onOpenTrail(openId);
}

class _ExploreFullScreenMap extends ConsumerStatefulWidget {
  const _ExploreFullScreenMap({required this.me, required this.onMyLocation});

  final LatLng? me;
  final Future<LatLng?> Function() onMyLocation;

  @override
  ConsumerState<_ExploreFullScreenMap> createState() => _ExploreFullScreenMapState();
}

class _ExploreFullScreenMapState extends ConsumerState<_ExploreFullScreenMap> {
  late LatLng? _me = widget.me;
  SearchCenter? _mapCenter;

  Future<void> _useMyLocation() async {
    final me = await widget.onMyLocation();
    if (!mounted) return;
    if (me == null) {
      showToast(context, ref.read(tProvider)('explore.locationDenied'));
    } else {
      setState(() => _me = me);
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
    final selected = state.results.where((r) => r.eventId == state.selectedId).firstOrNull;

    return Scaffold(
      backgroundColor: context.colors.map,
      body: MapSection(
        t: t,
        expanded: true,
        results: state.results,
        selectedId: state.selectedId,
        me: _me,
        onSelect: controller.select,
        onCenter: (lat, lon) => _mapCenter = SearchCenter(lat, lon),
        onMyLocation: _useMyLocation,
        onSearchHere: _searchHere,
        onToggleExpanded: () => Navigator.of(context).pop(),
        footer: selected == null
            ? null
            : TrailResultCard(
                t: t,
                trail: selected,
                selected: true,
                onTap: () => Navigator.of(context).pop(selected.eventId),
                onFocused: () {},
              ),
      ),
    );
  }
}
