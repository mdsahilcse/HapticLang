import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hapticlang/src/domain/playback_adapter.dart' show Renderer;
import 'package:hapticlang/src/lab/domain/grammar.dart';
import 'package:hapticlang/src/lab/domain/sequence_adapter.dart';
import 'package:hapticlang/src/lab/domain/text_rhythm.dart';
import 'package:hapticlang/src/lab/domain/touch_profile.dart';

import '../support/fakes.dart';

/// Slowest timing the profile bounds allow.
final TouchProfile slowest =
    const TouchProfile(environment: Environment.walking).copyWith(
      durationScale: ProfileBounds.maxDurationScale,
      gapScale: ProfileBounds.maxGapScale,
      contrast: ProfileBounds.maxContrast,
    );

String roundTrip(TextRhythm r) =>
    decodeTextParts([for (final p in r.parts) p.sequence]);

void main() {
  const profile = TouchProfile();

  test('empty text has no parts and nothing to play', () {
    final r = encodeText('', profile);
    expect(r.isEmpty, isTrue);
    expect(r.bytes, isEmpty);
    expect(r.totalMs, 0);
    expect(roundTrip(r), '');
  });

  test('each byte is eight pulses, MSB first: 0 short, 1 long', () {
    final r = encodeText('H', profile); // 0x48 = 01001000
    final classes = r.parts.single.sequence.pulses.map((p) => p.cls).toList();
    const s = PulseClass.short, l = PulseClass.long;
    expect(classes, [s, l, s, s, l, s, s, s]);
    expect(r.parts.single.bytes.single.bits, '01001000');
  });

  test('bytes are separated by the group gap, bits by the in-group gap', () {
    final r = encodeText('Hi', profile);
    final seq = r.parts.single.sequence;
    final gaps = seq.segments.where((s) => !s.on).map((s) => s.durationMs);
    final t = SignalTiming.of(profile);
    expect(gaps.where((g) => g == t.gapGroupMs), hasLength(1));
    expect(gaps.where((g) => g == t.gapInMs), hasLength(14));
  });

  for (final text in [
    'Hi 👋',
    '👨‍👩‍👧',
    '🇧🇩',
    '你好',
    'مرحبا',
    'Привет',
    'नमस्ते',
    'é vs é',
    'tab\tnew\nline',
  ]) {
    test('round-trips "$text" exactly from durations alone', () {
      final r = encodeText(text, profile);
      expect(r.text, text);
      expect(r.bytes, hasLength(utf8.encode(text).length));
      expect(roundTrip(r), text);
    });
  }

  test('encoding is deterministic', () {
    final a = encodeText('Same 🙂', profile);
    final b = encodeText('Same 🙂', profile);
    expect(
      [for (final p in a.parts) p.sequence.toWaveformTimings()],
      [for (final p in b.parts) p.sequence.toWaveformTimings()],
    );
  });

  test('long text is split into bounded parts that respect native limits', () {
    final text = 'a' * TextRhythmLimits.maxBytes;
    final r = encodeText(text, profile);
    expect(r.parts, hasLength(TextRhythmLimits.maxBytes ~/ 4));
    for (final p in r.parts) {
      expect(p.bytes.length, lessThanOrEqualTo(TextRhythmLimits.bytesPerPart));
      expect(
        p.sequence.segments.length,
        lessThanOrEqualTo(SequenceBounds.maxSegments),
      );
      expect(p.sequence.totalMs, lessThanOrEqualTo(SequenceBounds.maxTotalMs));
    }
    expect(roundTrip(r), text);
  });

  test('text over the limit is cut on a character boundary', () {
    final r = encodeText('${'a' * 158}👋', profile);
    expect(r.text, 'a' * 158, reason: 'a 4-byte emoji would not fit');
    expect(clampUtf8('b' * 400), hasLength(TextRhythmLimits.maxBytes));
    expect(clampUtf8('ok'), 'ok');
  });

  test('the slowest profile still fits every part and round-trips, even '
      'when a character spans parts', () {
    const text = '👋👋 hello 你好';
    final r = encodeText(text, slowest);
    for (final p in r.parts) {
      expect(p.sequence.totalMs, lessThanOrEqualTo(SequenceBounds.maxTotalMs));
    }
    expect(r.parts.length, greaterThan(utf8.encode(text).length ~/ 4));
    expect(roundTrip(r), text);
    // Continuation bytes are labelled with the character they belong to.
    final continued = r.parts.firstWhere((p) => !p.bytes.first.leading);
    expect(continued.bytes.first.character, isNotEmpty);
  });

  test('part previews list each character once, where it starts', () {
    final r = encodeText('ab👋cd', profile);
    expect(r.parts.map((p) => p.preview).join(), 'ab👋cd');
  });

  test('a corrupted rhythm is reported, not silently decoded', () {
    final seq = encodeText('A', profile).parts.single.sequence;
    final cut = seq.segments.sublist(0, seq.segments.length - 2);
    expect(
      () => decodeTextBytes(cut, seq.timing),
      throwsA(isA<TextDecodeException>()),
    );
  });

  test('text parts adapt to every device the grammar supports', () {
    final seq = encodeText('Hi 👋', profile).parts.first.sequence;
    expect(adaptSequence(seq, Hardware.absent).renderer, Renderer.visual);
    expect(adaptSequence(seq, Hardware.iphone).renderer, Renderer.coreHaptics);
    expect(
      adaptSequence(seq, Hardware.limitedAndroid).renderer,
      Renderer.androidTiming,
    );
    final rich = adaptSequence(seq, Hardware.capableAndroid);
    // Long byte runs can exceed envelope step limits: fallback with reason.
    expect(
      rich.renderer,
      anyOf(Renderer.androidEnvelope, Renderer.androidAmplitude),
    );
    if (rich.renderer == Renderer.androidAmplitude) {
      expect(rich.fallbackReason, isNotNull);
    }
    expect(seq.source, startsWith('text:'));
  });
}
