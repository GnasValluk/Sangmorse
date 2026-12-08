import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:morse_core/morse_core.dart';

import '../utils/app_log.dart';

/// Audio failure with a message that is safe to show to a learner.
final class MorseAudioException implements Exception {
  /// Creates an exception.
  const MorseAudioException(this.userMessage, {this.cause});

  /// Vietnamese message for the UI.
  final String userMessage;

  /// Original error for logs.
  final Object? cause;

  @override
  String toString() => userMessage;
}

/// Plays Morse messages for the app.
abstract interface class MorsePlayer {
  /// Renders and plays a bản điện from [text].
  ///
  /// [text] is the body only; the player wraps it with the `=` and `+` markers
  /// required by Vietnamese training conventions. [numeralStyle] selects full
  /// ITU digits or Vietnamese abbreviated digits. Use [playPattern] for a
  /// single character or prosign that should not be framed.
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
    double amplitude = 0.8,
    NumeralStyle numeralStyle = NumeralStyle.full,
    MorseAlphabet? alphabet,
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

  /// Selects the shortwave receiver character used for locally synthesized
  /// messages. Remote exam audio is never processed locally.
  void setRadioConfig(RadioConfig config);

  /// Stops any current playback.
  Future<void> stop();

  /// Releases engine resources.
  Future<void> dispose();
}

/// Plays Morse through SoLoud using PCM rendered by `audio_engine`.
final class SoLoudMorsePlayer implements MorsePlayer {
  SoundHandle? _handle;
  bool _initialized = false;
  RadioConfig _radio = const RadioConfig();

  @override
  void setRadioConfig(RadioConfig config) => _radio = config;

  @override
  Future<void> play({
    required String text,
    required double wpm,
    required double frequencyHz,
    double? farnsworthWpm,
    double amplitude = 0.8,
    NumeralStyle numeralStyle = NumeralStyle.full,
    MorseAlphabet? alphabet,
  }) {
    final dien = BanDien.fromInput(
      text,
      numeralStyle: numeralStyle,
      alphabet: alphabet,
    );
    if (!dien.hasContent) {
      throw const MorseAudioException(
        'Bản điện không có nội dung. Hãy nhập ký tự rồi phát lại.',
      );
    }
    return _playSchedule(
      scheduleText(
        dien.playable,
        TimingConfig(wpm: wpm, farnsworthWpm: farnsworthWpm),
        alphabet: dien.alphabet,
      ),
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
    // Fresh static on every transmission: a real receiver never repeats its
    // noise floor exactly, and the learner should not memorise the QRN.
    final radio = _radio.enabled
        ? _radio.copyWith(
            seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
          )
        : _radio;
    return _playAudio(
      synthesizeMorse(
        schedule,
        config: ToneConfig(frequencyHz: frequencyHz, amplitude: amplitude),
        radio: radio,
      ),
    );
  }

  Future<void> _playAudio(SynthesizedAudio audio) async {
    if (audio.samples.isEmpty) {
      throw const MorseAudioException(
        'Bản điện không có nội dung âm thanh. Hãy nhập ký tự rồi phát lại.',
      );
    }
    await _playWavBytes(
      encodeWav16(audio.samples, sampleRate: audio.sampleRate),
    );
  }

  Future<void> _playWavBytes(Uint8List wav) async {
    try {
      validateWav16(wav, label: 'sangmorse');
    } on FormatException catch (error) {
      logEvent('audio.invalid_wav', error);
      throw MorseAudioException(
        'Bản điện không có nội dung âm thanh. Hãy nhập ký tự rồi phát lại.',
        cause: error,
      );
    }

    await _ensureInitialized();
    await stop();

    final name = 'sangmorse_${DateTime.now().microsecondsSinceEpoch}.wav';
    try {
      final source = await SoLoud.instance.loadMem(
        name,
        wav,
        autoDispose: true,
      );
      _handle = SoLoud.instance.play(source);
      logEvent('audio.play', '${wav.length} bytes');
    } on SoLoudFileLoadFailedException catch (error) {
      logEvent('audio.load_failed', error);
      throw MorseAudioException(
        'Không đọc được tệp âm thanh. Hãy thử lại hoặc giảm tốc độ.',
        cause: error,
      );
    } on Object catch (error) {
      logEvent('audio.error', error);
      throw MorseAudioException(
        'Không phát được âm thanh. Hãy thử lại.',
        cause: error,
      );
    }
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
