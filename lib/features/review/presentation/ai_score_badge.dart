import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai/gemini_key.dart';
import '../application/review_controller.dart';
import 'review_infographic.dart';

/// A small "✨ 87%" chip with the chance of success from the trail's saved AI review. Shows
/// nothing when the feature is off or the trail has no review yet.
class AiScoreBadge extends ConsumerWidget {
  const AiScoreBadge({super.key, required this.trailId});

  final String trailId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(aiReviewAvailableProvider)) return const SizedBox.shrink();
    final prob = ref.watch(storedReviewProvider(trailId)).value?.successProbability;
    if (prob == null) return const SizedBox.shrink();
    final color = ReviewPalette.of(context).score(prob);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            '${prob.round()}%',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }
}
