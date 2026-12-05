/// The user's personal touch profile and the environment they are in.
///
/// The profile scales the shared grammar for one person: how strong a
/// pulse feels comfortable, the weakest pulse they notice, how long pulses
/// and gaps are, and how different "short" and "long" are. It never
/// changes what a pattern means, only how it is rendered.
library;

/// Where and how the phone is being felt.
enum Environment {
  inHand(
    'In hand',
    'Phone held in the hand.',
    pulseScale: 1.0,
    gapScale: 1.0,
    intensityBoost: 0.0,
    contrastBoost: 0.0,
  ),
  onDesk(
    'On a desk',
    'Phone lying on a hard surface. Vibration is loud and strong.',
    pulseScale: 0.9,
    gapScale: 1.0,
    intensityBoost: -0.15,
    contrastBoost: 0.0,
  ),
  inPocket(
    'In pocket',
    'Fabric damps vibration. Longer pulses and gaps, more strength.',
    pulseScale: 1.15,
    gapScale: 1.3,
    intensityBoost: 0.15,
    contrastBoost: 0.1,
  ),
  walking(
    'Walking / transit',
    'Body movement masks vibration. Largest gaps and strongest output.',
    pulseScale: 1.25,
    gapScale: 1.45,
    intensityBoost: 0.25,
    contrastBoost: 0.15,
  );

  const Environment(
    this.label,
    this.description, {
    required this.pulseScale,
    required this.gapScale,
    required this.intensityBoost,
    required this.contrastBoost,
  });

  final String label;
  final String description;
  final double pulseScale;
  final double gapScale;

  /// Added to the comfortable intensity (then clamped to 0..1).
  final double intensityBoost;

  /// Added to the short/long contrast.
  final double contrastBoost;
}

/// Bounds for every profile parameter. The UI sliders use the same values.
abstract final class ProfileBounds {
  static const double minIntensity = 0.3;
  static const double maxIntensity = 1.0;
  static const double minFloor = 0.05;
  static const double maxFloor = 0.8;
  static const double minDurationScale = 0.8;
  static const double maxDurationScale = 1.4;
  static const double minGapScale = 0.8;
  static const double maxGapScale = 1.8;
  static const double minContrast = 1.0;
  static const double maxContrast = 1.5;
  static const double minTexture = 0.0;
  static const double maxTexture = 1.0;
}

double _clamp(double v, double lo, double hi) =>
    v.isNaN ? lo : (v < lo ? lo : (v > hi ? hi : v));

final class TouchProfile {
  const TouchProfile({
    this.intensity = 0.75,
    this.floor = 0.25,
    this.durationScale = 1.0,
    this.gapScale = 1.0,
    this.contrast = 1.0,
    this.textureBias = 0.5,
    this.environment = Environment.inHand,
    this.calibrated = false,
    this.revision = 0,
  });

  static const int currentVersion = 1;

  /// Comfortable strength for the strongest pulse, 0..1.
  final double intensity;

  /// Weakest strength this person reliably notices, 0..1.
  final double floor;

  /// Multiplies every pulse duration.
  final double durationScale;

  /// Multiplies every gap.
  final double gapScale;

  /// Multiplies long and hold pulses so they differ more from short ones.
  final double contrast;

  /// 0 = smooth / low frequency, 1 = crisp / high frequency.
  final double textureBias;
  final Environment environment;

  /// The user completed the calibration flow at least once.
  final bool calibrated;

  /// Increases whenever the user applies a change, so decode sessions can be
  /// compared before and after personalization.
  final int revision;

  /// Effective intensity range after the environment is applied.
  double get effectiveMax =>
      _clamp(intensity + environment.intensityBoost, 0.05, 1.0);
  double get effectiveFloor => _clamp(floor, 0.0, effectiveMax);
  double get effectiveContrast => _clamp(
    contrast + environment.contrastBoost,
    ProfileBounds.minContrast,
    ProfileBounds.maxContrast + 0.2,
  );

  /// Maps a pattern level (0..1) to the strength actually requested.
  double strengthFor(double level) {
    final l = _clamp(level, 0, 1);
    return _clamp(
      effectiveFloor + (effectiveMax - effectiveFloor) * l,
      0.0,
      1.0,
    );
  }

  TouchProfile copyWith({
    double? intensity,
    double? floor,
    double? durationScale,
    double? gapScale,
    double? contrast,
    double? textureBias,
    Environment? environment,
    bool? calibrated,
    int? revision,
  }) => TouchProfile(
    intensity: _clamp(
      intensity ?? this.intensity,
      ProfileBounds.minIntensity,
      ProfileBounds.maxIntensity,
    ),
    floor: _clamp(
      floor ?? this.floor,
      ProfileBounds.minFloor,
      ProfileBounds.maxFloor,
    ),
    durationScale: _clamp(
      durationScale ?? this.durationScale,
      ProfileBounds.minDurationScale,
      ProfileBounds.maxDurationScale,
    ),
    gapScale: _clamp(
      gapScale ?? this.gapScale,
      ProfileBounds.minGapScale,
      ProfileBounds.maxGapScale,
    ),
    contrast: _clamp(
      contrast ?? this.contrast,
      ProfileBounds.minContrast,
      ProfileBounds.maxContrast,
    ),
    textureBias: _clamp(
      textureBias ?? this.textureBias,
      ProfileBounds.minTexture,
      ProfileBounds.maxTexture,
    ),
    environment: environment ?? this.environment,
    calibrated: calibrated ?? this.calibrated,
    revision: revision ?? this.revision,
  );

