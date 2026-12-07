import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/i18n/i18n.dart';
import '../../../core/router/nav.dart';
import '../../../core/ui/widgets.dart';
import '../../trail/application/trail_controller.dart';
import 'ai_review_section.dart';

/// The AI overview of one trail, opened from the "Overview" button on the trail's page.
class TrailOverviewView extends ConsumerWidget {
  const TrailOverviewView({super.key, required this.trailId});

  final String trailId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final trail = ref.watch(trailProvider(trailId));
    return PageScaffold(
      onBack: context.goBack,
      backLabel: trail?.name ?? t('detail.trails'),
      title: t('ai.overview'),
      body: trail == null
          ? Padding(padding: const EdgeInsets.all(20), child: Text(t('detail.notFound')))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [AiReviewSection(trail: trail)],
            ),
    );
  }
}
