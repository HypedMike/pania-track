import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai/gemini_key.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/router/nav.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../trail/domain/trail.dart';
import '../application/review_controller.dart';
import 'review_infographic.dart';

/// "Overview" on a trail's page: opens the AI overview. Once a review exists it previews the
/// chance of success. Shows nothing unless the AI feature is on and a key is saved.
class AiOverviewButton extends ConsumerWidget {
  const AiOverviewButton({super.key, required this.trail});

  final Trail trail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(aiReviewAvailableProvider)) return const SizedBox.shrink();
    final t = ref.watch(tProvider);
    final c = context.colors;
    final prob = ref.watch(storedReviewProvider(trail.id)).value?.successProbability;
    final working = ref.watch(reviewControllerProvider.select((m) => m[trail.id]?.loading ?? false));
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
      ),
      onPressed: () => context.goTo(Routes.trailOverview(trail.id)),
      child: Row(
        spacing: 10,
        children: [
          Icon(Icons.auto_awesome, size: 20, color: prob == null ? c.muted : ReviewPalette.of(context).score(prob)),
          Text(t('ai.overview'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const Spacer(),
          if (working)
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          else if (prob != null)
            Flexible(
              child: Text(
                t('ai.overviewHint', {'percent': prob.round()}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: ReviewPalette.of(context).score(prob),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
