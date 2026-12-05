/// Studio: an interactive tactile editor. Change duration, intensity,
/// frequency/texture, gaps and contrast, feel the difference immediately,
/// compare with the saved profile and browse the whole vocabulary.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../../app/profile_controller.dart' show fireAndForget;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/grammar.dart';
import '../../domain/semantic.dart';
import '../../domain/sequence_adapter.dart';
import '../../domain/touch_profile.dart';
import '../lab_widgets.dart';
import '../sequence_view.dart';

class StudioPage extends StatefulWidget {
  const StudioPage({super.key});

  @override
  State<StudioPage> createState() => _StudioPageState();
}

class _StudioPageState extends State<StudioPage> {
  TouchProfile? _draft;

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lab, lab.player]),
      builder: (context, _) {
        final saved = lab.profile;
        final draft = _draft ?? saved;
        final dirty = !draft.sameShape(saved);
        final m = lab.message;
        final seq = lab.sequenceFor(m, draft);
        final request = adaptSequence(seq, lab.capabilities);
        final timing = seq.timing;
        final t = Theme.of(context).textTheme;
        final caps = lab.capabilities;
        final vibrates = request.renderer.vibrates;
        final verb = vibrates ? 'Feel' : 'Preview';
        final playingDraft =
            identical(lab.player.activeRequest?.sequence.profile, draft) ||
            (lab.player.activeRequest?.sequence.profile.sameShape(draft) ??
                false);

        void edit(TouchProfile p) => setState(() => _draft = p);

        return PageBody(
          children: [
            Text('Tactile studio', style: t.headlineSmall),
            const SizedBox(height: HlSpace.xs),
            Muted(
              'Editing how “${m.meaning}” feels. Changes apply to every '
              'message, because the grammar is shared.',
            ),
            const SizedBox(height: HlSpace.lg),
            SequenceView(
              sequence: seq,
              playToken: playingDraft ? lab.player.activeToken : null,
            ),
            const SizedBox(height: HlSpace.sm),
            Text(
              '${seq.pulseCount} pulses · ${seconds(seq.totalMs)}'
              '${dirty ? ' · edited' : ''}',
              style: t.bodySmall?.copyWith(fontFeatures: tabularFigures),
            ),
            const SizedBox(height: HlSpace.md),
            FeelButton(
              player: lab.player,
              renderer: request.renderer,
              label: dirty ? '$verb edited version' : '$verb message',
              onFeel: () => fireAndForget(lab.feel(m, profile: draft)),
            ),
            if (dirty) ...[
              const SizedBox(height: HlSpace.sm),
              OutlinedButton.icon(
                onPressed: lab.player.isBusy
                    ? null
                    : () => fireAndForget(lab.feel(m)),
                icon: const Icon(Icons.compare_arrows),
                label: Text('$verb saved version (A/B)'),
              ),
            ],
            if (!vibrates) ...[
              const SizedBox(height: HlSpace.sm),
              const Muted(
                'No vibration is available, so playback is an on-screen '
                'preview only.',
              ),
            ],
            SequenceMessage(player: lab.player),
            const LabHeading('Intensity'),
            _ParamSlider(
              label: 'Comfortable strength',
              value: draft.intensity,
              min: ProfileBounds.minIntensity,
              max: ProfileBounds.maxIntensity,
              format: pct,
              note: caps.canVibrate && !caps.amplitudeControl
                  ? 'This motor has fixed strength; the value is kept for '
                        'phones that support it.'
                  : null,
              onChanged: (v) => edit(draft.copyWith(intensity: v)),
            ),
            _ParamSlider(
              label: 'Weakest felt strength',
              value: draft.floor,
              min: ProfileBounds.minFloor,
              max: ProfileBounds.maxFloor,
              format: pct,
              onChanged: (v) => edit(draft.copyWith(floor: v)),
            ),
            const LabHeading('Duration'),
            _ParamSlider(
              label: 'Pulse length',
              value: draft.durationScale,
              min: ProfileBounds.minDurationScale,
              max: ProfileBounds.maxDurationScale,
              format: (v) => '×${v.toStringAsFixed(2)}',
              onChanged: (v) => edit(draft.copyWith(durationScale: v)),
            ),
            _ParamSlider(
              label: 'Short / long contrast',
              value: draft.contrast,
              min: ProfileBounds.minContrast,
              max: ProfileBounds.maxContrast,
              format: (v) => '×${v.toStringAsFixed(2)}',
              onChanged: (v) => edit(draft.copyWith(contrast: v)),
            ),
            _ParamSlider(
              label: 'Gap length',
              value: draft.gapScale,
              min: ProfileBounds.minGapScale,
              max: ProfileBounds.maxGapScale,
              format: (v) => '×${v.toStringAsFixed(2)}',
              onChanged: (v) => edit(draft.copyWith(gapScale: v)),
            ),
            const LabHeading('Frequency / texture'),
            _ParamSlider(
              label: 'Smooth ↔ crisp',
              value: draft.textureBias,
              min: ProfileBounds.minTexture,
              max: ProfileBounds.maxTexture,
              format: pct,
              note: switch (request.lowHz) {
                final low? =>
                  'Carrier ${low.round()}–${request.highHz!.round()} Hz '
                      'on this motor.',
                null when caps.sharpnessControl =>
                  'Mapped to Core Haptics sharpness.',
                null =>
                  'This phone cannot change frequency; texture is '
                      'shown on screen only.',
              },
              onChanged: (v) => edit(draft.copyWith(textureBias: v)),
            ),
            const LabHeading('Repetition & environment'),
            const Muted(
              'Repetition carries urgency: routine plays once, important '
              'twice, critical adds three attention ticks first.',
            ),
            const SizedBox(height: HlSpace.sm),
            Wrap(
              spacing: HlSpace.sm,
              runSpacing: HlSpace.sm,
              children: [
                for (final e in Environment.values)
                  ChoiceChip(
                    label: Text(e.label),
                    selected: draft.environment == e,
                    onSelected: (_) => edit(draft.copyWith(environment: e)),
                  ),
              ],
            ),
            const LabHeading('Resulting timing'),
            Panel(
              child: Wrap(
                spacing: HlSpace.lg,
                runSpacing: HlSpace.sm,
                children: [
                  for (final e in timing.toJson().entries)
                    Text(
                      '${e.key.replaceAll('Ms', '')} ${e.value} ms',
                      style: t.bodySmall?.copyWith(
                        fontFeatures: tabularFigures,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: HlSpace.lg),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: dirty ? () => edit(saved) : null,
                    child: const Text('Discard'),
                  ),
                ),
                const SizedBox(width: HlSpace.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: dirty
                        ? () async {
                            await lab.saveProfile(draft);
                            if (mounted) setState(() => _draft = null);
                          }
                        : null,
                    child: const Text('Save to my profile'),
                  ),
                ),
              ],
            ),
            LabHeading(
              'Vocabulary',
              trailing: Text(m.domain.label, style: t.bodySmall),
            ),
            Muted(
              vibrates
                  ? 'Tap a value to feel its pattern on its own.'
                  : 'Tap a value to preview its pattern on screen.',
            ),
            const SizedBox(height: HlSpace.sm),
            _Vocabulary(lab: lab, profile: draft, vibrates: vibrates),
            const LabHeading('Export'),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: const JsonEncoder.withIndent('  ').convert({
                      'message': m.toJson(),
                      'profile': draft.toJson(),
                      'timing': timing.toJson(),
                      'segments': [
                        for (final s in seq.segments)
                          {
                            'on': s.on,
                            'ms': s.durationMs,
                            if (s.on) 'strength': s.strength,
                            if (s.on) 'texture': s.texture,
                            if (s.role != null) 'group': s.role!.name,
                          },
                      ],
                    }),
                  ),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pattern JSON copied.')),
                  );
                }
              },
              icon: const Icon(Icons.copy),
              label: const Text('Copy pattern as JSON'),
            ),
          ],
        );
      },
    );
  }
}

