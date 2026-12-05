/// Settings: comfort check, placement, pulse spacing, strength (only where
/// the phone supports it) and local data. Device diagnostics live on a
/// separate Device details screen.
library;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../../app/playback_controller.dart';
import '../../app/profile_controller.dart';
import '../../domain/cue.dart';
import '../../domain/device_capabilities.dart';
import '../../domain/pace_profile.dart';
import '../../domain/results_export.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';

/// The comfort sample is the opening practice cue.
const Cue comfortSample = Cue(direction: Direction.left, urgency: Urgency.now);

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) scope.playback.stop();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: Listenable.merge([
              scope.playback,
              scope.profile,
              scope.study,
            ]),
            builder: (context, _) => const _SettingsBody(),
          ),
        ),
      ),
    );
  }
}

class _SettingsBody extends StatelessWidget {
  const _SettingsBody();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final profile = scope.profile.profile;
    final caps = scope.playback.capabilities;
    final t = Theme.of(context).textTheme;
    final c = HlColors.of(context);

    return PageBody(
      children: [
        if (scope.profile.problem case final p?) ...[
          Text(p, style: t.bodyMedium?.copyWith(color: c.danger)),
          const SizedBox(height: HlSpace.md),
        ],
        const _ComfortCheck(),
        const SizedBox(height: HlSpace.xl),
        const Divider(),
        const SizedBox(height: HlSpace.lg),
        const SectionLabel('Where is your phone?'),
        SegmentedButton<CarryContext>(
          showSelectedIcon: false,
          segments: [
            for (final v in CarryContext.values)
              ButtonSegment(value: v, label: Text(v.label)),
          ],
          selected: {profile.context},
          onSelectionChanged: (s) =>
              fireAndForget(scope.profile.setContext(s.single)),
        ),
        const SizedBox(height: HlSpace.xs),
        Muted(
          profile.context == CarryContext.inPocket
              ? 'Pulses and pauses are a little longer'
                    '${caps.amplitudeControl ? ' and one step stronger' : ''} '
                    'so they come through clothing.'
              : 'Timing as designed, for a phone held in your hand.',
        ),
        const SizedBox(height: HlSpace.lg),
        const SectionLabel('Pulse spacing'),
        SegmentedButton<Pace>(
          showSelectedIcon: false,
          segments: [
            for (final v in Pace.values)
              ButtonSegment(value: v, label: Text(v.label)),
          ],
          selected: {profile.pace},
          onSelectionChanged: (s) =>
              fireAndForget(scope.profile.setPace(s.single)),
        ),
        const SizedBox(height: HlSpace.xs),
        Muted(
          profile.pace == Pace.spaced
              ? 'Every pulse and pause is about a third longer. The pattern '
                    'stays the same.'
              : 'The shortest timing that keeps short and long distinct.',
        ),
        const SizedBox(height: HlSpace.lg),
        const SectionLabel('Strength'),
        if (caps.canVibrate && caps.amplitudeControl)
          SegmentedButton<Strength>(
            showSelectedIcon: false,
            segments: [
              for (final v in Strength.values)
                ButtonSegment(value: v, label: Text(v.label)),
            ],
            selected: {profile.strength},
            onSelectionChanged: (s) =>
                fireAndForget(scope.profile.setStrength(s.single)),
          )
        else
          Muted(
            caps.canVibrate
                ? 'This phone uses one fixed vibration strength.'
                : 'This phone can show the rhythm on screen.',
          ),
        const SizedBox(height: HlSpace.xl),
        const Divider(),
        const SizedBox(height: HlSpace.lg),
        const _DataSection(),
        const SizedBox(height: HlSpace.xl),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Device details'),
          subtitle: const Text('What this phone’s vibration motor supports'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const DeviceDetailsPage()),
          ),
        ),
        const Divider(),
        const SizedBox(height: HlSpace.md),
        const Muted(
          'HapticLang works offline. Settings and results stay on this phone '
          'and are never uploaded.',
        ),
      ],
    );
  }
}

class _ComfortCheck extends StatelessWidget {
  const _ComfortCheck();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final playback = scope.playback;
    final profile = scope.profile.profile;
    final t = Theme.of(context).textTheme;
    final request = playback.prepare(comfortSample, profile);
    final busy = playback.isBusy && playback.activeCue == comfortSample;
    final vibrates = request.renderer.vibrates;

