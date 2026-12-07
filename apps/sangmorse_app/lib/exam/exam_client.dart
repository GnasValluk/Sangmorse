import 'dart:convert';
import 'dart:typed_data';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:http/http.dart' as http;

/// Error returned by the LAN exam server or by the connection itself.
final class ExamClientException implements Exception {
  /// Creates an exception.
  const ExamClientException(this.message, {this.statusCode});

  /// Human readable message.
  final String message;

  /// HTTP status when the server answered, otherwise `null`.
  final int? statusCode;

  @override
  String toString() => statusCode == null
      ? 'ExamClientException: $message'
      : 'ExamClientException($statusCode): $message';
}

/// A successful join, including the candidate token and exam settings.
final class ExamJoin {
  /// Creates a join result.
  const ExamJoin({
    required this.joinCode,
    required this.baseUri,
    required this.candidateId,
    required this.candidateNo,
    required this.candidateName,
    required this.token,
    required this.exam,
    required this.audioUrl,
    required this.startedAt,
    required this.endsAt,
  });

  /// Join code used to reach the exam.
  final String joinCode;

  /// Server base URI used for later requests.
  final Uri baseUri;

  /// Opaque candidate identifier.
  final String candidateId;

  /// Candidate number as entered on the day.
  final String candidateNo;

  /// Candidate name, possibly empty.
  final String candidateName;

  /// Bearer token for audio and submission.
  final String token;

  /// Exam settings shared by the server.
  final ExamSpec exam;

  /// Relative audio URL, resolved against [baseUri].
  final String audioUrl;

  /// Server start time.
  final DateTime startedAt;

  /// Server deadline.
  final DateTime endsAt;

  /// Absolute URI of the candidate's audio.
  Uri get audioUri => baseUri.resolve(audioUrl);
}

/// A signed submission returned by the server.
final class ExamSubmission {
  /// Creates a submission.
  const ExamSubmission({
    required this.result,
    required this.signature,
    required this.publicKey,
  });

  /// Scored result with per-category error counts.
  final ExamResult result;

  /// Base64 Ed25519 signature over the result.
  final String signature;

  /// Base64 public key used for [signature].
  final String publicKey;
}

/// Small HTTP gateway for the Sangmorse LAN exam server.
///
/// The server never sends the answer text: the client joins, downloads the
/// rendered WAV, then submits only what the candidate typed.
abstract interface class ExamGateway {
  /// Joins an exam by [joinCode].
  Future<ExamJoin> join({
    required Uri baseUri,
    required String joinCode,
    required String candidateNo,
    String name = '',
  });

  /// Downloads the candidate's audio.
  Future<Uint8List> fetchAudio(ExamJoin join);

  /// Submits [input] for scoring and signing.
  Future<ExamSubmission> submit({
    required ExamJoin join,
    required String input,
  });
}

/// Client-side anti-cheat events sent to the server audit log.
abstract interface class ExamEventReporter {
  /// Reports [type] with optional [detail]. Implementations must never throw
  /// for a lost connection: an exam in progress has to keep working offline.
  Future<void> reportEvent({
    required ExamJoin join,
    required String type,
    Map<String, Object?> detail = const {},
  });
}

/// HTTP implementation of [ExamGateway].
final class ExamClient implements ExamGateway, ExamEventReporter {
  /// Creates a client.
  ///
  /// Pass [httpClient] in tests to use a mock; [timeout] bounds every request.
  ExamClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 15),
  }) : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// Per-request timeout.
  final Duration timeout;

  @override
  Future<ExamJoin> join({
    required Uri baseUri,
    required String joinCode,
    required String candidateNo,
    String name = '',
  }) async {
    final code = joinCode.trim().toUpperCase();
    final uri = baseUri.resolve('/api/exams/$code/join');
    final response = await _post(uri, {
      'candidateNo': candidateNo,
      'name': name,
    });
    return ExamJoin(
      joinCode: code,
      baseUri: baseUri,
      candidateId: _string(response, 'candidateId'),
      candidateNo: _string(response, 'candidateNo'),
      candidateName: _string(response, 'candidateName'),
      token: _string(response, 'token'),
      exam: ExamSpec.fromJson(_map(response, 'exam')),
      audioUrl: _string(response, 'audioUrl'),
      startedAt: DateTime.parse(_string(response, 'startedAt')),
      endsAt: DateTime.parse(_string(response, 'endsAt')),
    );
  }

  @override
  Future<Uint8List> fetchAudio(ExamJoin join) async {
    final response = await _http
        .get(join.audioUri, headers: {'authorization': 'Bearer ${join.token}'})
        .timeout(timeout);
    if (response.statusCode != 200) {
      throw ExamClientException(
        'Không tải được audio (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return response.bodyBytes;
  }

  @override
  Future<ExamSubmission> submit({
    required ExamJoin join,
    required String input,
  }) async {
    final uri = join.baseUri.resolve('/api/exams/${join.joinCode}/submit');
    final response = await _post(uri, {'input': input}, token: join.token);
    final signature = _string(response, 'signature');
    final publicKey = _string(response, 'publicKey');
    return ExamSubmission(
      result: ExamResult.fromJson(response),
      signature: signature,
      publicKey: publicKey,
    );
  }

  @override
  Future<void> reportEvent({
    required ExamJoin join,
    required String type,
    Map<String, Object?> detail = const {},
  }) async {
    final uri = join.baseUri.resolve('/api/exams/${join.joinCode}/events');
    try {
      await _post(uri, {
        'type': type,
        'at': DateTime.now().toUtc().toIso8601String(),
        'detail': detail,
      }, token: join.token);
    } on Object {
      // Audit is best-effort; the candidate must be able to submit later.
    }
  }

  Future<Map<String, Object?>> _post(
    Uri uri,
    Map<String, Object?> body, {
    String? token,
  }) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            uri,
            headers: {
              'content-type': 'application/json',
              if (token != null) 'authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on Object catch (error) {
      throw ExamClientException('Không kết nối được máy chủ: $error');
    }

    final decoded = _decode(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = decoded['message'] ?? decoded['error'] ?? 'Lỗi máy chủ';
      throw ExamClientException('$message', statusCode: response.statusCode);
    }
    return decoded;
  }

  static Map<String, Object?> _decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    if (text.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, Object?>) return decoded;
    } on FormatException {
      // Fall through to the friendly error below.
    }
    throw const ExamClientException('Máy chủ trả về dữ liệu không hợp lệ.');
  }
}

Map<String, Object?> _map(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! Map<String, Object?>) {
    throw ExamClientException('Thiếu trường "$key" trong phản hồi.');
  }
  return value;
}

String _string(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw ExamClientException('Thiếu trường "$key" trong phản hồi.');
  }
  return value;
}
