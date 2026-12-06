/// State for the five HapticLang sections: the composed message, the
/// personal touch profile and decode sessions, persisted locally.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../app/local_store.dart';
import '../../app/playback_controller.dart';
import '../../domain/device_capabilities.dart';
import '../domain/decode_session.dart';
import '../domain/grammar.dart';
import '../domain/machine_decoder.dart';
import '../domain/semantic.dart';
import '../domain/sequence_adapter.dart';
import '../domain/text_rhythm.dart';
import '../domain/touch_profile.dart';
import 'sequence_player.dart';

/// How Compose builds a message: free text or structured fields.
enum ComposeMode {
  write('Write'),
  fields('Fields');

  const ComposeMode(this.label);
  final String label;
}

class LabController extends ChangeNotifier {
  LabController({
    required this._store,
    required this.player,
    required this.playback,
  }) {
    playback.addListener(_onCaps);
  }

  static const String profileDoc = 'touch_profile';
  static const String sessionsDoc = 'decode_sessions';
  static const int maxSessions = 200;

  final LocalStore _store;
  final SequencePlayer player;

  /// Source of device capabilities (refreshed on launch and resume).
  final PlaybackController playback;

  TouchProfile _profile = const TouchProfile();
  List<DecodeSession> _sessions = [];
  SemanticMessage _message = SemanticMessage.example(MessageDomain.navigation);
  String? _problem;

  TouchProfile get profile => _profile;
  List<DecodeSession> get sessions => List.unmodifiable(_sessions);
  SemanticMessage get message => _message;
  String? get problem => _problem;
  DeviceCapabilities get capabilities => playback.capabilities;

  void _onCaps() => notifyListeners();

  Future<void> load() async {
    final p = await _store.loadDoc(profileDoc);
    final s = await _store.loadDoc(sessionsDoc);
    final problems = <String>[?p.problem, ?s.problem];
    if (p.value != null) {
      try {
        _profile = TouchProfile.fromJson(p.value);
      } on FormatException catch (e) {
        problems.add('Touch profile could not be read (${e.message}).');
      }
    }
    if (s.value != null) {
      try {
        final raw = s.value;
        if (raw is! Map<String, Object?> || raw['version'] != 1) {
          throw const FormatException('Unsupported sessions file.');
        }
        final list = raw['sessions'];
        if (list is! List) throw const FormatException('Bad sessions.');
        _sessions = [for (final x in list) DecodeSession.fromJson(x)];
      } on FormatException catch (e) {
        problems.add('Decode history could not be read (${e.message}).');
      }
    }
    _problem = problems.isEmpty ? null : problems.join(' ');
    notifyListeners();
  }

  // ── Message ────────────────────────────────────────────────────────────

  void setMessage(SemanticMessage m) {
    if (m == _message && m.encode() == _message.encode()) return;
    player.stop();
    _message = m;
    notifyListeners();
  }

  void setSlot(Slot slot, FieldValue value) =>
      setMessage(_message.withValue(slot, value));

  void setDomain(MessageDomain d) {
    if (d == _message.domain) return;
    setMessage(SemanticMessage.example(d));
  }

  HapticSequence sequenceFor(SemanticMessage m, [TouchProfile? p]) =>
      encodeMessage(m, p ?? _profile);

  SequenceRequest requestFor(SemanticMessage m, [TouchProfile? p]) =>
      adaptSequence(sequenceFor(m, p), capabilities);

  MachineDecode machineCheck(SemanticMessage m, [TouchProfile? p]) =>
      decodeSequence(sequenceFor(m, p));

  Future<PresentationOutcome> feel(
    SemanticMessage m, {
    TouchProfile? profile,
  }) => player.present(requestFor(m, profile));

  Future<PresentationOutcome> feelSequence(HapticSequence seq) =>
      player.present(adaptSequence(seq, capabilities));

  // ── Write (free text) ──────────────────────────────────────────────────

  ComposeMode _mode = ComposeMode.fields;
  String _text = '';
  int _part = 0;
  TextRhythm? _rhythm;
  TouchProfile? _rhythmProfile;

