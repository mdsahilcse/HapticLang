/// Communicate: structured information in, a personalised tactile message
/// out. Shows the grammar groups, the device adaptation and a machine
/// decode of the generated timing.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../../app/profile_controller.dart' show fireAndForget;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/grammar.dart';
import '../../domain/machine_decoder.dart';
import '../../domain/semantic.dart';
import '../../domain/touch_profile.dart';
import '../lab_widgets.dart';
import '../sequence_view.dart';
import 'write_panel.dart';

/// Ready-made scenarios per domain.
final Map<MessageDomain, List<(String, SemanticMessage)>> scenarios = {
  MessageDomain.navigation: [
    (
      'Turn left in 150 m',
      const NavigationMessage(
        direction: NavDirection.left,
        distance: DistanceBand.mid,
        metres: 150,
        urgency: UrgencyLevel.important,
        confirmation: Confirmation.ask,
      ),
    ),
    (
      'Turn right now',
      const NavigationMessage(
        direction: NavDirection.right,
        distance: DistanceBand.near,
        urgency: UrgencyLevel.critical,
        confirmation: Confirmation.none,
      ),
    ),
    (
      'Keep straight',
      const NavigationMessage(
        direction: NavDirection.straight,
        distance: DistanceBand.far,
        urgency: UrgencyLevel.routine,
        confirmation: Confirmation.none,
      ),
    ),
    (
      'Correct turn',
      const NavigationMessage(
        direction: NavDirection.straight,
        distance: DistanceBand.far,
        urgency: UrgencyLevel.routine,
        confirmation: Confirmation.ok,
      ),
    ),
    (
      'Wrong turn — U-turn',
      const NavigationMessage(
        direction: NavDirection.uTurn,
        distance: DistanceBand.near,
        urgency: UrgencyLevel.critical,
        confirmation: Confirmation.wrong,
      ),
    ),
  ],
  MessageDomain.notification: [
    (
      'New messages',
      const NotificationMessage(
        category: AlertCategory.message,
        count: CountBand.few,
        urgency: UrgencyLevel.routine,
        confirmation: Confirmation.none,
      ),
    ),
    (
      'Incoming call',
      const NotificationMessage(
        category: AlertCategory.call,
        count: CountBand.one,
        urgency: UrgencyLevel.important,
        confirmation: Confirmation.ask,
      ),
    ),
    (
      'Meeting moved',
      const NotificationMessage(
        category: AlertCategory.calendar,
        count: CountBand.one,
        urgency: UrgencyLevel.important,
        confirmation: Confirmation.ask,
      ),
    ),
    (
      'Alarm',
      const NotificationMessage(
        category: AlertCategory.alarm,
        count: CountBand.one,
        urgency: UrgencyLevel.critical,
        confirmation: Confirmation.ask,
      ),
    ),
  ],
};

class CommunicatePage extends StatelessWidget {
  const CommunicatePage({super.key});

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lab, lab.player]),
      builder: (context, _) => _Body(lab: lab),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.lab});
  final LabController lab;

  @override
  Widget build(BuildContext context) {
    final write = lab.composeMode == ComposeMode.write;
    return PageBody(
      children: [
        // First, so the choice stays in view at any text size.
        _ModeSwitch(lab: lab),
        const SizedBox(height: HlSpace.lg),
        _Intro(
          kicker: write ? 'Write freely' : 'Structured message',
          title: write
              ? 'Write anything. Feel its rhythm.'
              : lab.message.meaning,
          lede: write
              ? 'Any language, emoji or symbol becomes a precise pattern of '
                    'short and long pulses.'
              : 'Pick a direction or an alert. HapticLang shapes it into one '
                    'shared touch grammar, tuned to you and to this phone.',
        ),
        const SizedBox(height: HlSpace.xl),
        if (write) WritePanel(lab: lab) else _FieldsBody(lab: lab),
      ],
    );
  }
}

/// Editorial page opening: small kicker, generous headline, calm lede.
class _Intro extends StatelessWidget {
  const _Intro({required this.kicker, required this.title, required this.lede});
  final String kicker;
  final String title;
  final String lede;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = HlColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: HlSpace.md),
        Text(
          kicker,
          style: t.labelLarge?.copyWith(
            color: c.accent,
            letterSpacing: 0.4,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: HlSpace.sm),
        Semantics(
          header: true,
          child: Text(
            title,
            style: t.headlineMedium?.copyWith(
              fontWeight: FontWeight.w500,
              letterSpacing: -0.5,
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: HlSpace.md),
        Text(lede, style: t.bodyLarge?.copyWith(color: c.muted, height: 1.5)),
      ],
    );
  }
}

