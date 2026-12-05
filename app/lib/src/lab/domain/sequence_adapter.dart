/// Device capability adaptation for full haptic sequences.
///
/// Chooses the richest renderer the phone supports and reports, for every
/// haptic dimension, whether it is rendered natively, approximated, or
/// unavailable (meaning still carried by rhythm).
library;

import '../../domain/device_capabilities.dart';
import '../../domain/playback_adapter.dart'
    show EnvelopePoint, Renderer, envelopeRampMs;
import 'grammar.dart';

/// How a dimension reaches the user on this device.
enum Support {
  native('Native'),
  approximated('Approximated'),
  unavailable('Not on this phone');

  const Support(this.label);
  final String label;
}

enum Dimension {
  duration('Duration'),
  repetition('Repetition'),
  intensity('Intensity'),
  frequency('Frequency / texture');

  const Dimension(this.label);
  final String label;
}

final class DimensionReport {
  const DimensionReport(this.dimension, this.support, this.detail);
  final Dimension dimension;
  final Support support;
  final String detail;
}

/// The adapted request for the native layer.
final class SequenceRequest {
  const SequenceRequest({
    required this.sequence,
    required this.renderer,
    required this.report,
    this.amplitudes,
    this.intensities,
    this.sharpnesses,
    this.envelope,
    this.lowHz,
    this.highHz,
    this.fallbackReason,
  });

  final HapticSequence sequence;
  final Renderer renderer;
  final List<DimensionReport> report;

  /// Android per-segment amplitude 0..255 (off segments 0), or null.
  final List<int>? amplitudes;

  /// Core Haptics per-pulse intensity 0..1.
  final List<double>? intensities;

  /// Core Haptics per-pulse sharpness 0..1.
  final List<double>? sharpnesses;

  /// Android API 36 envelope with per-point carrier frequency.
  final List<EnvelopePoint>? envelope;
  final double? lowHz;
  final double? highHz;
  final String? fallbackReason;

  int get totalMs => sequence.totalMs;

  /// Same channel contract as single cues (`dev.hapticlang/haptics` play),
  /// with optional per-pulse arrays for iOS.
  Map<String, Object?> toChannelArgs(int token) {
    final pulses = sequence.pulses;
    final avgIntensity = pulses.isEmpty
        ? 0.8
        : pulses.map((p) => p.strength).reduce((a, b) => a + b) / pulses.length;
    return {
      'token': token,
      'renderer': renderer.name,
      'timings': sequence.toWaveformTimings(),
      'amplitudes': [
        0,
        for (final (i, s) in sequence.segments.indexed)
          s.on ? (amplitudes?[i] ?? 255) : 0,
      ],
      'intensity': avgIntensity,
      'sharpness': sharpnesses == null || sharpnesses!.isEmpty
          ? null
          : sharpnesses!.reduce((a, b) => a + b) / sharpnesses!.length,
      'intensities': intensities,
      'sharpnesses': sharpnesses,
      'carrierHz': envelope?.first.frequencyHz,
      'envelope': envelope?.map((p) => p.toJson()).toList(),
    };
  }
}

/// Carrier frequency range used for texture on frequency-capable Android.
({double low, double high}) textureBand(FrequencyRange r) {
  final centre = (r.resonantHz != null && r.contains(r.resonantHz!))
      ? r.resonantHz!
      : (r.minHz + r.maxHz) / 2;
  var low = centre * 0.7;
  var high = centre * 1.4;
  if (low < r.minHz) low = r.minHz;
  if (high > r.maxHz) high = r.maxHz;
  if (high < low) high = low;
  return (low: low, high: high);
}

