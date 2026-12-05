/// Adapts one encoded cue to the actual device and profile.
///
/// The [TimingPlan] (meaning + context timing) is never altered here, so the
/// direction and urgency survive every renderer, including fallbacks.
library;

import 'device_capabilities.dart';
import 'pace_profile.dart';
import 'timing_plan.dart';

/// How a cue is rendered. Labelled in the UI and saved with each test.
enum Renderer {
  /// Android API 36 envelope with a carrier frequency in Hz.
  androidEnvelope('Vibration with frequency control'),

  /// Android `createWaveform` with per-pulse amplitude.
  androidAmplitude('Vibration with strength control'),

  /// Android fixed-strength motor: timings only.
  androidTiming('Vibration, fixed strength'),

  /// iOS Core Haptics with intensity and sharpness.
  coreHaptics('Vibration (Core Haptics)'),

  /// No actuator: the rhythm is shown on screen.
  visual('On-screen rhythm');

  const Renderer(this.label);
  final String label;

  bool get vibrates => this != visual;
}

/// Android `VibrationEffect.DEFAULT_AMPLITUDE`.
const int androidDefaultAmplitude = -1;

/// Comfortable Core Haptics intensity when the profile uses the default.
const double iosDefaultIntensity = 0.8;

/// Perceptual sharpness (0..1) per carrying context on Core Haptics.
const double iosSharpnessInHand = 0.5;
const double iosSharpnessInPocket = 0.35;

/// Ramp at each pulse edge in an envelope. Clamped up to the device minimum.
const int envelopeRampMs = 20;

/// One Android envelope control point: transition to [amplitude] at
/// [frequencyHz] over [durationMs] from the previous point.
final class EnvelopePoint {
  const EnvelopePoint(this.amplitude, this.frequencyHz, this.durationMs);
  final double amplitude;
  final double frequencyHz;
  final int durationMs;

  Map<String, Object> toJson() => {
    'amplitude': amplitude,
    'frequencyHz': frequencyHz,
    'durationMs': durationMs,
  };
}

/// What the user asked for, before device limits.
final class RequestedSettings {
  const RequestedSettings({
    required this.strength,
    required this.context,
    required this.carrierHz,
  });

  final Strength strength;
  final CarryContext context;

  /// Carrier frequency requested on frequency-capable Android hardware.
  final double? carrierHz;
}

/// The fully adapted playback request sent to the native adapter.
final class PlaybackRequest {
  const PlaybackRequest({
    required this.plan,
    required this.renderer,
    required this.requested,
    this.amplitude,
    this.intensity,
    this.sharpness,
    this.envelope,
    this.carrierHz,
    this.fallbackReason,
  });

  final TimingPlan plan;
  final Renderer renderer;
  final RequestedSettings requested;

  /// Android on-amplitude 1..255, or [androidDefaultAmplitude].
  final int? amplitude;

  /// Core Haptics intensity 0..1.
  final double? intensity;

  /// Core Haptics perceptual sharpness 0..1.
  final double? sharpness;

  /// Android envelope control points (envelope renderer only).
  final List<EnvelopePoint>? envelope;
  final double? carrierHz;

  /// Why a richer renderer was not used, for device details.
  final String? fallbackReason;

  /// Human-readable applied settings for the device details screen.
  String get appliedSummary {
    final parts = <String>[renderer.label];
    if (amplitude case final a? when a != androidDefaultAmplitude) {
      parts.add('amplitude $a/255');
    } else if (amplitude == androidDefaultAmplitude) {
      parts.add('phone default strength');
    }
    if (carrierHz case final hz?) parts.add('${hz.round()} Hz');
    if (intensity case final i?) parts.add('intensity ${i.toStringAsFixed(2)}');
    if (sharpness case final s?) parts.add('sharpness ${s.toStringAsFixed(2)}');
    return parts.join(' · ');
  }

  /// Native channel arguments.
  Map<String, Object?> toChannelArgs(int token) => {
    'token': token,
    'renderer': renderer.name,
    'timings': plan.toWaveformTimings(),
    'amplitudes': [
      0,
      for (final s in plan.segments) s.on ? (amplitude ?? 255) : 0,
    ],
    'intensity': intensity,
    'sharpness': sharpness,
    'carrierHz': carrierHz,
    'envelope': envelope?.map((p) => p.toJson()).toList(),
  };
}