/// Compact, prominent switch between free text and structured fields.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.lab});
  final LabController lab;

  @override
  Widget build(BuildContext context) => SegmentedButton<ComposeMode>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(
        value: ComposeMode.write,
        icon: Icon(Icons.edit_note),
        label: Text('Write'),
        tooltip: 'Write any text',
      ),
      ButtonSegment(
        value: ComposeMode.fields,
        icon: Icon(Icons.tune),
        label: Text('Fields'),
        tooltip: 'Directions and notifications',
      ),
    ],
    selected: {lab.composeMode},
    onSelectionChanged: (s) => lab.setComposeMode(s.first),
  );
}

class _FieldsBody extends StatelessWidget {
  const _FieldsBody({required this.lab});
  final LabController lab;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final m = lab.message;
    final domain = m.domain;
    final seq = lab.sequenceFor(m);
    final request = lab.requestFor(m);
    final machine = decodeSequence(seq);
    final active = lab.player.activeRequest?.sequence;
    final playing =
        active != null && active.source == null && active.message == m
        ? lab.player.activeToken
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<MessageDomain>(
          segments: [
            for (final d in MessageDomain.values)
              ButtonSegment(value: d, label: Text(d.label)),
          ],
          selected: {domain},
          onSelectionChanged: (s) => lab.setDomain(s.first),
        ),
        const SizedBox(height: HlSpace.md),
        Wrap(
          spacing: HlSpace.sm,
          runSpacing: HlSpace.sm,
          children: [
            for (final (name, msg) in scenarios[domain]!)
              ActionChip(
                avatar: const Icon(Icons.bolt, size: 18),
                label: Text(name),
                onPressed: () => lab.setMessage(msg),
              ),
          ],
        ),
        for (final slot in Slot.values) ...[
          LabHeading(slot.title(domain)),
          ValueChips(
            values: SemanticMessage.valuesFor(domain, slot),
            selected: m.valueAt(slot),
            onSelected: (v) => lab.setSlot(slot, v),
          ),
          if (slot == Slot.magnitude && m is NavigationMessage)
            _DistanceSlider(lab: lab, message: m),
        ],
        const LabHeading('Environment'),
        ValueChipsEnv(
          selected: lab.profile.environment,
          onSelected: (e) => lab.setEnvironment(e),
        ),
        const SizedBox(height: HlSpace.xs),
        Muted(lab.profile.environment.description),
        LabHeading(
          'Tactile sequence',
          top: HlSpace.xxl,
          trailing: Text(
            '${seq.pulseCount} pulses · ${seconds(seq.totalMs)}',
            style: t.bodySmall?.copyWith(fontFeatures: tabularFigures),
          ),
        ),
        Stage(
          child: SequenceView(sequence: seq, playToken: playing),
        ),
        const SizedBox(height: HlSpace.lg),
        FeelButton(
          player: lab.player,
          renderer: request.renderer,
          label: request.renderer.vibrates ? 'Feel message' : null,
          onFeel: () => fireAndForget(lab.feel(m)),
        ),
        SequenceMessage(
          player: lab.player,
          onRetry: () => fireAndForget(lab.feel(m)),
        ),
        const LabHeading('How it is built', top: HlSpace.xxl),
        _GrammarBreakdown(message: m),
        const LabHeading('Decoding check', top: HlSpace.xxl),
        Panel(
          child: switch (machine) {
            Decoded(:final message) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  message == m ? Icons.verified : Icons.error_outline,
                  color: message == m
                      ? HlColors.of(context).accent
                      : HlColors.of(context).danger,
                ),
                const SizedBox(width: HlSpace.sm),
                Expanded(
                  child: Text(
                    message == m
                        ? 'Decoded from pulse and gap lengths, using your '
                              'timing profile and the ${m.domain.label} '
                              'vocabulary: “${message.meaning}”. It matches '
                              'the input without strength or texture, so the '
                              'meaning survives on a fixed-strength motor.'
                        : 'Decoder read “${message.meaning}”, which differs.',
                  ),
                ),
              ],
            ),
            Undecodable(:final reason) => Text('Not decodable: $reason'),
          },
        ),
        const LabHeading('On this phone', top: HlSpace.xxl),
        Panel(child: SupportTable(request: request)),
        if (request.fallbackReason case final why?) ...[
          const SizedBox(height: HlSpace.sm),
          Muted(why),
        ],
        const LabHeading('Structured input', top: HlSpace.xxl),
        _JsonPanel(lab: lab),
      ],
    );
  }
}

