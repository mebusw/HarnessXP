// lib/api.dart
//
// Thin HTTP wrapper around the backend. Returns typed data.

import 'dart:convert';
import 'package:http/http.dart' as http;
import 'task.dart';

class Api {
  // In a real project this comes from a build-time config.
  // For the demo, the iOS simulator / Android emulator can
  // reach the host machine at 10.0.2.2 (Android) or localhost
  // (iOS sim). Override with --dart-define=API_BASE=...
  static const String base = String.fromEnvironment(
    'API_BASE',
    defaultValue: 'http://10.0.2.2:3000',
  );

  static Future<List<Task>> listTasks() async {
    final r = await http.get(Uri.parse('$base/api/tasks'));
    if (r.statusCode != 200) {
      throw Exception('listTasks failed: HTTP ${r.statusCode}');
    }
    final list = jsonDecode(r.body) as List<dynamic>;
    return list
        .map((e) => Task.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }
}
