/// Structured messages that HapticLang turns into touch.
///
/// Two domains share one grammar so the language is visibly reusable:
/// - navigation: direction + distance + urgency + confirmation
/// - notification: category + count + urgency + confirmation
///
/// Every message has the same four slots: an identity (what), a magnitude
/// (how far / how many), an urgency (how important) and a confirmation
/// (what reply is expected). Pure Dart, no Flutter imports.
library;

import 'dart:convert';

/// Wire version of the structured message format.
const int semanticSchemaVersion = 2;

/// Upper bound on a structured message accepted from the user.
const int maxMessageBytes = 2048;

/// Shared behaviour of every enumerated field value.
abstract interface class FieldValue {
  String get wire;
  String get label;
}

enum MessageDomain implements FieldValue {
  navigation('navigation', 'Navigation'),
  notification('notification', 'Notification');

  const MessageDomain(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;
}

/// The four grammar slots, in playback order.
enum Slot {
  identity,
  magnitude,
  urgency,
  confirmation;

  /// Field name in a given domain, as used in JSON and in the UI.
  String fieldName(MessageDomain d) => switch ((this, d)) {
    (Slot.identity, MessageDomain.navigation) => 'direction',
    (Slot.identity, MessageDomain.notification) => 'category',
    (Slot.magnitude, MessageDomain.navigation) => 'distance',
    (Slot.magnitude, MessageDomain.notification) => 'count',
    (Slot.urgency, _) => 'urgency',
    (Slot.confirmation, _) => 'confirmation',
  };

  /// Everyday question used when decoding.
  String question(MessageDomain d) => switch ((this, d)) {
    (Slot.identity, MessageDomain.navigation) => 'Which direction?',
    (Slot.identity, MessageDomain.notification) => 'What kind of alert?',
    (Slot.magnitude, MessageDomain.navigation) => 'How far?',
    (Slot.magnitude, MessageDomain.notification) => 'How many?',
    (Slot.urgency, _) => 'How urgent?',
    (Slot.confirmation, _) => 'What reply?',
  };

  String title(MessageDomain d) => switch ((this, d)) {
    (Slot.identity, MessageDomain.navigation) => 'Direction',
    (Slot.identity, MessageDomain.notification) => 'Category',
    (Slot.magnitude, MessageDomain.navigation) => 'Distance',
    (Slot.magnitude, MessageDomain.notification) => 'Count',
    (Slot.urgency, _) => 'Urgency',
    (Slot.confirmation, _) => 'Confirmation',
  };
}

enum NavDirection implements FieldValue {
  left('left', 'Left'),
  right('right', 'Right'),
  straight('straight', 'Straight'),
  uTurn('u_turn', 'U-turn');

  const NavDirection(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;
}

/// Distance is quantized into bands so it can be felt reliably.
enum DistanceBand implements FieldValue {
  far('far', 'Over 200 m'),
  mid('mid', '50–200 m'),
  near('near', 'Under 50 m');

  const DistanceBand(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;

  /// Maps a distance in metres to its band. Negative values are invalid.
  static DistanceBand fromMetres(num metres) {
    if (metres < 0 || !metres.isFinite) {
      throw ArgumentError.value(metres, 'metres', 'must be >= 0');
    }
    if (metres > 200) return far;
    if (metres >= 50) return mid;
    return near;
  }

  /// A representative distance, used when composing from a band.
  int get typicalMetres => switch (this) {
    far => 400,
    mid => 150,
    near => 20,
  };
}

enum AlertCategory implements FieldValue {
  message('message', 'Message'),
  call('call', 'Call'),
  calendar('calendar', 'Calendar'),
  alarm('alarm', 'Alarm');

  const AlertCategory(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;
}

enum CountBand implements FieldValue {
  one('one', '1'),
  few('few', '2–5'),
  many('many', '6 or more');

  const CountBand(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;

  static CountBand fromCount(int n) {
    if (n < 1) throw ArgumentError.value(n, 'count', 'must be >= 1');
    if (n == 1) return one;
    if (n <= 5) return few;
    return many;
  }
}

enum UrgencyLevel implements FieldValue {
  routine('routine', 'Routine'),
  important('important', 'Important'),
  critical('critical', 'Critical');

