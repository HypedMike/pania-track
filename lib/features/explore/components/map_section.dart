import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';
import '../data/explore_api.dart';
import '../presentation/explore_map.dart';

/// The map of results with the "my location", "search here" and full-screen buttons on top.
///
/// Inline it is a rounded box of fixed height; when [expanded] it fills its parent and keeps
/// its buttons clear of the system bars.
class MapSection extends StatelessWidget {
  const MapSection({
    super.key,
    required this.t,
    required this.results,
    required this.selectedId,
    required this.me,
    required this.onSelect,
    required this.onCenter,
    required this.onMyLocation,
    required this.onSearchHere,
    required this.onToggleExpanded,
    this.expanded = false,
    this.footer,
  });

  final TFunction t;
  final List<SharedTrail> results;
  final String? selectedId;
  final LatLng? me;
  final ValueChanged<String?> onSelect;
  final void Function(double lat, double lon) onCenter;
  final VoidCallback onMyLocation;
  final VoidCallback onSearchHere;
  final VoidCallback onToggleExpanded;
  final bool expanded;

  /// Shown above the bottom buttons, e.g. the selected trail.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final insets = expanded ? MediaQuery.paddingOf(context) : EdgeInsets.zero;
    final map = Stack(
      children: [
        Positioned.fill(
          child: ExploreMap(results: results, selectedId: selectedId, me: me, onSelect: onSelect, onCenter: onCenter),
        ),
        Positioned(
          top: 12 + insets.top,
          right: 12 + insets.right,
          child: RoundIconButton(
            icon: expanded ? Icons.fullscreen_exit : Icons.fullscreen,
            tooltip: expanded ? t('explore.exitFullScreen') : t('explore.fullScreen'),
            onPressed: onToggleExpanded,
          ),
        ),
        Positioned(
          left: 12 + insets.left,
          right: 12 + insets.right,
          bottom: 12 + insets.bottom,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (footer != null) ...[footer!, const SizedBox(height: 12)],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _MapButton(label: t('explore.myLocation'), onPressed: onMyLocation, filled: false),
                  _MapButton(label: t('explore.searchHere'), onPressed: onSearchHere, filled: true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    if (expanded) return map;
    return SizedBox(
      height: (MediaQuery.of(context).size.height * 0.4).clamp(256, 480),
      child: ClipRRect(borderRadius: BorderRadius.circular(16), child: map),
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