/// Chooses the renderer and applies strength, frequency or sharpness.
PlaybackRequest adaptPlayback(
  TimingPlan plan,
  UserProfile profile,
  DeviceCapabilities caps,
) {
  final hasStrength = caps.canVibrate && caps.amplitudeControl;
  final strength = hasStrength
      ? profile.strength.boosted(profile.context.strengthBoost)
      : profile.strength;
  final carrier = caps.frequencyControl ? _carrierFor(caps.frequency!) : null;
  final requested = RequestedSettings(
    strength: strength,
    context: profile.context,
    carrierHz: carrier,
  );

  if (!caps.canVibrate) {
    return PlaybackRequest(
      plan: plan,
      renderer: Renderer.visual,
      requested: requested,
      fallbackReason: caps.isSimulator
          ? 'Simulator or emulator: vibration cannot be felt here.'
          : 'No vibration motor detected.',
    );
  }

  if (caps.platform == HapticPlatform.ios) {
    return PlaybackRequest(
      plan: plan,
      renderer: Renderer.coreHaptics,
      requested: requested,
      intensity: hasStrength
          ? (strength.level ?? iosDefaultIntensity)
          : iosDefaultIntensity,
      sharpness: caps.sharpnessControl
          ? (profile.context == CarryContext.inPocket
                ? iosSharpnessInPocket
                : iosSharpnessInHand)
          : null,
    );
  }

  final amplitude = hasStrength ? _androidAmplitude(strength) : null;

  String? fallback;
  if (carrier != null) {
    final env = caps.envelope!;
    final result = buildEnvelope(plan, carrier, strength, env);
    if (result.points case final points?) {
      return PlaybackRequest(
        plan: plan,
        renderer: Renderer.androidEnvelope,
        requested: requested,
        envelope: points,
        carrierHz: carrier,
      );
    }
    fallback = result.reason;
  } else if (caps.platform == HapticPlatform.android) {
    fallback =
        'Frequency control not reported (needs Android 16 hardware '
        'support).';
  }

  return PlaybackRequest(
    plan: plan,
    renderer: hasStrength ? Renderer.androidAmplitude : Renderer.androidTiming,
    requested: requested,
    amplitude: amplitude,
    fallbackReason: fallback,
  );
}

int _androidAmplitude(Strength s) => switch (s.level) {
  null => androidDefaultAmplitude,
  final level => (level * 255).round().clamp(1, 255),
};

/// Requests the resonant frequency when known and in range, otherwise the
/// middle of the supported range.
double _carrierFor(FrequencyRange r) {
  final resonant = r.resonantHz;
  if (resonant != null && r.contains(resonant)) return resonant;
  return (r.minHz + r.maxHz) / 2;
}

typedef EnvelopeResult = ({List<EnvelopePoint>? points, String? reason});

/// Builds envelope control points preserving every segment duration exactly.
/// Returns a reason instead of points when the device limits cannot hold
/// this cue, so the caller falls back to ordinary timing playback.
EnvelopeResult buildEnvelope(
  TimingPlan plan,
  double carrierHz,
  Strength strength,
  EnvelopeLimits limits,
) {
  final level = strength.level ?? Strength.medium.level!;
  final ramp = envelopeRampMs < limits.minControlPointMs
      ? limits.minControlPointMs
      : envelopeRampMs;
  final points = <EnvelopePoint>[];
  for (final s in plan.segments) {
    if (s.on) {
      final hold = s.durationMs - 2 * ramp;
      if (hold < limits.minControlPointMs) {
        return (
          points: null,
          reason:
              'Pulse of ${s.durationMs} ms is too short for this '
              "motor's envelope steps.",
        );
      }
      points
        ..add(EnvelopePoint(level, carrierHz, ramp))
        ..add(EnvelopePoint(level, carrierHz, hold))
        ..add(EnvelopePoint(0, carrierHz, ramp));
    } else {
      points.add(EnvelopePoint(0, carrierHz, s.durationMs));
    }
  }
  if (points.length > limits.maxControlPoints) {
    return (
      points: null,
      reason:
          'Cue needs ${points.length} envelope steps; motor allows '
          '${limits.maxControlPoints}.',
    );
  }
  for (final p in points) {
    if (p.durationMs < limits.minControlPointMs ||
        p.durationMs > limits.maxControlPointMs) {
      return (
        points: null,
        reason:
            'Envelope step of ${p.durationMs} ms is '
            'outside the motor limits.',
      );
    }
  }
  if (plan.totalMs > limits.maxDurationMs) {
    return (points: null, reason: 'Cue is longer than the envelope limit.');
  }
  return (points: List.unmodifiable(points), reason: null);
}
