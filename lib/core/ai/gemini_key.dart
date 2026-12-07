import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pania_native/pania_native.dart';

import '../i18n/i18n.dart';
import '../settings/settings.dart';

const String _secretName = 'pania.geminiApiKey';

/// The person's Gemini API key, kept in the Android Keystore (encrypted, never in the settings
/// file). The state is the key, or null when none is saved. Off Android there is no Keystore: the
/// key cannot be saved and reads as absent.
class GeminiKeyController extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async {
    try {
      final key = await PaniaNative.getSecret(_secretName);
      return key == null || key.isEmpty ? null : key;
    } catch (_) {
      return null;
    }
  }

  /// Saves [key]. Throws a readable [Exception] if it is empty or cannot be stored.
  Future<void> save(String key) async {
    final clean = key.trim();
    if (clean.isEmpty) throw Exception(I18n.t('ai.keyEmpty'));
    if (!PaniaNative.supported) throw Exception(I18n.t('ai.keyUnsupported'));
    try {
      await PaniaNative.setSecret(_secretName, clean);
    } catch (e) {
      throw Exception(I18n.t('ai.keySaveFailed', {'error': '$e'.replaceFirst('Exception: ', '')}));
    }
    state = AsyncData(clean);
  }

  /// Removes the key. The feature is switched off with it: it cannot run without one.
  Future<void> clear() async {
    try {
      await PaniaNative.deleteSecret(_secretName);
    } catch (_) {
      // Nothing was stored, or there is no Keystore.
    }
    ref.read(settingsProvider.notifier).setAiEnabled(false);
    state = const AsyncData(null);
  }
}

final geminiKeyProvider = AsyncNotifierProvider<GeminiKeyController, String?>(GeminiKeyController.new);

/// The key's last four characters, to show that one is saved without showing the key.
String keyHint(String key) => key.length <= 4 ? '••••' : '…${key.substring(key.length - 4)}';

/// True when the feature is switched on and a key is saved: what decides whether the review
/// button shows on a trail.
final aiReviewAvailableProvider = Provider<bool>((ref) {
  final enabled = ref.watch(settingsProvider.select((s) => s.aiEnabled));
  final key = ref.watch(geminiKeyProvider).value;
  return enabled && key != null && key.isNotEmpty;
});