  ComposeMode get composeMode => _mode;
  String get text => _text;

  /// Selected part of [textRhythm], always in range (0 when empty).
  int get textPart => _part;

  /// Rhythm of the current text for the live profile (cached).
  TextRhythm get textRhythm {
    final cached = _rhythm;
    if (cached != null && cached.text == _text && _rhythmProfile == _profile) {
      return cached;
    }
    _rhythmProfile = _profile;
    final fresh = encodeText(_text, _profile);
    _rhythm = fresh;
    return fresh;
  }

  /// True while a written-text part is playing.
  bool get playingText =>
      player.activeRequest?.sequence.source?.startsWith('text:') ?? false;

  void setComposeMode(ComposeMode m) {
    if (m == _mode) return;
    player.stop();
    _mode = m;
    notifyListeners();
  }

  /// Replaces the text. A part that is playing stops, because its timeline
  /// no longer matches what is on screen.
  void setText(String value) {
    final next = clampUtf8(value);
    if (next == _text) return;
    if (playingText) player.stop();
    _text = next;
    final parts = textRhythm.parts.length;
    if (_part >= parts) _part = parts == 0 ? 0 : parts - 1;
    notifyListeners();
  }

  void setTextPart(int i) {
    final parts = textRhythm.parts.length;
    if (parts == 0) return;
    final next = i.clamp(0, parts - 1);
    if (next == _part) return;
    if (playingText) player.stop();
    _part = next;
    notifyListeners();
  }

  /// Plays the selected part through the same adapter and player as
  /// structured messages (profile, fallback and interruption included).
  Future<PresentationOutcome> feelTextPart() {
    final rhythm = textRhythm;
    if (rhythm.isEmpty) return Future.value(PresentationOutcome.failed);
    return feelSequence(rhythm.parts[_part].sequence);
  }

  // ── Profile ────────────────────────────────────────────────────────────

  /// Saves [next]. When the playback shape changed, bumps the revision so
  /// later decode sessions are compared against earlier ones.
  Future<void> saveProfile(TouchProfile next) async {
    final bump =
        !next.sameShape(_profile) && next.revision == _profile.revision;
    final value = bump ? next.copyWith(revision: _profile.revision + 1) : next;
    if (value == _profile) return;
    _profile = value;
    notifyListeners();
    await _persist(profileDoc, _profile.toJson());
  }

  Future<void> setEnvironment(Environment e) =>
      saveProfile(_profile.copyWith(environment: e));

  Future<void> resetProfile() =>
      saveProfile(TouchProfile(revision: _profile.revision + 1));

  // ── Sessions ───────────────────────────────────────────────────────────

  Future<void> addSession(DecodeSession s) async {
    _sessions = [..._sessions, s];
    if (_sessions.length > maxSessions) {
      _sessions = _sessions.sublist(_sessions.length - maxSessions);
    }
    notifyListeners();
    await _persistSessions();
  }

  Future<void> clearSessions() async {
    _sessions = [];
    notifyListeners();
    await _persistSessions();
  }

  Future<void> _persistSessions() => _persist(sessionsDoc, {
    'version': 1,
    'sessions': [for (final s in _sessions) s.toJson()],
  });

  Future<void> _persist(String name, Object json) async {
    try {
      await _store.saveDoc(name, json);
      if (_problem != null) {
        _problem = null;
        notifyListeners();
      }
    } on Exception catch (e) {
      _problem = 'Could not save: $e';
      notifyListeners();
    }
  }

  @override
  void dispose() {
    playback.removeListener(_onCaps);
    super.dispose();
  }
}

/// Makes the [LabController] available below the app.
class LabScope extends InheritedWidget {
  const LabScope({super.key, required this.lab, required super.child});

  final LabController lab;

  static LabController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LabScope>();
    assert(scope != null, 'LabScope missing above $context');
    return scope!.lab;
  }

  @override
  bool updateShouldNotify(LabScope oldWidget) => lab != oldWidget.lab;
}
