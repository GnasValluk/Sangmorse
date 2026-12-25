import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../data/speed_profile.dart';
import '../l10n/app_language.dart';
import '../utils/app_log.dart';
import '../exam/exam_client.dart';
import '../widgets/speed_calibration_note.dart';
import '../exam/exam_command_channel.dart';
import '../exam/join_link.dart';
import '../exam/kiosk_mode.dart';
import '../exam/qr_scan_screen.dart';
import 'teacher_screen.dart';

/// LAN exam client: join with a code, listen to streamed audio and submit.
///
/// The server holds the answer text; the app only receives rendered audio and
/// a signed score, so the message can never be read from the device.
class ExamScreen extends StatefulWidget {
  /// Creates the exam screen.
  const ExamScreen({
    super.key,
    required this.player,
    this.gateway,
    this.events,
    this.commands,
    this.kiosk,
    this.onSessionChanged,
    this.speedUnit = SpeedUnit.charactersPerMinute,
    this.embedded = false,
  });

  /// Shared audio player.
  final MorsePlayer player;

  /// Unit used for the speed chip on an exam card.
  final SpeedUnit speedUnit;

  /// Renders only the exam body when hosted in the combined tab.
  final bool embedded;

  /// Optional gateway override for tests.
  final ExamGateway? gateway;

  /// Optional anti-cheat event reporter.
  final ExamEventReporter? events;

  /// Optional teacher command channel override.
  final ExamCommandChannel? commands;

  /// Optional kiosk override for tests.
  final KioskMode? kiosk;

  /// Called when a candidate enters or leaves an active exam.
  final ValueChanged<bool>? onSessionChanged;

  @override
  State<ExamScreen> createState() => _ExamScreenState();
}

class _ExamScreenState extends State<ExamScreen> with WidgetsBindingObserver {
  late final ExamGateway _gateway = widget.gateway ?? ExamClient();
  late final KioskMode _kiosk = widget.kiosk ?? PlatformKioskMode();
  late final ExamEventReporter? _events =
      widget.events ??
      (widget.gateway is ExamEventReporter
          ? widget.gateway as ExamEventReporter
          : (widget.gateway == null ? ExamClient() : null));
  late final ExamCommandChannel? _commands =
      widget.commands ??
      (widget.gateway == null ? WebSocketExamCommands() : null);

  final TextEditingController _hostController = TextEditingController(
    text: '192.168.1.10',
  );
  final TextEditingController _portController = TextEditingController(
    text: '8080',
  );
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _candidateNoController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _answerController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();

