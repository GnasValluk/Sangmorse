/// 16-bit PCM WAV encoding (RIFF/WAVE, little endian).
library;

import 'dart:typed_data';

/// Encodes mono Float32 [samples] as a 16-bit PCM WAV file.
Uint8List encodeWav16(Float32List samples, {int sampleRate = 48000}) {
  if (sampleRate <= 0) {
    throw ArgumentError.value(sampleRate, 'sampleRate', 'must be > 0');
  }

  const channels = 1;
  const bitsPerSample = 16;
  final bytesPerSample = bitsPerSample ~/ 8;
  final blockAlign = channels * bytesPerSample;
  final dataSize = samples.length * bytesPerSample;
  final byteRate = sampleRate * blockAlign;
  final fileSize = 44 + dataSize;

  final bytes = ByteData(fileSize);
  var offset = 0;

  void writeAscii(String value) {
    for (final codeUnit in value.codeUnits) {
      bytes.setUint8(offset++, codeUnit);
    }
  }

  void writeUint32(int value) {
    bytes.setUint32(offset, value, Endian.little);
    offset += 4;
  }

  void writeUint16(int value) {
    bytes.setUint16(offset, value, Endian.little);
    offset += 2;
  }

  writeAscii('RIFF');
  writeUint32(fileSize - 8);
  writeAscii('WAVE');
  writeAscii('fmt ');
  writeUint32(16);
  writeUint16(1); // PCM
  writeUint16(channels);
  writeUint32(sampleRate);
  writeUint32(byteRate);
  writeUint16(blockAlign);
  writeUint16(bitsPerSample);
  writeAscii('data');
  writeUint32(dataSize);

  for (final sample in samples) {
    final clamped = sample.clamp(-1.0, 1.0);
    final value = (clamped * 32767).round();
    bytes.setInt16(offset, value, Endian.little);
    offset += 2;
  }

  return bytes.buffer.asUint8List();
}

/// Decodes a mono 16-bit PCM WAV file back to Float32 samples.
///
/// Intended for tests and diagnostics, not for arbitrary third-party files.
Float32List decodeWav16(Uint8List wav) {
  if (wav.length < 12) {
    throw const FormatException('File too short for RIFF/WAVE');
  }
  final bytes = ByteData.sublistView(wav);
  if (String.fromCharCodes(wav.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(wav.sublist(8, 12)) != 'WAVE') {
    throw const FormatException('Not a RIFF/WAVE file');
  }

  var offset = 12;
  int? channels;
  int? sampleRate;
  int? bitsPerSample;
  int? dataOffset;
  int? dataSize;

  while (offset + 8 <= wav.length) {
    final id = String.fromCharCodes(wav.sublist(offset, offset + 4));
    final size = bytes.getUint32(offset + 4, Endian.little);
    offset += 8;
    if (id == 'fmt ') {
      final format = bytes.getUint16(offset, Endian.little);
      if (format != 1) throw const FormatException('Only PCM is supported');
      channels = bytes.getUint16(offset + 2, Endian.little);
      sampleRate = bytes.getUint32(offset + 4, Endian.little);
      bitsPerSample = bytes.getUint16(offset + 14, Endian.little);
    } else if (id == 'data') {
      dataOffset = offset;
      dataSize = size;
      break;
    }
    offset += size + (size.isOdd ? 1 : 0);
  }

  if (channels != 1 || bitsPerSample != 16) {
    throw const FormatException('Only mono 16-bit PCM is supported');
  }
  if (dataOffset == null || dataSize == null || sampleRate == null) {
    throw const FormatException('Missing fmt/data chunk');
  }

  final sampleCount = dataSize ~/ 2;
  final samples = Float32List(sampleCount);
  for (var i = 0; i < sampleCount; i++) {
    samples[i] = bytes.getInt16(dataOffset + i * 2, Endian.little) / 32767;
  }
  return samples;
}

/// Playback duration of a PCM WAV file, computed from its `data` chunk.
///
/// Used to hold audio focus and a wakelock for exactly as long as a remote
/// exam audio file will play. Throws [FormatException] for malformed files.
Duration wavDuration(Uint8List wav) {
  if (wav.length < 12) {
    throw const FormatException('File too short for RIFF/WAVE');
  }
  final bytes = ByteData.sublistView(wav);
  if (String.fromCharCodes(wav.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(wav.sublist(8, 12)) != 'WAVE') {
    throw const FormatException('Not a RIFF/WAVE file');
  }

  var offset = 12;
  int? byteRate;
  int? dataSize;

  while (offset + 8 <= wav.length) {
    final id = String.fromCharCodes(wav.sublist(offset, offset + 4));
    final size = bytes.getUint32(offset + 4, Endian.little);
    offset += 8;
    if (id == 'fmt ') {
      byteRate = bytes.getUint32(offset + 8, Endian.little);
    } else if (id == 'data') {
      dataSize = size;
      break;
    }
    offset += size + (size.isOdd ? 1 : 0);
  }

  if (byteRate == null || byteRate <= 0 || dataSize == null) {
    throw const FormatException('Missing fmt/data chunk');
  }
  return Duration(
    microseconds: (dataSize * Duration.microsecondsPerSecond / byteRate)
        .round(),
  );
}
