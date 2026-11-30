import 'package:flutter/material.dart';

import 'study_protocol.dart';

class StudySurvey extends StatefulWidget {
  const StudySurvey({
    super.key,
    required this.items,
    required this.askFeedback,
    required this.onComplete,
  });

  final List<StudySurveyItem> items;
  final bool askFeedback;
  final void Function(Map<String, Object> responses, String feedback)
  onComplete;

  @override
  State<StudySurvey> createState() => _StudySurveyState();
}

class _StudySurveyState extends State<StudySurvey> {
  final _responses = <String, Object>{};
  final _feedback = TextEditingController();
  final _scrollController = ScrollController();
  int _index = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    _feedback.dispose();
    super.dispose();
  }

  void _goTo(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _index = index);
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final itemCount = widget.items.length + (widget.askFeedback ? 1 : 0);
    final feedbackPage = _index == widget.items.length;
    final item = feedbackPage ? null : widget.items[_index];
    final selection = item == null ? null : _responses[item.key];
    final last = _index == itemCount - 1;

    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Text(
          'Post-task survey',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Question ${_index + 1} of $itemCount',
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        LinearProgressIndicator(value: (_index + 1) / itemCount),
        const SizedBox(height: 24),
        if (item == null) ...[
          Text(
            'Which part was hardest, and what would have helped?',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _feedback,
            minLines: 3,
            maxLines: 6,
            maxLength: 500,
            style: theme.textTheme.bodyLarge,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Optional response',
              helperText: 'Leave out names and contact details.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
        ] else ...[
          Text(
            item.prompt,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          for (final (index, label) in item.responseLabels.indexed)
            _SurveyOption(
              label: '${index + 1} · $label',
              selected: selection == index + 1,
              onTap: () => setState(() => _responses[item.key] = index + 1),
            ),
          if (item.canMarkUnreached)
            _SurveyOption(
              label: 'I did not reach this step',
              selected: selection == 'unreached',
              onTap: () => setState(() => _responses[item.key] = 'unreached'),
            ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 54)),
          onPressed: item != null && selection == null
              ? null
              : () {
                  if (last) {
                    widget.onComplete(
                      Map.of(_responses),
                      _feedback.text.trim(),
                    );
                  } else {
                    _goTo(_index + 1);
                  }
                },
          child: Text(last ? 'Finish survey' : 'Next question'),
        ),
        if (_index > 0)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => _goTo(_index - 1),
            child: const Text('Previous question'),
          ),
      ],
    );
  }
}

class _SurveyOption extends StatelessWidget {
  const _SurveyOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 54),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
            backgroundColor: selected ? colors.primaryContainer : null,
            foregroundColor: selected
                ? colors.onPrimaryContainer
                : colors.onSurface,
          ),
          onPressed: onTap,
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
