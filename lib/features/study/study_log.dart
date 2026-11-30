import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class StudyLog {
  static const _key = 'human_app.study_records.v1';

  Future<void> append(Map<String, Object?> record) async {
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList(_key) ?? [];
    final saved = await preferences.setStringList(_key, [
      ...records,
      jsonEncode(record),
    ]);
    if (!saved) throw StateError('Study record could not be saved');
  }

  Future<String> exportJson() async {
    final preferences = await SharedPreferences.getInstance();
    final records = preferences.getStringList(_key) ?? [];
    return const JsonEncoder.withIndent('  ').convert({
      'schemaVersion': 1,
      'records': records.map(jsonDecode).toList(),
    });
  }
}