/// Environment chips (environment is not a [FieldValue]).
class ValueChipsEnv extends StatelessWidget {
  const ValueChipsEnv({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final Environment selected;
  final ValueChanged<Environment> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: HlSpace.sm,
    runSpacing: HlSpace.sm,
    children: [
      for (final e in Environment.values)
        ChoiceChip(
          label: Text(e.label),
          selected: e == selected,
          onSelected: (_) => onSelected(e),
        ),
    ],
  );
}

class _DistanceSlider extends StatelessWidget {
  const _DistanceSlider({required this.lab, required this.message});
  final LabController lab;
  final NavigationMessage message;

  @override
  Widget build(BuildContext context) {
    final metres = (message.metres ?? message.distance.typicalMetres)
        .clamp(0, 500)
        .toDouble();
    return Padding(
      padding: const EdgeInsets.only(top: HlSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Slider(
              value: metres,
              min: 0,
              max: 500,
              divisions: 50,
              label: '${metres.round()} m',
              semanticFormatterCallback: (v) => '${v.round()} metres',
              onChanged: (v) => lab.setMessage(
                NavigationMessage(
                  direction: message.direction,
                  distance: DistanceBand.fromMetres(v),
                  metres: v.round(),
                  urgency: message.urgency,
                  confirmation: message.confirmation,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              '${metres.round()} m',
              textAlign: TextAlign.end,
              style: const TextStyle(fontFeatures: tabularFigures),
            ),
          ),
        ],
      ),
    );
  }
}

class _GrammarBreakdown extends StatelessWidget {
  const _GrammarBreakdown({required this.message});
  final SemanticMessage message;

  @override
  Widget build(BuildContext context) {
    final d = message.domain;
    final rows = <(String, String, String)>[
      if (message.urgency == UrgencyLevel.critical)
        ('Attention', 'Critical', Vocabulary.describe(Vocabulary.attention)),
      (
        Slot.identity.title(d),
        message.identity.label,
        Vocabulary.describe(Vocabulary.identity(message.identity)),
      ),
      (
        Slot.magnitude.title(d),
        message.magnitude.label,
        Vocabulary.describe(Vocabulary.magnitude(message.magnitude)),
      ),
      (
        'Urgency',
        message.urgency.label,
        switch (message.urgency) {
          UrgencyLevel.routine => 'played once, softer',
          UrgencyLevel.important => 'played twice',
          UrgencyLevel.critical =>
            'attention ticks, then played twice, '
                'strongest',
        },
      ),
      (
        'Confirmation',
        message.confirmation.label,
        Vocabulary.describe(Vocabulary.confirmation(message.confirmation)),
      ),
    ];
    final t = Theme.of(context).textTheme;
    return Panel(
      child: Column(
        children: [
          for (final (slot, value, pattern) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 104, child: Text(slot, style: t.bodySmall)),
                  Expanded(
                    child: Text(
                      value,
                      style: t.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(child: Text(pattern, style: t.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _JsonPanel extends StatelessWidget {
  const _JsonPanel({required this.lab});
  final LabController lab;

  Future<void> _edit(BuildContext context) async {
    final result = await showDialog<SemanticMessage>(
      context: context,
      builder: (_) => _JsonDialog(
        initial: const JsonEncoder.withIndent('  ')
            .convert(lab.message.toJson()),
      ),
    );
    if (result != null) lab.setMessage(result);
  }

  @override
  Widget build(BuildContext context) {
    final pretty = const JsonEncoder.withIndent('  ')
        .convert(lab.message.toJson());
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SelectableText(
            pretty,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
          const SizedBox(height: HlSpace.sm),
          Wrap(
            spacing: HlSpace.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () => fireAndForget(_edit(context)),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit JSON'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: lab.message.encode()),
                  );
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Message JSON copied.')),
                    );
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _JsonDialog extends StatefulWidget {
  const _JsonDialog({required this.initial});
  final String initial;

  @override
  State<_JsonDialog> createState() => _JsonDialogState();
}

class _JsonDialogState extends State<_JsonDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.initial,
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open() {
    try {
      Navigator.pop(context, parseMessage(_text.text.trim()));
    } on MessageFormatException catch (e) {
      setState(() => _error = e.detail);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Structured message'),
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _text,
        maxLines: 10,
        minLines: 6,
        style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
        decoration: InputDecoration(
          helperText:
              'Example: {"domain":"navigation","direction":"left",'
              '"distance_m":150,"urgency":"important","confirmation":"ask"}',
          helperMaxLines: 4,
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _open, child: const Text('Use message')),
    ],
  );
}
