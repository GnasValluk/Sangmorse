import 'package:flutter/services.dart';

/// Locks the device into the exam UI while a candidate is working.
abstract interface class KioskMode {
  /// Enables secure mode: no screenshots, immersive system UI and keep-awake.
  Future<void> enable();

  /// Restores the normal app chrome.
  Future<void> disable();
}

/// Platform implementation.
///
/// Android handles `FLAG_SECURE` and `FLAG_KEEP_SCREEN_ON` natively through
/// `sangmorse/kiosk`. Other platforms simply get immersive full screen; the
/// missing method channel is treated as a graceful no-op.
final class PlatformKioskMode implements KioskMode {
  /// Creates a kiosk controller.
  PlatformKioskMode({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('sangmorse/kiosk');

  final MethodChannel _channel;
  bool _enabled = false;

  @override
  Future<void> enable() async {
    if (_enabled) return;
    _enabled = true;
    try {
      await _channel.invokeMethod<void>('enable');
    } on MissingPluginException {
      // Windows and other desktop targets do not implement FLAG_SECURE.
    } on PlatformException {
      // Never block the exam because the OS refused a cosmetic lock.
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } on Object {
      // System chrome is best-effort.
    }
  }

  @override
  Future<void> disable() async {
    if (!_enabled) return;
    _enabled = false;
    try {
      await _channel.invokeMethod<void>('disable');
    } on MissingPluginException {
      // No-op on desktop.
    } on PlatformException {
      // No-op.
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } on Object {
      // No-op.
    }
  }
}

/// Kiosk double used by tests.
final class FakeKioskMode implements KioskMode {
  /// Number of enable calls.
  int enables = 0;

  /// Number of disable calls.
  int disables = 0;

  /// Whether the fake is currently enabled.
  bool enabled = false;

  @override
  Future<void> enable() async {
    enables++;
    enabled = true;
  }

  @override
  Future<void> disable() async {
    disables++;
    enabled = false;
  }
}
