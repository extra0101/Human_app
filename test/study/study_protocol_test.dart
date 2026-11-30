import 'package:flutter_test/flutter_test.dart';
import 'package:human_app/features/study/study_protocol.dart';

void main() {
  test('planning slots are balanced between two independent groups', () {
    final trials = [
      for (var slot = 1; slot <= 60; slot++)
        StudyAssignment.forSlot(StudyExperiment.planning, slot).trials.single,
    ];

    expect(
      trials.where((trial) => trial.workflow == StudyWorkflow.standard),
      hasLength(30),
    );
    expect(
      trials.where((trial) => trial.workflow == StudyWorkflow.eatMode),
      hasLength(30),
    );
    expect(
      trials.every((trial) => trial.disruption == StudyDisruption.none),
      isTrue,
    );
    expect(
      () => StudyAssignment.forSlot(StudyExperiment.planning, 61),
      throwsRangeError,
    );
  });

  test('each crossover sequence has eight slots with four case A starts', () {
    final firstCounts = <(StudyWorkflow, StudyDisruption, String?), int>{};
    final secondCounts = <(StudyWorkflow, StudyDisruption, String?), int>{};

    for (var slot = 1; slot <= 32; slot++) {
      final sequence = StudyAssignment.forSlot(
        StudyExperiment.recovery,
        slot,
      ).trials;
      final first = sequence.first;
      final second = sequence.last;
      expect(first.position, 1);
      expect(second.position, 2);
      expect(second.workflow, isNot(first.workflow));
      expect(second.disruption, isNot(first.disruption));
      expect(second.caseLabel, isNot(first.caseLabel));
      firstCounts.update(
        (first.workflow, first.disruption, first.caseLabel),
        (n) => n + 1,
        ifAbsent: () => 1,
      );
      secondCounts.update(
        (second.workflow, second.disruption, second.caseLabel),
        (n) => n + 1,
        ifAbsent: () => 1,
      );
    }

    expect(firstCounts, hasLength(8));
    expect(firstCounts.values, everyElement(4));
    expect(secondCounts, firstCounts);
  });

  test('the questionnaire selects the protocol items and opt-outs', () {
    final planning = studySurveyItems(StudyExperiment.planning);
    final recovery = studySurveyItems(StudyExperiment.recovery);
    final field = studySurveyItems(StudyExperiment.moderatedLunch);

    expect(planning, hasLength(7));
    expect(
      planning.where((item) => item.canMarkUnreached).map((item) => item.key),
      ['vegetarianDish', 'addedTravel', 'onwardService'],
    );
    expect(recovery.map((item) => item.key), [
      'ease',
      'satisfaction',
      'confidence',
      'mentalEffort',
    ]);
    expect(field.map((item) => item.key), ['ease', 'satisfaction']);
  });

  test('scoring distinguishes eligible, capped and interrupted trials', () {
    const oneMinute = Duration(minutes: 1);
    const threeMinutes = Duration(minutes: 3);
    expect(
      studyTimeScoreMs(
        StudyExperiment.planning,
        StudyOutcome.eligible,
        oneMinute,
        0,
      ),
      60000,
    );
    expect(
      studyTimeScoreMs(
        StudyExperiment.planning,
        StudyOutcome.ineligible,
        oneMinute,
        0,
      ),
      120000,
    );
    expect(
      studyTimeScoreMs(
        StudyExperiment.recovery,
        StudyOutcome.timeout,
        threeMinutes,
        0,
      ),
      180000,
    );
    expect(
      studyTimeScoreMs(
        StudyExperiment.recovery,
        StudyOutcome.interrupted,
        oneMinute,
        0,
      ),
      isNull,
    );
    expect(
      studyResult(
        StudyExperiment.moderatedLunch,
        StudyOutcome.eligible,
        oneMinute,
        0,
      ),
      'independentSuccess',
    );
    expect(
      studyResult(
        StudyExperiment.moderatedLunch,
        StudyOutcome.eligible,
        threeMinutes,
        0,
      ),
      'lateUnaided',
    );
    expect(
      studyResult(
        StudyExperiment.moderatedLunch,
        StudyOutcome.eligible,
        threeMinutes,
        1,
      ),
      'assisted',
    );
  });
}
