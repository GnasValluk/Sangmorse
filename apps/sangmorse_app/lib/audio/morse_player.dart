import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:morse_core/morse_core.dart';

/// Plays Morse messages for the app.
abstract interface class MorsePlayer {
  /// Renders and plays [text].
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
  });

  /// Renders and plays a raw Morse [pattern] (dots and dashes).
  ///
  /// Use this for prosigns, whose pattern is not the concatenation of the
  /// patterns of their letters.
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
  });

  /// Stops any current playback.
  Future<void> stop();

  /// Releases engine resources.
  Future<void> dispose();
}

/// Plays Morse through SoLoud using PCM rendered by `audio_engine`.
final class SoLoudMorsePlayer implements MorsePlayer {
  SoundHandle? _handle;
  bool _initialized = false;

  @override
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
  }) {
    return _playSchedule(
      scheduleText(
        text,
        TimingConfig(wpm: wpm, farnsworthWpm: farnsworthWpm),
      ),
      frequencyHz: frequencyHz,
    );
  }

  @override
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
  }) {
    return _playSchedule(
      schedule(
        encodePattern(pattern, character: label),
        TimingConfig(wpm: wpm, includeTrailingWordGap: false),
      ),
      frequencyHz: frequencyHz,
    );
  }

  Future<void> _playSchedule(
    ScheduleResult schedule, {
    required double frequencyHz,
  }) async {
    await _ensureInitialized();
    await stop();

    final audio = synthesizeMorse(
      schedule,
      config: ToneConfig(frequencyHz: frequencyHz),
    );
    final Uint8List wav = encodeWav16(
      audio.samples,
      sampleRate: audio.sampleRate,
    );

    final name = 'sangmorse_${DateTime.now().microsecondsSinceEpoch}.wav';
    final source = await SoLoud.instance.loadMem(name, wav, autoDispose: true);
    _handle = SoLoud.instance.play(source);
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await SoLoud.instance.init(
      sampleRate: 48000,
      channels: Channels.mono,
      lowLatency: true,
    );
    _initialized = true;
  }

  @override
  Future<void> stop() async {
    final handle = _handle;
    _handle = null;
    if (handle == null || !_initialized) return;
    if (!SoLoud.instance.getIsValidVoiceHandle(handle)) return;
    await SoLoud.instance.stop(handle);
  }

  @override
  Future<void> dispose() async {
    await stop();
    if (_initialized) {
      SoLoud.instance.deinit();
      _initialized = false;
    }
  }
}
