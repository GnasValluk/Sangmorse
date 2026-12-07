import 'dart:async';
import 'dart:convert';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'exam_client.dart';

/// Receives teacher commands for one candidate over the exam WebSocket.
abstract interface class ExamCommandChannel {
  /// Commands in arrival order.
  Stream<ExamCommand> get commands;

  /// Opens the channel for [join]. Throws when the server cannot be reached.
  Future<void> connect(ExamJoin join);

  /// Closes the socket. The command stream stays open so a later reconnect can
  /// reuse the same instance.
  Future<void> close();
}

/// WebSocket implementation of [ExamCommandChannel].
///
/// The socket also acknowledges each command so the server audit chain records
/// that the device saw it. Parse or transport errors are ignored: an exam in
/// progress must not break because the command channel dropped.
final class WebSocketExamCommands implements ExamCommandChannel {
  /// Creates a channel.
  WebSocketExamCommands({this.timeout = const Duration(seconds: 10)});

  /// Connection timeout.
  final Duration timeout;

  final StreamController<ExamCommand> _controller =
      StreamController<ExamCommand>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _heartbeat;

  @override
  Stream<ExamCommand> get commands => _controller.stream;

  @override
  Future<void> connect(ExamJoin join) async {
    await close();
    final base = join.baseUri;
    final uri = base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '/ws',
      queryParameters: {'token': join.token},
    );
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;
    try {
      await channel.ready.timeout(timeout);
    } on Object {
      await close();
      rethrow;
    }
    _subscription = channel.stream.listen(
      _onMessage,
      onDone: _stopHeartbeat,
      onError: (Object _) => _stopHeartbeat(),
    );
    _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
      _send({'type': 'heartbeat'});
    });
  }

  void _onMessage(Object? raw) {
    final Map<String, Object?> json;
    try {
      final text = raw is String ? raw : utf8.decode(raw as List<int>);
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, Object?>) return;
      json = decoded;
    } on Object {
      return;
    }
    final type = json['type'];
    if (type is! String || !type.startsWith('exam.')) return;
    final ExamCommand command;
    try {
      command = ExamCommand.fromJson(json);
    } on FormatException {
      return;
    }
    _send({'type': 'command.ack', 'commandId': command.id});
    if (!_controller.isClosed) _controller.add(command);
  }

  void _send(Map<String, Object?> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } on Object {
      // The peer may have gone away; the exam continues offline.
    }
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  @override
  Future<void> close() async {
    _stopHeartbeat();
    await _subscription?.cancel();
    _subscription = null;
    final channel = _channel;
    _channel = null;
    if (channel == null) return;
    try {
      await channel.sink.close();
    } on Object {
      // Already closed.
    }
  }
}
