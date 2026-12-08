import 'package:flutter/foundation.dart';

/// Lightweight structured logging for audio and exam diagnostics.
///
/// Logs are only emitted in debug builds; release users never see technical
/// details, but developers can follow the audio pipeline from the console.
void logEvent(String event, [Object? data]) {
  if (!kDebugMode) return;
  if (data == null) {
    debugPrint('[sangmorse] $event');
  } else {
    debugPrint('[sangmorse] $event: $data');
  }
}
