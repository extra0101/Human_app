import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'study_log.dart';
import 'study_protocol.dart';
import 'study_survey.dart';

export 'study_protocol.dart';

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, this.openTrial});

  final Future<void> Function(StudyTrial trial)? openTrial;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

enum _Stage {
  setup,
  ready,
  running,
  scorable,
  survey,
  comprehension,
  beta,
  saving,
  complete,
}

class _StudyScreenState extends State<StudyScreen> {
  final _log = StudyLog();
  final _clock = Stopwatch();
  final _slot = TextEditingController();
  final _restaurant = TextEditingController();
  final _beforeLunch = TextEditingController();
  final _afterLunch = TextEditingController();
  final _arrival = TextEditingController();
  final _notes = TextEditingController();
  final _fieldCriteria = TextEditingController();
  final _shortlist = TextEditingController();
  final _comprehension = <String, bool>{};
  final _trialResults = <String>[];

  var _experiment = StudyExperiment.planning;
  var _stage = _Stage.setup;
  var _position = 0;
  var _elapsed = Duration.zero;
  var _allowStorage = false;
  var _opened = false;
  var _hintCount = 0;
  var _backtracks = 0;
  var _betaEntries = 0;
  var _scriptedBetaEvent = false;
  var _writing = false;
  var _surveyAnswers = <String, Object>{};
  var _feedback = '';
  Timer? _timer;
  StudyAssignment? _assignment;
  StudyOutcome? _outcome;
  Duration? _openedEatModeAt;
  BetaTripOutcome? _betaOutcome;
  bool? _betaRecovered;
  String? _firstAction;
  String? _slotError;
  String? _saveError;
  Map<String, Object?>? _pendingRecord;

  StudyTrial get _trial => _assignment!.trials[_position];
  bool get _lastTrial => _position == _assignment!.trials.length - 1;

