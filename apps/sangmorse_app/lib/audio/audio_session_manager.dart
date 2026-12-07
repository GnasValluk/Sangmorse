import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Why Morse playback had to stop.
enum AudioInterruption {
  /// Headphones were unplugged; continuing would blast the speaker.
  noisy,

  /// Another app took audio focus, for example a phone call.
  system,
}

/// Keeps the OS audio session and the screen wakelock in sync with playback.
///
/// Abstracted so widget tests can run without native plugins.
abstract interface class AudioSessionManager {
  /// Configures and activates the audio session, and keeps the screen awake.
  Future<void> activate();

  /// Releases audio focus and lets the screen sleep again.
  Future<void> deactivate();

  /// Emits whenever playback must stop immediately.
  Stream<AudioInterruption> get interruptions;

  /// Releases platform resources.
  Future<void> dispose();
}

/// Real implementation backed by `audio_session` and `wakelock_plus`.
///
/// The session is configured once as `music`: Morse tones are media, not
/// speech, so the system should not duck or route them like a voice call.
/// `audio_session` has no Windows implementation, so a missing plugin is
/// tolerated and only the wakelock is applied there.
final class PlatformAudioSessionManager implements AudioSessionManager {
  final StreamController<AudioInterruption> _interruptions =
      StreamController<AudioInterruption>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];

  AudioSession? _session;
  bool _sessionUnavailable = false;
  bool _active = false;
  bool _wakelock = false;

  @override
  Stream<AudioInterruption> get interruptions => _interruptions.stream;

  Future<AudioSession?> _ensureSession() async {
    final existing = _session;
    if (existing != null) return existing;
    if (_sessionUnavailable) return null;

    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());

      _subscriptions.add(
        session.interruptionEventStream.listen((event) {
          if (!event.begin) return;
          _interruptions.add(AudioInterruption.system);
          unawaited(deactivate());
        }),
      );
      _subscriptions.add(
        session.becomingNoisyEventStream.listen((_) {
          _interruptions.add(AudioInterruption.noisy);
          unawaited(deactivate());
        }),
      );

      _session = session;
      return session;
    } on Object {
      // Desktop builds have no audio_session implementation; playing Morse
      // without session management is still better than refusing to play.
      _sessionUnavailable = true;
      return null;
    }
  }

  @override
  Future<void> activate() async {
    if (!_wakelock) {
      try {
        await WakelockPlus.enable();
        _wakelock = true;
      } on Object {
        // The screen sleeping is annoying but never fatal for audio.
      }
    }

    final session = await _ensureSession();
    if (session == null || _active) return;

    try {
      await session.setActive(true);
      _active = true;
    } on Object {
      // Focus may be refused during a call; the player keeps going.
    }
  }

  @override
  Future<void> deactivate() async {
    final session = _session;
    if (session != null && _active) {
      _active = false;
      try {
        await session.setActive(false);
      } on Object {
        // Losing focus is already the desired outcome.
      }
    }

    if (_wakelock) {
      _wakelock = false;
      try {
        await WakelockPlus.disable();
      } on Object {
        // Ignore platform failures while releasing.
      }
    }
  }

  @override
  Future<void> dispose() async {
    await deactivate();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _interruptions.close();
  }
}
