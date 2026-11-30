import 'dart:math';

enum StudyExperiment { planning, recovery, moderatedLunch, beta }

enum StudyWorkflow { standard, eatMode }

enum StudyDisruption { none, restaurantClosure, missedConnection }

enum StudyOutcome { eligible, ineligible, timeout, interrupted }

enum BetaTripOutcome {
  eligiblePlan,
  failedLoad,
  noMatches,
  restaurantDisruption,
  transitDisruption,
}

enum StudyEvent { eatModeOpened, firstAction, backtrack, submission }

extension StudyExperimentProtocol on StudyExperiment {
  String get label => switch (this) {
    StudyExperiment.planning => 'Meal-stop planning',
    StudyExperiment.recovery => 'Disruption recovery',
    StudyExperiment.moderatedLunch => 'Moderated lunch field test',
    StudyExperiment.beta => 'One-week closed beta',
  };

  int get participantCount => switch (this) {
    StudyExperiment.planning => 60,
    StudyExperiment.recovery => 32,
    StudyExperiment.moderatedLunch => 10,
    StudyExperiment.beta => 12,
  };

  Duration? get timeLimit => switch (this) {
    StudyExperiment.planning => const Duration(seconds: 120),
    StudyExperiment.recovery => const Duration(seconds: 180),
    StudyExperiment.moderatedLunch => const Duration(seconds: 300),
    StudyExperiment.beta => null,
  };
}

extension StudyWorkflowLabel on StudyWorkflow {
  String get label => switch (this) {
    StudyWorkflow.standard => 'Standard workflow',
    StudyWorkflow.eatMode => 'Eat Mode',
  };
}

extension StudyDisruptionLabel on StudyDisruption {
  String? get label => switch (this) {
    StudyDisruption.none => null,
    StudyDisruption.restaurantClosure => 'Restaurant closure',
    StudyDisruption.missedConnection => 'Missed connection',
  };
}

extension StudyOutcomeLabel on StudyOutcome {
  String get label => switch (this) {
    StudyOutcome.eligible => 'Eligible plan',
    StudyOutcome.ineligible => 'Ineligible plan',
    StudyOutcome.timeout => 'Time limit reached',
    StudyOutcome.interrupted => 'Interrupted trial',
  };
}

extension BetaTripOutcomeLabel on BetaTripOutcome {
  String get label => switch (this) {
    BetaTripOutcome.eligiblePlan => 'Eligible plan',
    BetaTripOutcome.failedLoad => 'Failed load',
    BetaTripOutcome.noMatches => 'No matches',
    BetaTripOutcome.restaurantDisruption => 'Restaurant disruption',
    BetaTripOutcome.transitDisruption => 'Transit disruption',
  };
}

typedef StudyEventObserver = void Function(StudyEvent event, String? detail);

class StudyTrial {
  const StudyTrial({
    required this.experiment,
    required this.workflow,
    required this.position,
    this.disruption = StudyDisruption.none,
    this.caseLabel,
    StudyEventObserver? observer,
  }) : _observer = observer;

  final StudyExperiment experiment;
  final StudyWorkflow workflow;
  final int position;
  final StudyDisruption disruption;
  final String? caseLabel;
  final StudyEventObserver? _observer;

  StudyTrial withObserver(StudyEventObserver observer) {
    return StudyTrial(
      experiment: experiment,
      workflow: workflow,
      position: position,
      disruption: disruption,
      caseLabel: caseLabel,
      observer: observer,
    );
  }

  void recordEatModeOpened() => _observer?.call(StudyEvent.eatModeOpened, null);

  void recordFirstAction(String label) {
    _observer?.call(StudyEvent.firstAction, label);
  }

  void recordBacktrack() => _observer?.call(StudyEvent.backtrack, null);

  /// Call at the moderator's common submission cue, in either workflow.
  void recordSubmission() => _observer?.call(StudyEvent.submission, null);
}

class _RecoverySequence {
  const _RecoverySequence(this.firstWorkflow, this.firstAlert, this.caseLabel);

  final StudyWorkflow firstWorkflow;
  final StudyDisruption firstAlert;
  final String caseLabel;
}

class StudyAssignment {
  const StudyAssignment({required this.slot, required this.trials});

  final int slot;
  final List<StudyTrial> trials;

  // Fixed schedules let all moderators use the same preassigned slots offline.
  static final List<StudyWorkflow> _planning = [
    ...List.filled(30, StudyWorkflow.standard),
    ...List.filled(30, StudyWorkflow.eatMode),
  ]..shuffle(Random(391228));

  static final List<_RecoverySequence> _recovery = [
    for (final workflow in StudyWorkflow.values)
      for (final alert in [
        StudyDisruption.restaurantClosure,
        StudyDisruption.missedConnection,
      ])
        for (final caseLabel in ['A', 'B'])
          ...List.generate(
            4,
            (_) => _RecoverySequence(workflow, alert, caseLabel),
          ),
  ]..shuffle(Random(752817));

