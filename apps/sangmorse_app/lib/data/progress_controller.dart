import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:morse_core/morse_core.dart';
import 'package:path_provider/path_provider.dart';

import 'progress_models.dart';

/// Tiny persistence abstraction so tests never touch the file system.
abstract interface class ProgressStore {
  /// Reads the stored JSON, or `null` when no profile exists yet.
  Future<String?> read();

  /// Writes the JSON snapshot.
  Future<void> write(String json);
}

/// File-backed store used by the app.
///
/// The file lives under the platform application-support directory. Read and
/// write failures are reported to [ProgressController] and never crash the UI.
final class FileProgressStore implements ProgressStore {
  /// Creates a store.
  ///
  /// [fileName] is injectable for tests and future migrations.
  FileProgressStore({this.fileName = 'progress.json'});

  /// Name of the JSON file.
  final String fileName;

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    final folder = Directory(
      '${directory.path}${Platform.pathSeparator}sangmorse',
    );
    await folder.create(recursive: true);
    return File('${folder.path}${Platform.pathSeparator}$fileName');
  }

  @override
  Future<String?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String json) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(json, flush: true);
    await temporary.rename(file.path);
  }
}

/// In-memory store used by widget tests and previews.
final class MemoryProgressStore implements ProgressStore {
  /// Creates a store, optionally with an initial snapshot.
  MemoryProgressStore([this.value]);

  /// Current JSON snapshot.
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String json) async => value = json;
}

/// Loads, mutates and saves the local learner profile.
final class ProgressController extends ChangeNotifier {
  /// Creates a controller.
  ///
  /// Pass [store] in tests; the app uses [FileProgressStore]. [clock] is
  /// injectable so streak and SRS tests are deterministic.
  ProgressController({ProgressStore? store, DateTime Function()? clock})
    : _store = store ?? FileProgressStore(),
      _clock = clock ?? DateTime.now {
    _data = ProgressData.initial(_clock());
  }

  final ProgressStore _store;
  final DateTime Function() _clock;

  ProgressData _data = ProgressData.initial(DateTime.now());
  bool _loaded = false;
  Object? _lastError;

  /// Current profile. Until [load] completes this is a fresh profile.
  ProgressData get data => _data;

  /// Whether a profile has been read (or a fresh one was created).
  bool get isLoaded => _loaded;

  /// Last persistence error, if any. The UI may show it as a warning.
  Object? get lastError => _lastError;

  /// Reads the profile from the store.
  Future<void> load() async {
    if (_loaded) return;
    try {
      final json = await _store.read();
      if (json != null && json.trim().isNotEmpty) {
        final decoded = jsonDecode(json);
        if (decoded is Map<String, Object?>) {
          _data = ProgressData.fromJson(decoded, _clock());
        }
      }
    } on Object catch (error) {
      _lastError = error;
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  /// Adds an attempt and persists the profile.
  Future<void> recordAttempt(PracticeAttempt attempt) async {
    _data = _data.copyWith(attempts: [attempt, ..._data.attempts]);
    notifyListeners();
    await _save();
  }

  /// Applies a review grade to [character] and persists.
  Future<void> reviewCharacter(String character, int quality) async {
    _data = _data.copyWith(
      deck: _data.deck.review(character, quality, _clock()),
    );
    notifyListeners();
    await _save();
  }

  /// Stores updated learner settings.
  Future<void> updateSettings(LearnerSettings settings) async {
    _data = _data.copyWith(settings: settings);
    notifyListeners();
    await _save();
  }

  /// Stores the Koch state after a session.
  Future<void> updateKoch(KochState koch) async {
    _data = _data.copyWith(koch: koch);
    notifyListeners();
    await _save();
  }

  /// Adds or replaces a saved transmission.
  Future<void> saveMessage(SavedMessage message) async {
    final next = [
      message,
      for (final existing in _data.messages)
        if (existing.id != message.id) existing,
    ];
    _data = _data.copyWith(messages: next);
    notifyListeners();
    await _save();
  }

  /// Renames a saved transmission.
  Future<void> renameMessage(String id, String name) async {
    _data = _data.copyWith(
      messages: [
        for (final message in _data.messages)
          if (message.id == id) message.copyWith(name: name) else message,
      ],
    );
    notifyListeners();
    await _save();
  }

  /// Removes a saved transmission.
  Future<void> deleteMessage(String id) async {
    _data = _data.copyWith(
      messages: [
        for (final message in _data.messages)
          if (message.id != id) message,
      ],
    );
    notifyListeners();
    await _save();
  }

  /// Replaces the whole transmission library, used by `.txt` imports.
  Future<void> replaceMessages(List<SavedMessage> messages) async {
    _data = _data.copyWith(messages: List.unmodifiable(messages));
    notifyListeners();
    await _save();
  }

  /// Forgets all attempts but keeps settings and the SRS schedule.
  Future<void> clearHistory() async {
    _data = _data.copyWith(attempts: const []);
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      await _store.write(jsonEncode(_data.toJson()));
      _lastError = null;
    } on Object catch (error) {
      _lastError = error;
      notifyListeners();
    }
  }
}
