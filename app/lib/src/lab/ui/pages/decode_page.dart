/// Decode: blind recognition sessions with measurable accuracy.
///
/// Messages are played without showing their meaning. The user answers
/// every slot. On a phone without vibration the rhythm is drawn without
/// labels and the session is recorded as on-screen, never mixed with felt
/// results.
library;

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/playback_controller.dart' show PresentationOutcome;
import '../../../domain/playback_adapter.dart' show Renderer;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/decode_session.dart';
import '../../domain/semantic.dart';
import '../../domain/touch_profile.dart';
import '../lab_widgets.dart';
import '../sequence_view.dart';

class DecodePage extends StatefulWidget {
  const DecodePage({super.key, this.random, this.clock, this.onShowInsights});

  final Random? random;
  final DateTime Function()? clock;
  final VoidCallback? onShowInsights;

  @override
  State<DecodePage> createState() => _DecodePageState();
}

class _DecodePageState extends State<DecodePage> {
  late final Random _random = widget.random ?? Random();
  DateTime _now() => (widget.clock ?? DateTime.now)();

  MessageDomain _domain = MessageDomain.navigation;
  int _count = 8;

  // Active session.
  List<SemanticMessage>? _plan;
  int _index = 0;
  final List<DecodeTrial> _done = [];
  final Map<Slot, String> _answers = {};
  int _replays = 0;
  DateTime? _heardAt;
  bool _revealed = false;
  DateTime? _startedAt;
  DecodeSession? _finished;

  /// Profile frozen at session start: every message plays with it and the
  /// session records its revision, even if the profile changes meanwhile.
  TouchProfile _sessionProfile = const TouchProfile();

  /// Felt (true) or on-screen (false), fixed by the first play.
  bool? _felt;

  /// Renderers that completed a play. The adapter picks per message (a long
  /// message may not fit the envelope limits), so one felt session can use
  /// several vibration renderers; all are recorded.
  final Set<Renderer> _used = {};

  /// True while the finished session is being saved.
  bool _saving = false;

  bool get _active => _plan != null;

  void _start() {
    final profile = LabScope.of(context).profile;
    setState(() {
      _plan = planTrials(_domain, _count, _random);
      _index = 0;
      _done.clear();
      _answers.clear();
      _replays = 0;
      _heardAt = null;
      _revealed = false;
      _sessionProfile = profile;
      _felt = null;
      _used.clear();
      _saving = false;
      _startedAt = _now();
      _finished = null;
    });
  }