  factory StudyAssignment.forSlot(StudyExperiment experiment, int slot) {
    RangeError.checkValueInInterval(
      slot,
      1,
      experiment.participantCount,
      'slot',
    );
    switch (experiment) {
      case StudyExperiment.planning:
        return StudyAssignment(
          slot: slot,
          trials: [
            StudyTrial(
              experiment: experiment,
              workflow: _planning[slot - 1],
              position: 1,
            ),
          ],
        );
      case StudyExperiment.recovery:
        final sequence = _recovery[slot - 1];
        final secondWorkflow = sequence.firstWorkflow == StudyWorkflow.standard
            ? StudyWorkflow.eatMode
            : StudyWorkflow.standard;
        final secondDisruption =
            sequence.firstAlert == StudyDisruption.restaurantClosure
            ? StudyDisruption.missedConnection
            : StudyDisruption.restaurantClosure;
        return StudyAssignment(
          slot: slot,
          trials: [
            StudyTrial(
              experiment: experiment,
              workflow: sequence.firstWorkflow,
              disruption: sequence.firstAlert,
              caseLabel: sequence.caseLabel,
              position: 1,
            ),
            StudyTrial(
              experiment: experiment,
              workflow: secondWorkflow,
              disruption: secondDisruption,
              caseLabel: sequence.caseLabel == 'A' ? 'B' : 'A',
              position: 2,
            ),
          ],
        );
      case StudyExperiment.moderatedLunch:
      case StudyExperiment.beta:
        return StudyAssignment(
          slot: slot,
          trials: [
            StudyTrial(
              experiment: experiment,
              workflow: StudyWorkflow.eatMode,
              position: 1,
            ),
          ],
        );
    }
  }
}

class StudySurveyItem {
  const StudySurveyItem(
    this.key,
    this.prompt, {
    this.canMarkUnreached = false,
    this.effort = false,
  });

  final String key;
  final String prompt;
  final bool canMarkUnreached;
  final bool effort;

  List<String> get responseLabels => effort
      ? const ['Very low', 'Low', 'Moderate', 'High', 'Very high']
      : const [
          'Strongly disagree',
          'Disagree',
          'Neutral',
          'Agree',
          'Strongly agree',
        ];
}

const _ease = StudySurveyItem('ease', 'It was easy to complete this task.');
const _dish = StudySurveyItem(
  'vegetarianDish',
  'I could identify a dish that met the vegetarian requirement.',
  canMarkUnreached: true,
);
const _addedTravel = StudySurveyItem(
  'addedTravel',
  'I could tell how much travel time the stop would add.',
  canMarkUnreached: true,
);
const _onwardService = StudySurveyItem(
  'onwardService',
  'I knew what transit service to board after lunch.',
  canMarkUnreached: true,
);
const _satisfaction = StudySurveyItem(
  'satisfaction',
  'I was satisfied with the experience of using this interface.',
);
const _confidence = StudySurveyItem(
  'confidence',
  'I felt confident I could meet the trip requirements.',
);
const _effort = StudySurveyItem(
  'mentalEffort',
  'How much mental effort did this task require?',
  effort: true,
);

List<StudySurveyItem> studySurveyItems(StudyExperiment experiment) {
  return switch (experiment) {
    StudyExperiment.planning => const [
      _ease,
      _dish,
      _addedTravel,
      _onwardService,
      _satisfaction,
      _confidence,
      _effort,
    ],
    StudyExperiment.recovery => const [
      _ease,
      _satisfaction,
      _confidence,
      _effort,
    ],
    StudyExperiment.moderatedLunch => const [_ease, _satisfaction],
    StudyExperiment.beta => const [],
  };
}

String? studyResult(
  StudyExperiment experiment,
  StudyOutcome outcome,
  Duration elapsed,
  int hints,
) {
  if (outcome != StudyOutcome.eligible) return null;
  if (experiment == StudyExperiment.recovery) return 'eligibleRecovery';
  if (elapsed <= const Duration(seconds: 120) && hints == 0) {
    return 'independentSuccess';
  }
  return hints == 0 ? 'lateUnaided' : 'assisted';
}

int? studyTimeScoreMs(
  StudyExperiment experiment,
  StudyOutcome outcome,
  Duration elapsed,
  int hints,
) {
  if (experiment != StudyExperiment.planning &&
      experiment != StudyExperiment.recovery) {
    return null;
  }
  if (outcome == StudyOutcome.interrupted) return null;
  final result = studyResult(experiment, outcome, elapsed, hints);
  return result != null && result != 'assisted' && result != 'lateUnaided'
      ? elapsed.inMilliseconds
      : experiment.timeLimit!.inMilliseconds;
}
