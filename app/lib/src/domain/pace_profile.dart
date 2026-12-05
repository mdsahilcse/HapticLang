/// The user's learning profile: pace, carrying context and strength.
///
/// Versioned and strictly validated. Version 1 (pace + raw amplitude) is
/// migrated to version 2 on load.
library;

enum Pace {
  standard('Standard', 1.0),
  spaced('Spaced', 1.35);

  const Pace(this.label, this.scale);
  final String label;
  final double scale;
}

/// Where the phone is carried. The pocket preset lengthens pulses and gaps
/// and raises strength by one step where strength control exists.
enum CarryContext {
  inHand('In hand', pulseScale: 1.0, gapScale: 1.0, strengthBoost: 0),
  inPocket('In pocket', pulseScale: 1.15, gapScale: 1.3, strengthBoost: 1);

  const CarryContext(
    this.label, {
    required this.pulseScale,
    required this.gapScale,
    required this.strengthBoost,
  });

  final String label;
  final double pulseScale;
  final double gapScale;

  /// Strength steps added on hardware with strength control.
  final int strengthBoost;
}

/// Bounded strength choices. [systemDefault] keeps the OS default amplitude.
enum Strength {
  systemDefault('Phone default', null),
  gentle('Gentle', 0.55),
  medium('Medium', 0.78),
  strong('Strong', 1.0);

  const Strength(this.label, this.level);
  final String label;

  /// Relative intensity 0..1, or null for the device default.
  final double? level;

  /// Raises by [steps], bounded at [strong]. The default counts as medium
  /// when boosted so a pocket boost is always a real, bounded change.
  Strength boosted(int steps) {
    if (steps <= 0) return this;
    final base = this == systemDefault ? medium : this;
    final i = (base.index + steps).clamp(gentle.index, strong.index);
    return Strength.values[i];
  }
}

final class UserProfile {
  const UserProfile({
    this.pace = Pace.standard,
    this.context = CarryContext.inHand,
    this.strength = Strength.systemDefault,
    this.sampleConfirmed = false,
  });

  static const int currentVersion = 2;

  final Pace pace;
  final CarryContext context;
  final Strength strength;

  /// The user played a sample in Settings and marked it comfortable.
  final bool sampleConfirmed;

  UserProfile copyWith({
    Pace? pace,
    CarryContext? context,
    Strength? strength,
    bool? sampleConfirmed,
  }) => UserProfile(
    pace: pace ?? this.pace,
    context: context ?? this.context,
    strength: strength ?? this.strength,
    sampleConfirmed: sampleConfirmed ?? this.sampleConfirmed,
  );

  Map<String, Object> toJson() => {
    'version': currentVersion,
    'pace': pace.name,
    'context': context.name,
    'strength': strength.name,
    'sampleConfirmed': sampleConfirmed,
  };

  /// Strict parse with migration. Throws [FormatException] on bad input.
  static UserProfile fromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Profile must be an object.');
    }
    final version = raw['version'];
    // `1.0 == 1` in Dart, so require an actual integer first.
    if (version is! int) {
      throw FormatException('Unsupported profile version: $version');
    }
    return switch (version) {
      1 => _fromV1(raw),
      2 => _fromV2(raw),
      _ => throw FormatException('Unsupported profile version: $version'),
    };
  }

  static UserProfile _fromV2(Map<String, Object?> raw) {
    _onlyKeys(raw, const {
      'version',
      'pace',
      'context',
      'strength',
      'sampleConfirmed',
    });
    final confirmed = raw['sampleConfirmed'];
    if (confirmed is! bool) {
      throw const FormatException('sampleConfirmed must be true or false.');
    }
    return UserProfile(
      pace: _enum(Pace.values, raw['pace'], 'pace'),
      context: _enum(CarryContext.values, raw['context'], 'context'),
      strength: _enum(Strength.values, raw['strength'], 'strength'),
      sampleConfirmed: confirmed,
    );
  }

  /// v1: `{version: 1, pace, strength: int 1..255 | null}`.
  static UserProfile _fromV1(Map<String, Object?> raw) {
    _onlyKeys(raw, const {'version', 'pace', 'strength'});
    final amplitude = raw['strength'];
    final Strength strength;
    if (amplitude == null) {
      strength = Strength.systemDefault;
    } else if (amplitude is int && amplitude >= 1 && amplitude <= 255) {
      strength = _nearestStrength(amplitude / 255);
    } else {
      throw FormatException('Invalid v1 strength: $amplitude');
    }
    return UserProfile(
      pace: _enum(Pace.values, raw['pace'], 'pace'),
      strength: strength,
    );
  }

  static Strength _nearestStrength(double level) {
    var best = Strength.gentle;
    for (final s in Strength.values.skip(1)) {
      if ((s.level! - level).abs() < (best.level! - level).abs()) best = s;
    }
    return best;
  }

  static void _onlyKeys(Map<String, Object?> raw, Set<String> allowed) {
    final extra = raw.keys.where((k) => !allowed.contains(k));
    if (extra.isNotEmpty) {
      throw FormatException('Unknown profile field: ${extra.first}');
    }
  }

  static T _enum<T extends Enum>(List<T> values, Object? name, String field) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    throw FormatException('Invalid $field: $name');
  }

  @override
  bool operator ==(Object other) =>
      other is UserProfile &&
      other.pace == pace &&
      other.context == context &&
      other.strength == strength &&
      other.sampleConfirmed == sampleConfirmed;

  @override
  int get hashCode => Object.hash(pace, context, strength, sampleConfirmed);
}
