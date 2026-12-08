import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audio_engine/audio_engine.dart';
import 'package:exam_protocol/exam_protocol.dart';
import 'package:morse_core/morse_core.dart';
import 'package:ui_kit/ui_kit.dart';

import '../audio/morse_player.dart';
import '../utils/app_log.dart';
import '../exam/exam_client.dart';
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
  });

  /// Shared audio player.
  final MorsePlayer player;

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
              () => _notice =
                  'App đã mất focus $_focusLosses lần. '
                  'Sự kiện đã được ghi vào nhật ký ca thi.',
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
        () => _notice =
            'Không mở được kênh lệnh của giáo viên: $error. '
            'Vẫn có thể làm bài và nộp.',
      );
    }
  }

  Future<void> _onCommand(ExamCommand command) async {
    if (!mounted) return;
    switch (command.type) {
      case ExamCommand.start:
        setState(() => _notice = 'Giáo viên đã bắt đầu ca thi.');
      case ExamCommand.pause:
        setState(() {
          _paused = true;
          _notice = 'Giáo viên tạm dừng ca thi. Đồng hồ đã dừng.';
        });
        await widget.player.stop();
      case ExamCommand.resume:
        setState(() {
          _paused = false;
          _notice = 'Ca thi tiếp tục.';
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
          _notice = 'Giáo viên gia hạn thêm ${command.minutes} phút.';
        });
      case ExamCommand.announce:
        setState(() => _announcement = command.message);
      case ExamCommand.finish:
        if (_finished) return;
        setState(() {
          _finished = true;
          _paused = false;
          _notice = 'Giáo viên đã kết thúc ca thi. Bài làm được nộp tự động.';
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
      setState(() => _error = 'Nhập địa chỉ máy chủ và cổng hợp lệ.');
      return;
    }
    if (code.isEmpty || candidateNo.isEmpty) {
      setState(() => _error = 'Cần nhập mã ca thi và số báo danh.');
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
        _error = 'Không vào được ca thi: $error';
      });
    }
  }

  Future<void> _applyJoinLink() async {
    final link = JoinLink.parse(_linkController.text);
    if (link == null) {
      setState(
        () => _error =
            'Liên kết không hợp lệ. Cần dạng '
            'sangmorse://join?host=…&port=…&code=…',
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
      setState(() => _error = 'Bộ nhớ tạm không có liên kết ca thi.');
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
    if (join == null) return;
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
        _error =
            'Đề không có nội dung âm thanh. Hãy bấm “Tải lại đề” để thử lại.';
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
        _error = 'Không phát được đề. Hãy kiểm tra kết nối rồi thử lại.';
      });
    }
  }

  Future<void> _submit({bool force = false}) async {
    final join = _join;
    if (join == null || _submitting || _submission != null) return;
    if (!force && _answerController.text.trim().isEmpty) {
      setState(() => _error = 'Nhập bài làm trước khi nộp.');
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
        _error = 'Không nộp được bài: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final join = _join;
    return PopScope(
      canPop: join == null || _submission != null,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || join == null || _submission != null) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ca thi đang diễn ra — nộp bài trước khi rời màn.'),
          ),
        );
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Thi trên LAN'),
          actions: [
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
              label: const Text('Giáo viên'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Stack(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          join == null
                              ? 'Vào ca thi do giáo viên mở.'
                              : 'Đang trong ca thi — nghe đề rồi nhập bài.',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Đáp án chỉ nằm ở máy chủ. App nhận file âm thanh và '
                          'gửi bài làm để chấm, ký kết quả.',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 16),
                          StatusBanner(
                            message: _error!,
                            tone: StatusTone.error,
                            actionLabel: join == null ? null : 'Tải lại đề',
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
                          const _FocusBanner(
                            key: Key('examPausedBanner'),
                            message:
                                'Ca thi đang tạm dừng theo lệnh giáo viên. '
                                'Đồng hồ và âm thanh đã dừng.',
                            icon: Icons.pause_circle_outline,
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (join == null)
                          _buildJoinCard(context)
                        else ...[
                          _buildExamCard(context, join),
                          const SizedBox(height: 16),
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
                              'SBD ${join.candidateNo}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          if (_focusLosses > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Mất focus: $_focusLosses',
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
      ),
    );
  }

  Widget _buildJoinCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.lan, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'Thông tin vào thi',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('examJoinLink'),
                    controller: _linkController,
                    enabled: !_joining,
                    decoration: const InputDecoration(
                      labelText: 'Liên kết / mã QR ca thi',
                      hintText: 'sangmorse://join?host=…&port=…&code=…',
                      prefixIcon: Icon(Icons.qr_code_2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_canScanQr) ...[
                  IconButton.filledTonal(
                    key: const Key('examScanQr'),
                    tooltip: 'Quét mã QR',
                    onPressed: _joining ? null : _scanJoinLink,
                    icon: const Icon(Icons.qr_code_scanner),
                  ),
                  const SizedBox(width: 4),
                ],
                IconButton.filledTonal(
                  tooltip: 'Dán từ bộ nhớ tạm',
                  onPressed: _joining ? null : _pasteJoinLink,
                  icon: const Icon(Icons.content_paste),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  tooltip: 'Điền thông tin',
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
                  decoration: const InputDecoration(
                    labelText: 'Máy chủ',
                    hintText: '192.168.1.10',
                    prefixIcon: Icon(Icons.dns_outlined),
                  ),
                );
                final port = TextField(
                  key: const Key('examPort'),
                  controller: _portController,
                  enabled: !_joining,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Cổng',
                    prefixIcon: Icon(Icons.settings_ethernet),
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
              decoration: const InputDecoration(
                labelText: 'Mã ca thi',
                hintText: '6 ký tự do giáo viên cung cấp',
                prefixIcon: Icon(Icons.qr_code_2),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('examCandidateNo'),
                    controller: _candidateNoController,
                    enabled: !_joining,
                    decoration: const InputDecoration(
                      labelText: 'Số báo danh',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: const Key('examName'),
                    controller: _nameController,
                    enabled: !_joining,
                    decoration: const InputDecoration(
                      labelText: 'Họ tên (không bắt buộc)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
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
                label: Text(_joining ? 'Đang vào ca thi…' : 'Vào ca thi'),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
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
                  label: Text(formatSpeed(join.exam.wpm)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('${join.exam.groups} nhóm')),
                Chip(label: Text('${join.exam.groupSize} từ/nhóm')),
                Chip(label: Text(join.exam.numeralStyle.label)),
                Chip(label: Text('${join.exam.frequencyHz.round()} Hz')),
                Chip(label: Text('Kết thúc ${_hhmm(end)}')),
                if (_commandConnected)
                  const Chip(
                    avatar: Icon(Icons.wifi_tethering, size: 16),
                    label: Text('Lệnh trực tiếp'),
                  ),
                if (_paused)
                  const Chip(
                    avatar: Icon(Icons.pause, size: 16),
                    label: Text('Tạm dừng'),
                  ),
                if (_finished)
                  const Chip(
                    avatar: Icon(Icons.flag_outlined, size: 16),
                    label: Text('Đã kết thúc'),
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
                      ? 'Đang tải đề…'
                      : _audio == null
                      ? 'Tải và phát đề'
                      : 'Phát lại đề',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Âm thanh được phát trực tiếp từ máy chủ. Không thoát app khi '
              'đang nghe đề. Các lệnh tạm dừng, gia hạn và thông báo của '
              'giáo viên được nhận qua kênh riêng.',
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
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Bài làm',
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
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Nhập nội dung nghe được',
                hintText: 'Ví dụ: PARIS PARIS',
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
                label: Text(_submitting ? 'Đang nộp…' : 'Nộp bài'),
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
                'Đã nộp — ${result.score} điểm',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Chip(label: Text('SBD ${join.candidateNo}')),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Đúng ${result.correctCharacters} · Sai ${result.substitutions} · '
            'Thiếu ${result.missing} · Thừa ${result.extra}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Kết quả đã được ký Ed25519 bởi máy chủ.',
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
