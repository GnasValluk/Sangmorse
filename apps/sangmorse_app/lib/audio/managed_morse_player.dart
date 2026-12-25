import 'dart:async';
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';

import 'audio_session_manager.dart';
import 'morse_player.dart';

/// Adds audio focus, interruption handling and a screen wakelock to a player.
///
/// The wrapped player only renders and plays samples. This wrapper:
///
/// * activates the audio session before playback and releases it when the
///   expected audio duration has elapsed (or sooner on [stop]);
/// * keeps the screen awake while a message is playing;
/// * stops immediately when headphones are unplugged or another app truly takes
///   audio focus, then releases focus so the next play can start cleanly.
///   Transient ducking for notification sounds does not stop playback.
final class ManagedMorsePlayer implements MorsePlayer {
  /// Creates a managed player.
  ManagedMorsePlayer({
    required MorsePlayer inner,
    required AudioSessionManager session,
  }) : _inner = inner,
       _session = session {
    _interruptions = session.interruptions.listen((_) {
      unawaited(_stopForInterruption());
    });
  }

  /// Tail after the last Morse element before releasing audio focus.
  static const Duration _tail = Duration(milliseconds: 200);

  final MorsePlayer _inner;
  final AudioSessionManager _session;

  late final StreamSubscription<AudioInterruption> _interruptions;
  Timer? _releaseTimer;
  int _generation = 0;

  @override
  Future<int?> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
    double amplitude = 0.8,
    NumeralStyle numeralStyle = NumeralStyle.full,
    MorseAlphabet? alphabet,
    bool preserveFraming = false,
    Set<String> slowSignals = const {},
    double slowSignalPercent = 0,
    bool transition = false,
    int startCharacter = 0,
    LiveHandover? Function()? liveHandover,
  }) {
    final dien = BanDien.fromInput(
      text,
      numeralStyle: numeralStyle,
      alphabet: alphabet,
      preserveFraming: preserveFraming,
    );
    final duration = scheduleText(
      dien.playable,
      TimingConfig(
        wpm: wpm,
        farnsworthWpm: farnsworthWpm,
        slowSignals: slowSignals,
        slowSignalPercent: slowSignalPercent,
      ),
      alphabet: dien.alphabet,
    ).totalDuration;
    return _run(
      duration,
      () => _inner.play(
        text: text,
        wpm: wpm,
        frequencyHz: frequencyHz,
        farnsworthWpm: farnsworthWpm,
        amplitude: amplitude,
        numeralStyle: numeralStyle,
        alphabet: alphabet,
        preserveFraming: preserveFraming,
        slowSignals: slowSignals,
        slowSignalPercent: slowSignalPercent,
        transition: transition,
        startCharacter: startCharacter,
        liveHandover: liveHandover,
      ),
    );
  }

  @override
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
    double amplitude = 0.8,
  }) {
    final duration = schedule(
      encodePattern(pattern, character: label),
      TimingConfig(wpm: wpm, includeTrailingWordGap: false),
    ).totalDuration;
    return _run(
      duration,
      () => _inner.playPattern(
        pattern: pattern,
        label: label,
        wpm: wpm,
        frequencyHz: frequencyHz,
        amplitude: amplitude,
      ),
    );
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) {
    return _run(
      duration,
      () => _inner.playTone(
        frequencyHz: frequencyHz,
        amplitude: amplitude,
        duration: duration,
      ),
    );
  }

  @override
  Future<void> playWav({required Uint8List wav}) {
    return _run(wavDuration(wav), () => _inner.playWav(wav: wav));
  }

  @override
  void setRadioConfig(RadioConfig config) => _inner.setRadioConfig(config);

  Future<T> _run<T>(Duration duration, Future<T> Function() action) async {
    final generation = ++_generation;
    _releaseTimer?.cancel();
    await _activateBestEffort();
    final T result;
    try {
      result = await action();
    } on Object {
      await _release(generation);
      rethrow;
    }

    _releaseTimer = Timer(duration + _tail, () {
      unawaited(_release(generation));
    });
    return result;
  }

  Future<void> _activateBestEffort() async {
    try {
      await _session.activate();
    } on Object {
      // Audio focus is best effort: some platforms refuse it during calls or
      // when the device is in a restricted mode, but SoLoud may still play.
    }
  }

  Future<void> _release(int generation) async {
    if (generation != _generation) return;
    _releaseTimer?.cancel();
    _releaseTimer = null;
    await _session.deactivate();
  }

  Future<void> _stopForInterruption() async {
    ++_generation;
    _releaseTimer?.cancel();
    _releaseTimer = null;
    try {
      await _inner.stop();
    } on Object {
      // The native side may already have been torn down by the interruption.
    }
    await _session.deactivate();
  }

  @override
  Future<void> stop() async {
    ++_generation;
    _releaseTimer?.cancel();
    _releaseTimer = null;
    try {
      await _inner.stop();
    } finally {
      await _session.deactivate();
    }
  }

  @override
  Future<void> dispose() async {
    ++_generation;
    _releaseTimer?.cancel();
    _releaseTimer = null;
    await _interruptions.cancel();
    try {
      await _inner.dispose();
    } finally {
      await _session.dispose();
    }
  }
}
