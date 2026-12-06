/// Written text → haptic rhythm, deterministic and reversible.
///
/// Method (shown on the Write screen):
/// 1. The text is encoded as UTF-8 bytes, exactly as typed (no Unicode
///    normalisation), so any script, emoji or symbol is accepted.
/// 2. Every byte becomes 8 pulses, most significant bit first:
///    0 → short pulse, 1 → long pulse.
/// 3. Pulses inside a byte are separated by the short in-group gap; bytes
///    are separated by the longer group gap.
/// 4. Bytes are split into parts of at most [TextRhythmLimits.bytesPerPart]
///    bytes that also respect the native segment and duration limits. Each
///    part is played on its own and navigated explicitly.
///
/// Only pulse and gap lengths carry information, so the text survives a
/// fixed-strength motor. [decodeTextParts] reverses it from durations and
/// the shared timing profile.
library;

import 'dart:convert';

import 'grammar.dart';
import 'semantic.dart';
import 'touch_profile.dart';

abstract final class TextRhythmLimits {
  /// Longest accepted text, in UTF-8 bytes (≈ 160 Latin letters or
  /// 40 emoji).
  static const int maxBytes = 160;

  /// Bytes per playable part, so each part stays a comfortable length.
  static const int bytesPerPart = 4;

  static const int bitsPerByte = 8;
}

/// One byte of the written text and the character it belongs to.
final class TextByte {
  const TextByte({
    required this.value,
    required this.character,
    required this.leading,
  });

  /// Byte value 0..255.
  final int value;

  /// The Unicode character (code point) this byte is part of.
  final String character;

  /// True for the first byte of [character].
  final bool leading;

  /// Bits, most significant first, e.g. "01001000".
  String get bits => value.toRadixString(2).padLeft(8, '0');
}

/// One playable part: a bounded run of bytes and its sequence.
final class TextPart {
  const TextPart({
    required this.index,
    required this.bytes,
    required this.sequence,
  });

  final int index;
  final List<TextByte> bytes;
  final HapticSequence sequence;

  /// Characters that start in this part (continuation bytes of a character
  /// begun in an earlier part belong to that character).
  String get preview =>
      bytes.where((b) => b.leading).map((b) => b.character).join();
}

/// The whole text, split into parts.
final class TextRhythm {
  TextRhythm._(this.text, List<TextByte> bytes, List<TextPart> parts)
    : bytes = List.unmodifiable(bytes),
      parts = List.unmodifiable(parts);

  final String text;
  final List<TextByte> bytes;
  final List<TextPart> parts;

  bool get isEmpty => parts.isEmpty;
  int get totalMs => parts.fold(0, (sum, p) => sum + p.sequence.totalMs);
}

/// UTF-8 length of [text].
int utf8Length(String text) => utf8.encode(text).length;

/// Cuts [text] to at most [maxBytes] UTF-8 bytes on a code point boundary.
String clampUtf8(String text, [int maxBytes = TextRhythmLimits.maxBytes]) {
  if (utf8Length(text) <= maxBytes) return text;
  final out = StringBuffer();
  var used = 0;
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    final n = utf8Length(ch);
    if (used + n > maxBytes) break;
    out.write(ch);
    used += n;
  }
  return out.toString();
}

List<TextByte> _bytesOf(String text) => [
  for (final rune in text.runes)
    for (final (i, b) in utf8.encode(String.fromCharCode(rune)).indexed)
      TextByte(value: b, character: String.fromCharCode(rune), leading: i == 0),
];

/// Encodes [text] for [profile]. Text longer than
/// [TextRhythmLimits.maxBytes] is cut on a character boundary first.
TextRhythm encodeText(String text, TouchProfile profile) {
  final clamped = clampUtf8(text);
  final bytes = _bytesOf(clamped);
  final timing = SignalTiming.of(profile);
  final context = SemanticMessage.example(MessageDomain.notification);
  final parts = <TextPart>[];
  var start = 0;
  while (start < bytes.length) {
    var end = start + 1;
    var best = _segmentsFor(bytes.sublist(start, end), timing, profile);
    while (end < bytes.length && end - start < TextRhythmLimits.bytesPerPart) {
      final next = _segmentsFor(bytes.sublist(start, end + 1), timing, profile);
      if (!_fits(next)) break;
      best = next;
      end++;
    }
    parts.add(
      TextPart(
        index: parts.length,
        bytes: List.unmodifiable(bytes.sublist(start, end)),
        sequence: HapticSequence.custom(
          context: context,
          profile: profile,
          timing: timing,
          segments: best,
          source: 'text:${parts.length}:$clamped',
        ),
      ),
    );
    start = end;
  }
  return TextRhythm._(clamped, bytes, parts);
}

bool _fits(List<HapticSegment> s) =>
    s.length <= SequenceBounds.maxSegments &&
    s.fold(0, (sum, x) => sum + x.durationMs) <= SequenceBounds.maxTotalMs;

List<HapticSegment> _segmentsFor(
  List<TextByte> bytes,
  SignalTiming timing,
  TouchProfile profile,
) {
  final strength = profile.strengthFor(TactonLevel.normal);
  final out = <HapticSegment>[];
  for (final (bi, b) in bytes.indexed) {
    if (bi > 0) {
      out.add(HapticSegment(on: false, durationMs: timing.gapGroupMs));
    }
    for (var bit = 0; bit < TextRhythmLimits.bitsPerByte; bit++) {
      if (bit > 0) {
        out.add(HapticSegment(on: false, durationMs: timing.gapInMs));
      }
      final one = (b.value >> (7 - bit)) & 1 == 1;
      final cls = one ? PulseClass.long : PulseClass.short;
      out.add(
        HapticSegment(
          on: true,
          durationMs: timing.durationOf(cls),
          strength: strength,
          // Redundant cue only: long pulses smooth, short pulses crisp.
          texture: blendTexture(
            one ? TactonTexture.smooth : TactonTexture.crisp,
            profile,
          ),
          cls: cls,
        ),
      );
    }
  }
  return out;
}

final class TextDecodeException implements Exception {
  const TextDecodeException(this.message);
  final String message;

  @override
  String toString() => 'TextDecodeException: $message';
}

/// Reads bytes back from one part's on/off durations, given the shared
/// timing profile. Ignores strength and texture.
List<int> decodeTextBytes(List<HapticSegment> segments, SignalTiming timing) {
  final pulseSplit = (timing.shortMs + timing.longMs) / 2;
  final gapSplit = (timing.gapInMs + timing.gapGroupMs) / 2;
  final bytes = <int>[];
  var value = 0;
  var bits = 0;
  void closeByte() {
    if (bits != TextRhythmLimits.bitsPerByte) {
      throw TextDecodeException('A byte had $bits pulses instead of 8.');
    }
    bytes.add(value);
    value = 0;
    bits = 0;
  }

  for (final s in segments) {
    if (s.on) {
      value = (value << 1) | (s.durationMs > pulseSplit ? 1 : 0);
      bits++;
    } else if (s.durationMs > gapSplit) {
      closeByte();
    }
  }
  if (bits > 0) closeByte();
  return bytes;
}

/// Reverses [encodeText] from all parts, in order.
String decodeTextParts(List<HapticSequence> parts) {
  final bytes = [
    for (final p in parts) ...decodeTextBytes(p.segments, p.timing),
  ];
  try {
    return utf8.decode(bytes);
  } on FormatException catch (e) {
    throw TextDecodeException('Not valid UTF-8: ${e.message}');
  }
}
