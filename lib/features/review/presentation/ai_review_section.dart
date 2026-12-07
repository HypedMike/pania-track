import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai/gemini_key.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/ui/toast.dart';
import '../../../core/ui/widgets.dart';
import '../../trail/domain/trail.dart';
import '../application/review_controller.dart';
import '../data/review_export.dart';
import 'review_infographic.dart';

/// The body of the trail's overview page: the "Review with AI" button, then the saved review as an
/// infographic with "Re-elaborate", "Refresh the week" and "Export PNG". Shows nothing unless the feature is on and a key is saved.
class AiReviewSection extends ConsumerStatefulWidget {
  const AiReviewSection({super.key, required this.trail});

  final Trail trail;

  @override
  ConsumerState<AiReviewSection> createState() => _AiReviewSectionState();
}

class _AiReviewSectionState extends ConsumerState<AiReviewSection> {
  final _boundary = GlobalKey();
  bool _exporting = false;

  Future<void> _export() async {
    final t = ref.read(tProvider);
    final render = _boundary.currentContext?.findRenderObject();
    if (render is! RenderRepaintBoundary) return;
    setState(() => _exporting = true);
    try {
      await shareReviewPng(widget.trail, render);
    } catch (e) {
      AppToast.show(t('ai.exportFailed', {'error': '$e'.replaceFirst('Exception: ', '')}), level: ToastLevel.error);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(aiReviewAvailableProvider)) return const SizedBox.shrink();
    final t = ref.watch(tProvider);
    final id = widget.trail.id;
    final job = ref.watch(reviewControllerProvider.select((m) => m[id]));
    final review = ref.watch(storedReviewProvider(id)).value;
    final loading = job?.loading ?? false;
    void generate() => ref.read(reviewControllerProvider.notifier).generate(widget.trail);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (review == null && !loading)
          PrimaryButton(icon: Icons.auto_awesome, label: t('ai.review'), onPressed: generate),
        if (loading)
          Panel(
            child: Row(
              spacing: 12,
              children: [
                const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                Expanded(child: Text(t(job?.weekOnly == true ? 'ai.refreshingWeek' : 'ai.working'))),
              ],
            ),
          ),
        if (job?.error != null) ErrorText(job!.error!),
        if (review != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: RepaintBoundary(
              key: _boundary,
              child: ReviewInfographic(trail: widget.trail, review: review),
            ),
          ),
          if (review.week.isNotEmpty)
            SecondaryButton(
              icon: Icons.event_repeat_outlined,
              label: t('ai.refreshWeek'),
              onPressed: loading ? null : () => ref.read(reviewControllerProvider.notifier).refreshWeek(widget.trail),
            ),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: SecondaryButton(
                  icon: Icons.refresh,
                  label: t('ai.reelaborate'),
                  onPressed: loading ? null : generate,
                ),
              ),
              Expanded(
                child: PrimaryButton(
                  icon: Icons.image_outlined,
                  label: t('ai.exportPng'),
                  onPressed: loading || _exporting ? null : _export,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
