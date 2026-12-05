/// What the phone's actuator can do. Each control is detected independently.
///
/// Pure Dart; built from the native capability report or from test fixtures.
library;

enum HapticPlatform { android, ios, none }

/// Android API 36 envelope limits (`VibratorEnvelopeEffectInfo`).
final class EnvelopeLimits {
  const EnvelopeLimits({
    required this.maxControlPoints,
    required this.minControlPointMs,
    required this.maxControlPointMs,
    required this.maxDurationMs,
  });

  final int maxControlPoints;
  final int minControlPointMs;
  final int maxControlPointMs;
  final int maxDurationMs;

  bool get isUsable =>
      maxControlPoints > 0 &&
      minControlPointMs > 0 &&
      maxControlPointMs >= minControlPointMs &&
      maxDurationMs > 0;
}

/// Supported carrier frequency range (`VibratorFrequencyProfile`).
final class FrequencyRange {
  const FrequencyRange({
    required this.minHz,
    required this.maxHz,
    this.resonantHz,
  });

  final double minHz;
  final double maxHz;

  /// Null when the device reports NaN / unknown.
  final double? resonantHz;

  bool get isUsable => minHz > 0 && maxHz >= minHz;

  bool contains(double hz) => hz >= minHz && hz <= maxHz;
}

final class DeviceCapabilities {
  const DeviceCapabilities({
    required this.platform,
    required this.hasActuator,
    this.amplitudeControl = false,
    this.frequency,
    this.envelope,
    this.sharpnessControl = false,
    this.isSimulator = false,
    this.osVersion = '',
  });

  /// Host with no native adapter (tests, previews) or an unknown platform.
  const DeviceCapabilities.none({this.osVersion = ''})
    : platform = HapticPlatform.none,
      hasActuator = false,
      amplitudeControl = false,
      frequency = null,
      envelope = null,
      sharpnessControl = false,
      isSimulator = false;

  final HapticPlatform platform;
  final bool hasActuator;

  /// Android `hasAmplitudeControl()` or Core Haptics intensity.
  final bool amplitudeControl;

  /// Android API 36+ carrier frequency range, else null.
  final FrequencyRange? frequency;

  /// Android API 36+ envelope effect limits, else null.
  final EnvelopeLimits? envelope;

  /// Core Haptics perceptual sharpness (not a carrier frequency).
  final bool sharpnessControl;
  final bool isSimulator;
  final String osVersion;

  bool get canVibrate => hasActuator && !isSimulator;

  /// True carrier-frequency control: Android with both a usable frequency
  /// profile and usable envelope limits.
  bool get frequencyControl =>
      platform == HapticPlatform.android &&
      (frequency?.isUsable ?? false) &&
      (envelope?.isUsable ?? false);

  /// Parses the native capability map. Unknown or malformed fields fall back
  /// to "not supported" so a bad report never claims extra capability.
  factory DeviceCapabilities.fromNative(Map<Object?, Object?>? raw) {
    if (raw == null) return const DeviceCapabilities.none();
    final platform = switch (raw['platform']) {
      'android' => HapticPlatform.android,
      'ios' => HapticPlatform.ios,
      _ => HapticPlatform.none,
    };
    bool flag(String k) => raw[k] == true;
    double? real(String k) {
      final v = raw[k];
      if (v is! num) return null;
      final d = v.toDouble();
      return d.isFinite ? d : null;
    }

    int? whole(String k) {
      final v = raw[k];
      return v is int ? v : null;
    }

    FrequencyRange? frequency;
    final minHz = real('minFrequencyHz');
    final maxHz = real('maxFrequencyHz');
    if (minHz != null && maxHz != null) {
      final range = FrequencyRange(
        minHz: minHz,
        maxHz: maxHz,
        resonantHz: real('resonantFrequencyHz'),
      );
      frequency = range.isUsable ? range : null;
    }

    EnvelopeLimits? envelope;
    final maxPoints = whole('envelopeMaxControlPoints');
    final minPointMs = whole('envelopeMinControlPointMs');
    final maxPointMs = whole('envelopeMaxControlPointMs');
    final maxDurationMs = whole('envelopeMaxDurationMs');
    if (maxPoints != null &&
        minPointMs != null &&
        maxPointMs != null &&
        maxDurationMs != null) {
      final limits = EnvelopeLimits(
        maxControlPoints: maxPoints,
        minControlPointMs: minPointMs,
        maxControlPointMs: maxPointMs,
        maxDurationMs: maxDurationMs,
      );
      envelope = limits.isUsable ? limits : null;
    }

    final os = raw['osVersion'];
    return DeviceCapabilities(
      platform: platform,
      hasActuator: flag('hasVibrator'),
      amplitudeControl: flag('amplitudeControl'),
      frequency: frequency,
      envelope: envelope,
      sharpnessControl: flag('sharpnessControl'),
      isSimulator: flag('isSimulator'),
      osVersion: os is String ? os : '',
    );
  }
}
