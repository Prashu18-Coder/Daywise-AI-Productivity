import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'providers.dart';

/// Sends a conversation to the FastAPI backend (which holds the Groq key).
/// Returns {'reply': String, 'actions': List<{type, label}>}.
Future<Map<String, dynamic>> askAiChat(List<Map<String, String>> messages) async {
  final token = sb.auth.currentSession?.accessToken;
  final now = DateTime.now();
  http.Response r;
  try {
    r = await http
        .post(
          Uri.parse('${Config.apiUrl}/ai/chat'),
          headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
          body: jsonEncode({
            'messages': messages,
            'client_now': now.toIso8601String(),
            'tz_offset_min': now.timeZoneOffset.inMinutes,
          }),
        )
        .timeout(const Duration(seconds: 60));
  } catch (_) {
    throw 'Cannot reach the backend at ${Config.apiUrl}. Is uvicorn running?';
  }
  final body = jsonDecode(utf8.decode(r.bodyBytes));
  if (r.statusCode == 200) return Map<String, dynamic>.from(body as Map);
  throw (body['detail'] ?? 'Request failed (${r.statusCode})').toString();
}

/// One-shot question.
Future<String> askAi(String prompt) async =>
    (await askAiChat([
      {'role': 'user', 'content': prompt}
    ]))['reply'] as String;