    void play() {
      playback.clearMessage();
      fireAndForget(playback.present(request).then((_) {}));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Comfort check'),
        Muted(
          vibrates
              ? 'Play a sample before your first test. It should feel clear '
                    'and comfortable.'
              : 'This phone can show the rhythm on screen. No comfort check '
                    'is needed.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: HlSpace.md),
        FilledButton.icon(
          onPressed: busy ? playback.stop : play,
          icon: Icon(busy ? Icons.stop_rounded : Icons.vibration),
          label: Text(busy ? 'Stop' : playLabel(request.renderer)),
        ),
        PlaybackMessage(state: playback.state, onRetry: play),
        if (vibrates)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Feels clear and comfortable'),
            value: profile.sampleConfirmed,
            onChanged: (v) =>
                fireAndForget(scope.profile.confirmSample(comfortable: v)),
          ),
      ],
    );
  }
}

class _DataSection extends StatelessWidget {
  const _DataSection();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final study = scope.study;
    final hasResults = study.history.isNotEmpty;
    final messenger = ScaffoldMessenger.of(context);

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: exportCsv(study.history)));
      messenger.showSnackBar(
        const SnackBar(content: Text('Results copied as CSV.')),
      );
    }

    Future<void> clear() async {
      final ok = await confirm(
        context,
        title: 'Clear all results?',
        body: 'Every saved test result on this phone will be deleted.',
        action: 'Clear results',
      );
      if (!ok) return;
      await study.clearHistory();
      messenger.showSnackBar(const SnackBar(content: Text('Results cleared.')));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Results'),
        if (study.problem case final p?)
          Padding(
            padding: const EdgeInsets.only(bottom: HlSpace.sm),
            child: Text(
              p,
              style: TextStyle(color: HlColors.of(context).danger),
            ),
          ),
        Wrap(
          spacing: HlSpace.sm,
          children: [
            TextButton(
              onPressed: hasResults ? () => fireAndForget(copy()) : null,
              child: const Text('Copy results (CSV)'),
            ),
            TextButton(
              onPressed: hasResults ? () => fireAndForget(clear()) : null,
              child: const Text('Clear results'),
            ),
          ],
        ),
      ],
    );
  }
}

/// Hardware diagnostics: what was detected, what was requested and what
/// the native adapter reported it applied.
class DeviceDetailsPage extends StatelessWidget {
  const DeviceDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Device details')),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([scope.playback, scope.profile]),
          builder: (context, _) => PageBody(
            children: deviceDetailRows(
              scope.playback,
              scope.profile.profile,
            ).map((r) => _DetailRow(label: r.$1, value: r.$2)).toList(),
          ),
        ),
      ),
    );
  }
}

/// Plain-language rows for the device details screen. Exposed for tests.
List<(String, String)> deviceDetailRows(
  PlaybackController playback,
  UserProfile profile,
) {
  final caps = playback.capabilities;
  if (!playback.capabilitiesLoaded) return const [('Vibration', 'Checking…')];
  final request = playback.prepare(comfortSample, profile);
  final last = playback.lastRequest;
  return [
    (
      'Vibration motor',
      switch ((caps.hasActuator, caps.isSimulator)) {
        (_, true) => 'Simulator, no motor',
        (true, _) => 'Available',
        _ => 'Not available',
      },
    ),
    if (caps.osVersion.isNotEmpty) ('System', caps.osVersion),
    ('Strength control', caps.amplitudeControl ? 'Available' : 'Not available'),
    ('Frequency control', _frequencyText(caps)),
    if (caps.platform == HapticPlatform.ios)
      (
        'Sharpness control',
        caps.sharpnessControl ? 'Available' : 'Not available',
      ),
    ('Output for practice', request.appliedSummary),
    if (request.fallbackReason case final r?) ('Why this output', r),
    if (last != null) ...[
      ('Last cue requested', last.appliedSummary),
      (
        'Last cue applied',
        playback.lastApplied?.label ?? 'Waiting for the phone to reply',
      ),
      if (playback.lastDetail case final d? when d.isNotEmpty)
        ('Phone reported', d),
    ],
    (
      'Note',
      'These are software requests. Feel and timing on this phone have not '
          'been measured.',
    ),
  ];
}

String _frequencyText(DeviceCapabilities caps) {
  final freq = caps.frequency;
  if (!caps.frequencyControl || freq == null) return 'Not available';
  final range = '${freq.minHz.round()}–${freq.maxHz.round()} Hz';
  final resonant = freq.resonantHz;
  return resonant == null ? range : '$range, resonant ${resonant.round()} Hz';
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: HlSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Muted(label, style: t.bodySmall),
            const SizedBox(height: 2),
            Text(value, style: t.bodyLarge),
          ],
        ),
      ),
    );
  }
}
