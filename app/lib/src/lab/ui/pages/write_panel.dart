/// Compose → Write: any Unicode text in, a reversible rhythm out.
///
/// Uses the same adapter, profile and player as structured messages, so
/// device fallback, interruption and lifecycle handling are shared.
library;

import 'package:flutter/services.dart'
    show TextEditingValue, TextInputFormatter, TextSelection;
import 'package:material_ui/material_ui.dart';

import '../../../app/profile_controller.dart' show fireAndForget;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/sequence_adapter.dart';
import '../../domain/text_rhythm.dart';
import '../lab_widgets.dart';
import '../sequence_view.dart';

/// Quick starts that show different scripts and emoji.
const List<String> writeSamples = [
  'Hi 👋',
  'On my way',
  'Привет',
  '你好',
  'مرحبا',
];

/// Keeps typed or pasted text within the byte limit, cutting whole
/// user-perceived characters so emoji are never split.
class Utf8LimitFormatter extends TextInputFormatter {
  const Utf8LimitFormatter([this.maxBytes = TextRhythmLimits.maxBytes]);
  final int maxBytes;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (utf8Length(newValue.text) <= maxBytes) return newValue;
    final out = StringBuffer();
    var used = 0;
    for (final ch in newValue.text.characters) {
      final n = utf8Length(ch);
      if (used + n > maxBytes) break;
      out.write(ch);
      used += n;
    }
    final text = out.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

class WritePanel extends StatefulWidget {
  const WritePanel({super.key, required this.lab});
  final LabController lab;

  @override
  State<WritePanel> createState() => _WritePanelState();
}

class _WritePanelState extends State<WritePanel> {
  late final TextEditingController _input = TextEditingController(
    text: widget.lab.text,
  );

  /// Samples and Clear change the text outside the field.
  void _syncFromLab() {
    final text = widget.lab.text;
    if (_input.text == text) return;
    _input.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _syncFromLab();
    final lab = widget.lab;
    final rhythm = lab.textRhythm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TextInput(controller: _input, lab: lab),
        const SizedBox(height: HlSpace.md),
        Wrap(
          spacing: HlSpace.sm,
          runSpacing: HlSpace.sm,
          children: [
            for (final s in writeSamples)
              ActionChip(label: Text(s), onPressed: () => lab.setText(s)),
          ],
        ),
        if (rhythm.isEmpty)
          const _EmptyStage()
        else
          _RhythmStage(lab: lab, rhythm: rhythm),
        const LabHeading('How text becomes touch', top: HlSpace.xxl),
        _Method(rhythm: rhythm),
      ],
    );
  }
}

class _TextInput extends StatelessWidget {
  const _TextInput({required this.controller, required this.lab});
  final TextEditingController controller;
  final LabController lab;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final t = Theme.of(context).textTheme;
    final used = utf8Length(lab.text);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(HlSize.controlRadius),
      borderSide: BorderSide(color: c.divider),
    );
    return TextField(
      controller: controller,
      onChanged: lab.setText,
      minLines: 2,
      maxLines: 5,
      inputFormatters: const [Utf8LimitFormatter()],
      textCapitalization: TextCapitalization.sentences,
      style: t.titleLarge?.copyWith(fontWeight: FontWeight.w400, height: 1.35),
      decoration: InputDecoration(
        labelText: 'Your text',
        hintText: 'A word, a name, an emoji…',
        filled: true,
        fillColor: c.surface,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: c.accent, width: 2),
        ),
        counterText: '$used / ${TextRhythmLimits.maxBytes} bytes',
        suffixIcon: lab.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear text',
                icon: const Icon(Icons.close),
                onPressed: () => lab.setText(''),
              ),
      ),
    );
  }
}

class _EmptyStage extends StatelessWidget {
  const _EmptyStage();

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: HlSpace.xl),
      child: Stage(
        child: Column(
          children: [
            Icon(Icons.graphic_eq, size: 32, color: c.muted),
            const SizedBox(height: HlSpace.sm),
            Text(
              'Nothing to feel yet. Type above or pick a sample, and its '
              'rhythm appears here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: c.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _RhythmStage extends StatelessWidget {
  const _RhythmStage({required this.lab, required this.rhythm});
  final LabController lab;
  final TextRhythm rhythm;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final index = lab.textPart;
    final part = rhythm.parts[index];
    final count = rhythm.parts.length;
    final request = adaptSequence(part.sequence, lab.capabilities);
    final playing = lab.player.activeRequest?.sequence == part.sequence
        ? lab.player.activeToken
        : null;
    // Shared scale so a short final part looks shorter.
    final scale = rhythm.parts
        .map((p) => p.sequence.totalMs)
        .reduce((a, b) => a > b ? a : b);
    final label = count > 1 ? 'Feel part ${index + 1}' : 'Feel text';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabHeading(
          'Rhythm',
          top: HlSpace.xxl,
          trailing: Text(
            '${part.sequence.pulseCount} pulses · '
            '${seconds(part.sequence.totalMs)}',
            style: t.bodySmall?.copyWith(fontFeatures: tabularFigures),
          ),
        ),
        Stage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SequenceView(
                key: const ValueKey('text-rhythm'),
                sequence: part.sequence,
                scaleMs: scale,
                playToken: playing,
                height: 84,
                showLegend: false,
                semanticsLabel:
                    'Rhythm of part ${index + 1} of $count: '
                    '${part.sequence.pulseCount} pulses over '
                    '${seconds(part.sequence.totalMs)}.',
              ),
              const SizedBox(height: HlSpace.md),
              _ByteStrip(part: part),
            ],
          ),
        ),
        if (count > 1) _PartNavigator(lab: lab, rhythm: rhythm),
        const SizedBox(height: HlSpace.lg),
        FeelButton(
          player: lab.player,
          renderer: request.renderer,
          label: request.renderer.vibrates ? label : null,
          onFeel: () => fireAndForget(lab.feelTextPart()),
        ),
        SequenceMessage(
          player: lab.player,
          onRetry: () => fireAndForget(lab.feelTextPart()),
        ),
        if (request.fallbackReason case final why?) ...[
          const SizedBox(height: HlSpace.sm),
          Muted(why),
        ],
        const LabHeading('On this phone', top: HlSpace.xxl),
        Panel(child: SupportTable(request: request)),
      ],
    );
  }
}

