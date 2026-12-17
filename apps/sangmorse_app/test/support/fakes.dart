import 'dart:async';
import 'dart:typed_data';

import 'package:audio_engine/audio_engine.dart';
import 'package:sangmorse_app/audio/audio_session_manager.dart';
import 'package:sangmorse_app/audio/morse_player.dart';
import 'package:sangmorse_app/exam/exam_client.dart';
import 'package:sangmorse_app/exam/exam_command_channel.dart';
import 'package:sangmorse_app/exam/teacher_client.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';

/// In-memory [MorsePlayer] for tests that must not load native audio.
final class FakeMorsePlayer implements MorsePlayer {
  final List<String> played = [];
  final List<double> playedWpms = [];
  final List<NumeralStyle> playedStyles = [];
  final List<MorseAlphabet?> playedAlphabets = [];
  final List<bool> playedPreserveFraming = [];
  final List<Set<String>> playedSlowSignals = [];
  final List<double> playedSlowSignalPercents = [];
  final List<bool> playedTransitions = [];
  final List<int> playedStartCharacters = [];
  final List<int?> playedStartedAt = [];
  final List<({String label, String pattern})> patterns = [];
  final List<({double frequencyHz, double amplitude, Duration duration})>
  tones = [];
  final List<Uint8List> wavs = [];
  RadioConfig radio = const RadioConfig();
  int stopCount = 0;
  bool get stopped => stopCount > 0;
  bool disposed = false;

  /// When set, [play] waits for it before reporting that audio started.
  Completer<void>? playGate;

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
  }) async {
    await playGate?.future;
    played.add(text);
    playedWpms.add(wpm);
    playedStyles.add(numeralStyle);
    playedAlphabets.add(alphabet);
    playedPreserveFraming.add(preserveFraming);
    playedSlowSignals.add(slowSignals);
    playedSlowSignalPercents.add(slowSignalPercent);
    playedTransitions.add(transition);
    playedStartCharacters.add(startCharacter);
    var startedAt = startCharacter;
    if (transition && liveHandover != null) {
      final handover = liveHandover();
      if (handover == null) {
        playedStartedAt.add(null);
        return null;
      }
      startedAt = handover.startCharacter;
    }
    playedStartedAt.add(startedAt);
    return startedAt;
  }

  @override
  Future<void> playPattern({
    required String pattern,
    required String label,
    required double wpm,
    required double frequencyHz,
    double amplitude = 0.8,
  }) async {
    patterns.add((label: label, pattern: pattern));
  }

  @override
  Future<void> playTone({
    required double frequencyHz,
    required double amplitude,
    required Duration duration,
  }) async {
    tones.add((
      frequencyHz: frequencyHz,
      amplitude: amplitude,
      duration: duration,
    ));
  }

  @override
  Future<void> playWav({required Uint8List wav}) async {
    wavs.add(wav);
  }

  @override
  void setRadioConfig(RadioConfig config) => radio = config;

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

/// [AudioSessionManager] double that records lifecycle calls.
final class FakeAudioSessionManager implements AudioSessionManager {
  final StreamController<AudioInterruption> _interruptions =
      StreamController<AudioInterruption>.broadcast();

  int activations = 0;
  int deactivations = 0;
  bool disposed = false;
  Object? activateError;

  @override
  Stream<AudioInterruption> get interruptions => _interruptions.stream;

  /// Simulates the OS taking audio focus or headphones being unplugged.
  void emit(AudioInterruption interruption) => _interruptions.add(interruption);

  @override
  Future<void> activate() async {
    final error = activateError;
    if (error != null) throw error;
    activations++;
  }

  @override
  Future<void> deactivate() async {
    deactivations++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await _interruptions.close();
  }
}

/// [ExamGateway] double for widget tests; no sockets are opened.
final class FakeExamGateway implements ExamGateway {
  ExamJoin? joinResult;
  Uint8List audio = Uint8List(0);
  ExamSubmission? submissionResult;
  Object? joinError;
  Object? submitError;

  int joins = 0;
  int fetches = 0;
  int submissions = 0;
  String? submittedInput;
  ExamJoin? submittedJoin;

