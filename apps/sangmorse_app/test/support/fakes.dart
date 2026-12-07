import 'dart:async';

import 'package:sangmorse_app/audio/audio_session_manager.dart';
import 'package:sangmorse_app/audio/morse_player.dart';

/// In-memory [MorsePlayer] for tests that must not load native audio.
final class FakeMorsePlayer implements MorsePlayer {
  final List<String> played = [];
  final List<({String label, String pattern})> patterns = [];
  final List<({double frequencyHz, double amplitude, Duration duration})>
  tones = [];
  int stopCount = 0;
  bool get stopped => stopCount > 0;
  bool disposed = false;

  @override
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
    double amplitude = 0.8,
  }) async {
    played.add(text);
  }

  @override
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
    double amplitude = 0.8,
  }) async {
    patterns.add((label: label, pattern: pattern));
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) async {
    tones.add((
      frequencyHz: frequencyHz,
      amplitude: amplitude,
      duration: duration,
    ));
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

/// [AudioSessionManager] double that records lifecycle calls.
final class FakeAudioSessionManager implements AudioSessionManager {
  final StreamController<AudioInterruption> _interruptions =
      StreamController<AudioInterruption>.broadcast();

  int activations = 0;
  int deactivations = 0;
  bool disposed = false;
  Object? activateError;

  @override
  Stream<AudioInterruption> get interruptions => _interruptions.stream;

  /// Simulates the OS taking audio focus or headphones being unplugged.
  void emit(AudioInterruption interruption) => _interruptions.add(interruption);

  @override
  Future<void> activate() async {
    final error = activateError;
    if (error != null) throw error;
    activations++;
  }

  @override
  Future<void> deactivate() async {
    deactivations++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _interruptions.close();
  }
}
