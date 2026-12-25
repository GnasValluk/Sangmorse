import 'package:audio_engine/audio_engine.dart';
import 'package:flutter/foundation.dart';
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

/// Where a live replacement takes over from the voice that is playing.
///
/// A speed or tone change must not restart the character that is already
/// sounding. The player asks for a handover after it has rendered the
/// replacement, so the answer is based on the real playback position.
final class LiveHandover {
  /// Creates a handover plan.
  const LiveHandover({
    required this.startCharacter,
    required this.delay,
    this.offset = Duration.zero,
  });

  /// Global (framed text) index of the first character to play.
  final int startCharacter;

  /// How long the current voice should keep sounding before the swap.
  final Duration delay;

  /// Position inside the prepared audio where playback starts.
  ///
  /// This skips characters that finished keying while the replacement was
  /// still rendering, so they are never heard twice.
  final Duration offset;
}

/// Plays Morse messages for the app.
abstract interface class MorsePlayer {
  /// Renders and plays a bản điện from [text].
  ///
  /// [text] is normally the body only; the player wraps it with the `=` and `+`
  /// markers required by Vietnamese training conventions. Set [preserveFraming]
  /// when [text] already contains the markers the learner chose to keep.
  /// [numeralStyle] selects full ITU digits or Vietnamese abbreviated digits.
  /// Use [playPattern] for a single character or prosign that should not be
  /// framed.
  ///
  /// [slowSignals] lists characters whose keying is stretched by
  /// [slowSignalPercent] percent (`0`–`80`). Only the character itself is
  /// slowed; gaps between characters keep the selected speed.
  ///
  /// Set [transition] when replacing audio that is already playing, such as a
  /// live speed or tone change. The new message renders while the old voice
  /// keeps sounding, then [liveHandover] is asked where to swap. The
  /// replacement starts at the next character gap, never by replaying the
  /// character already being keyed. [startCharacter] is the global index of the
  /// first character in [text].
  ///
  /// Returns the global character index the voice started at, or `null` when a
  /// live replacement was superseded or had no characters left to play.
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
///
/// Rendering is CPU heavy (especially with the shortwave receiver simulation),
/// so it runs on a worker isolate. A generation counter discards any render
/// that was superseded by a newer tap while it was still running; this keeps
/// rapid tapping responsive instead of queueing minutes of stale audio.
final class SoLoudMorsePlayer implements MorsePlayer {
  SoundHandle? _handle;
  bool _initialized = false;
  Future<void>? _initializing;
  RadioConfig _radio = const RadioConfig();
  int _generation = 0;

  @override
  void setRadioConfig(RadioConfig config) => _radio = config;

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
    if (!dien.hasContent) {
      throw const MorseAudioException(
        'Bản điện không có nội dung. Hãy nhập ký tự rồi phát lại.',
      );
    }
    return _playRequest(
      {
        'kind': 'text',
        'text': text,
        'numeralStyle': numeralStyle.name,
        'codes': dien.alphabet.codes,
        'alphabetName': dien.alphabet.name,
        'preserveFraming': preserveFraming,
        'slowSignals': slowSignals.toList(),
        'slowSignalPercent': slowSignalPercent,
        'wpm': wpm,
        'farnsworthWpm': farnsworthWpm,
        'frequencyHz': frequencyHz,
        'amplitude': amplitude,
        'radio': _radioRequest(),
      },
      transition: transition,
      startCharacter: startCharacter,
      liveHandover: liveHandover,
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
    return _playRequest({
      'kind': 'pattern',
      'pattern': pattern,
      'label': label,
      'wpm': wpm,
      'frequencyHz': frequencyHz,
      'amplitude': amplitude,
      'radio': _radioRequest(),
    });
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) {
    return _playRequest({
      'kind': 'tone',
      'durationMicros': duration.inMicroseconds,
      'frequencyHz': frequencyHz,
      'amplitude': amplitude,
    });
  }

  @override
  Future<void> playWav({required Uint8List wav}) async {
    final generation = ++_generation;
    await _stopVoice();
    await _playWavBytes(wav, generation);
  }

  Map<String, Object?> _radioRequest() {
    // Fresh static on every transmission: a real receiver never repeats its
    // noise floor exactly, and the learner should not memorise the QRN.
    final radio = _radio.enabled
        ? _radio.copyWith(
            seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff,
          )
        : _radio;
    return {
      'enabled': radio.enabled,
      'noise': radio.noise,
      'fading': radio.fading,
      'crackle': radio.crackle,
      'bandwidthHz': radio.bandwidthHz,
      'drive': radio.drive,
      'hum': radio.hum,
      'seed': radio.seed,
    };
  }