  @override
  Future<ExamJoin> join({
    required Uri baseUri,
    required String joinCode,
    required String candidateNo,
    String name = '',
  }) async {
    joins++;
    final error = joinError;
    if (error != null) throw error;
    final result = joinResult!;
    return ExamJoin(
      joinCode: joinCode,
      baseUri: baseUri,
      candidateId: result.candidateId,
      candidateNo: candidateNo,
      candidateName: name.isEmpty ? result.candidateName : name,
      token: result.token,
      exam: result.exam,
      audioUrl: result.audioUrl,
      startedAt: result.startedAt,
      endsAt: result.endsAt,
    );
  }

  @override
  Future<Uint8List> fetchAudio(ExamJoin join) async {
    fetches++;
    return audio;
  }

  @override
  Future<ExamSubmission> submit({
    required ExamJoin join,
    required String input,
  }) async {
    submissions++;
    submittedInput = input;
    submittedJoin = join;
    final error = submitError;
    if (error != null) throw error;
    return submissionResult!;
  }
}

/// [ExamEventReporter] double that records anti-cheat events.
final class FakeExamEventReporter implements ExamEventReporter {
  final List<({String type, Map<String, Object?> detail})> events = [];
  Object? error;

  @override
  Future<void> reportEvent({
    required ExamJoin join,
    required String type,
    Map<String, Object?> detail = const {},
  }) async {
    final failure = error;
    if (failure != null) throw failure;
    events.add((type: type, detail: detail));
  }
}

/// [ExamCommandChannel] double that lets tests push teacher commands.
final class FakeExamCommandChannel implements ExamCommandChannel {
  final StreamController<ExamCommand> _controller =
      StreamController<ExamCommand>.broadcast();
  final List<ExamCommand> received = [];

  int connects = 0;
  bool closed = false;
  ExamJoin? lastJoin;
  Object? connectError;

  @override
  Stream<ExamCommand> get commands => _controller.stream;

  @override
  Future<void> connect(ExamJoin join) async {
    connects++;
    lastJoin = join;
    final failure = connectError;
    if (failure != null) throw failure;
  }

  /// Pushes [command] to the screen, as if it arrived over the socket.
  void emit(ExamCommand command) {
    received.add(command);
    _controller.add(command);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

/// [TeacherGateway] double that returns canned exam state without sockets.
final class FakeTeacherGateway implements TeacherGateway {
  TeacherExam? createResult;
  TeacherStatus? statusResult;
  TeacherCandidateDetail? detailResult;
  String resultsCsv = 'candidateNo,name\r\n';

  int creates = 0;
  int fetches = 0;
  int details = 0;
  final List<({String type, int minutes, String message})> commands = [];
  Object? createError;
  Object? statusError;
  Object? commandError;
  Object? detailError;

  @override
  Future<TeacherExam> createExam({
    required Uri baseUri,
    required ExamSpec spec,
    String rosterCsv = '',
  }) async {
    creates++;
    final error = createError;
    if (error != null) throw error;
    final exam = createResult!;
    return TeacherExam(
      baseUri: baseUri,
      examId: exam.examId,
      joinCode: exam.joinCode,
      joinUri: exam.joinUri,
      teacherToken: exam.teacherToken,
      createdAt: exam.createdAt,
      rosterSize: spec.groups,
    );
  }

  @override
  Future<TeacherStatus> fetchStatus(TeacherExam exam) async {
    fetches++;
    final error = statusError;
    if (error != null) throw error;
    return statusResult!;
  }

  @override
  Future<TeacherCommandAck> sendCommand({
    required TeacherExam exam,
    required String type,
    String? candidateNo,
    int minutes = 0,
    String message = '',
  }) async {
    final error = commandError;
    if (error != null) throw error;
    commands.add((type: type, minutes: minutes, message: message));
    return TeacherCommandAck(
      commandId: 'cmd-${commands.length}',
      type: type,
      recipients: 1,
      paused: type == ExamCommand.pause,
      finishedAt: type == ExamCommand.finish ? DateTime.now() : null,
    );
  }

  @override
  Future<String> fetchResultsCsv(TeacherExam exam) async => resultsCsv;

  @override
  Future<TeacherCandidateDetail> fetchCandidateDetail(
    TeacherExam exam,
    String candidateId,
  ) async {
    details++;
    final error = detailError;
    if (error != null) throw error;
    return detailResult!;
  }
}
