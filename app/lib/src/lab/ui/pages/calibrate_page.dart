/// Calibrate: discovers what this person can feel and tell apart, then
/// personalises the profile with an explained list of changes.
///
/// Steps: weakest felt strength → comfortable strength → short vs long
/// (6 trials) → two vs three ticks (6 trials) → environment → apply.
library;

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/playback_controller.dart' show PresentationOutcome;
import '../../../ui/theme/tokens.dart';
import '../../../ui/widgets/common.dart';
import '../../app/lab_controller.dart';
import '../../domain/grammar.dart';
import '../../domain/semantic.dart';
import '../../domain/touch_profile.dart';
import '../lab_widgets.dart';

enum _Step { intro, threshold, comfort, shortLong, count, environment, done }

class CalibratePage extends StatefulWidget {
  const CalibratePage({super.key, this.random});

  /// Injected for tests.
  final Random? random;

  @override
  State<CalibratePage> createState() => _CalibratePageState();
}

class _CalibratePageState extends State<CalibratePage> {
  static const List<double> _levels = [
    0.05,
    0.1,
    0.15,
    0.2,
    0.3,
    0.4,
    0.5,
    0.6,
    0.8,
    1.0,
  ];
  static const int _trials = 6;

  late final Random _random = widget.random ?? Random();
  _Step _step = _Step.intro;

  int _levelIndex = 0;
  double? _floor;
  double _comfort = 0.75;

  final List<bool> _slTargets = [];
  int _slCorrect = 0;
  final List<int> _countTargets = [];
  int _countCorrect = 0;
  bool _played = false;
  Environment _environment = Environment.inHand;

  List<ProfileChange> _changes = const [];

  /// A profile whose strongest pulse is exactly [level] (no clamping), so
  /// the threshold search can go below the normal minimum.
  static TouchProfile _rawAt(double level) =>
      TouchProfile(floor: 0, intensity: level);

  SemanticMessage get _ctx => SemanticMessage.example(MessageDomain.navigation);

  Future<PresentationOutcome> _play(List<TactonPulse> pulses, TouchProfile p) {
    final lab = LabScope.of(context);
    return lab.feelSequence(encodeTacton(_ctx, pulses, p, GroupRole.identity));
  }

  TouchProfile get _timingProfile =>
      LabScope.of(context).profile.copyWith(environment: _environment);

  void _start() {
    final lab = LabScope.of(context);
    final p = lab.profile;
    setState(() {
      _environment = p.environment;
      _comfort = p.intensity;
      _floor = null;
      _levelIndex = 0;
      _slTargets
        ..clear()
        ..addAll(List.generate(_trials, (i) => i.isEven))
        ..shuffle(_random);
      _countTargets
        ..clear()
        ..addAll(List.generate(_trials, (i) => i.isEven ? 2 : 3))
        ..shuffle(_random);
      _slCorrect = 0;
      _countCorrect = 0;
      _played = false;
      final caps = lab.capabilities;
      _step = caps.canVibrate && caps.amplitudeControl
          ? _Step.threshold
          : _Step.shortLong;
    });
  }

  int get _slIndex =>
      _trials - _slTargets.length; // targets are consumed as answered
  int get _countIndex => _trials - _countTargets.length;

  void _answerShortLong(bool saidLong) {
    final target = _slTargets.removeAt(0);
    setState(() {
      if (target == saidLong) _slCorrect++;
      _played = false;
      if (_slTargets.isEmpty) _step = _Step.count;
    });
  }

  void _answerCount(int said) {
    final target = _countTargets.removeAt(0);
    setState(() {
      if (target == said) _countCorrect++;
      _played = false;
      if (_countTargets.isEmpty) _step = _Step.environment;
    });
  }