  /// True when the parameters that shape playback are the same.
  bool sameShape(TouchProfile o) =>
      o.intensity == intensity &&
      o.floor == floor &&
      o.durationScale == durationScale &&
      o.gapScale == gapScale &&
      o.contrast == contrast &&
      o.textureBias == textureBias &&
      o.environment == environment;

  Map<String, Object> toJson() => {
    'version': currentVersion,
    'intensity': intensity,
    'floor': floor,
    'durationScale': durationScale,
    'gapScale': gapScale,
    'contrast': contrast,
    'textureBias': textureBias,
    'environment': environment.name,
    'calibrated': calibrated,
    'revision': revision,
  };

  /// Strict parse. Throws [FormatException].
  static TouchProfile fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Touch profile must be an object.');
    }
    final version = raw['version'];
    if (version is! int || version != currentVersion) {
      throw FormatException('Unsupported touch profile version: $version');
    }
    double real(String k) {
      final v = raw[k];
      if (v is! num || !v.isFinite) throw FormatException('Bad $k: $v');
      return v.toDouble();
    }

    final env = raw['environment'];
    final environment = Environment.values
        .where((e) => e.name == env)
        .firstOrNull;
    if (environment == null) throw FormatException('Bad environment: $env');
    final calibrated = raw['calibrated'];
    if (calibrated is! bool) throw const FormatException('Bad calibrated.');
    final revision = raw['revision'];
    if (revision is! int || revision < 0) {
      throw const FormatException('Bad revision.');
    }
    return const TouchProfile().copyWith(
      intensity: real('intensity'),
      floor: real('floor'),
      durationScale: real('durationScale'),
      gapScale: real('gapScale'),
      contrast: real('contrast'),
      textureBias: real('textureBias'),
      environment: environment,
      calibrated: calibrated,
      revision: revision,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TouchProfile &&
      sameShape(other) &&
      other.calibrated == calibrated &&
      other.revision == revision;

  @override
  int get hashCode => Object.hash(
    intensity,
    floor,
    durationScale,
    gapScale,
    contrast,
    textureBias,
    environment,
    calibrated,
    revision,
  );
}

/// Results of the calibration exercises.
final class CalibrationResult {
  const CalibrationResult({
    this.detectedFloor,
    this.comfortableIntensity,
    required this.shortLongCorrect,
    required this.shortLongTrials,
    required this.countCorrect,
    required this.countTrials,
  });

  /// Lowest strength the user reported feeling (null: not measured, e.g. a
  /// phone without strength control).
  final double? detectedFloor;
  final double? comfortableIntensity;
  final int shortLongCorrect;
  final int shortLongTrials;
  final int countCorrect;
  final int countTrials;

  double get shortLongAccuracy =>
      shortLongTrials == 0 ? 1 : shortLongCorrect / shortLongTrials;
  double get countAccuracy => countTrials == 0 ? 1 : countCorrect / countTrials;
}

/// One explained change to the profile.
final class ProfileChange {
  const ProfileChange(this.parameter, this.from, this.to, this.reason);
  final String parameter;
  final double from;
  final double to;
  final String reason;
}

/// Turns calibration results into a new profile plus the reasons for each
/// change. Discrimination below 5 of 6 widens contrast or gaps.
({TouchProfile profile, List<ProfileChange> changes}) applyCalibration(
  TouchProfile p,
  CalibrationResult r,
) {
  final changes = <ProfileChange>[];
  var next = p;

  void change(
    String name,
    double from,
    double to,
    String why,
    TouchProfile Function(double) apply,
  ) {
    final updated = apply(to);
    final actual = switch (name) {
      'Weakest felt strength' => updated.floor,
      'Comfortable strength' => updated.intensity,
      'Short/long contrast' => updated.contrast,
      'Gap length' => updated.gapScale,
      _ => updated.durationScale,
    };
    if ((actual - from).abs() > 1e-9) {
      changes.add(ProfileChange(name, from, actual, why));
      next = updated;
    }
  }

  if (r.detectedFloor case final f?) {
    change(
      'Weakest felt strength',
      next.floor,
      f,
      'You first felt a pulse at this strength.',
      (v) => next.copyWith(floor: v),
    );
  }
  if (r.comfortableIntensity case final c?) {
    change(
      'Comfortable strength',
      next.intensity,
      c,
      'You chose this as comfortable.',
      (v) => next.copyWith(intensity: v),
    );
  }
  if (r.shortLongTrials > 0 && r.shortLongAccuracy < 5 / 6) {
    change(
      'Short/long contrast',
      next.contrast,
      next.contrast + 0.2,
      'Short and long pulses were confused '
          '(${r.shortLongCorrect}/${r.shortLongTrials} correct).',
      (v) => next.copyWith(contrast: v),
    );
    change(
      'Pulse length',
      next.durationScale,
      next.durationScale + 0.1,
      'Slightly longer pulses are easier to tell apart.',
      (v) => next.copyWith(durationScale: v),
    );
  }
  if (r.countTrials > 0 && r.countAccuracy < 5 / 6) {
    change(
      'Gap length',
      next.gapScale,
      next.gapScale + 0.25,
      'Pulse counts were confused '
          '(${r.countCorrect}/${r.countTrials} correct).',
      (v) => next.copyWith(gapScale: v),
    );
  }
  next = next.copyWith(calibrated: true, revision: p.revision + 1);
  return (profile: next, changes: changes);
}
