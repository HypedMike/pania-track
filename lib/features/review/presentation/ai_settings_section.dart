import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai/gemini.dart';
import '../../../core/ai/gemini_key.dart';
import '../../../core/i18n/i18n.dart';
import '../../../core/settings/settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';

/// Settings block for the AI review: the Gemini API key, the model, and the on/off switch. The
/// switch only works while a key is saved.
class AiSettingsSection extends ConsumerStatefulWidget {
  const AiSettingsSection({super.key});

  @override
  ConsumerState<AiSettingsSection> createState() => _AiSettingsSectionState();
}

class _AiSettingsSectionState extends ConsumerState<AiSettingsSection> {
  final _key = TextEditingController();
  late final TextEditingController _model;
  bool _show = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _model = TextEditingController(text: ref.read(settingsProvider).aiModel);
  }

  @override
  void dispose() {
    _key.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(geminiKeyProvider.notifier).save(_key.text);
      _key.clear();
    } catch (e) {
      if (mounted) setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _onModelChanged(String value) {
    final model = value.trim();
    ref.read(settingsProvider.notifier).setAiModel(isValidModelName(model) ? model : defaultAiModel);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final c = context.colors;
    final s = ref.watch(settingsProvider);
    final key = ref.watch(geminiKeyProvider).value;
    final hasKey = key != null && key.isNotEmpty;
    final modelOk = isValidModelName(_model.text.trim());
    final muted = TextStyle(fontSize: 14, color: c.muted);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('settings.ai'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              Text(t('settings.aiHint'), style: muted),
            ],
          ),
          Text(hasKey ? t('ai.keySaved', {'hint': keyHint(key)}) : t('ai.keyNone'), style: muted),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: TextField(
                  controller: _key,
                  obscureText: !_show,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: t('ai.keyPlaceholder'),
                    suffixIcon: IconButton(
                      tooltip: t(_show ? 'ai.hideKey' : 'ai.showKey'),
                      icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
              ),
              SmallButton(
                primary: true,
                label: t('ai.keySave'),
                onPressed: _saving || _key.text.trim().isEmpty ? null : _saveKey,
              ),
            ],
          ),
          if (_error != null) ErrorText(_error!),
          if (hasKey)
            Align(
              alignment: Alignment.centerLeft,
              child: SmallButton(
                label: t('ai.keyRemove'),
                onPressed: () => ref.read(geminiKeyProvider.notifier).clear(),
              ),
            ),
          LabeledField(label: t('ai.modelLabel'), controller: _model, onChanged: _onModelChanged),
          Text(
            modelOk ? t('ai.modelHint', {'model': defaultAiModel}) : t('ai.error.model'),
            style: TextStyle(fontSize: 12, color: modelOk ? c.muted : c.danger),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('ai.enable'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    if (!hasKey) Text(t('ai.enableNeedsKey'), style: TextStyle(fontSize: 12, color: c.muted)),
                  ],
                ),
              ),
              Switch(
                value: s.aiEnabled && hasKey,
                onChanged: hasKey ? ref.read(settingsProvider.notifier).setAiEnabled : null,
              ),
            ],
          ),
          Text(t('ai.privacy'), style: TextStyle(fontSize: 12, color: c.muted)),
        ],
      ),
    );
  }
}