  Future<void> _finish() async {
    final lab = LabScope.of(context);
    final base = lab.profile.copyWith(environment: _environment);
    final caps = lab.capabilities;
    final result = applyCalibration(
      base,
      CalibrationResult(
        detectedFloor: _floor,
        comfortableIntensity: caps.amplitudeControl ? _comfort : null,
        shortLongCorrect: _slCorrect,
        shortLongTrials: _trials,
        countCorrect: _countCorrect,
        countTrials: _trials,
      ),
    );
    await lab.saveProfile(result.profile);
    if (!mounted) return;
    setState(() {
      _changes = result.changes;
      _step = _Step.done;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lab = LabScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([lab, lab.player]),
      builder: (context, _) => PageBody(
        children: [
          Text('Calibrate', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: HlSpace.xs),
          const Muted(
            'About two minutes. Hold the phone the way you will use it. '
            'Answer honestly — mistakes are what personalise the patterns.',
          ),
          const SizedBox(height: HlSpace.lg),
          if (!lab.capabilities.canVibrate) ...[
            Panel(
              child: Text(
                lab.capabilities.isSimulator
                    ? 'This is a simulator: vibration cannot be felt here. '
                          'Run calibration on a real phone.'
                    : 'No vibration motor was detected. Calibration needs '
                          'a phone that vibrates.',
              ),
            ),
            const SizedBox(height: HlSpace.lg),
          ],
          ..._stepBody(context, lab),
          SequenceMessage(player: lab.player),
        ],
      ),
    );
  }

  List<Widget> _stepBody(BuildContext context, LabController lab) {
    final t = Theme.of(context).textTheme;
    final busy = lab.player.isBusy;
    Widget progress(String label, int i, int n) => Padding(
      padding: const EdgeInsets.only(bottom: HlSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: t.titleMedium),
          const SizedBox(height: HlSpace.xs),
          LinearProgressIndicator(value: n == 0 ? 0 : i / n),
        ],
      ),
    );

    switch (_step) {
      case _Step.intro:
        final p = lab.profile;
        return [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.calibrated ? 'Calibrated' : 'Not calibrated yet',
                  style: t.titleMedium,
                ),
                const SizedBox(height: HlSpace.xs),
                Text(
                  'Strength ${pct(p.intensity)} · weakest felt '
                  '${pct(p.floor)} · pulse ×${p.durationScale.toStringAsFixed(2)}'
                  ' · gaps ×${p.gapScale.toStringAsFixed(2)} · contrast '
                  '×${p.contrast.toStringAsFixed(2)} · ${p.environment.label}',
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: HlSpace.lg),
          FilledButton(
            onPressed: _start,
            child: Text(p.calibrated ? 'Calibrate again' : 'Start calibration'),
          ),
          const SizedBox(height: HlSpace.sm),
          OutlinedButton(
            onPressed: () => fireAndForgetFuture(lab.resetProfile()),
            child: const Text('Reset to defaults'),
          ),
        ];

