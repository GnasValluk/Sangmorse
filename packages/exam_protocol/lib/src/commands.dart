/// Teacher commands sent to candidates over the exam WebSocket.
library;

/// One command issued by the teacher during a LAN exam.
///
/// Commands are transport-agnostic: the server broadcasts the JSON form on the
/// candidate WebSocket and the app applies it to its local timer and UI. The
/// message text never carries answer material.
final class ExamCommand {
  /// Creates a command.
  const ExamCommand({
    required this.id,
    required this.type,
    required this.issuedAt,
    this.message = '',
    this.minutes = 0,
    this.endsAt,
  });

  /// Starts (or announces the start of) the exam.
  static const String start = 'exam.start';

  /// Pauses the candidate clock and playback.
  static const String pause = 'exam.pause';

  /// Resumes after [pause].
  static const String resume = 'exam.resume';

  /// Extends the deadline by [minutes].
  static const String extend = 'exam.extend';

  /// Shows a teacher announcement in [message].
  static const String announce = 'exam.announce';

  /// Ends the exam; the client submits what it has.
  static const String finish = 'exam.finish';

  /// Every command type understood by this protocol version.
  static const Set<String> types = {
    start,
    pause,
    resume,
    extend,
    announce,
    finish,
  };

  /// Opaque command identifier, used for acknowledgements.
  final String id;

  /// One of [types].
  final String type;

  /// Server time when the command was issued.
  final DateTime issuedAt;

  /// Announcement text for [announce], otherwise empty.
  final String message;

  /// Deadline extension for [extend], otherwise 0.
  final int minutes;

  /// Server deadline after applying this command, when known.
  final DateTime? endsAt;

  /// Whether [type] is part of this protocol version.
  bool get isKnown => types.contains(type);

  /// Wire representation.
  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'issuedAt': issuedAt.toUtc().toIso8601String(),
    if (message.isNotEmpty) 'message': message,
    if (minutes != 0) 'minutes': minutes,
    if (endsAt != null) 'endsAt': endsAt!.toUtc().toIso8601String(),
  };

  /// Parses a command received from the server.
  ///
  /// Throws [FormatException] for malformed or unknown commands so a client
  /// can ignore stray messages without crashing.
  factory ExamCommand.fromJson(Map<String, Object?> json) {
    final id = json['id'];
    final type = json['type'];
    final issuedAt = json['issuedAt'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('command id must be a non-empty string');
    }
    if (type is! String || !types.contains(type)) {
      throw FormatException('unknown command type: $type');
    }
    if (issuedAt is! String) {
      throw const FormatException('issuedAt must be an ISO-8601 string');
    }
    final message = json['message'];
    final minutes = json['minutes'];
    final endsAt = json['endsAt'];
    if (message != null && message is! String) {
      throw const FormatException('message must be a string');
    }
    if (minutes != null && minutes is! int) {
      throw const FormatException('minutes must be an integer');
    }
    if (endsAt != null && endsAt is! String) {
      throw const FormatException('endsAt must be an ISO-8601 string');
    }
    return ExamCommand(
      id: id,
      type: type,
      issuedAt: DateTime.parse(issuedAt),
      message: message is String ? message : '',
      minutes: minutes is int ? minutes : 0,
      endsAt: endsAt is String ? DateTime.parse(endsAt) : null,
    );
  }
}
