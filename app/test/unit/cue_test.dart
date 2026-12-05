import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/cue.dart';

Matcher _rejects(CueErrorCode code) =>
    throwsA(isA<CueFormatException>().having((e) => e.code, 'code', code));

void main() {
  const leftNow = Cue(direction: Direction.left, urgency: Urgency.now);

  test('opening cue reads as everyday meaning and explanation', () {
    expect(leftNow.meaning, 'Turn left now');
    expect(
      leftNow.explanation,
      'Short then long means left. Two taps mean now.',
    );
  });

  test('serialization is deterministic and matches the fixture', () {
    final fixture = File('test/fixtures/cue_navigation_left_now.json')
        .readAsStringSync()
        .trim();
    expect(leftNow.encode(), fixture);
    expect(leftNow.encode(), leftNow.encode());
  });

  test('every cue round-trips through encode and parse', () {
    for (final c in Cue.all) {
      expect(parseCue(c.encode()), c);
    }
  });

  test('rejects fractional schema version', () {
    expect(
      () => parseCue(
        '{"version":1.0,"kind":"navigation","direction":"left","timing":"now"}',
      ),
      _rejects(CueErrorCode.unsupportedVersion),
    );
  });

  test('rejects future version, wrong kind and bad values', () {
    expect(
      () => parseCue(
        '{"version":2,"kind":"navigation","direction":"left","timing":"now"}',
      ),
      _rejects(CueErrorCode.unsupportedVersion),
    );
    expect(
      () => parseCue(
        '{"version":1,"kind":"other","direction":"left","timing":"now"}',
      ),
      _rejects(CueErrorCode.unsupportedKind),
    );
    expect(
      () => parseCue(
        '{"version":1,"kind":"navigation","direction":"up","timing":"now"}',
      ),
      _rejects(CueErrorCode.invalidDirection),
    );
    expect(
      () => parseCue(
        '{"version":1,"kind":"navigation","direction":"left","timing":"later"}',
      ),
      _rejects(CueErrorCode.invalidUrgency),
    );
  });

  test('rejects missing and unknown fields, non-objects and non-JSON', () {
    expect(
      () => parseCue('{"version":1,"kind":"navigation","direction":"left"}'),
      _rejects(CueErrorCode.missingField),
    );
    expect(
      () => parseCue(
        '{"version":1,"kind":"navigation","direction":"left","timing":"now",'
        '"x":1}',
      ),
      _rejects(CueErrorCode.unexpectedField),
    );
    expect(() => parseCue('[1]'), _rejects(CueErrorCode.notObject));
    expect(() => parseCue('turn left'), _rejects(CueErrorCode.notJson));
  });

  test('rejects oversized payloads before parsing', () {
    expect(
      () => parseCue('x' * (maxCuePayloadBytes + 1)),
      _rejects(CueErrorCode.tooLarge),
    );
    // Multi-byte text under the character limit but over the byte limit.
    expect(
      () => parseCue('é' * (maxCuePayloadBytes ~/ 2 + 1)),
      _rejects(CueErrorCode.tooLarge),
    );
  });
}
