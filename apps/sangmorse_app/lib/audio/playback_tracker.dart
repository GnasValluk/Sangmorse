import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:morse_core/morse_core.dart';

/// Follows a scheduled Morse transmission and reports the character that is
/// being keyed right now.
///
/// The audio engine plays a pre-rendered WAV, so the tracker advances a
/// [Stopwatch] over the same [ScheduleResult] that produced that WAV. It is
/// intentionally presentation-only: it never changes what is played and it is
/// reset whenever playback stops.
final class PlaybackTracker extends ChangeNotifier {
  Timer? _timer;
  Stopwatch? _watch;
  List<Duration> _segmentEnds = const [];
  Duration _total = Duration.zero;
  int _segmentIndex = 0;
  int? _characterIndex;
  String? _character;
  String? _pattern;
  bool _tracking = false;
  bool _keyDown = false;
  bool _disposed = false;
  double _progress = 0;
  int _characterOffset = 0;
  Duration _startOffset = Duration.zero;

  /// Whether playback is currently being followed.
  bool get isTracking => _tracking;

  /// Zero-based index of the current character in the framed transmission.
  int? get characterIndex => _characterIndex;

  /// Index of the next character that has not started keying yet.
  ///
  /// Zero-based and already shifted by `characterOffset`. Returns `null` when
  /// playback is not tracked or the current character is the last one.
  int? get nextCharacterIndex {
    if (!_tracking) return null;
    final current = _characterIndex;
    if (current == null) return null;
    final next = current + 1;
    return _startOfGlobalCharacter(next) == null ? null : next;
  }

  /// Time from now until [nextCharacterIndex] starts keying.
  ///
  /// This is the remaining end of the current character and its trailing gap,
  /// so a live speed or tone change can wait for a real character boundary
  /// instead of restarting the character that is already sounding.
  Duration? get timeUntilNextCharacterStarts {
    final next = nextCharacterIndex;
    if (next == null) return null;
    final start = _startOfGlobalCharacter(next);
    if (start == null) return null;
    final remaining = start - _elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }

  /// Character currently being keyed (or the most recent one during a gap).
  String? get character => _character;

  /// Morse pattern of [character].
  String? get pattern => _pattern;

  /// Whether the key is down at the current position.
  bool get keyDown => _keyDown;

  /// Playback progress in `0..1`.
  double get progress => _progress;

  /// Starts following [schedule]. Calling it again replaces the previous run.
  ///
  /// [characterOffset] is the index of the first scheduled character in the
  /// complete transmission. It lets a playback resumed from the middle keep
  /// highlighting the right character in the full text.
  ///
  /// [startCharacter] starts the timeline part-way through [schedule] without
  /// resetting the highlight to the first character. It is used when live
  /// audio is seeked forward after a slow render.
  void start(
    ScheduleResult schedule, {
    int characterOffset = 0,
    int startCharacter = 0,
  }) {
    if (_disposed) return;
    _characterOffset = characterOffset < 0 ? 0 : characterOffset;
    _timer?.cancel();
    _timer = null;
    _watch?.stop();
    _watch = null;
    _characterIndex = null;
    _character = null;
    _pattern = null;
    _segmentIndex = 0;
    _progress = 0;
    _keyDown = false;
    _startOffset = Duration.zero;

    if (schedule.segments.isEmpty) {
      _segmentEnds = const [];
      _lastSegments = const [];
      _total = Duration.zero;
      _tracking = false;
      notifyListeners();
      return;
    }

    final ends = <Duration>[];
    var total = Duration.zero;
    for (final segment in schedule.segments) {
      total += segment.duration;
      ends.add(total);
    }
    _segmentEnds = ends;
    _lastSegments = schedule.segments;
    _total = total;
    _startOffset =
        characterStartTime(schedule, startCharacter) ?? Duration.zero;
    _tracking = true;
    _watch = Stopwatch()..start();
    _update(_startOffset);
    _timer = Timer.periodic(const Duration(milliseconds: 32), (_) => _tick());
    notifyListeners();
  }

  /// Stops following playback and clears the current character.
  void stop() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = null;
    _watch?.stop();
    _watch = null;
    _segmentEnds = const [];
    _lastSegments = const [];
    _total = Duration.zero;
    _segmentIndex = 0;
    _characterIndex = null;
    _character = null;
    _pattern = null;
    _progress = 0;
    _keyDown = false;
    _startOffset = Duration.zero;
    if (!_tracking) return;
    _tracking = false;
    notifyListeners();
  }

  void _tick() {
    if (_disposed) return;
    final watch = _watch;
    if (watch == null || _segmentEnds.isEmpty || _lastSegments.isEmpty) return;
    final elapsed = _elapsed;
    if (elapsed >= _total) {
      _progress = 1;
      _keyDown = false;
      _timer?.cancel();
      _timer = null;
      _tracking = false;
      notifyListeners();
      return;
    }
    _update(elapsed);
    notifyListeners();
  }

  Duration get _elapsed => _startOffset + (_watch?.elapsed ?? Duration.zero);

  /// Start time of [index] inside the tracked schedule, or `null` when absent.
  Duration? _startOfCharacter(int index) {
    var elapsed = Duration.zero;
    for (final segment in _lastSegments) {
      if (segment.characterIndex == index) return elapsed;
      elapsed += segment.duration;
    }
    return null;
  }

  /// Start time of the global [index], translated to the tracked schedule.
  Duration? _startOfGlobalCharacter(int index) =>
      _startOfCharacter(index - _characterOffset);

  void _update(Duration elapsed) {
    if (_segmentEnds.isEmpty || _lastSegments.isEmpty) return;
    var index = _segmentIndex.clamp(0, _segmentEnds.length - 1);
    while (index < _segmentEnds.length - 1 && elapsed >= _segmentEnds[index]) {
      index++;
    }
    _segmentIndex = index;
    _progress = _total.inMicroseconds == 0
        ? 0
        : (elapsed.inMicroseconds / _total.inMicroseconds).clamp(0.0, 1.0);

    final segment =
        _lastSegments[index < _lastSegments.length
            ? index
            : _lastSegments.length - 1];
    if (segment.character != null) {
      _character = segment.character;
      _characterIndex = segment.characterIndex == null
          ? null
          : segment.characterIndex! + _characterOffset;
      _pattern = segment.pattern;
    }
    _keyDown = segment.on;
  }

  // Kept separately so the tracker does not depend on Flutter rebuilding the
  // schedule. It is populated by [start].
  List<MorseSegment> _lastSegments = const [];

  List<MorseSegment> get segments => _lastSegments;

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _watch?.stop();
    _watch = null;
    super.dispose();
  }
}
