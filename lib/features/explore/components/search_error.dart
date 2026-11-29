import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/router/nav.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';

/// A failed search, with a shortcut to the relay settings.
class SearchError extends StatelessWidget {
  const SearchError({super.key, required this.t, required this.error});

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
