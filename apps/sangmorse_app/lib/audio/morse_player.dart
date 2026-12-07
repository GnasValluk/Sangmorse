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
    double amplitude = 0.8,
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
    double amplitude = 0.8,
  });

  /// Renders and plays a continuous sine tone for calibration.
  ///
  /// [amplitude] is in 0..1; callers should keep calibration tones short and
  /// quiet. Playback starts immediately and runs for [duration].
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  });

  /// Plays an already encoded 16-bit PCM WAV file.
  ///
  /// Used for exam audio streamed from the LAN server, which the client may
  /// not be able to synthesize because it does not hold the answer.
  Future<void> playWav({required Uint8List wav});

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
    double amplitude = 0.8,
  }) {
    return _playSchedule(
      scheduleText(text, TimingConfig(wpm: wpm, farnsworthWpm: farnsworthWpm)),
      frequencyHz: frequencyHz,
      amplitude: amplitude,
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
    return _playSchedule(
      schedule(
        encodePattern(pattern, character: label),
        TimingConfig(wpm: wpm, includeTrailingWordGap: false),
      ),
      frequencyHz: frequencyHz,
      amplitude: amplitude,
    );
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) {
    return _playAudio(
      synthesizeTone(
        duration,
        config: ToneConfig(frequencyHz: frequencyHz, amplitude: amplitude),
      ),
    );
  }

  @override
  Future<void> playWav({required Uint8List wav}) => _playWavBytes(wav);

  Future<void> _playSchedule(
    ScheduleResult schedule, {
    required double frequencyHz,
    double amplitude = 0.8,
  }) {
    return _playAudio(
      synthesizeMorse(
        schedule,
        config: ToneConfig(frequencyHz: frequencyHz, amplitude: amplitude),
      ),
    );
  }

  Future<void> _playAudio(SynthesizedAudio audio) async {
    await _playWavBytes(
      encodeWav16(audio.samples, sampleRate: audio.sampleRate),
    );
  }

  Future<void> _playWavBytes(Uint8List wav) async {
    await _ensureInitialized();
    await stop();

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