  const UrgencyLevel(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;
}

enum Confirmation implements FieldValue {
  none('none', 'No reply'),
  ask('ask', 'Please confirm'),
  ok('ok', 'Confirmed'),
  wrong('wrong', 'Wrong / rejected');

  const Confirmation(this.wire, this.label);
  @override
  final String wire;
  @override
  final String label;
}

/// A structured message in one of the two domains.
sealed class SemanticMessage {
  const SemanticMessage();

  MessageDomain get domain;
  FieldValue get identity;
  FieldValue get magnitude;
  UrgencyLevel get urgency;
  Confirmation get confirmation;

  /// Value in a slot.
  FieldValue valueAt(Slot s) => switch (s) {
    Slot.identity => identity,
    Slot.magnitude => magnitude,
    Slot.urgency => urgency,
    Slot.confirmation => confirmation,
  };

  /// Plain-language meaning, e.g. "Turn left in 50–200 m · Important ·
  /// Please confirm".
  String get meaning;

  /// Returns a copy with one slot changed. [value] must match the slot.
  SemanticMessage withValue(Slot slot, FieldValue value);

  Map<String, Object> toJson();

  /// Deterministic serialization.
  String encode() => jsonEncode(toJson());

  /// Every value a slot can take in [domain], in a stable order.
  static List<FieldValue> valuesFor(MessageDomain domain, Slot slot) {
    switch (slot) {
      case Slot.identity:
        if (domain == MessageDomain.navigation) return NavDirection.values;
        return AlertCategory.values;
      case Slot.magnitude:
        if (domain == MessageDomain.navigation) return DistanceBand.values;
        return CountBand.values;
      case Slot.urgency:
        return UrgencyLevel.values;
      case Slot.confirmation:
        return Confirmation.values;
    }
  }

  /// Every message in [domain] (navigation 144, notification 144).
  static List<SemanticMessage> allIn(MessageDomain domain) {
    final out = <SemanticMessage>[];
    for (final i in valuesFor(domain, Slot.identity)) {
      for (final m in valuesFor(domain, Slot.magnitude)) {
        for (final u in UrgencyLevel.values) {
          for (final c in Confirmation.values) {
            out.add(switch (domain) {
              MessageDomain.navigation => NavigationMessage(
                direction: i as NavDirection,
                distance: m as DistanceBand,
                urgency: u,
                confirmation: c,
              ),
              MessageDomain.notification => NotificationMessage(
                category: i as AlertCategory,
                count: m as CountBand,
                urgency: u,
                confirmation: c,
              ),
            });
          }
        }
      }
    }
    return out;
  }

  /// A sensible starting message per domain.
  static SemanticMessage example(MessageDomain domain) => switch (domain) {
    MessageDomain.navigation => const NavigationMessage(
      direction: NavDirection.left,
      distance: DistanceBand.mid,
      urgency: UrgencyLevel.important,
      confirmation: Confirmation.ask,
    ),
    MessageDomain.notification => const NotificationMessage(
      category: AlertCategory.message,
      count: CountBand.few,
      urgency: UrgencyLevel.routine,
      confirmation: Confirmation.none,
    ),
  };
}

final class NavigationMessage extends SemanticMessage {
  const NavigationMessage({
    required this.direction,
    required this.distance,
    required this.urgency,
    required this.confirmation,
    this.metres,
  });

  final NavDirection direction;
  final DistanceBand distance;

  /// The exact distance the user typed, if any (display only).
  final int? metres;
  @override
  final UrgencyLevel urgency;
  @override
  final Confirmation confirmation;

  @override
  MessageDomain get domain => MessageDomain.navigation;
  @override
  FieldValue get identity => direction;
  @override
  FieldValue get magnitude => distance;

  @override
  String get meaning {
    final where = switch (direction) {
      NavDirection.left => 'Turn left',
      NavDirection.right => 'Turn right',
      NavDirection.straight => 'Go straight',
      NavDirection.uTurn => 'Make a U-turn',
    };
    final dist = metres != null ? '$metres m' : distance.label.toLowerCase();
    final reply = confirmation == Confirmation.none
        ? ''
        : ' · ${confirmation.label}';
    return '$where in $dist · ${urgency.label}$reply';
  }