  Future<void> _play() async {
    final lab = LabScope.of(context);
    final target = _plan![_index];
    final request = lab.requestFor(target, _sessionProfile);
    final vibrates = request.renderer.vibrates;
    if (_felt != null && _felt != vibrates) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Vibration availability changed. End this session and start a '
            'new one so felt and on-screen results stay separate.',
          ),
        ),
      );
      return;
    }
    _felt ??= vibrates;
    if (_heardAt != null) setState(() => _replays++);
    // Require the renderer chosen for this message, so a native fallback
    // mid-session fails visibly instead of silently changing the output.
    final outcome = await lab.player.present(
      request,
      requireRenderer: vibrates ? request.renderer : null,
    );
    if (!mounted) return;
    if (outcome == PresentationOutcome.completed) {
      setState(() {
        _used.add(request.renderer);
        _heardAt ??= _now();
      });
    }
  }

  String get _rendererLabel {
    if (_used.isEmpty) return Renderer.visual.label;
    final ordered = _used.toList()..sort((a, b) => a.index - b.index);
    return ordered.map((r) => r.label).join(' + ');
  }

  void _submit() {
    final target = _plan![_index];
    final ms = _heardAt == null
        ? 0
        : _now().difference(_heardAt!).inMilliseconds;
    setState(() {
      _done.add(
        DecodeTrial(
          target: target,
          answers: Map.of(_answers),
          responseMs: ms,
          replays: _replays,
        ),
      );
      _revealed = true;
    });
  }

  Future<void> _next() async {
    // Ignore a second tap that lands before the rebuild (it would skip a
    // message or record the session twice).
    if (!_revealed || _saving || _plan == null) return;
    final lab = LabScope.of(context);
    if (_index + 1 < _plan!.length) {
      setState(() {
        _index++;
        _answers.clear();
        _replays = 0;
        _heardAt = null;
        _revealed = false;
      });
      return;
    }
    _saving = true;
    final session = DecodeSession(
      startedAt: _startedAt ?? _now(),
      domain: _domain,
      profileRevision: _sessionProfile.revision,
      environment: _sessionProfile.environment,
      renderer: _rendererLabel,
      trials: List.of(_done),
    );
    await lab.addSession(session);
    if (!mounted) return;
    setState(() {
      _finished = session;
      _plan = null;
      _saving = false;
    });
  }

  void _abandon() {
    LabScope.of(context).player.stop();
    setState(() {
      _plan = null;
      _done.clear();
      _saving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lab, lab.player]),
      builder: (context, _) {
        if (_active) return _trial(context, lab);
        if (_finished case final s?) return _summary(context, s);
        return _setup(context, lab);
      },
    );
  }

  Widget _setup(BuildContext context, LabController lab) {
    final t = Theme.of(context).textTheme;
    final vibrates = lab.requestFor(lab.message).renderer.vibrates;
    return PageBody(
      children: [
        Text('Blind decoding', style: t.headlineSmall),
        const SizedBox(height: HlSpace.xs),
        const Muted(
          'Messages play without their meaning on screen. Answer every '
          'field. HapticLang scores each field and whole messages, and '
          'records the profile and environment used.',
        ),
        const LabHeading('Domain'),
        SegmentedButton<MessageDomain>(
          segments: [
            for (final d in MessageDomain.values)
              ButtonSegment(value: d, label: Text(d.label)),
          ],
          selected: {_domain},
          onSelectionChanged: (s) => setState(() => _domain = s.first),
        ),
        const LabHeading('Messages'),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 4, label: Text('4')),
            ButtonSegment(value: 8, label: Text('8')),
            ButtonSegment(value: 12, label: Text('12')),
          ],
          selected: {_count},
          onSelectionChanged: (s) => setState(() => _count = s.first),
        ),
        const SizedBox(height: HlSpace.lg),
        Panel(
          child: Text(
            '${vibrates ? 'Felt through vibration' : 'Shown on screen (no vibration here)'}'
            ' · ${lab.profile.environment.label} · profile revision '
            '${lab.profile.revision}',
          ),
        ),
        const SizedBox(height: HlSpace.lg),
        FilledButton(
          onPressed: _start,
          child: const Text('Start blind session'),
        ),
      ],
    );
  }

  Widget _trial(BuildContext context, LabController lab) {
    final t = Theme.of(context).textTheme;
    final c = HlColors.of(context);
    final target = _plan![_index];
    final request = lab.requestFor(target, _sessionProfile);
    final busy = lab.player.isBusy;
    final visual = !request.renderer.vibrates;
    final complete = Slot.values.every(_answers.containsKey);

    // A fresh scroll position per message, so "Play message" is in view
    // instead of the previous message's "Next message" offset.
    return PageBody(
      key: ValueKey<int>(_index),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Message ${_index + 1} of ${_plan!.length}',
                style: t.titleLarge,
              ),
            ),
            TextButton(onPressed: _abandon, child: const Text('End')),
          ],
        ),
        LinearProgressIndicator(value: _index / _plan!.length),
        const SizedBox(height: HlSpace.lg),
        if (visual) ...[
          SequenceView(
            sequence: request.sequence,
            playToken: lab.player.activeToken,
            showLegend: false,
            semanticsLabel: 'Rhythm drawing. Meaning hidden.',
          ),
          const SizedBox(height: HlSpace.md),
        ],
        FilledButton.icon(
          onPressed: busy || _revealed ? null : () => unawaited(_play()),
          icon: Icon(visual ? Icons.play_arrow : Icons.vibration),
          label: Text(
            busy
                ? (visual ? 'Watch the rhythm…' : 'Feel the message…')
                : (_heardAt == null ? 'Play message' : 'Play again'),
          ),
        ),
        SequenceMessage(player: lab.player),
        for (final slot in Slot.values) ...[
          LabHeading(slot.question(target.domain)),
          ValueChips(
            values: SemanticMessage.valuesFor(target.domain, slot),
            selected: _answers[slot] == null
                ? null
                : valueByWire(target.domain, slot, _answers[slot]!),
            enabled: _heardAt != null && !_revealed,
            onSelected: (v) => setState(() => _answers[slot] = v.wire),
          ),
          if (_revealed)
            Padding(
              padding: const EdgeInsets.only(top: HlSpace.xs),
              child: Text(
                _answers[slot] == target.valueAt(slot).wire
                    ? 'Correct'
                    : 'It was ${target.valueAt(slot).label}',
                style: t.bodySmall?.copyWith(
                  color: _answers[slot] == target.valueAt(slot).wire
                      ? c.accent
                      : c.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
        const SizedBox(height: HlSpace.xl),
        if (!_revealed)
          FilledButton(
            onPressed: complete && !busy ? _submit : null,
            child: const Text('Check answer'),
          )
        else ...[
          Text(target.meaning, style: t.titleMedium),
          const SizedBox(height: HlSpace.md),
          FilledButton(
            onPressed: () => unawaited(_next()),
            child: Text(
              _index + 1 < _plan!.length ? 'Next message' : 'See results',
            ),
          ),
        ],
      ],
    );
  }

  Widget _summary(BuildContext context, DecodeSession s) {
    final t = Theme.of(context).textTheme;
    return PageBody(
      children: [
        Text('Session results', style: t.headlineSmall),
        const SizedBox(height: HlSpace.sm),
        Text(
          '${pct(s.messageAccuracy)} of messages fully correct',
          style: t.titleLarge,
        ),
        Muted(
          '${s.trials.length} messages · ${s.renderer} · '
          '${s.environment.label} · mean answer time '
          '${seconds(s.meanResponseMs.round())}',
        ),
        const LabHeading('Accuracy by field'),
        for (final slot in Slot.values)
          AccuracyBar(label: slot.title(s.domain), value: s.accuracy(slot)),
        const SizedBox(height: HlSpace.xl),
        FilledButton(
          onPressed: widget.onShowInsights,
          child: const Text('Open insights'),
        ),
        const SizedBox(height: HlSpace.sm),
        OutlinedButton(
          onPressed: () => setState(() => _finished = null),
          child: const Text('New session'),
        ),
      ],
    );
  }
}
