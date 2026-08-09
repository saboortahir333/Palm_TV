import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Temporary debug-session logger for startup timing (session 99e88a).
/// #region agent log
void agentStartupLog({
  required String location,
  required String message,
  required String hypothesisId,
  Map<String, Object?> data = const {},
  String runId = 'pre-fix',
}) {
  final payload = <String, Object?>{
    'sessionId': '99e88a',
    'location': location,
    'message': message,
    'hypothesisId': hypothesisId,
    'runId': runId,
    'data': data,
    'timestamp': DateTime.now().millisecondsSinceEpoch,
  };
  // Always visible in `flutter run` / logcat (primary capture path on device).
  debugPrint('AGENT_LOG ${jsonEncode(payload)}');
  // Best-effort ingest (needs `adb reverse tcp:7807 tcp:7807`); never block UI.
  () async {
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(milliseconds: 200);
      final req = await client.postUrl(
        Uri.parse(
          'http://127.0.0.1:7807/ingest/6751e907-dea7-461c-8017-aeaf3b14238f',
        ),
      );
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set('X-Debug-Session-Id', '99e88a');
      req.add(utf8.encode(jsonEncode(payload)));
      await req.close().timeout(const Duration(milliseconds: 300));
      client.close(force: true);
    } catch (_) {}
  }();
}
/// #endregion