class _ParamSlider extends StatelessWidget {
  const _ParamSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.format,
    required this.onChanged,
    this.note,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String Function(double) format;
  final ValueChanged<double> onChanged;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(min, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              format(v),
              style: const TextStyle(fontFeatures: tabularFigures),
            ),
          ],
        ),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: 20,
          label: format(v),
          semanticFormatterCallback: format,
          onChanged: onChanged,
        ),
        if (note != null) ...[Muted(note!), const SizedBox(height: HlSpace.sm)],
      ],
    );
  }
}

class _Vocabulary extends StatelessWidget {
  const _Vocabulary({
    required this.lab,
    required this.profile,
    required this.vibrates,
  });
  final LabController lab;
  final TouchProfile profile;

  /// Whether playback reaches the motor, or is an on-screen preview only.
  final bool vibrates;

  @override
  Widget build(BuildContext context) {
    final m = lab.message;
    final d = m.domain;
    final t = Theme.of(context).textTheme;
    final entries = <(String, String, List<TactonPulse>, GroupRole)>[
      for (final v in SemanticMessage.valuesFor(d, Slot.identity))
        (
          Slot.identity.title(d),
          v.label,
          Vocabulary.identity(v),
          GroupRole.identity,
        ),
      for (final v in SemanticMessage.valuesFor(d, Slot.magnitude))
        (
          Slot.magnitude.title(d),
          v.label,
          Vocabulary.magnitude(v),
          GroupRole.magnitude,
        ),
      (
        'Urgency',
        'Critical (attention)',
        Vocabulary.attention,
        GroupRole.attention,
      ),
      for (final c in Confirmation.values)
        if (c != Confirmation.none)
          (
            'Confirmation',
            c.label,
            Vocabulary.confirmation(c),
            GroupRole.confirmation,
          ),
    ];
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
      child: Column(
        children: [
          for (final (slot, value, pulses, role) in entries)
            ListTile(
              dense: true,
              title: Text(value),
              subtitle: Text('$slot · ${Vocabulary.describe(pulses)}'),
              trailing: IconButton(
                tooltip: vibrates ? 'Feel $value' : 'Preview $value on screen',
                icon: Icon(vibrates ? Icons.vibration : Icons.play_arrow),
                onPressed: lab.player.isBusy
                    ? null
                    : () => fireAndForget(
                        lab.feelSequence(
                          encodeTacton(m, pulses, profile, role),
                        ),
                      ),
              ),
              titleTextStyle: t.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }
}