  @override
  SemanticMessage withValue(Slot slot, FieldValue value) => switch (slot) {
    Slot.identity => _copy(direction: value as NavDirection),
    Slot.magnitude => _copy(distance: value as DistanceBand, clearMetres: true),
    Slot.urgency => _copy(urgency: value as UrgencyLevel),
    Slot.confirmation => _copy(confirmation: value as Confirmation),
  };

  NavigationMessage _copy({
    NavDirection? direction,
    DistanceBand? distance,
    UrgencyLevel? urgency,
    Confirmation? confirmation,
    bool clearMetres = false,
  }) => NavigationMessage(
    direction: direction ?? this.direction,
    distance: distance ?? this.distance,
    urgency: urgency ?? this.urgency,
    confirmation: confirmation ?? this.confirmation,
    metres: clearMetres ? null : metres,
  );

  @override
  Map<String, Object> toJson() => {
    'version': semanticSchemaVersion,
    'domain': domain.wire,
    'direction': direction.wire,
    if (metres != null) 'distance_m': metres! else 'distance': distance.wire,
    'urgency': urgency.wire,
    'confirmation': confirmation.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is NavigationMessage &&
      other.direction == direction &&
      other.distance == distance &&
      other.urgency == urgency &&
      other.confirmation == confirmation;

  @override
  int get hashCode => Object.hash(direction, distance, urgency, confirmation);

  @override
  String toString() =>
      'Nav(${direction.wire},${distance.wire},'
      '${urgency.wire},${confirmation.wire})';
}

final class NotificationMessage extends SemanticMessage {
  const NotificationMessage({
    required this.category,
    required this.count,
    required this.urgency,
    required this.confirmation,
  });

  final AlertCategory category;
  final CountBand count;
  @override
  final UrgencyLevel urgency;
  @override
  final Confirmation confirmation;

  @override
  MessageDomain get domain => MessageDomain.notification;
  @override
  FieldValue get identity => category;
  @override
  FieldValue get magnitude => count;

  @override
  String get meaning {
    final reply = confirmation == Confirmation.none
        ? ''
        : ' · ${confirmation.label}';
    return '${category.label} × ${count.label} · ${urgency.label}$reply';
  }

  @override
  SemanticMessage withValue(Slot slot, FieldValue value) => switch (slot) {
    Slot.identity => NotificationMessage(
      category: value as AlertCategory,
      count: count,
      urgency: urgency,
      confirmation: confirmation,
    ),
    Slot.magnitude => NotificationMessage(
      category: category,
      count: value as CountBand,
      urgency: urgency,
      confirmation: confirmation,
    ),
    Slot.urgency => NotificationMessage(
      category: category,
      count: count,
      urgency: value as UrgencyLevel,
      confirmation: confirmation,
    ),
    Slot.confirmation => NotificationMessage(
      category: category,
      count: count,
      urgency: urgency,
      confirmation: value as Confirmation,
    ),
  };

  @override
  Map<String, Object> toJson() => {
    'version': semanticSchemaVersion,
    'domain': domain.wire,
    'category': category.wire,
    'count': count.wire,
    'urgency': urgency.wire,
    'confirmation': confirmation.wire,
  };

  @override
  bool operator ==(Object other) =>
      other is NotificationMessage &&
      other.category == category &&
      other.count == count &&
      other.urgency == urgency &&
      other.confirmation == confirmation;

  @override
  int get hashCode => Object.hash(category, count, urgency, confirmation);

  @override
  String toString() =>
      'Note(${category.wire},${count.wire},'
      '${urgency.wire},${confirmation.wire})';
}

/// Rejected structured input, with a message fit to show the user.
final class MessageFormatException implements Exception {
  const MessageFormatException(this.detail);
  final String detail;

