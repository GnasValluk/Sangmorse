import 'dart:async';
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:morse_core/morse_core.dart';
import 'package:sangmorse_app/audio/audio_session_manager.dart';
import 'package:sangmorse_app/audio/managed_morse_player.dart';

import 'support/fakes.dart';

void main() {
  test('activates focus before playback and releases it after the message', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      unawaited(player.play(text: 'PARIS', wpm: 20, frequencyHz: 650));
      async.flushMicrotasks();

      expect(inner.played, ['PARIS']);
      expect(session.activations, 1);
      expect(session.deactivations, 0);

      // The bản điện is framed with '=' and '+' markers, so focus is held for
      // the framed duration plus the 200 ms tail.
      final framed = scheduleText(
        BanDien.fromInput('PARIS').playable,
        TimingConfig(wpm: 20),
      ).totalDuration;
      async.elapse(framed);
      expect(session.deactivations, 0);
      async.elapse(const Duration(milliseconds: 250));
      expect(session.deactivations, 1);
    });
  });

  test('forwards the numeral style to the inner player', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      unawaited(
        player.play(
          text: '123',
          wpm: 20,
          frequencyHz: 650,
          numeralStyle: NumeralStyle.abbreviated,
        ),
      );
      async.flushMicrotasks();

      expect(inner.playedStyles.single, NumeralStyle.abbreviated);
      async.elapse(const Duration(seconds: 10));
    });
  });

  test('dispose releases the inner player and the session', () async {
    final inner = FakeMorsePlayer();
    final session = FakeAudioSessionManager();
    final player = ManagedMorsePlayer(inner: inner, session: session);

    await player.dispose();

    expect(inner.disposed, isTrue);
    expect(session.disposed, isTrue);
  });

  test('stop releases focus immediately', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      unawaited(player.play(text: 'PARIS', wpm: 20, frequencyHz: 650));
      async.flushMicrotasks();
      unawaited(player.stop());
      async.flushMicrotasks();

      expect(inner.stopCount, 1);
      expect(session.deactivations, 1);

      // The pending end-of-message timer must not release a second time.
      async.elapse(const Duration(seconds: 5));
      expect(session.deactivations, 1);
    });
  });

  test('interruption stops the inner player and releases focus', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      unawaited(player.play(text: 'PARIS', wpm: 20, frequencyHz: 650));
      async.flushMicrotasks();
      session.emit(AudioInterruption.system);
      async.flushMicrotasks();

      expect(inner.stopCount, 1);
      expect(session.deactivations, 1);

      async.elapse(const Duration(seconds: 5));
      expect(session.deactivations, 1);
    });
  });

  test('a refused audio session does not block playback', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager()
        ..activateError = StateError('focus refused');
      final player = ManagedMorsePlayer(inner: inner, session: session);

      unawaited(
        player.playTone(
          frequencyHz: 650,
          amplitude: 0.3,
          duration: const Duration(milliseconds: 80),
        ),
      );
      async.flushMicrotasks();

      expect(inner.tones, hasLength(1));
      expect(session.deactivations, 0);
      // 80 ms tone + 200 ms tail.
      async.elapse(const Duration(milliseconds: 300));
      expect(session.deactivations, 1);
    });
  });

  test('the wakelock window follows the rendered pattern length', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      // S (...): 3 dots + 2 gaps at 20 WPM = 300 ms.
      unawaited(
        player.playPattern(
          pattern: '...',
          label: 'S',
          wpm: 20,
          frequencyHz: 650,
        ),
      );
      async.flushMicrotasks();
      expect(inner.patterns.single.label, 'S');

      async.elapse(const Duration(milliseconds: 450));
      expect(session.deactivations, 0);
      async.elapse(const Duration(milliseconds: 100));
      expect(session.deactivations, 1);
    });
  });

  test('playWav holds focus for the duration in the WAV header', () {
    fakeAsync((async) {
      final inner = FakeMorsePlayer();
      final session = FakeAudioSessionManager();
      final player = ManagedMorsePlayer(inner: inner, session: session);

      // 0.5 s of silence at 48 kHz.
      final wav = encodeWav16(Float32List(24000), sampleRate: 48000);
      unawaited(player.playWav(wav: wav));
      async.flushMicrotasks();
      expect(inner.wavs, hasLength(1));

      async.elapse(const Duration(milliseconds: 650));
      expect(session.deactivations, 0);
      async.elapse(const Duration(milliseconds: 100));
      expect(session.deactivations, 1);
    });
  });
}