  @override
  void dispose() {
    _timer?.cancel();
    for (final controller in [
      _slot,
      _restaurant,
      _beforeLunch,
      _afterLunch,
      _arrival,
      _notes,
      _fieldCriteria,
      _shortlist,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _assign() {
    final number = int.tryParse(_slot.text.trim());
    if (number == null || number < 1 || number > _experiment.participantCount) {
      setState(
        () => _slotError =
            'Enter a slot from 1 to ${_experiment.participantCount}.',
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _assignment = StudyAssignment.forSlot(_experiment, number);
      _position = 0;
      _stage = _Stage.ready;
      _slotError = null;
    });
  }

  void _begin() {
    FocusManager.instance.primaryFocus?.unfocus();
    _timer?.cancel();
    _clock
      ..reset()
      ..start();
    setState(() => _stage = _Stage.running);
    if (_experiment != StudyExperiment.beta) {
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        final elapsed = _clock.elapsed;
        if (elapsed >= _experiment.timeLimit!) {
          _stop(StudyOutcome.timeout);
        } else if (elapsed.inSeconds != _elapsed.inSeconds) {
          setState(() => _elapsed = elapsed);
        }
      });
    }
    unawaited(_openAssignedWorkflow());
  }

  Future<void> _openAssignedWorkflow() async {
    final openTrial = widget.openTrial;
    if (openTrial == null || _opened) return;
    final trial = _trial;
    setState(() => _opened = true);
    try {
      await openTrial(
        trial.withObserver((event, detail) {
          if (!mounted || _stage != _Stage.running || _trial != trial) return;
          switch (event) {
            case StudyEvent.eatModeOpened:
              _openedEatModeAt ??= _clock.elapsed;
            case StudyEvent.firstAction:
              _firstAction ??= detail;
            case StudyEvent.backtrack:
              _backtracks += 1;
            case StudyEvent.submission:
              if (_experiment != StudyExperiment.beta) _stop();
          }
        }),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The assigned workflow could not open. Try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opened = false);
    }
  }

  void _stop([StudyOutcome? outcome]) {
    if (_stage != _Stage.running) return;
    _timer?.cancel();
    _clock.stop();
    final limit = _experiment.timeLimit;
    var elapsed = _clock.elapsed;
    if (limit != null &&
        elapsed > limit &&
        outcome != StudyOutcome.interrupted) {
      elapsed = limit;
      outcome = StudyOutcome.timeout;
    }
    setState(() {
      _elapsed = elapsed;
      _outcome = outcome;
      _stage = _Stage.scorable;
    });
  }

  void _endBetaDiscovery() {
    _clock.stop();
    final openedAt = _openedEatModeAt;
    _record({
      ..._baseRecord(),
      'recordType': 'betaDiscovery',
      'unaidedDiscoveryWithin60Seconds':
          openedAt != null && openedAt <= const Duration(seconds: 60),
      'eatModeOpenedMs': openedAt?.inMilliseconds,
    });
  }

  void _resetTrial() {
    _clock
      ..stop()
      ..reset();
    _timer?.cancel();
    _elapsed = Duration.zero;
    _openedEatModeAt = null;
    _outcome = null;
    _hintCount = 0;
    _firstAction = null;
    _backtracks = 0;
    for (final controller in _researchFields) {
      controller.clear();
    }
    _comprehension.clear();
    _surveyAnswers = {};
    _feedback = '';
  }

  List<TextEditingController> get _researchFields => [
    _restaurant,
    _beforeLunch,
    _afterLunch,
    _arrival,
    _shortlist,
    _notes,
  ];

  void _surveyComplete(Map<String, Object> answers, String feedback) {
    _surveyAnswers = answers;
    _feedback = feedback;
    if (_experiment == StudyExperiment.planning) {
      setState(() => _stage = _Stage.comprehension);
    } else {
      _completeTrial();
    }
  }

  void _completeTrial() {
    final outcome = _outcome!;
    final result = studyResult(_experiment, outcome, _elapsed, _hintCount);
    final openedAt = _openedEatModeAt;
    final resultLabel = switch (result) {
      'independentSuccess' => 'Independent success',
      'lateUnaided' => 'Late unaided completion',
      'assisted' => 'Assisted completion',
      _ => outcome.label,
    };
    _trialResults.add('Trial ${_trial.position} · $resultLabel');
    _record({
      ..._baseRecord(),
      'outcome': outcome.name,
      'result': result,
      'elapsedMs': _elapsed.inMilliseconds,
      'timeScoreMs': studyTimeScoreMs(
        _experiment,
        outcome,
        _elapsed,
        _hintCount,
      ),
      'eatModeOpenedMs': openedAt?.inMilliseconds,
      if (_experiment == StudyExperiment.planning &&
          _trial.workflow == StudyWorkflow.eatMode)
        'independentWithin120SecondsOfEatModeEntry':
            result == 'independentSuccess' &&
            openedAt != null &&
            _elapsed - openedAt <= const Duration(seconds: 120),
      'hints': _hintCount,
      'firstAction': _firstAction,
      'backtracks': _backtracks,
      'survey': _surveyAnswers,
      if (_feedback.isNotEmpty) 'openResponse': _feedback,
      if (_comprehension.isNotEmpty) 'comprehension': _comprehension,
      if (outcome == StudyOutcome.eligible ||
          outcome == StudyOutcome.ineligible)
        'submission': {
          'restaurant': _restaurant.text.trim(),
          'beforeLunch': _beforeLunch.text.trim(),
          'afterLunch': _afterLunch.text.trim(),
          'finalArrival': _arrival.text.trim(),
        },
      if (_notes.text.trim().isNotEmpty) 'moderatorNotes': _notes.text.trim(),
      if (_experiment == StudyExperiment.moderatedLunch) ...{
        'recordedCriteria': _fieldCriteria.text.trim(),
        'shortlist': _shortlist.text.trim(),
      },
    });
  }

  void _recordBetaTrip() {
    _record({
      ..._baseRecord(),
      'recordType': 'betaTrip',
      'tripOutcome': _betaOutcome!.name,
      'source': _scriptedBetaEvent ? 'scripted' : 'field',
      if (_betaRecovered != null) 'recovered': _betaRecovered,
      if (_notes.text.trim().isNotEmpty) 'diary': _notes.text.trim(),
    });
  }

  Map<String, Object?> _baseRecord() => {
    'experiment': _experiment.name,
    'participantSlot': _assignment!.slot,
    'recordedAtUtc': DateTime.now().toUtc().toIso8601String(),
    'trial': _trial.position,
    'workflow': _trial.workflow.name,
    if (_trial.disruption != StudyDisruption.none)
      'disruption': _trial.disruption.name,
    if (_trial.caseLabel != null) 'case': _trial.caseLabel,
  };

  void _record(Map<String, Object?> record) {
    _pendingRecord = record;
    if (!_allowStorage) {
      _advanceAfterRecord();
      return;
    }
    setState(() => _stage = _Stage.saving);
    unawaited(_writePendingRecord());
  }

  Future<void> _writePendingRecord() async {
    if (_writing || _pendingRecord == null) return;
    setState(() {
      _writing = true;
      _saveError = null;
    });
    try {
      await _log.append(_pendingRecord!);
      if (mounted) {
        _advanceAfterRecord();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _saveError = 'Could not save this record on this device.',
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _advanceAfterRecord() {
    final isBetaTrip = _pendingRecord?['recordType'] == 'betaTrip';
    setState(() {
      _pendingRecord = null;
      if (_experiment == StudyExperiment.beta) {
        if (isBetaTrip) _betaEntries += 1;
        _betaOutcome = null;
        _betaRecovered = null;
        _scriptedBetaEvent = false;
        _notes.clear();
        _stage = _Stage.beta;
      } else if (_lastTrial) {
        _stage = _Stage.complete;
      } else {
        _position += 1;
        _resetTrial();
        _stage = _Stage.ready;
      }
    });
  }

  Future<void> _copyStudyRecords() async {
    try {
      final json = await _log.exportJson();
      await Clipboard.setData(ClipboardData(text: json));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Study records copied as JSON.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Study records could not be copied.')),
      );
    }
  }

  static const _itemLabels = {
    'eligibleDish': 'Identifies the eligible dish',
    'addedTravelExcludesLunch': 'Explains how lunch is treated in added travel',
    'nextServiceAndStop': 'Identifies the next service and boarding stop',
    'shorelineArrival': 'Reports the final arrival time',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Study tools')),
      body: SafeArea(
        child: switch (_stage) {
          _Stage.survey => StudySurvey(
            key: ValueKey(_position),
            items: studySurveyItems(_experiment),
            askFeedback:
                _lastTrial && _experiment != StudyExperiment.moderatedLunch,
            onComplete: _surveyComplete,
          ),
          _ => _page(switch (_stage) {
            _Stage.setup => _setup(),
            _Stage.ready => _ready(),
            _Stage.running => _running(),
            _Stage.scorable => _scorable(),
            _Stage.comprehension => _scoreComprehension(),
            _Stage.beta => _betaDiary(),
            _Stage.saving => _saving(),
            _Stage.complete => _complete(),
            _Stage.survey => const [],
          }),
        },
      ),
    );
  }

  Widget _page(List<Widget> children) {
    return ListView(
      key: ValueKey(_stage),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: children,
    );
  }

  Widget _title(String value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      value,
      style: Theme.of(
        context,
      ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
  );

  Widget _body(String value) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(value, style: Theme.of(context).textTheme.bodyLarge),
  );

  Widget _button(String label, VoidCallback? action, {bool secondary = false}) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: secondary
          ? OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: action,
              child: Text(label, textAlign: TextAlign.center),
            )
          : FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
              onPressed: action,
              child: Text(label, textAlign: TextAlign.center),
            ),
    );
  }

  Widget _entry(
    TextEditingController controller,
    String label, {
    int lines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        minLines: lines,
        maxLines: lines + (lines > 1 ? 2 : 0),
        maxLength: lines > 1 ? 500 : 120,
        textCapitalization: TextCapitalization.sentences,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
      ),
    );
  }

  List<Widget> _setup() {
    return [
      _title('Select a protocol'),
      DropdownButtonFormField<StudyExperiment>(
        initialValue: _experiment,
        isExpanded: true,
        style: Theme.of(context).textTheme.bodyLarge,
        decoration: const InputDecoration(
          labelText: 'Protocol',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final experiment in StudyExperiment.values)
            DropdownMenuItem(
              value: experiment,
              child: Text(experiment.label, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (value) {
          if (value != null) {
            setState(() {
              _experiment = value;
              _slotError = null;
            });
          }
        },
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _slot,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: 'Participant slot (1–${_experiment.participantCount})',
          border: const OutlineInputBorder(),
          errorText: _slotError,
        ),
      ),
      const SizedBox(height: 8),
      _body(
        'Use each preassigned slot once. Keep participant names outside the app.',
      ),
      CheckboxListTile(
        value: _allowStorage,
        onChanged: (value) => setState(() => _allowStorage = value ?? false),
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text('Participant opted in to local logging'),
        subtitle: const Text(
          'Saves study responses on this device for manual export.',
        ),
      ),
      _button('Prepare session', _assign),
      _button('Copy saved records as JSON', _copyStudyRecords, secondary: true),
    ];
  }

  List<Widget> _ready() {
    final alert = _trial.disruption.label;
    return [
      _title(_experiment.label),
      _body(
        'Slot ${_assignment!.slot} · Trial ${_trial.position} of ${_assignment!.trials.length}',
      ),
      _body(_trial.workflow.label),
      if (alert != null) _body('Case ${_trial.caseLabel} · $alert'),
      _body(switch (_experiment) {
        StudyExperiment.planning =>
          'Use the same starting route and instructions for both groups. Start at the common cue. Ask for the transit details after recording the first submission.',
        StudyExperiment.recovery =>
          'Show the planned itinerary first. Start the timer at the scripted alert and give feedback after both trials.',
        StudyExperiment.moderatedLunch =>
          'After consent, record the destination, dining needs, budget, walking limit, and latest arrival. Start from the shared screen.',
        StudyExperiment.beta =>
          'At enrollment, ask the participant to find Eat Mode unaided. For later trips, open the diary directly.',
      }),
      if (_experiment == StudyExperiment.moderatedLunch)
        _entry(_fieldCriteria, 'Recorded trip criteria', lines: 3),
      _button(switch (_experiment) {
        StudyExperiment.recovery => 'Present alert and begin',
        StudyExperiment.beta => 'Begin discovery',
        _ => 'Begin',
      }, _begin),
      if (_experiment == StudyExperiment.beta)
        _button(
          'Open trip diary',
          () => setState(() => _stage = _Stage.beta),
          secondary: true,
        ),
    ];
  }

  List<Widget> _running() {
    if (_experiment == StudyExperiment.beta) {
      return [
        _title('Eat Mode discovery'),
        _body(
          _openedEatModeAt == null
              ? 'Return here after the discovery attempt to open the trip diary.'
              : 'Eat Mode opened after ${_openedEatModeAt!.inSeconds} seconds.',
        ),
        if (widget.openTrial != null)
          _button(
            'Open Normal route',
            _opened ? null : () => unawaited(_openAssignedWorkflow()),
            secondary: true,
          ),
        _button('Open trip diary', _endBetaDiscovery),
      ];
    }
    final timeLeft = _experiment.timeLimit! - _elapsed;
    final seconds = (_elapsed.inMilliseconds / 1000).floor();
    final remaining = (timeLeft.inMilliseconds / 1000).ceil();
    final clock =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    return [
      _title('Trial in progress'),
      Text(
        clock,
        style: Theme.of(
          context,
        ).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      _body('$remaining seconds remaining'),
      if (_experiment == StudyExperiment.moderatedLunch) ...[
        _body(
          seconds < 120
              ? 'Keep the first two minutes unaided.'
              : 'Give a scripted hint on request or after 30 seconds without progress.',
        ),
        _body('Hints recorded: $_hintCount'),
        _button(
          'Record hint',
          seconds < 120 ? null : () => setState(() => _hintCount++),
          secondary: true,
        ),
      ],
      _button('Record submission', () => _stop()),
      if (widget.openTrial != null)
        _button(
          'Reopen assigned workflow',
          _opened ? null : () => unawaited(_openAssignedWorkflow()),
          secondary: true,
        ),
      _button(
        'Record interruption',
        () => _stop(StudyOutcome.interrupted),
        secondary: true,
      ),
    ];
  }

  List<Widget> _scorable() {
    return [
      _title('Record trial outcome'),
      _body(
        '${(_elapsed.inMilliseconds / 1000).toStringAsFixed(1)} seconds elapsed',
      ),
      if (_outcome == StudyOutcome.timeout ||
          _outcome == StudyOutcome.interrupted)
        _body(_outcome!.label)
      else ...[
        _body(
          'Apply the same eligibility criteria and answer key in both workflows.',
        ),
        _entry(_restaurant, 'Restaurant named'),
        _entry(_beforeLunch, 'Transit before lunch'),
        _entry(_afterLunch, 'Next service and boarding stop'),
        _entry(_arrival, 'Final arrival time'),
        if (_experiment == StudyExperiment.moderatedLunch)
          _entry(_shortlist, 'Shortlist shown', lines: 2),
        DropdownButtonFormField<StudyOutcome>(
          initialValue: _outcome,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Eligibility',
            border: OutlineInputBorder(),
          ),
          items: [
            for (final outcome in [
              StudyOutcome.eligible,
              StudyOutcome.ineligible,
            ])
              DropdownMenuItem(value: outcome, child: Text(outcome.label)),
          ],
          onChanged: (value) => setState(() => _outcome = value),
        ),
        const SizedBox(height: 12),
      ],
      _entry(_notes, 'Errors, difficulties or live-data issues', lines: 2),
      _button(
        'Start survey',
        _outcome == null ? null : () => setState(() => _stage = _Stage.survey),
      ),
    ];
  }

  List<Widget> _scoreComprehension() {
    return [
      _title('Comprehension checks'),
      _body(
        'Show the same menu and trip example in the assigned interface. Mark each answer separately.',
      ),
      if (widget.openTrial != null)
        _button(
          'Show assigned example',
          _opened ? null : () => unawaited(_openAssignedWorkflow()),
          secondary: true,
        ),
      const SizedBox(height: 10),
      for (final entry in _itemLabels.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _body(entry.value),
              SegmentedButton<bool>(
                emptySelectionAllowed: true,
                segments: const [
                  ButtonSegment(value: true, label: Text('Correct')),
                  ButtonSegment(value: false, label: Text('Incorrect')),
                ],
                selected: {
                  if (_comprehension.containsKey(entry.key))
                    _comprehension[entry.key]!,
                },
                onSelectionChanged: (values) {
                  setState(() {
                    if (values.isEmpty) {
                      _comprehension.remove(entry.key);
                    } else {
                      _comprehension[entry.key] = values.first;
                    }
                  });
                },
              ),
            ],
          ),
        ),
      _button(
        'Finish trial',
        _comprehension.length == _itemLabels.length ? _completeTrial : null,
      ),
    ];
  }

  List<Widget> _betaDiary() {
    final disruption =
        _betaOutcome == BetaTripOutcome.restaurantDisruption ||
        _betaOutcome == BetaTripOutcome.transitDisruption;
    return [
      _title('Trip diary'),
      _body(
        'Record one entry after each trip. Leave out names and contact details.',
      ),
      _body('Trips recorded this visit: $_betaEntries'),
      DropdownButtonFormField<BetaTripOutcome>(
        key: ValueKey(_betaEntries),
        initialValue: _betaOutcome,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Trip outcome',
          border: OutlineInputBorder(),
        ),
        items: [
          for (final outcome in BetaTripOutcome.values)
            DropdownMenuItem(value: outcome, child: Text(outcome.label)),
        ],
        onChanged: (value) => setState(() {
          _betaOutcome = value;
          _betaRecovered = null;
        }),
      ),
      CheckboxListTile(
        title: const Text('This was a scripted event'),
        value: _scriptedBetaEvent,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (value) =>
            setState(() => _scriptedBetaEvent = value ?? false),
      ),
      if (disruption) ...[
        _body('Did the revised plan satisfy the original criteria?'),
        SegmentedButton<bool>(
          emptySelectionAllowed: true,
          segments: const [
            ButtonSegment(value: true, label: Text('Yes')),
            ButtonSegment(value: false, label: Text('No')),
          ],
          selected: {?_betaRecovered},
          onSelectionChanged: (values) =>
              setState(() => _betaRecovered = values.firstOrNull),
        ),
        const SizedBox(height: 12),
      ],
      _entry(_notes, 'Optional trip notes', lines: 2),
      _button('Record trip', _betaOutcome == null ? null : _recordBetaTrip),
      if (widget.openTrial != null)
        _button(
          'Open route planner',
          _opened ? null : () => unawaited(_openAssignedWorkflow()),
          secondary: true,
        ),
      _button(
        'Finish this visit',
        () => setState(() => _stage = _Stage.complete),
        secondary: true,
      ),
    ];
  }

  List<Widget> _saving() {
    return [
      _title('Study record'),
      if (_saveError == null)
        const Center(child: CircularProgressIndicator())
      else ...[
        _body(_saveError!),
        _button(
          'Retry saving',
          _writing ? null : () => unawaited(_writePendingRecord()),
        ),
        _button(
          'Continue without saving',
          _advanceAfterRecord,
          secondary: true,
        ),
      ],
    ];
  }

  List<Widget> _complete() {
    return [
      _title('Session complete'),
      _body(
        _allowStorage
            ? 'Local records are available to copy.'
            : 'Local logging was off for this session.',
      ),
      if (_allowStorage)
        _button('Copy saved records as JSON', _copyStudyRecords),
      _button('New session', () {
        setState(() {
          _resetTrial();
          _fieldCriteria.clear();
          _slot.clear();
          _allowStorage = false;
          _betaEntries = 0;
          _stage = _Stage.setup;
        });
      }, secondary: true),
    ];
  }
}
