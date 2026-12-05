import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';

void main() {
  test('v2 round-trips', () {
    const p = UserProfile(
      pace: Pace.spaced,
      context: CarryContext.inPocket,
      strength: Strength.strong,
      sampleConfirmed: true,
    );
    expect(UserProfile.fromJson(p.toJson()), p);
  });

  test('v1 migrates raw amplitude to the nearest strength', () {
    expect(
      UserProfile.fromJson({'version': 1, 'pace': 'spaced', 'strength': 140}),
      const UserProfile(pace: Pace.spaced, strength: Strength.gentle),
    );
    expect(
      UserProfile.fromJson({
        'version': 1,
        'pace': 'standard',
        'strength': null,
      }).strength,
      Strength.systemDefault,
    );
  });

  test('rejects malformed profiles', () {
    final bad = <Object?>[
      null,
      'x',
      {'version': 1.0, 'pace': 'standard', 'strength': null},
      {'version': 3},
      {'version': 1, 'pace': 'standard', 'strength': 0},
      {'version': 1, 'pace': 'standard', 'strength': 300},
      {'version': 1, 'pace': 'fast', 'strength': null},
      {
        'version': 2,
        'pace': 'standard',
        'context': 'inBag',
        'strength': 'medium',
        'sampleConfirmed': false,
      },
      {
        'version': 2,
        'pace': 'standard',
        'context': 'inHand',
        'strength': 'medium',
        'sampleConfirmed': 'yes',
      },
      {
        'version': 2,
        'pace': 'standard',
        'context': 'inHand',
        'strength': 'medium',
        'sampleConfirmed': false,
        'extra': 1,
      },
    ];
    for (final raw in bad) {
      expect(
        () => UserProfile.fromJson(raw),
        throwsFormatException,
        reason: '$raw',
      );
    }
  });

  test('pocket boost raises strength one step, bounded at strong', () {
    expect(Strength.gentle.boosted(1), Strength.medium);
    expect(Strength.systemDefault.boosted(1), Strength.strong);
    expect(Strength.strong.boosted(1), Strength.strong);
    expect(Strength.medium.boosted(0), Strength.medium);
  });
}