  ExamJoin? _join;
  Uint8List? _audio;
  ExamSubmission? _submission;
  StreamSubscription<ExamCommand>? _commandSubscription;
  DateTime? _deadline;
  bool _commandConnected = false;
  bool _paused = false;
  bool _finished = false;
  bool _joining = false;
  bool _loadingAudio = false;
  bool _submitting = false;
  bool _inBackground = false;
  int _focusLosses = 0;
  String? _error;
  String? _notice;
  String? _announcement;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_commandSubscription?.cancel());
    unawaited(_commands?.close());
    unawaited(_kiosk.disable());
    widget.onSessionChanged?.call(false);
    unawaited(widget.player.stop());
    for (final controller in [
      _hostController,
      _portController,
      _codeController,
      _candidateNoController,
      _nameController,
      _answerController,
      _linkController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = _join != null && _submission == null;
    if (!active) return;
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        if (!_inBackground) {
          _inBackground = true;
          _focusLosses++;
          _report('exam.focus_lost', {'state': state.name});
          unawaited(widget.player.stop());
        }
      case AppLifecycleState.inactive:
        if (!_inBackground) {
          _inBackground = true;
          _focusLosses++;
          _report('exam.focus_lost', {'state': state.name});
        }
      case AppLifecycleState.resumed:
        if (_inBackground) {
          _inBackground = false;
          _report('exam.focus_resumed', {'focusLosses': _focusLosses});
          if (mounted) {
            setState(
              () => _notice = context.tr(
                'App đã mất focus $_focusLosses lần. '
                    'Sự kiện đã được ghi vào nhật ký ca thi.',
                'The app lost focus $_focusLosses time(s). '
                    'The event was recorded in the exam session log.',
              ),
            );
          }
        }
    }
  }

  void _report(String type, [Map<String, Object?> detail = const {}]) {
    final join = _join;
    final events = _events;
    if (join == null || events == null) return;
    unawaited(events.reportEvent(join: join, type: type, detail: detail));
  }

  Future<void> _connectCommands(ExamJoin join) async {
    final channel = _commands;
    if (channel == null) return;
    await _commandSubscription?.cancel();
    _commandSubscription = channel.commands.listen((command) {
      unawaited(_onCommand(command));
    });
    try {
      await channel.connect(join);
      if (!mounted) return;
      setState(() => _commandConnected = true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(
        () => _notice = context.tr(
          'Không mở được kênh lệnh của giáo viên: $error. '
              'Vẫn có thể làm bài và nộp.',
          'Could not open the teacher command channel: $error. '
              'You can still take the exam and submit.',
        ),
      );
    }
  }

  Future<void> _onCommand(ExamCommand command) async {
    if (!mounted) return;
    switch (command.type) {
      case ExamCommand.start:
        setState(
          () => _notice = context.tr(
            'Giáo viên đã bắt đầu ca thi.',
            'The teacher started the exam.',
          ),
        );
      case ExamCommand.pause:
        setState(() {
          _paused = true;
          _notice = context.tr(
            'Giáo viên tạm dừng ca thi. Đồng hồ đã dừng.',
            'The teacher paused the exam. The clock has stopped.',
          );
        });
        await widget.player.stop();
      case ExamCommand.resume:
        setState(() {
          _paused = false;
          _notice = context.tr('Ca thi tiếp tục.', 'The exam has resumed.');
        });
      case ExamCommand.extend:
        final join = _join;
        final deadline =
            command.endsAt ??
            (join == null
                ? null
                : (_deadline ?? join.endsAt).add(
                    Duration(minutes: command.minutes),
                  ));
        setState(() {
          if (deadline != null) _deadline = deadline;
          _notice = context.tr(
            'Giáo viên gia hạn thêm ${command.minutes} phút.',
            'The teacher extended the exam by ${command.minutes} minutes.',
          );
        });
      case ExamCommand.announce:
        setState(() => _announcement = command.message);
      case ExamCommand.finish:
        if (_finished) return;
        setState(() {
          _finished = true;
          _paused = false;
          _notice = context.tr(
            'Giáo viên đã kết thúc ca thi. Bài làm được nộp tự động.',
            'The teacher ended the exam. Your answer was submitted '
                'automatically.',
          );
        });
        await widget.player.stop();
        await _submit(force: true);
    }
  }

  Uri? _baseUri() {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    return Uri(scheme: 'http', host: host, port: port);
  }

  Future<void> _joinExam() async {
    final baseUri = _baseUri();
    final code = _codeController.text.trim();
    final candidateNo = _candidateNoController.text.trim();
    if (baseUri == null) {
      setState(
        () => _error = context.tr(
          'Nhập địa chỉ máy chủ và cổng hợp lệ.',
          'Enter a valid server address and port.',
        ),
      );
      return;
    }
    if (code.isEmpty || candidateNo.isEmpty) {
      setState(
        () => _error = context.tr(
          'Cần nhập mã ca thi và số báo danh.',
          'Enter the exam code and candidate number.',
        ),
      );
      return;
    }

    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final join = await _gateway.join(
        baseUri: baseUri,
        joinCode: code,
        candidateNo: candidateNo,
        name: _nameController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _join = join;
        _joining = false;
        _submission = null;
        _audio = null;
        _notice = null;
        _announcement = null;
        _deadline = join.endsAt;
        _paused = false;
        _finished = false;
        _focusLosses = 0;
        _inBackground = false;
      });
      widget.onSessionChanged?.call(true);
      unawaited(_kiosk.enable());
      unawaited(_connectCommands(join));
      _report('exam.joined', {'examId': join.exam.title});
      await _loadAudio();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _joining = false;
        _error = context.tr(
          'Không vào được ca thi: $error',
          'Could not join the exam: $error',
        );
      });
    }
  }

  Future<void> _applyJoinLink() async {
    final link = JoinLink.parse(_linkController.text);
    if (link == null) {
      setState(
        () => _error = context.tr(
          'Liên kết không hợp lệ. Cần dạng '
              'sangmorse://join?host=…&port=…&code=…',
          'Invalid link. Expected format: '
              'sangmorse://join?host=…&port=…&code=…',
        ),
      );
      return;
    }
    setState(() {
      _hostController.text = link.host;
      _portController.text = '${link.port}';
      _codeController.text = link.joinCode;
      _error = null;
    });
  }

  Future<void> _pasteJoinLink() async {
    final clipboard = await Clipboard.getData('text/plain');
    final text = clipboard?.text;
    if (text == null || text.trim().isEmpty) {
      setState(
        () => _error = context.tr(
          'Bộ nhớ tạm không có liên kết ca thi.',
          'The clipboard has no exam link.',
        ),
      );
      return;
    }
    _linkController.text = text;
    await _applyJoinLink();
  }

  bool get _canScanQr {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  Future<void> _scanJoinLink() async {
    final link = await Navigator.of(context).push<JoinLink>(
      MaterialPageRoute<JoinLink>(builder: (_) => const QrScanScreen()),
    );
    if (link == null || !mounted) return;
    _linkController.text = link.toString();
    await _applyJoinLink();
  }

  Future<void> _loadAudio() async {
    final join = _join;
    if (join == null || _loadingAudio) return;
    setState(() {
      _loadingAudio = true;
      _error = null;
    });
    try {
      final wav = _audio ?? await _gateway.fetchAudio(join);
      validateWav16(wav, label: 'exam');
      if (!mounted) return;
      _audio = wav;
      await widget.player.playWav(wav: wav);
      if (!mounted) return;
      _report('audio.loaded', {'bytes': wav.length});
      setState(() => _loadingAudio = false);
    } on FormatException catch (error) {
      logEvent('exam.invalid_wav', error);
      if (!mounted) return;
      _audio = null;
      setState(() {
        _loadingAudio = false;
        _error = context.tr(
          'Đề không có nội dung âm thanh. Hãy bấm “Tải lại đề” để thử lại.',
          'The prompt has no audio. Tap “Reload prompt” to try again.',
        );
      });
    } on MorseAudioException catch (error) {
      logEvent('exam.play_failed', error.cause ?? error);
      if (!mounted) return;
      setState(() {
        _loadingAudio = false;
        _error = error.userMessage;
      });
    } on Object catch (error) {
      logEvent('exam.play_failed', error);
      if (!mounted) return;
      setState(() {
        _loadingAudio = false;
        _error = context.tr(
          'Không phát được đề. Hãy kiểm tra kết nối rồi thử lại.',
          'Could not play the prompt. Check the connection and try again.',
        );
      });
    }
  }

  Future<void> _submit({bool force = false}) async {
    final join = _join;
    if (join == null || _submitting || _submission != null) return;
    if (!force && _answerController.text.trim().isEmpty) {
      setState(
        () => _error = context.tr(
          'Nhập bài làm trước khi nộp.',
          'Enter your answer before submitting.',
        ),
      );
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final submission = await _gateway.submit(
        join: join,
        input: stripBanDienFraming(_answerController.text),
      );
      if (!mounted) return;
      setState(() {
        _submission = submission;
        _submitting = false;
        _notice = null;
      });
      _report('exam.submitted', {'score': submission.result.score});
      await widget.player.stop();
      unawaited(_kiosk.disable());
      widget.onSessionChanged?.call(false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = context.tr(
          'Không nộp được bài: $error',
          'Could not submit your answer: $error',
        );
      });
    }
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      title: Text(context.tr('Bài thi', 'Exam')),
      actions: [
        const ThemeToggleButton(),
        TextButton.icon(
          key: const Key('openTeacherDashboard'),
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TeacherScreen(
                  initialHost: _hostController.text.trim().isEmpty
                      ? '192.168.1.10'
                      : _hostController.text.trim(),
                  initialPort: _portController.text.trim().isEmpty
                      ? '8080'
                      : _portController.text.trim(),
                ),
              ),
            );
          },
          icon: const Icon(Icons.school_outlined),
          label: Text(context.tr('Giáo viên', 'Teacher')),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final join = _join;
    final body = AmbientBackdrop(
      intensity: 0.6,
      child: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
                8,
                MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
                32,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 900),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        join == null
                            ? context.tr(
                                'Vào ca thi do giáo viên mở.',
                                'Join an exam opened by your teacher.',
                              )
                            : context.tr(
                                'Đang trong ca thi — nghe đề rồi nhập bài.',
                                'Exam in progress — listen to the prompt, '
                                    'then enter your answer.',
                              ),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        StatusBanner(
                          message: _error!,
                          tone: StatusTone.error,
                          actionLabel: join == null
                              ? null
                              : context.tr('Tải lại đề', 'Reload prompt'),
                          onAction: join == null || _loadingAudio
                              ? null
                              : _loadAudio,
                          onClose: () => setState(() => _error = null),
                        ),
                      ],
                      if (_notice != null) ...[
                        const SizedBox(height: 16),
                        _FocusBanner(message: _notice!),
                      ],
                      if (_announcement != null) ...[
                        const SizedBox(height: 12),
                        _FocusBanner(
                          key: const Key('examAnnouncement'),
                          message: _announcement!,
                          icon: Icons.campaign_outlined,
                        ),
                      ],
                      if (_paused) ...[
                        const SizedBox(height: 12),
                        _FocusBanner(
                          key: const Key('examPausedBanner'),
                          message: context.tr(
                            'Ca thi đang tạm dừng theo lệnh giáo viên. '
                                'Đồng hồ và âm thanh đã dừng.',
                            'The exam is paused by the teacher. '
                                'The clock and audio have stopped.',
                          ),
                          icon: Icons.pause_circle_outline,
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (join == null)
                        _buildJoinCard(context)
                      else ...[
                        _buildExamCard(context, join),
                        const SizedBox(height: 12),
                        _buildAnswerCard(context, join),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (join != null)
              Positioned(
                top: 0,
                right: 0,
                child: IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            context.tr(
                              'SBD ${join.candidateNo}',
                              'Candidate ${join.candidateNo}',
                            ),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        if (_focusLosses > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            context.tr(
                              'Mất focus: $_focusLosses',
                              'Focus lost: $_focusLosses',
                            ),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final content = PopScope(
      canPop: join == null || _submission != null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || join == null || _submission != null) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.tr(
                'Ca thi đang diễn ra — nộp bài trước khi rời màn.',
                'The exam is in progress — submit before leaving this screen.',
              ),
            ),
          ),
        );
      },
      child: body,
    );
    if (widget.embedded) return content;
    return Scaffold(appBar: _buildAppBar(context), body: content);
  }

  Widget _buildJoinCard(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(compact ? 12 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lan, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  context.tr('Thông tin vào thi', 'Exam entry details'),
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            SizedBox(height: compact ? 12 : 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('examJoinLink'),
                    controller: _linkController,
                    enabled: !_joining,
                    decoration: InputDecoration(
                      labelText: context.tr(
                        'Liên kết / mã QR ca thi',
                        'Exam link / QR code',
                      ),
                      hintText: 'sangmorse://join?host=…&port=…&code=…',
                      prefixIcon: const Icon(Icons.qr_code_2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_canScanQr) ...[
                  IconButton.filledTonal(
                    key: const Key('examScanQr'),
                    tooltip: context.tr('Quét mã QR', 'Scan QR code'),
                    onPressed: _joining ? null : _scanJoinLink,
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                  const SizedBox(width: 4),
                ],
                IconButton.filledTonal(
                  tooltip: context.tr(
                    'Dán từ bộ nhớ tạm',
                    'Paste from clipboard',
                  ),
                  onPressed: _joining ? null : _pasteJoinLink,
                  icon: const Icon(Icons.content_paste),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  tooltip: context.tr('Điền thông tin', 'Fill in details'),
                  onPressed: _joining ? null : _applyJoinLink,
                  icon: const Icon(Icons.arrow_forward),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 560;
                final host = TextField(
                  key: const Key('examHost'),
                  controller: _hostController,
                  enabled: !_joining,
                  decoration: InputDecoration(
                    labelText: context.tr('Máy chủ', 'Server'),
                    hintText: '192.168.1.10',
                    prefixIcon: const Icon(Icons.dns_outlined),
                  ),
                );
                final port = TextField(
                  key: const Key('examPort'),
                  controller: _portController,
                  enabled: !_joining,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: context.tr('Cổng', 'Port'),
                    prefixIcon: const Icon(Icons.settings_ethernet),
                  ),
                );
                if (!wide) {
                  return Column(
                    children: [host, const SizedBox(height: 12), port],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: host),
                    const SizedBox(width: 12),
                    Expanded(flex: 1, child: port),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('examCode'),
              controller: _codeController,
              enabled: !_joining,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: context.tr('Mã ca thi', 'Exam code'),
                hintText: context.tr(
                  '6 ký tự do giáo viên cung cấp',
                  '6 characters provided by your teacher',
                ),
                prefixIcon: const Icon(Icons.qr_code_2),
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final candidate = TextField(
                  key: const Key('examCandidateNo'),
                  controller: _candidateNoController,
                  enabled: !_joining,
                  decoration: InputDecoration(
                    labelText: context.tr('Số báo danh', 'Candidate number'),
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                );
                final name = TextField(
                  key: const Key('examName'),
                  controller: _nameController,
                  enabled: !_joining,
                  decoration: InputDecoration(
                    labelText: context.tr(
                      'Họ tên (không bắt buộc)',
                      'Full name (optional)',
                    ),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                );
                if (constraints.maxWidth < 420) {
                  return Column(
                    children: [candidate, const SizedBox(height: 12), name],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: candidate),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: name),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('examJoinButton'),
                onPressed: _joining ? null : _joinExam,
                icon: _joining
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.login),
                label: Text(
                  _joining
                      ? context.tr('Đang vào ca thi…', 'Joining exam…')
                      : context.tr('Vào ca thi', 'Join exam'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExamCard(BuildContext context, ExamJoin join) {
    final theme = Theme.of(context);
    final end = (_deadline ?? join.endsAt).toLocal();
    final speedCalibration = calibrationForExam(join.exam);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.assignment_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    join.exam.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.bolt, size: 18),
                  label: Text(
                    formatCalibratedSpeed(
                      join.exam.wpm,
                      calibration: speedCalibration,
                      unit: widget.speedUnit,
                      english: context.isEnglish,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SpeedCalibrationNote(
              key: const Key('examSpeedCalibrationNote'),
              wpm: join.exam.wpm,
              calibration: speedCalibration,
              unit: widget.speedUnit,
              contentType: SpeedContentType.mixed,
              farnsworthWpm:
                  join.exam.farnsworthWpm != null &&
                      join.exam.farnsworthWpm! < join.exam.wpm
                  ? join.exam.farnsworthWpm
                  : null,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  label: Text(
                    context.tr(
                      '${join.exam.groups} nhóm',
                      '${join.exam.groups} groups',
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    context.tr(
                      '${join.exam.groupSize} từ/nhóm',
                      '${join.exam.groupSize} words/group',
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    join.exam.numeralStyle == NumeralStyle.full
                        ? context.tr('Số đầy đủ', 'Full numerals')
                        : context.tr('Số tắt', 'Abbreviated numerals'),
                  ),
                ),
                Chip(label: Text('${join.exam.frequencyHz.round()} Hz')),
                Chip(
                  label: Text(
                    context.tr('Kết thúc ${_hhmm(end)}', 'Ends ${_hhmm(end)}'),
                  ),
                ),
                if (_commandConnected)
                  Chip(
                    avatar: const Icon(Icons.wifi_tethering, size: 16),
                    label: Text(context.tr('Lệnh trực tiếp', 'Live commands')),
                  ),
                if (_paused)
                  Chip(
                    avatar: const Icon(Icons.pause, size: 16),
                    label: Text(context.tr('Tạm dừng', 'Paused')),
                  ),
                if (_finished)
                  Chip(
                    avatar: const Icon(Icons.flag_outlined, size: 16),
                    label: Text(context.tr('Đã kết thúc', 'Finished')),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                key: const Key('examPlayButton'),
                onPressed: _loadingAudio || _paused || _finished
                    ? null
                    : _loadAudio,
                icon: _loadingAudio
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.headphones),
                label: Text(
                  _loadingAudio
                      ? context.tr('Đang tải đề…', 'Loading prompt…')
                      : _audio == null
                      ? context.tr('Tải và phát đề', 'Load and play prompt')
                      : context.tr('Phát lại đề', 'Replay prompt'),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'Âm thanh được phát trực tiếp từ máy chủ. Không thoát app khi '
                    'đang nghe đề. Các lệnh tạm dừng, gia hạn và thông báo của '
                    'giáo viên được nhận qua kênh riêng.',
                'Audio is streamed live from the server. Do not leave the app '
                    'while listening to the prompt. Pause, extension and '
                    'announcement commands from the teacher arrive on a '
                    'separate channel.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnswerCard(BuildContext context, ExamJoin join) {
    final theme = Theme.of(context);
    final submission = _submission;

    return Card(
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 700 ? 12 : 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('Bài làm', 'Your answer'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('examAnswer'),
              controller: _answerController,
              enabled: submission == null && !_submitting,
              minLines: 3,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: context.tr(
                  'Nhập nội dung nghe được',
                  'Type what you hear',
                ),
                hintText: context.tr(
                  'Ví dụ: PARIS PARIS',
                  'Example: PARIS PARIS',
                ),
                counterText: '',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('examSubmitButton'),
                onPressed: submission != null || _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file),
                label: Text(
                  _submitting
                      ? context.tr('Đang nộp…', 'Submitting…')
                      : context.tr('Nộp bài', 'Submit'),
                ),
              ),
            ),
            if (submission != null) ...[
              const SizedBox(height: 16),
              _ResultCard(submission: submission, join: join),
            ],
          ],
        ),
      ),
    );
  }

  static String _hhmm(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.submission, required this.join});

  final ExamSubmission submission;
  final ExamJoin join;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = submission.result;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                context.tr(
                  'Đã nộp — ${result.score} điểm',
                  'Submitted — ${result.score} points',
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Chip(
                label: Text(
                  context.tr(
                    'SBD ${join.candidateNo}',
                    'Candidate ${join.candidateNo}',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Đúng ${result.correctCharacters} · Sai ${result.substitutions} · '
                  'Thiếu ${result.missing} · Thừa ${result.extra}',
              'Correct ${result.correctCharacters} · '
                  'Wrong ${result.substitutions} · '
                  'Missing ${result.missing} · Extra ${result.extra}',
            ),
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            context.tr(
              'Kết quả đã được ký Ed25519 bởi máy chủ.',
              'The result was signed by the server with Ed25519.',
            ),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FocusBanner extends StatelessWidget {
  const _FocusBanner({
    super.key,
    required this.message,
    this.icon = Icons.visibility_off_outlined,
  });

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: theme.colorScheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }
}
