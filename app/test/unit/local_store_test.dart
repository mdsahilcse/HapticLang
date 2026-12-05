import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/app/local_store.dart';
import 'package:hapticlang/src/domain/pace_profile.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart';
import 'package:hapticlang/src/domain/study.dart';

StudyBlock _finishedBlock() => StudyBlock.start(
  id: 'b1',
  startedAt: DateTime.utc(2026, 12, 5),
  conditions: const BlockConditions(
    mode: StudyMode.vibration,
    profile: UserProfile(),
    renderer: Renderer.coreHaptics,
  ),
  random: Random(3),
).stop();

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('hapticlang_store'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('first launch has no data and no problem', () async {
    final store = FileStore(dir);
    final profile = await store.loadProfile();
    final blocks = await store.loadBlocks();
    expect(profile.value, isNull);
    expect(profile.problem, isNull);
    expect(blocks.value, isEmpty);
  });

  test(
    'profile and results persist across a new store (app restart)',
    () async {
      const profile = UserProfile(
        pace: Pace.spaced,
        context: CarryContext.inPocket,
        sampleConfirmed: true,
      );
      final first = FileStore(dir);
      await first.saveProfile(profile);
      await first.saveBlocks([_finishedBlock()]);

      final restarted = FileStore(dir);
      expect((await restarted.loadProfile()).value, profile);
      final blocks = (await restarted.loadBlocks()).value;
      expect(blocks.single.toJson(), _finishedBlock().toJson());
      expect(File('${dir.path}/profile.json.tmp').existsSync(), isFalse);
    },
  );

  test('writes are serialized: the last save wins', () async {
    final store = FileStore(dir);
    await Future.wait([
      store.saveProfile(const UserProfile(pace: Pace.spaced)),
      store.saveProfile(const UserProfile(context: CarryContext.inPocket)),
    ]);
    expect(
      (await FileStore(dir).loadProfile()).value,
      const UserProfile(context: CarryContext.inPocket),
    );
  });

  test('corrupt files are set aside and reported, not overwritten', () async {
    File('${dir.path}/profile.json').writeAsStringSync('{"version":1.0}');
    File('${dir.path}/results.json').writeAsStringSync('not json');
    final store = FileStore(dir);
    final profile = await store.loadProfile();
    final blocks = await store.loadBlocks();
    expect(profile.value, isNull);
    expect(profile.problem, contains('set aside'));
    expect(blocks.value, isEmpty);
    expect(blocks.problem, isNotNull);
    expect(File('${dir.path}/profile.json.corrupt').existsSync(), isTrue);
    expect(File('${dir.path}/results.json.corrupt').existsSync(), isTrue);
  });

  test('oversized results file is refused', () async {
    File('${dir.path}/results.json')
        .writeAsStringSync('x' * (maxResultsFileBytes + 1));
    final loaded = await FileStore(dir).loadBlocks();
    expect(loaded.value, isEmpty);
    expect(loaded.problem, contains('too large'));
  });
}