/// Each byte of the part: the character it belongs to and its bits, in the
/// same order as the pulses above.
class _ByteStrip extends StatelessWidget {
  const _ByteStrip({required this.part});
  final TextPart part;

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final t = Theme.of(context).textTheme;
    return Wrap(
      spacing: HlSpace.md,
      runSpacing: HlSpace.sm,
      children: [
        for (final b in part.bytes)
          Semantics(
            label:
                '${b.leading ? b.character : 'continues ${b.character}'}, '
                'bits ${b.bits}',
            excludeSemantics: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  b.leading ? b.character : '··',
                  style: t.titleMedium?.copyWith(
                    color: b.leading ? c.text : c.muted,
                  ),
                ),
                Text(
                  b.bits,
                  style: t.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    fontFeatures: tabularFigures,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PartNavigator extends StatelessWidget {
  const _PartNavigator({required this.lab, required this.rhythm});
  final LabController lab;
  final TextRhythm rhythm;

  @override
  Widget build(BuildContext context) {
    final i = lab.textPart;
    final count = rhythm.parts.length;
    final t = Theme.of(context).textTheme;
    final preview = rhythm.parts[i].preview;
    return Padding(
      padding: const EdgeInsets.only(top: HlSpace.sm),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous part',
            icon: const Icon(Icons.chevron_left),
            onPressed: i > 0 ? () => lab.setTextPart(i - 1) : null,
          ),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                preview.isEmpty
                    ? 'Part ${i + 1} of $count'
                    : 'Part ${i + 1} of $count · “$preview”',
                textAlign: TextAlign.center,
                style: t.bodyMedium?.copyWith(fontFeatures: tabularFigures),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next part',
            icon: const Icon(Icons.chevron_right),
            onPressed: i < count - 1 ? () => lab.setTextPart(i + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _Method extends StatelessWidget {
  const _Method({required this.rhythm});
  final TextRhythm rhythm;

  static const _steps = [
    'Your text is read as UTF-8 bytes, exactly as typed, so any script, '
        'symbol or emoji works.',
    'Each byte becomes eight pulses: a short pulse for 0, a long one for 1.',
    'A longer pause separates bytes. Text plays in parts of up to '
        '${TextRhythmLimits.bytesPerPart} bytes, which you step through.',
  ];

  @override
  Widget build(BuildContext context) {
    final c = HlColors.of(context);
    final t = Theme.of(context).textTheme;
    final roundTrip = _roundTrip();
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, s) in _steps.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      '${i + 1}',
                      style: t.titleMedium?.copyWith(color: c.accent),
                    ),
                  ),
                  Expanded(
                    child: Text(s, style: t.bodyMedium?.copyWith(height: 1.45)),
                  ),
                ],
              ),
            ),
          if (roundTrip != null) ...[
            const SizedBox(height: HlSpace.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  roundTrip.ok ? Icons.verified : Icons.error_outline,
                  size: 20,
                  color: roundTrip.ok ? c.accent : c.danger,
                ),
                const SizedBox(width: HlSpace.sm),
                Expanded(child: Text(roundTrip.text, style: t.bodySmall)),
              ],
            ),
          ],
          const SizedBox(height: HlSpace.md),
          Muted(
            'This is an exact code for machines and patient practice, not a '
            'quick-to-learn language. For directions and alerts meant to be '
            'understood by feel, use Fields.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }

  ({bool ok, String text})? _roundTrip() {
    if (rhythm.isEmpty) return null;
    final n = rhythm.parts.length;
    try {
      final back = decodeTextParts([for (final p in rhythm.parts) p.sequence]);
      if (back != rhythm.text) {
        return (ok: false, text: 'Decoding gave different text: “$back”.');
      }
      return (
        ok: true,
        text:
            'Reversible: reading only the pulse and pause lengths of '
            '${n == 1 ? 'this rhythm' : 'all $n parts'} gives back '
            'exactly your text.',
      );
    } on TextDecodeException catch (e) {
      return (ok: false, text: 'Not decodable: ${e.message}');
    }
  }
}
