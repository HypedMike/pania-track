import 'dart:convert';

import 'package:http/http.dart' as http;

import '../i18n/i18n.dart';

/// Google's Gemini API (https://ai.google.dev/api/generate-content). The person's own API key goes
/// in a header, never in the URL, so it does not end up in logs.
const String _base = 'https://generativelanguage.googleapis.com/v1beta/models';

/// Model names are letters, digits, dots, dashes and underscores. Anything else would change the URL.
final RegExp _modelName = RegExp(r'^[A-Za-z0-9._-]{1,80}$');

bool isValidModelName(String model) => _modelName.hasMatch(model);

/// The message inside Google's error body (`{"error": {"message": "..."}}`), if there is one.
String geminiErrorDetail(String body) {
  try {
    final json = jsonDecode(body);
    if (json is Map && json['error'] is Map) {
      final message = (json['error'] as Map)['message'];
      if (message is String && message.trim().isNotEmpty) {
        final text = message.trim();
        return text.length > 200 ? '${text.substring(0, 200)}…' : text;
      }
    }
  } catch (_) {
    // Not JSON: nothing worth showing.
  }
  return '';
}

/// The text of the first candidate of a `generateContent` answer. Throws a readable [Exception]
/// when Gemini blocked the request or sent nothing.
String geminiAnswerText(Map<String, Object?> answer) {
  final candidates = answer['candidates'];
  if (candidates is! List || candidates.isEmpty) {
    final feedback = answer['promptFeedback'];
    final reason = feedback is Map ? feedback['blockReason'] : null;
    throw Exception(I18n.t('ai.error.blocked', {'reason': reason ?? '—'}));
  }
  final content = (candidates.first as Map)['content'];
  final parts = content is Map ? content['parts'] : null;
  final text = parts is List ? parts.whereType<Map>().map((p) => p['text']).whereType<String>().join() : '';
  if (text.trim().isEmpty) {
    final reason = (candidates.first as Map)['finishReason'];
    throw Exception(I18n.t('ai.error.blocked', {'reason': reason ?? '—'}));
  }
  return text;
}

/// Asks [model] for an answer in JSON and returns the answer's text (still to be parsed).
Future<String> generateGeminiJson({
  required String apiKey,
  required String model,
  required String prompt,
  http.Client? client,
}) async {
  if (!isValidModelName(model)) throw Exception(I18n.t('ai.error.model'));
  final c = client ?? http.Client();
  try {
    http.Response response;
    try {
      response = await c
          .post(
            Uri.parse('$_base/$model:generateContent'),
            headers: {'content-type': 'application/json', 'x-goog-api-key': apiKey},
            body: jsonEncode({
              'contents': [
                {
                  'role': 'user',
                  'parts': [
                    {'text': prompt},
                  ],
                },
              ],
              'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.4},
            }),
          )
          .timeout(const Duration(seconds: 120));
    } catch (_) {
      throw Exception(I18n.t('ai.error.offline'));
    }
    if (response.statusCode != 200) {
      final detail = geminiErrorDetail(utf8.decode(response.bodyBytes, allowMalformed: true));
      final message = I18n.t('ai.error.server', {'status': response.statusCode});
      throw Exception(detail.isEmpty ? message : '$message $detail');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
    return geminiAnswerText(body);
  } finally {
    if (client == null) c.close();
  }
}