  @override
  String toString() => 'MessageFormatException: $detail';
}

/// Parses structured JSON into a message. Throws [MessageFormatException].
///
/// Navigation accepts `distance` (far|mid|near) or `distance_m` (metres).
/// Notification accepts `count` (one|few|many) or `count_n` (integer).
/// `urgency` defaults to routine and `confirmation` to none.
SemanticMessage parseMessage(String text) {
  if (text.length > maxMessageBytes ||
      utf8.encode(text).length > maxMessageBytes) {
    throw const MessageFormatException(
      'Messages are limited to $maxMessageBytes bytes.',
    );
  }
  final Object? raw;
  try {
    raw = jsonDecode(text);
  } on FormatException {
    throw const MessageFormatException('This is not valid JSON.');
  }
  if (raw is! Map<String, Object?>) {
    throw const MessageFormatException('The message must be a JSON object.');
  }
  return messageFromJson(raw);
}

SemanticMessage messageFromJson(Map<String, Object?> json) {
  final version = json['version'];
  if (version != null &&
      (version is! int || version != semanticSchemaVersion)) {
    throw MessageFormatException('Unsupported version: $version.');
  }
  final domain = _pick(MessageDomain.values, json['domain'], 'domain');
  final allowed = switch (domain) {
    MessageDomain.navigation => const {
      'version',
      'domain',
      'direction',
      'distance',
      'distance_m',
      'urgency',
      'confirmation',
    },
    MessageDomain.notification => const {
      'version',
      'domain',
      'category',
      'count',
      'count_n',
      'urgency',
      'confirmation',
    },
  };
  for (final k in json.keys) {
    if (!allowed.contains(k)) {
      throw MessageFormatException('Unknown field for ${domain.wire}: $k.');
    }
  }
  final urgency = json.containsKey('urgency')
      ? _pick(UrgencyLevel.values, json['urgency'], 'urgency')
      : UrgencyLevel.routine;
  final confirmation = json.containsKey('confirmation')
      ? _pick(Confirmation.values, json['confirmation'], 'confirmation')
      : Confirmation.none;

  switch (domain) {
    case MessageDomain.navigation:
      final direction = _pick(
        NavDirection.values,
        json['direction'],
        'direction',
      );
      final metresRaw = json['distance_m'];
      final bandRaw = json['distance'];
      if (metresRaw != null && bandRaw != null) {
        throw const MessageFormatException(
          'Give either distance or distance_m, not both.',
        );
      }
      if (metresRaw != null) {
        if (metresRaw is! num ||
            !metresRaw.isFinite ||
            metresRaw < 0 ||
            metresRaw > 100000) {
          throw MessageFormatException(
            'distance_m must be a number from 0 to 100000, not $metresRaw.',
          );
        }
        // Whole metres only: rounding a fraction such as 49.9 would export
        // 50 and silently move the message from near to mid on reparse.
        if (metresRaw % 1 != 0) {
          throw MessageFormatException(
            'distance_m must be whole metres, not $metresRaw. '
            'Round it first, or use distance (far, mid or near).',
          );
        }
        final metres = metresRaw.toInt();
        return NavigationMessage(
          direction: direction,
          distance: DistanceBand.fromMetres(metres),
          metres: metres,
          urgency: urgency,
          confirmation: confirmation,
        );
      }
      return NavigationMessage(
        direction: direction,
        distance: _pick(DistanceBand.values, bandRaw, 'distance'),
        urgency: urgency,
        confirmation: confirmation,
      );
    case MessageDomain.notification:
      final category = _pick(
        AlertCategory.values,
        json['category'],
        'category',
      );
      final nRaw = json['count_n'];
      final bandRaw = json['count'];
      if (nRaw != null && bandRaw != null) {
        throw const MessageFormatException(
          'Give either count or count_n, not both.',
        );
      }
      final CountBand count;
      if (nRaw != null) {
        if (nRaw is! int || nRaw < 1 || nRaw > 9999) {
          throw MessageFormatException(
            'count_n must be a whole number from 1 to 9999, not $nRaw.',
          );
        }
        count = CountBand.fromCount(nRaw);
      } else {
        count = _pick(CountBand.values, bandRaw, 'count');
      }
      return NotificationMessage(
        category: category,
        count: count,
        urgency: urgency,
        confirmation: confirmation,
      );
  }
}

T _pick<T extends FieldValue>(List<T> values, Object? wire, String field) {
  if (wire == null) throw MessageFormatException('Missing field: $field.');
  for (final v in values) {
    if (v.wire == wire) return v;
  }
  final options = values.map((v) => v.wire).join(', ');
  throw MessageFormatException('$field must be one of $options, not $wire.');
}

/// Looks up a value by wire name within a slot. Returns null if unknown.
FieldValue? valueByWire(MessageDomain domain, Slot slot, String wire) {
  for (final v in SemanticMessage.valuesFor(domain, slot)) {
    if (v.wire == wire) return v;
  }
  return null;
}
