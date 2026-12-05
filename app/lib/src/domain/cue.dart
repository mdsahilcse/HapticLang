/// Core cue message model and schema validation.
///
/// Pure Dart: no Flutter or platform imports. Transport IDs, session IDs and
/// delivery state live outside this type by design.
library;

import 'dart:convert';

/// Current schema version written by this build.
const int cueSchemaVersion = 1;

/// Upper bound on serialized cue size accepted for preview, import or
/// playback. A valid v1 navigation cue is under 80 bytes.
const int maxCuePayloadBytes = 1024;

enum Direction {
  left('left', 'Left'),
  right('right', 'Right');

  const Direction(this.wire, this.label);
  final String wire;
  final String label;

  Direction get other => this == left ? right : left;
}

/// The urgency group. Serialized under the v1 field name `timing`.
enum Urgency {
  soon('soon', 'Soon'),
  now('now', 'Now');

  const Urgency(this.wire, this.label);
  final String wire;
  final String label;

  Urgency get other => this == soon ? now : soon;
}

/// Cue kinds permitted by schema v1.
enum CueKind {
  navigation('navigation');

  const CueKind(this.wire);
  final String wire;
}

/// A navigation cue: one direction group followed by one urgency group.
final class Cue {
  const Cue({required this.direction, required this.urgency});

  final Direction direction;
  final Urgency urgency;

  CueKind get kind => CueKind.navigation;

  /// Everyday meaning, e.g. "Turn left now".
  String get meaning =>
      'Turn ${direction.label.toLowerCase()} ${urgency.wire}';

  /// Short form for lists and history, e.g. "Left now".
  String get shortName => '${direction.label} ${urgency.wire}';

  /// Plain explanation of the rhythm, tied to this cue.
  String get explanation {
    final d = switch (direction) {
      Direction.left => 'Short then long means left.',
      Direction.right => 'Long then short means right.',
    };
    final u = switch (urgency) {
      Urgency.soon => 'One tap means soon.',
      Urgency.now => 'Two taps mean now.',
    };
    return '$d $u';
  }

  /// All four navigation combinations in a stable order.
  static const List<Cue> all = [
    Cue(direction: Direction.left, urgency: Urgency.soon),
    Cue(direction: Direction.left, urgency: Urgency.now),
    Cue(direction: Direction.right, urgency: Urgency.soon),
    Cue(direction: Direction.right, urgency: Urgency.now),
  ];

  Map<String, Object> toJson() => {
    'version': cueSchemaVersion,
    'kind': kind.wire,
    'direction': direction.wire,
    'timing': urgency.wire,
  };

  /// Deterministic serialization (fixed key order, no whitespace).
  String encode() => jsonEncode(toJson());

  Cue copyWith({Direction? direction, Urgency? urgency}) => Cue(
    direction: direction ?? this.direction,
    urgency: urgency ?? this.urgency,
  );

  @override
  bool operator ==(Object other) =>
      other is Cue && other.direction == direction && other.urgency == urgency;

  @override
  int get hashCode => Object.hash(direction, urgency);

  @override
  String toString() => 'Cue($shortName)';
}

/// Why a cue payload was rejected. Each case maps to a user-facing message.
enum CueErrorCode {
  tooLarge,
  notJson,
  notObject,
  missingField,
  unsupportedVersion,
  unsupportedKind,
  invalidDirection,
  invalidUrgency,
  unexpectedField,
}

final class CueFormatException implements Exception {
  const CueFormatException(this.code, this.detail);

  final CueErrorCode code;
  final String detail;

  @override
  String toString() => 'CueFormatException(${code.name}): $detail';
}

const _allowedKeys = {'version', 'kind', 'direction', 'timing'};

/// Parses and validates a serialized cue. Throws [CueFormatException].
///
/// Size is checked before any decoding work.
Cue parseCue(String payload) {
  // UTF-8 is never shorter than the UTF-16 length, so this cheap check
  // rejects oversized input before encoding or parsing it.
  if (payload.length > maxCuePayloadBytes ||
      utf8.encode(payload).length > maxCuePayloadBytes) {
    throw const CueFormatException(
      CueErrorCode.tooLarge,
      'Cue files are limited to $maxCuePayloadBytes bytes.',
    );
  }
  final Object? decoded;
  try {
    decoded = jsonDecode(payload);
  } on FormatException {
    throw const CueFormatException(
      CueErrorCode.notJson,
      'This is not a cue. Copy the whole cue text and try again.',
    );
  }
  if (decoded is! Map<String, Object?>) {
    throw const CueFormatException(
      CueErrorCode.notObject,
      'This is not a cue. Copy the whole cue text and try again.',
    );
  }
  return cueFromJson(decoded);
}

/// Validates an already-decoded JSON map.
Cue cueFromJson(Map<String, Object?> json) {
  final extra = json.keys.where((k) => !_allowedKeys.contains(k)).toList();
  if (extra.isNotEmpty) {
    throw CueFormatException(
      CueErrorCode.unexpectedField,
      'Unknown field: ${extra.first}.',
    );
  }
  for (final key in _allowedKeys) {
    if (!json.containsKey(key)) {
      throw CueFormatException(
        CueErrorCode.missingField,
        'Missing field: $key.',
      );
    }
  }
  // `1.0 == 1` is true in Dart, so require an actual integer.
  final version = json['version'];
  if (version is! int || version != cueSchemaVersion) {
    throw CueFormatException(
      CueErrorCode.unsupportedVersion,
      'This cue was made by a different app version ($version).',
    );
  }
  if (json['kind'] != CueKind.navigation.wire) {
    throw CueFormatException(
      CueErrorCode.unsupportedKind,
      'Unsupported cue kind: ${json['kind']}.',
    );
  }
  final direction = _byWire(Direction.values, json['direction'], (d) => d.wire);
  if (direction == null) {
    throw CueFormatException(
      CueErrorCode.invalidDirection,
      'Direction must be left or right, not ${json['direction']}.',
    );
  }
  final urgency = _byWire(Urgency.values, json['timing'], (u) => u.wire);
  if (urgency == null) {
    throw CueFormatException(
      CueErrorCode.invalidUrgency,
      'Timing must be soon or now, not ${json['timing']}.',
    );
  }
  return Cue(direction: direction, urgency: urgency);
}

T? _byWire<T>(List<T> values, Object? wire, String Function(T) key) {
  for (final v in values) {
    if (key(v) == wire) return v;
  }
  return null;
}
