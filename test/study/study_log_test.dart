import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/features/study/study_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('local records export participant and trial linkage', () async {
    SharedPreferences.setMockInitialValues({});
    final log = StudyLog();
    final first = {'participantSlot': 12, 'trial': 1, 'outcome': 'ineligible'};
    final second = {'participantSlot': 12, 'trial': 2, 'outcome': 'eligible'};

    await log.append(first);
    await log.append(second);
    final exported = jsonDecode(await log.exportJson()) as Map<String, dynamic>;
    expect(exported['schemaVersion'], 1);
    expect(exported['records'], [first, second]);
  });
}