  Future<int?> _playRequest(
    Map<String, Object?> request, {
    bool transition = false,
    int startCharacter = 0,
    LiveHandover? Function()? liveHandover,
  }) async {
    final generation = ++_generation;
    // Stop the previous voice immediately so a new tap never plays on top of
    // the old transmission. A live speed/tone change keeps it sounding while
    // the replacement renders, so the swap is seamless instead of leaving a
    // silent gap.
    if (!transition) {
      await _stopVoice();
    }

    final Uint8List wav;
    try {
      wav = await _renderWav(request);
    } on MorseAudioException {
      rethrow;
    } on Object catch (error) {
      logEvent('audio.render_failed', error);
      throw MorseAudioException(
        'Không phát được âm thanh. Hãy thử lại.',
        cause: error,
      );
    }
    if (generation != _generation) return null;
    return _playWavBytes(
      wav,
      generation,
      startCharacter: startCharacter,
      liveHandover: transition ? liveHandover : null,
    );
  }

  /// Renders [request] on a worker isolate. `compute` falls back to the
  /// current thread on platforms without isolates (web).
  Future<Uint8List> _renderWav(Map<String, Object?> request) {
    return compute(_renderWavSync, request);
  }

  Future<int?> _playWavBytes(
    Uint8List wav,
    int generation, {
    int startCharacter = 0,
    LiveHandover? Function()? liveHandover,
  }) async {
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
    if (generation != _generation) return null;

    final name = 'sangmorse_${DateTime.now().microsecondsSinceEpoch}.wav';
    try {
      // Load while the previous voice is still sounding so a live speed or
      // tone change only pauses for the native stop/play hand-off.
      final source = await SoLoud.instance.loadMem(
        name,
        wav,
        autoDispose: true,
      );
      if (generation != _generation) {
        // A newer tap superseded this render before it started. The source
        // never played, so autoDispose will not release it; do it here.
        await _disposeQuietly(source);
        return null;
      }

      var startedAt = startCharacter;
      LiveHandover? handover;
      final Stopwatch? waitingSince;
      if (liveHandover != null) {
        // Ask only now, after rendering and loading, so the answer reflects
        // the real playback position. Rendering may have taken long enough to
        // pass one or more character boundaries.
        handover = liveHandover();
        if (handover == null) {
          // Playback reached the final character; let the current voice finish.
          await _disposeQuietly(source);
          return null;
        }
        startedAt = handover.startCharacter;
        waitingSince = Stopwatch()..start();
      } else {
        waitingSince = null;
      }

      // Prepare the replacement paused and seek past characters that finished
      // while it rendered. The old voice keeps sounding until the gap, then the
      // new one only has to be unmuted. Nothing is replayed.
      final handle = SoLoud.instance.play(source, paused: true);
      _applyVolume(handle);
      if (handover != null && handover.offset > Duration.zero) {
        try {
          SoLoud.instance.seek(handle, handover.offset);
        } on Object catch (error) {
          // Seeking an exotic source is best effort; playing from its start is
          // still better than dropping the live change.
          logEvent('audio.seek_failed', error);
        }
      }
      if (generation != _generation) {
        await _stopHandle(handle);
        await _disposeQuietly(source);
        return null;
      }
      if (handover != null) {
        final remaining =
            handover.delay - (waitingSince?.elapsed ?? Duration.zero);
        if (remaining > Duration.zero) {
          await Future<void>.delayed(remaining);
          if (generation != _generation) {
            await _stopHandle(handle);
            await _disposeQuietly(source);
            return null;
          }
        }
      }
      await _stopVoice();
      if (generation != _generation) {
        await _stopHandle(handle);
        await _disposeQuietly(source);
        return null;
      }
      _handle = handle;
      SoLoud.instance.setPause(handle, false);
      logEvent('audio.play', '${wav.length} bytes');
      return startedAt;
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

  Future<void> _disposeQuietly(AudioSource source) async {
    try {
      await SoLoud.instance.disposeSource(source);
    } on Object {
      // The engine may already be shutting down; nothing else to do.
    }
  }

  /// Keeps every voice at the same unity level.
  ///
  /// A previous interruption or system duck can leave SoLoud's global volume
  /// lower than expected; resetting both the global and per-handle level keeps
  /// calibrations and messages at a stable volume across plays.
  void _applyVolume(SoundHandle handle) {
    try {
      SoLoud.instance.setGlobalVolume(1);
      SoLoud.instance.setVolume(handle, 1);
    } on Object catch (error) {
      logEvent('audio.volume_failed', error);
    }
  }

  Future<void> _ensureInitialized() async {
    if (_initialized && SoLoud.instance.isInitialized) return;
    final pending = _initializing;
    if (pending != null) {
      await pending;
      return;
    }
    final future = _initialize();
    _initializing = future;
    try {
      await future;
    } finally {
      if (identical(_initializing, future)) _initializing = null;
    }
  }

  Future<void> _initialize() async {
    if (!SoLoud.instance.isInitialized) {
      await SoLoud.instance.init(
        sampleRate: 48000,
        channels: Channels.mono,
        lowLatency: true,
      );
    }
    _initialized = true;
    try {
      SoLoud.instance.setGlobalVolume(1);
    } on Object catch (error) {
      logEvent('audio.volume_failed', error);
    }
  }

  Future<void> _stopVoice() async {
    final handle = _handle;
    _handle = null;
    if (handle == null) return;
    await _stopHandle(handle);
  }

  Future<void> _stopHandle(SoundHandle handle) async {
    if (!_initialized || !SoLoud.instance.getIsValidVoiceHandle(handle)) {
      return;
    }
    await SoLoud.instance.stop(handle);
  }

  @override
  Future<void> stop() async {
    ++_generation;
    await _stopVoice();
  }

  @override
  Future<void> dispose() async {
    ++_generation;
    await _stopVoice();
    if (_initialized) {
      _initialized = false;
      try {
        SoLoud.instance.deinit();
      } on Object {
        // The engine may already be shutting down.
      }
    }
  }
}

/// Worker-isolate entry point for PCM rendering.
///
/// The request only contains primitive values and maps so it can be copied
/// between isolates without sharing mutable state with the UI.
Uint8List _renderWavSync(Map<String, Object?> request) {
  final frequencyHz = (request['frequencyHz'] as num).toDouble();
  final amplitude = (request['amplitude'] as num?)?.toDouble() ?? 0.8;
  final config = ToneConfig(frequencyHz: frequencyHz, amplitude: amplitude);
  final kind = request['kind'] as String;

  if (kind == 'tone') {
    final duration = Duration(
      microseconds: (request['durationMicros'] as num).toInt(),
    );
    final audio = synthesizeTone(duration, config: config);
    if (audio.samples.isEmpty) {
      throw const FormatException('empty tone');
    }
    return encodeWav16(audio.samples, sampleRate: audio.sampleRate);
  }

  final ScheduleResult scheduleResult;
  if (kind == 'pattern') {
    scheduleResult = schedule(
      encodePattern(
        request['pattern'] as String,
        character: (request['label'] as String?) ?? '?',
      ),
      TimingConfig(
        wpm: (request['wpm'] as num).toDouble(),
        includeTrailingWordGap: false,
      ),
    );
  } else {
    final codes = (request['codes'] as Map?)?.cast<String, String>();
    final alphabet = codes == null
        ? null
        : MorseAlphabet(
            codes,
            name: (request['alphabetName'] as String?) ?? 'custom',
          );
    final dien = BanDien.fromInput(
      request['text'] as String,
      numeralStyle: NumeralStyle.fromName(request['numeralStyle'] as String?),
      alphabet: alphabet,
      preserveFraming: request['preserveFraming'] as bool? ?? false,
    );
    scheduleResult = scheduleText(
      dien.playable,
      TimingConfig(
        wpm: (request['wpm'] as num).toDouble(),
        farnsworthWpm: (request['farnsworthWpm'] as num?)?.toDouble(),
        slowSignals: {
          for (final symbol in (request['slowSignals'] as List?) ?? const [])
            symbol.toString(),
        },
        slowSignalPercent:
            (request['slowSignalPercent'] as num?)?.toDouble() ?? 0,
      ),
      alphabet: dien.alphabet,
    );
  }

  final rawRadio = request['radio'] as Map?;
  final radio = rawRadio == null
      ? const RadioConfig()
      : RadioConfig(
          enabled: rawRadio['enabled'] as bool? ?? false,
          noise: (rawRadio['noise'] as num?)?.toDouble() ?? 0.35,
          fading: (rawRadio['fading'] as num?)?.toDouble() ?? 0.28,
          crackle: (rawRadio['crackle'] as num?)?.toDouble() ?? 0.22,
          bandwidthHz: (rawRadio['bandwidthHz'] as num?)?.toDouble() ?? 2600,
          drive: (rawRadio['drive'] as num?)?.toDouble() ?? 0.18,
          hum: (rawRadio['hum'] as num?)?.toDouble() ?? 0.015,
          seed: (rawRadio['seed'] as num?)?.toInt() ?? 20260408,
        );

  final audio = synthesizeMorse(scheduleResult, config: config, radio: radio);
  if (audio.samples.isEmpty) {
    throw const FormatException('empty message');
  }
  return encodeWav16(audio.samples, sampleRate: audio.sampleRate);
}
