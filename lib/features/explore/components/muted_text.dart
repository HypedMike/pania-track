import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Secondary status text (searching, location denied, nothing found).
class MutedText extends StatelessWidget {
  const MutedText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: TextStyle(fontSize: 14, color: context.colors.muted));
}
