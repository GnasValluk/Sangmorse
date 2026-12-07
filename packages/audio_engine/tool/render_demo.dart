import 'dart:io';

import 'package:audio_engine/audio_engine.dart';
import 'package:morse_core/morse_core.dart';

/// Renders demo WAV files under `artifacts/`.
///
/// Run from `packages/audio_engine`:
/// `dart run tool/render_demo.dart`
void main() {
  final output = Directory('../../artifacts')..createSync(recursive: true);

  _render(
    output,
    'paris_20wpm_650hz.wav',
    text: 'PARIS PARIS PARIS',
    timing: TimingConfig(wpm: 20),
  );
  _render(
    output,
    'farnsworth_25_10.wav',
    text: 'KMRSU APTLO WJIFV GHDBN',
    timing: TimingConfig(wpm: 25, farnsworthWpm: 10),
  );
  _render(
    output,
    'sos_18wpm_700hz.wav',
    text: 'SOS SOS',
    timing: TimingConfig(wpm: 18),
    tone: const ToneConfig(frequencyHz: 700),
  );
}

void _render(
  Directory output,
  String name, {
  required String text,
  required TimingConfig timing,
  ToneConfig tone = const ToneConfig(),
}) {
  final schedule = scheduleText(text, timing);
  final audio = synthesizeMorse(schedule, config: tone);
  final wav = encodeWav16(audio.samples, sampleRate: audio.sampleRate);
  final file = File('${output.path}${Platform.pathSeparator}$name')
    ..writeAsBytesSync(wav);

  final markWindow = _longestMarkWindow(schedule, audio.sampleRate);
  final frequency = _estimateFrequency(
    audio.samples.sublist(
      markWindow.start,
      markWindow.start + markWindow.length,
    ),
    audio.sampleRate,
  );
  stdout.writeln(
    '${file.path}\n'
    '  text: $text\n'
    '  duration: ${formatDuration(audio.duration)} '
    '(target ${formatDuration(schedule.totalDuration)})\n'
    '  samples: ${audio.samples.length} @ ${audio.sampleRate} Hz\n'
    '  peak: ${audio.peak.toStringAsFixed(3)}  '
    'rms: ${audio.rms.toStringAsFixed(3)}\n'
    '  measured tone: ${frequency.toStringAsFixed(1)} Hz '
    '(target ${tone.frequencyHz.toStringAsFixed(1)} Hz)\n'
    '  file size: ${wav.length} bytes',
  );
}

({int start, int length}) _longestMarkWindow(
  ScheduleResult schedule,
  int sampleRate,
) {
  var offset = 0;
  var bestStart = 0;
  var bestLength = 0;
  for (final segment in schedule.segments) {
    final count = (segment.duration.inMicroseconds * sampleRate / 1000000)
        .round();
    if (segment.on && count > bestLength) {
      bestStart = offset;
      bestLength = count;
    }
    offset += count;
  }
  return (start: bestStart, length: bestLength);
}

double _estimateFrequency(List<double> samples, int sampleRate) {
  final window = samples;
  var crossings = 0;
  for (var i = 1; i < window.length; i++) {
    if (window[i - 1] <= 0 && window[i] > 0) crossings++;
  }
  final seconds = window.length / sampleRate;
  return seconds == 0 ? 0 : crossings / seconds;
}