SequenceRequest adaptSequence(HapticSequence seq, DeviceCapabilities caps) {
  const durationNative = DimensionReport(
    Dimension.duration,
    Support.native,
    'Exact pulse and gap lengths.',
  );
  const repetitionNative = DimensionReport(
    Dimension.repetition,
    Support.native,
    'Repeats and the attention signal play as timed pulses.',
  );

  if (!caps.canVibrate) {
    return SequenceRequest(
      sequence: seq,
      renderer: Renderer.visual,
      fallbackReason: caps.isSimulator
          ? 'Simulator or emulator: vibration cannot be felt here.'
          : 'No vibration motor detected.',
      report: const [
        DimensionReport(
          Dimension.duration,
          Support.approximated,
          'Shown on screen with a moving cursor.',
        ),
        DimensionReport(
          Dimension.repetition,
          Support.approximated,
          'Shown on screen.',
        ),
        DimensionReport(
          Dimension.intensity,
          Support.approximated,
          'Bar height shows strength.',
        ),
        DimensionReport(
          Dimension.frequency,
          Support.approximated,
          'Bar colour shows texture.',
        ),
      ],
    );
  }

  if (caps.platform == HapticPlatform.ios) {
    final pulses = seq.pulses;
    return SequenceRequest(
      sequence: seq,
      renderer: Renderer.coreHaptics,
      intensities: [for (final p in pulses) p.strength],
      sharpnesses: caps.sharpnessControl
          ? [for (final p in pulses) p.texture]
          : null,
      report: [
        durationNative,
        repetitionNative,
        const DimensionReport(
          Dimension.intensity,
          Support.native,
          'Core Haptics intensity per pulse.',
        ),
        DimensionReport(
          Dimension.frequency,
          caps.sharpnessControl ? Support.approximated : Support.unavailable,
          caps.sharpnessControl
              ? 'Core Haptics sharpness (perceived texture, not Hz).'
              : 'No sharpness control.',
        ),
      ],
    );
  }

  final hasStrength = caps.amplitudeControl;
  final amplitudes = hasStrength
      ? [
          for (final s in seq.segments)
            s.on ? (s.strength * 255).round().clamp(1, 255) : 0,
        ]
      : null;

  String? fallback;
  if (caps.frequencyControl) {
    final band = textureBand(caps.frequency!);
    final env = buildSequenceEnvelope(seq, band.low, band.high, caps.envelope!);
    if (env.points case final points?) {
      return SequenceRequest(
        sequence: seq,
        renderer: Renderer.androidEnvelope,
        envelope: points,
        amplitudes: amplitudes,
        lowHz: band.low,
        highHz: band.high,
        report: [
          durationNative,
          repetitionNative,
          const DimensionReport(
            Dimension.intensity,
            Support.native,
            'Envelope amplitude per pulse.',
          ),
          DimensionReport(
            Dimension.frequency,
            Support.native,
            'Carrier ${band.low.round()}–${band.high.round()} Hz per pulse.',
          ),
        ],
      );
    }
    fallback = env.reason;
  }

  return SequenceRequest(
    sequence: seq,
    renderer: hasStrength ? Renderer.androidAmplitude : Renderer.androidTiming,
    amplitudes: amplitudes,
    fallbackReason: fallback,
    report: [
      durationNative,
      repetitionNative,
      DimensionReport(
        Dimension.intensity,
        hasStrength ? Support.native : Support.unavailable,
        hasStrength
            ? 'Amplitude 1–255 per pulse.'
            : 'Fixed-strength motor. Meaning is kept by rhythm.',
      ),
      DimensionReport(
        Dimension.frequency,
        Support.unavailable,
        fallback ??
            'Carrier frequency control needs Android 16 hardware support.',
      ),
    ],
  );
}

typedef SequenceEnvelope = ({List<EnvelopePoint>? points, String? reason});

/// Envelope with one ramp-hold-ramp per pulse at the pulse's texture
/// frequency. Returns a reason when the motor's limits cannot hold it.
SequenceEnvelope buildSequenceEnvelope(
  HapticSequence seq,
  double lowHz,
  double highHz,
  EnvelopeLimits limits,
) {
  final ramp = envelopeRampMs < limits.minControlPointMs
      ? limits.minControlPointMs
      : envelopeRampMs;
  final points = <EnvelopePoint>[];
  var lastHz = lowHz;
  for (final s in seq.segments) {
    if (s.on) {
      final hz = lowHz + (highHz - lowHz) * s.texture;
      final hold = s.durationMs - 2 * ramp;
      if (hold < limits.minControlPointMs) {
        return (
          points: null,
          reason:
              'A ${s.durationMs} ms pulse is too short for this '
              "motor's envelope steps.",
        );
      }
      points
        ..add(EnvelopePoint(s.strength, hz, ramp))
        ..add(EnvelopePoint(s.strength, hz, hold))
        ..add(EnvelopePoint(0, hz, ramp));
      lastHz = hz;
    } else {
      points.add(EnvelopePoint(0, lastHz, s.durationMs));
    }
  }
  if (points.length > limits.maxControlPoints) {
    return (
      points: null,
      reason:
          'Message needs ${points.length} envelope steps; this motor '
          'allows ${limits.maxControlPoints}. Using strength control.',
    );
  }
  for (final p in points) {
    if (p.durationMs < limits.minControlPointMs ||
        p.durationMs > limits.maxControlPointMs) {
      return (
        points: null,
        reason:
            'Envelope step of ${p.durationMs} ms is outside the motor '
            'limits.',
      );
    }
  }
  if (seq.totalMs > limits.maxDurationMs) {
    return (points: null, reason: 'Message is longer than the envelope limit.');
  }
  return (points: List.unmodifiable(points), reason: null);
}
