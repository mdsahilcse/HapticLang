/// Local persistence for the profile and finished blocks.
///
/// Files are written atomically (temp file + rename) and parsed strictly.
/// A corrupt file is moved aside as `*.corrupt` and reported, never
/// silently overwritten with defaults.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/pace_profile.dart';
import '../domain/study.dart';

/// Results larger than this are refused as corrupt rather than parsed.
const int maxResultsFileBytes = 2 * 1024 * 1024;
const int maxProfileFileBytes = 4 * 1024;

/// Result of a load: the value plus an optional user-facing problem.
typedef Loaded<T> = ({T value, String? problem});

abstract interface class LocalStore {
  Future<Loaded<UserProfile?>> loadProfile();
  Future<void> saveProfile(UserProfile profile);
  Future<Loaded<List<StudyBlock>>> loadBlocks();
  Future<void> saveBlocks(List<StudyBlock> blocks);

  /// Named JSON documents for newer features (touch profile, sessions).
  /// Returns null when absent; a problem when present but unreadable.
  Future<Loaded<Object?>> loadDoc(String name);
  Future<void> saveDoc(String name, Object json);
}

/// Largest named document accepted.
const int maxDocBytes = 2 * 1024 * 1024;

final RegExp _docName = RegExp(r'^[a-z][a-z0-9_]{0,40}$');

void _checkDocName(String name) {
  if (!_docName.hasMatch(name)) {
    throw ArgumentError.value(name, 'name', 'invalid document name');
  }
}

/// Session-only store for tests and previews.
final class MemoryStore implements LocalStore {
  MemoryStore({UserProfile? profile, List<StudyBlock>? blocks})
    : _saved = profile,
      _blocks = [...?blocks];

  UserProfile? _saved;
  List<StudyBlock> _blocks;
  int profileWrites = 0;
  int blockWrites = 0;

  @override
  Future<Loaded<UserProfile?>> loadProfile() async =>
      (value: _saved, problem: null);

  @override
  Future<void> saveProfile(UserProfile profile) async {
    profileWrites++;
    _saved = profile;
  }

  @override
  Future<Loaded<List<StudyBlock>>> loadBlocks() async =>
      (value: List.of(_blocks), problem: null);

  @override
  Future<void> saveBlocks(List<StudyBlock> blocks) async {
    blockWrites++;
    _blocks = List.of(blocks);
  }

  final Map<String, String> docs = {};

  @override
  Future<Loaded<Object?>> loadDoc(String name) async {
    _checkDocName(name);
    final text = docs[name];
    return (value: text == null ? null : jsonDecode(text), problem: null);
  }

  @override
  Future<void> saveDoc(String name, Object json) async {
    _checkDocName(name);
    docs[name] = jsonEncode(json);
  }
}

/// JSON files in the app's private support directory.
final class FileStore implements LocalStore {
  FileStore(this.directory);

  final Directory directory;

  /// Serializes writes so a slow save cannot land after a newer one.
  Future<void> _queue = Future.value();

  File get _profileFile => File('${directory.path}/profile.json');
  File get _resultsFile => File('${directory.path}/results.json');

  static const int resultsVersion = 1;

  @override
  Future<Loaded<UserProfile?>> loadProfile() =>
      _read(_profileFile, maxProfileFileBytes, UserProfile.fromJson);

  @override
  Future<void> saveProfile(UserProfile profile) =>
      _write(_profileFile, profile.toJson());

  @override
  Future<Loaded<List<StudyBlock>>> loadBlocks() async {
    final loaded = await _read(
      _resultsFile,
      maxResultsFileBytes,
      _blocksFromJson,
    );
    return (value: loaded.value ?? <StudyBlock>[], problem: loaded.problem);
  }

  @override
  Future<void> saveBlocks(List<StudyBlock> blocks) => _write(_resultsFile, {
    'version': resultsVersion,
    'blocks': [for (final b in blocks) b.toJson()],
  });

  @override
  Future<Loaded<Object?>> loadDoc(String name) {
    _checkDocName(name);
    return _read<Object?>(
      File('${directory.path}/$name.json'),
      maxDocBytes,
      (o) => o,
    );
  }

  @override
  Future<void> saveDoc(String name, Object json) {
    _checkDocName(name);
    return _write(File('${directory.path}/$name.json'), json);
  }

  static List<StudyBlock> _blocksFromJson(Object? raw) {
    if (raw is! Map<String, Object?>) {
      throw const FormatException('Unsupported results file.');
    }
    final version = raw['version'];
    if (version is! int || version != resultsVersion) {
      throw const FormatException('Unsupported results file.');
    }
    final blocks = raw['blocks'];
    if (blocks is! List) throw const FormatException('Bad blocks.');
    return [for (final b in blocks) StudyBlock.fromJson(b)];
  }

  Future<Loaded<T?>> _read<T>(
    File file,
    int maxBytes,
    T Function(Object?) parse,
  ) async {
    if (!await file.exists()) return (value: null, problem: null);
    try {
      if (await file.length() > maxBytes) {
        throw const FormatException('File too large.');
      }
      final text = await file.readAsString();
      return (value: parse(jsonDecode(text)), problem: null);
    } on FormatException catch (e) {
      await _quarantine(file);
      return (
        value: null,
        problem:
            'Saved data could not be read and was set aside (${e.message}).',
      );
    } on FileSystemException catch (e) {
      return (value: null, problem: 'Could not read saved data: ${e.message}');
    }
  }

  Future<void> _quarantine(File file) async {
    try {
      await file.rename('${file.path}.corrupt');
    } on FileSystemException {
      // Leave it in place; the next save replaces it atomically.
    }
  }

  Future<void> _write(File file, Object json) {
    final next = _queue.then((_) async {
      await directory.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(json), flush: true);
      await tmp.rename(file.path);
    });
    // Keep the chain alive after a failure; the caller still sees the error.
    _queue = next.catchError((Object _) {});
    return next;
  }
}