      case _Step.threshold:
        final level = _levels[_levelIndex];
        return [
          progress(
            '1 · Weakest pulse you can feel',
            _levelIndex,
            _levels.length,
          ),
          Text('Strength ${pct(level)}', style: t.headlineSmall),
          const SizedBox(height: HlSpace.sm),
          const Muted('Play the pulse. Did you feel anything at all?'),
          const SizedBox(height: HlSpace.md),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    setState(() => _played = true);
                    fireAndForgetFuture(
                      _play(const [
                        TactonPulse(PulseClass.hold, 1, TactonTexture.neutral),
                      ], _rawAt(level)),
                    );
                  },
            icon: const Icon(Icons.vibration),
            label: const Text('Play pulse'),
          ),
          const SizedBox(height: HlSpace.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: !_played || busy
                      ? null
                      : () => setState(() {
                          _played = false;
                          if (_levelIndex < _levels.length - 1) {
                            _levelIndex++;
                          } else {
                            _floor = _levels.last;
                            _step = _Step.comfort;
                          }
                        }),
                  child: const Text('Nothing yet'),
                ),
              ),
              const SizedBox(width: HlSpace.sm),
              Expanded(
                child: FilledButton(
                  onPressed: !_played || busy
                      ? null
                      : () => setState(() {
                          _played = false;
                          _floor = level;
                          if (_comfort < level + 0.2) {
                            _comfort = (level + 0.2).clamp(0.3, 1.0);
                          }
                          _step = _Step.comfort;
                        }),
                  child: const Text('I felt it'),
                ),
              ),
            ],
          ),
        ];

      case _Step.comfort:
        return [
          progress('2 · Comfortable strength', 1, 1),
          const Muted(
            'Pick the strength that is clearly noticeable but not '
            'unpleasant. Play it as often as you like.',
          ),
          Slider(
            value: _comfort,
            min: ProfileBounds.minIntensity,
            max: ProfileBounds.maxIntensity,
            divisions: 14,
            label: pct(_comfort),
            semanticFormatterCallback: pct,
            onChanged: (v) => setState(() => _comfort = v),
          ),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () => fireAndForgetFuture(
                    _play(const [
                      TactonPulse(PulseClass.short, 1, TactonTexture.neutral),
                      TactonPulse(PulseClass.long, 1, TactonTexture.neutral),
                    ], _rawAt(_comfort)),
                  ),
            icon: const Icon(Icons.vibration),
            label: Text('Feel ${pct(_comfort)}'),
          ),
          const SizedBox(height: HlSpace.sm),
          OutlinedButton(
            onPressed: busy
                ? null
                : () => setState(() => _step = _Step.shortLong),
            child: const Text('This is comfortable'),
          ),
        ];

      case _Step.shortLong:
        final longTarget = _slTargets.first;
        return [
          progress('3 · Short or long?', _slIndex, _trials),
          const Muted(
            'You will feel one pulse. Was it short or long? No hints are '
            'shown.',
          ),
          const SizedBox(height: HlSpace.md),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    setState(() => _played = true);
                    fireAndForgetFuture(
                      _play([
                        TactonPulse(
                          longTarget ? PulseClass.long : PulseClass.short,
                          TactonLevel.normal,
                          TactonTexture.neutral,
                        ),
                      ], _timingProfile),
                    );
                  },
            icon: const Icon(Icons.vibration),
            label: Text(_played ? 'Play again' : 'Play pulse'),
          ),
          const SizedBox(height: HlSpace.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: !_played || busy
                      ? null
                      : () => _answerShortLong(false),
                  child: const Text('Short'),
                ),
              ),
              const SizedBox(width: HlSpace.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: !_played || busy
                      ? null
                      : () => _answerShortLong(true),
                  child: const Text('Long'),
                ),
              ),
            ],
          ),
        ];

      case _Step.count:
        final tickTarget = _countTargets.first;
        return [
          progress('4 · Two or three ticks?', _countIndex, _trials),
          const Muted('Count the quick ticks.'),
          const SizedBox(height: HlSpace.md),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    setState(() => _played = true);
                    fireAndForgetFuture(
                      _play(
                        List.filled(
                          tickTarget,
                          const TactonPulse(
                            PulseClass.tick,
                            TactonLevel.normal,
                            TactonTexture.crisp,
                          ),
                        ),
                        _timingProfile,
                      ),
                    );
                  },
            icon: const Icon(Icons.vibration),
            label: Text(_played ? 'Play again' : 'Play ticks'),
          ),
          const SizedBox(height: HlSpace.sm),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: !_played || busy ? null : () => _answerCount(2),
                  child: const Text('Two'),
                ),
              ),
              const SizedBox(width: HlSpace.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: !_played || busy ? null : () => _answerCount(3),
                  child: const Text('Three'),
                ),
              ),
            ],
          ),
        ];

      case _Step.environment:
        return [
          progress('5 · Where will you feel messages?', 1, 1),
          Wrap(
            spacing: HlSpace.sm,
            runSpacing: HlSpace.sm,
            children: [
              for (final e in Environment.values)
                ChoiceChip(
                  label: Text(e.label),
                  selected: e == _environment,
                  onSelected: (_) => setState(() => _environment = e),
                ),
            ],
          ),
          const SizedBox(height: HlSpace.sm),
          Muted(_environment.description),
          const SizedBox(height: HlSpace.lg),
          Text(
            'Short/long: $_slCorrect of $_trials · ticks: $_countCorrect '
            'of $_trials',
            style: t.bodyMedium,
          ),
          const SizedBox(height: HlSpace.md),
          FilledButton(
            onPressed: () => fireAndForgetFuture(_finish()),
            child: const Text('Apply to my profile'),
          ),
        ];

      case _Step.done:
        return [
          Text('Profile personalised', style: t.titleLarge),
          const SizedBox(height: HlSpace.sm),
          if (_changes.isEmpty)
            const Muted(
              'Your answers were accurate, so the timing stays as it was. '
              'Strength and environment were saved.',
            )
          else
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in _changes)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: HlSpace.xs),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  '${c.parameter}: '
                                  '${c.from.toStringAsFixed(2)} → '
                                  '${c.to.toStringAsFixed(2)}. ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(text: c.reason),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: HlSpace.lg),
          const Muted(
            'Next: run a Decode session to measure recognition with the '
            'new profile. Insights compares it with earlier sessions.',
          ),
          const SizedBox(height: HlSpace.md),
          OutlinedButton(
            onPressed: () => setState(() => _step = _Step.intro),
            child: const Text('Done'),
          ),
        ];
    }
  }
}

void fireAndForgetFuture(Future<Object?> f) => unawaited(f);
