import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// A labelled dropdown over [options] (value → text shown), with [optionValue] selected.
///
/// Looks like the app's text fields (see `LabeledField` and the theme's input decoration):
/// label above, filled surface, `lineStrong` border, 14 px corners.
class Select<T> extends StatelessWidget {
  const Select({super.key, required this.options, required this.optionValue, required this.optionName, this.onChanged});

  final Map<T, String> options;
  final T optionValue;

  /// The label shown above the dropdown.
  final String optionName;

  /// Null disables the dropdown.
  final ValueChanged<T>? onChanged;

  List<DropdownMenuItem<T>> formatOptions() => [
    for (final e in options.entries) DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    final textStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: enabled ? c.ink : c.muted);
    // DropdownButton shows nothing when its value is null, so a null option
    // (like "All") is shown through the hint instead.
    final nullLabel = optionValue == null && options.containsKey(optionValue) ? options[optionValue] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(optionName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        // InputDecorator picks up the theme's field look (fill, border, padding).
        InputDecorator(
          isEmpty: false,
          decoration: InputDecoration(
            enabled: enabled,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: optionValue,
              isExpanded: true,
              isDense: true,
              items: formatOptions(),
              hint: nullLabel == null ? null : Text(nullLabel, style: textStyle),
              disabledHint: Text(options[optionValue] ?? '', style: textStyle),
              onChanged: onChanged == null ? null : (v) => onChanged(v as T),
              style: textStyle,
              icon: Icon(Icons.expand_more, color: c.muted),
              dropdownColor: c.surface,
              borderRadius: BorderRadius.circular(14),
              menuMaxHeight: 360,
            ),
          ),
        ),
      ],
    );
  }
}
