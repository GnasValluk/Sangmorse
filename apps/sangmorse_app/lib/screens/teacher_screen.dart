import 'dart:async';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:morse_core/morse_core.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ui_kit/ui_kit.dart';

import '../data/speed_profile.dart';
import '../exam/exam_report_assets.dart';
import '../exam/exam_report_writer.dart';
import '../exam/teacher_client.dart';
import '../exam/teacher_session_store.dart';
import '../l10n/app_language.dart';
import '../widgets/speed_calibration_note.dart';

/// Teacher dashboard for the LAN exam server.
///
/// Creates a session, prints the join code/QR, watches candidates join and
/// submit, sends live commands and exports the results CSV. Answers stay on the
/// server; this screen only ever sees the roster and signed scores.
class TeacherScreen extends StatefulWidget {
  /// Creates the screen.
  ///
  /// [gateway] and the initial address are injectable so widget tests can run
  /// without an HTTP server.
  const TeacherScreen({
    super.key,
    this.gateway,
    this.sessionStore,
    this.saveReport,
    this.initialHost = '192.168.1.10',
    this.initialPort = '8080',
  });

  /// Optional gateway override.
  final TeacherGateway? gateway;

  /// Optional session persistence override.
  final TeacherSessionStore? sessionStore;

  /// Optional report writer override; returns the saved path.
  final Future<String> Function(Uint8List bytes, String fileName)? saveReport;

  /// Pre-filled server host.
  final String initialHost;

  /// Pre-filled server port.
  final String initialPort;

  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  late final TeacherGateway _gateway = widget.gateway ?? TeacherClient();
  late final TeacherSessionStore _sessions =
      widget.sessionStore ?? FileTeacherSessionStore();

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _hostController = TextEditingController(
    text: widget.initialHost,
  );
  late final TextEditingController _portController = TextEditingController(
    text: widget.initialPort,
  );
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _groupsController = TextEditingController(
    text: '10',
  );
  final TextEditingController _groupSizeController = TextEditingController(
    text: '5',
  );
  final TextEditingController _wpmController = TextEditingController(
    text: '18',
  );
  final TextEditingController _durationController = TextEditingController(
    text: '15',
  );
  final TextEditingController _frequencyController = TextEditingController(
    text: '650',
  );
  final TextEditingController _farnsworthController = TextEditingController(
    text: '12',
  );
  final TextEditingController _rosterController = TextEditingController();

  TeacherExam? _exam;
  TeacherStatus? _status;
  Timer? _pollTimer;
  NumeralStyle _numeralStyle = NumeralStyle.full;
  bool _farnsworth = false;
  bool _autoRefresh = true;
  bool _creating = false;
  bool _refreshing = false;
  bool _sending = false;
  bool _exporting = false;
  bool _exportingPdf = false;
  bool _loadingReview = false;
  bool _titleSeeded = false;
  String? _error;
  String? _notice;
  DateTime? _lastRefresh;

  @override
  void initState() {
    super.initState();
    _rosterController.addListener(_onRosterChanged);
    unawaited(_restoreSession());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_titleSeeded) return;
    _titleSeeded = true;
    _titleController.text = context.tr('Ca thi Morse', 'Morse exam');
  }

  /// Restores the last teacher session saved before the app was closed.
  Future<void> _restoreSession() async {
    final saved = await _sessions.read();
    if (!mounted || saved == null || _exam != null || _creating) return;
    setState(() {
      _exam = saved;
      _notice = context.tr(
        'Đã khôi phục ca thi ${saved.joinCode}.',
        'Restored exam ${saved.joinCode}.',
      );
    });
    _startPolling();
    await _refresh();
  }

  Future<void> _persistSession(TeacherExam exam) async {
    try {
      await _sessions.write(exam);
    } on Object {
      // A failed write must not block a running exam.
    }
  }

  Future<void> _clearSession() async {
    try {
      await _sessions.clear();
    } on Object {
      // Ignore: the next create overwrites the file.
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    for (final controller in [
      _hostController,
      _portController,
      _titleController,
      _groupsController,
      _groupSizeController,
      _wpmController,
      _durationController,
      _frequencyController,
      _farnsworthController,
      _rosterController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onRosterChanged() => setState(() {});

  Uri? _baseUri() {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    if (host.isEmpty || port == null || port <= 0 || port > 65535) {
      return null;
    }
    return Uri(scheme: 'http', host: host, port: port);
  }

  ({int count, String? error}) _rosterPreview() {
    final text = _rosterController.text.trim();
    if (text.isEmpty) return (count: 0, error: null);
    try {
      return (count: parseCandidateCsv(text).length, error: null);
    } on FormatException catch (error) {
      return (count: 0, error: error.message);
    }
  }

  Future<void> _createExam() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final baseUri = _baseUri();
    if (baseUri == null) {
      setState(
        () => _error = context.tr(
          'Nhập địa chỉ máy chủ và cổng hợp lệ.',
          'Enter a valid server address and port.',
        ),
      );
      return;
    }
    final preview = _rosterPreview();
    if (preview.error != null) {
      setState(
        () => _error = context.tr(
          'Danh sách thí sinh lỗi: ${preview.error}',
          'Candidate roster error: ${preview.error}',
        ),
      );
      return;
    }

    final spec = ExamSpec(
      title: _titleController.text.trim(),
      groups: int.parse(_groupsController.text),
      groupSize: int.parse(_groupSizeController.text),
      wpm: double.parse(_wpmController.text),
      farnsworthWpm: _farnsworth
          ? double.parse(_farnsworthController.text)
          : null,
      durationMinutes: int.parse(_durationController.text),
      frequencyHz: double.parse(_frequencyController.text),
      numeralStyle: _numeralStyle,
    );

    setState(() {
      _creating = true;
      _error = null;
      _notice = null;
    });
    try {
      final exam = await _gateway.createExam(
        baseUri: baseUri,
        spec: spec,
        rosterCsv: _rosterController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _exam = exam;
        _creating = false;
        _status = null;
        _notice = context.tr(
          'Đã tạo ca thi ${exam.joinCode}. Mời thí sinh quét mã QR để vào.',
          'Created exam ${exam.joinCode}. Ask candidates to scan the QR code.',
        );
      });
      unawaited(_persistSession(exam));
      _startPolling();
      await _refresh();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = context.tr(
          'Không tạo được ca thi: $error',
          'Could not create the exam: $error',
        );
      });
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_autoRefresh) unawaited(_refresh(silent: true));
    });
  }

  Future<void> _refresh({bool silent = false}) async {
    final exam = _exam;
    if (exam == null || _refreshing) return;
    if (!silent) setState(() => _refreshing = true);
    try {
      final status = await _gateway.fetchStatus(exam);
      if (!mounted) return;
      setState(() {
        _status = status;
        _lastRefresh = DateTime.now();
        _refreshing = false;
        if (silent) _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _refreshing = false;
        if (!silent) {
          _error = context.tr(
            'Không cập nhật được trạng thái: $error',
            'Could not refresh the status: $error',
          );
        }
      });
    }
  }

  Future<void> _send(
    String type, {
    int minutes = 0,
    String message = '',
  }) async {
    final exam = _exam;
    if (exam == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final ack = await _gateway.sendCommand(
        exam: exam,
        type: type,
        minutes: minutes,
        message: message,
      );
      if (!mounted) return;
      setState(() {
        _sending = false;
        _notice = _commandLabel(type, ack.recipients);
      });
      await _refresh();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = context.tr(
          'Không gửi được lệnh: $error',
          'Could not send the command: $error',
        );
      });
    }
  }

  String _commandLabel(String type, int recipients) {
    final label = switch (type) {
      ExamCommand.start => context.tr('Đã bắt đầu ca thi', 'Exam started'),
      ExamCommand.pause => context.tr('Đã tạm dừng ca thi', 'Exam paused'),
      ExamCommand.resume => context.tr('Đã tiếp tục ca thi', 'Exam resumed'),
      ExamCommand.extend => context.tr('Đã gia hạn ca thi', 'Exam extended'),
      ExamCommand.announce => context.tr(
        'Đã gửi thông báo',
        'Announcement sent',
      ),
      ExamCommand.finish => context.tr('Đã kết thúc ca thi', 'Exam finished'),
      _ => context.tr('Đã gửi lệnh', 'Command sent'),
    };
    return context.tr(
      '$label · $recipients thiết bị nhận.',
      '$label · $recipients devices notified.',
    );
  }

  Future<void> _extend() async {
    final minutes = await showDialog<int>(
      context: context,
      builder: (context) => const _ExtendDialog(),
    );
    if (minutes == null || !mounted) return;
    await _send(ExamCommand.extend, minutes: minutes);
  }

  Future<void> _announce() async {
    final message = await showDialog<String>(
      context: context,
      builder: (context) => const _AnnounceDialog(),
    );
    if (message == null || !mounted) return;
    await _send(ExamCommand.announce, message: message);
  }

  Future<void> _finish() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Kết thúc ca thi?', 'Finish the exam?')),
        content: Text(
          context.tr(
            'Máy chủ sẽ khóa ca thi và app của thí sinh tự nộp bài. '
                'Thao tác này không thể hoàn tác.',
            'The server will lock the exam and candidate apps will submit '
                'automatically. This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('Hủy', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('Kết thúc', 'Finish')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _send(ExamCommand.finish);
    _pollTimer?.cancel();
  }

  Future<void> _exportCsv() async {
    final exam = _exam;
    if (exam == null || _exporting) return;
    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final csv = await _gateway.fetchResultsCsv(exam);
      if (!mounted) return;
      setState(() => _exporting = false);
      await showDialog<void>(
        context: context,
        builder: (context) => _CsvDialog(csv: csv, joinCode: exam.joinCode),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _error = context.tr(
          'Không xuất được kết quả: $error',
          'Could not export the results: $error',
        );
      });
    }
  }

  Future<void> _exportPdf() async {
    final exam = _exam;
    final status = _status;
    if (exam == null || status == null || _exportingPdf) return;
    setState(() {
      _exportingPdf = true;
      _error = null;
    });
    try {
      final bytes = await buildExamReportPdfFromAssets(status);
      final fileName =
          'exam-${exam.joinCode}-${_fileStamp(DateTime.now())}.pdf';
      final save = widget.saveReport ?? saveReportToDocuments;
      final path = await save(bytes, fileName);
      if (!mounted) return;
      setState(() => _exportingPdf = false);
      await showDialog<void>(
        context: context,
        builder: (context) => _PdfDialog(path: path, joinCode: exam.joinCode),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _exportingPdf = false;
        _error = context.tr(
          'Không xuất được PDF: $error',
          'Could not export the PDF: $error',
        );
      });
    }
  }

  Future<void> _reviewCandidate(TeacherCandidate row) async {
    final exam = _exam;
    if (exam == null || _loadingReview) return;
    setState(() {
      _loadingReview = true;
      _error = null;
    });
    try {
      final detail = await _gateway.fetchCandidateDetail(exam, row.candidateId);
      if (!mounted) return;
      setState(() => _loadingReview = false);
      await showDialog<void>(
        context: context,
        builder: (context) => _CandidateReviewDialog(detail: detail),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingReview = false;
        _error = context.tr(
          'Không mở được bài phúc khảo: $error',
          'Could not open the review: $error',
        );
      });
    }
  }

  static String _fileStamp(DateTime time) {
    final local = time.toLocal();
    return '${local.year}${_two(local.month)}${_two(local.day)}-'
        '${_two(local.hour)}${_two(local.minute)}${_two(local.second)}';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  Future<void> _copy(String value, String label) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr('Đã sao chép $label.', 'Copied $label.')),
      ),
    );
  }

  void _resetSession() {
    _pollTimer?.cancel();
    setState(() {
      _exam = null;
      _status = null;
      _notice = null;
      _error = null;
      _lastRefresh = null;
    });
    unawaited(_clearSession());
  }

  @override
  Widget build(BuildContext context) {
    final exam = _exam;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Ca thi', 'Exam')),
        actions: [
          const ThemeToggleButton(),
          if (exam != null)
            IconButton(
              tooltip: context.tr('Tạo ca thi khác', 'Create another exam'),
              onPressed: _creating ? null : _resetSession,
              icon: const Icon(Icons.add_circle_outline),
            ),
          IconButton(
            key: const Key('teacherExportPdf'),
            tooltip: context.tr('Xuất PDF', 'Export PDF'),
            onPressed: exam == null || _status == null || _exportingPdf
                ? null
                : _exportPdf,
            icon: _exportingPdf
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: context.tr('Xuất CSV', 'Export CSV'),
            onPressed: exam == null || _exporting ? null : _exportCsv,
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: AmbientBackdrop(
        intensity: 0.6,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      exam == null
                          ? context.tr(
                              'Mở ca thi cho học viên.',
                              'Open an exam for candidates.',
                            )
                          : context.tr(
                              'Ca thi ${exam.joinCode} đang mở.',
                              'Exam ${exam.joinCode} is open.',
                            ),
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      _Banner(
                        message: _error!,
                        color: Theme.of(context).colorScheme.error,
                        icon: Icons.error_outline,
                        key: const Key('teacherError'),
                      ),
                    ],
                    if (_notice != null) ...[
                      const SizedBox(height: 16),
                      _Banner(
                        key: const Key('teacherNotice'),
                        message: _notice!,
                        color: AppColors.purple,
                        icon: Icons.info_outline,
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (exam == null)
                      _buildCreateCard(context)
                    else ...[
                      _buildSessionCard(context, exam),
                      const SizedBox(height: 20),
                      _buildStats(context),
                      const SizedBox(height: 20),
                      _buildCandidates(context),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCreateCard(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _rosterPreview();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.dns_outlined, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    context.tr('Máy chủ và đề thi', 'Server and exam'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const Key('teacherHost'),
                      controller: _hostController,
                      enabled: !_creating,
                      decoration: InputDecoration(
                        labelText: context.tr(
                          'Địa chỉ máy chủ',
                          'Server address',
                        ),
                        hintText: '192.168.1.10',
                        prefixIcon: const Icon(Icons.lan_outlined),
                      ),
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? context.tr('Nhập địa chỉ', 'Enter an address')
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('teacherPort'),
                      controller: _portController,
                      enabled: !_creating,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: context.tr('Cổng', 'Port'),
                        prefixIcon: const Icon(Icons.settings_ethernet),
                      ),
                      validator: (value) => (int.tryParse(value ?? '') ?? 0) > 0
                          ? null
                          : context.tr('Cổng sai', 'Invalid port'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('teacherTitle'),
                controller: _titleController,
                enabled: !_creating,
                decoration: InputDecoration(
                  labelText: context.tr('Tên ca thi', 'Exam name'),
                  prefixIcon: const Icon(Icons.assignment_outlined),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? context.tr('Nhập tên ca thi', 'Enter an exam name')
                    : null,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 720;
                  final fields = <Widget>[
                    _NumberField(
                      key: const Key('teacherGroups'),
                      controller: _groupsController,
                      label: context.tr('Số nhóm', 'Groups'),
                      icon: Icons.tag,
                      enabled: !_creating,
                      min: 1,
                      max: 200,
                    ),
                    _NumberField(
                      key: const Key('teacherGroupSize'),
                      controller: _groupSizeController,
                      label: context.tr('Từ/nhóm', 'Characters/group'),
                      icon: Icons.short_text,
                      enabled: !_creating,
                      min: 1,
                      max: 20,
                    ),
                    _NumberField(
                      key: const Key('teacherWpm'),
                      controller: _wpmController,
                      label: context.tr('Tốc độ (WPM)', 'Speed (WPM)'),
                      icon: Icons.speed,
                      enabled: !_creating,
                      min: 5,
                      max: 40,
                      helperText: context.tr(
                        'Chuẩn PARIS · 5 ký tự mỗi từ',
                        'PARIS standard · 5 characters per word',
                      ),
                    ),
                    _NumberField(
                      key: const Key('teacherDuration'),
                      controller: _durationController,
                      label: context.tr(
                        'Thời gian (phút)',
                        'Duration (minutes)',
                      ),
                      icon: Icons.timer_outlined,
                      enabled: !_creating,
                      min: 1,
                      max: 180,
                    ),
                    _NumberField(
                      key: const Key('teacherFrequency'),
                      controller: _frequencyController,
                      label: context.tr('Âm sắc (Hz)', 'Tone (Hz)'),
                      icon: Icons.graphic_eq,
                      enabled: !_creating,
                      min: 300,
                      max: 1500,
                    ),
                  ];
                  if (wide) {
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final field in fields)
                          SizedBox(width: 210, child: field),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      for (final field in fields) ...[
                        field,
                        const SizedBox(height: 12),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('Kiểu chữ số', 'Numeral style'),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<NumeralStyle>(
                key: const Key('teacherNumeralStyle'),
                segments: [
                  ButtonSegment(
                    value: NumeralStyle.full,
                    label: Text(context.tr('Số đầy đủ', 'Full numerals')),
                  ),
                  ButtonSegment(
                    value: NumeralStyle.abbreviated,
                    label: Text(context.tr('Số tắt', 'Abbreviated numerals')),
                  ),
                ],
                selected: {_numeralStyle},
                onSelectionChanged: _creating
                    ? null
                    : (selection) =>
                          setState(() => _numeralStyle = selection.first),
              ),
              SwitchListTile.adaptive(
                key: const Key('teacherFarnsworth'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  context.tr('Giãn cách Farnsworth', 'Farnsworth spacing'),
                ),
                subtitle: Text(
                  context.tr(
                    'Giữ tốc độ ký tự, nới khoảng nghỉ cho người mới.',
                    'Keep the character speed and stretch the gaps for '
                        'beginners.',
                  ),
                ),
                value: _farnsworth,
                onChanged: _creating
                    ? null
                    : (value) => setState(() => _farnsworth = value),
              ),
              if (_farnsworth)
                SizedBox(
                  width: 210,
                  child: _NumberField(
                    key: const Key('teacherFarnsworthWpm'),
                    controller: _farnsworthController,
                    label: context.tr('Tốc độ hiệu dụng', 'Effective speed'),
                    icon: Icons.tune,
                    enabled: !_creating,
                    min: 5,
                    max: 40,
                  ),
                ),
              const Divider(height: 32),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr(
                        'Danh sách thí sinh (SBD, họ tên)',
                        'Candidate roster (ID, full name)',
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _creating ? null : _pasteRoster,
                    icon: const Icon(Icons.content_paste),
                    label: Text(context.tr('Dán CSV', 'Paste CSV')),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  'Mỗi dòng “SBD,Họ tên”. Để trống nếu cho phép thí sinh tự nhập '
                      'SBD khi vào thi.',
                  'One “ID,Full name” per line. Leave empty to let candidates '
                      'enter their own ID when joining.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('teacherRoster'),
                controller: _rosterController,
                enabled: !_creating,
                minLines: 5,
                maxLines: 12,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '01,Nguyễn An\n02,Trần Bình\n03,Lê Chi',
                  errorText: preview.error,
                  helperText: preview.count > 0
                      ? context.tr(
                          '${preview.count} thí sinh',
                          '${preview.count} candidates',
                        )
                      : context.tr(
                          'Không giới hạn danh sách',
                          'No roster limit',
                        ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('teacherCreateButton'),
                  onPressed: _creating ? null : _createExam,
                  icon: _creating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.rocket_launch_outlined),
                  label: Text(
                    _creating
                        ? context.tr('Đang tạo ca thi…', 'Creating exam…')
                        : context.tr(
                            'Tạo ca thi trên máy chủ',
                            'Create exam on the server',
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

  Future<void> _pasteRoster() async {
    final clipboard = await Clipboard.getData('text/plain');
    final text = clipboard?.text;
    if (text == null || text.trim().isEmpty) {
      setState(
        () => _error = context.tr(
          'Bộ nhớ tạm không có nội dung CSV.',
          'The clipboard has no CSV content.',
        ),
      );
      return;
    }
    _rosterController.text = text;
    setState(() => _error = null);
  }

  Widget _buildSessionCard(BuildContext context, TeacherExam exam) {
    final theme = Theme.of(context);
    final status = _status;
    final finished = status?.isFinished ?? false;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            final info = _buildSessionInfo(context, exam);
            final qr = _buildQrCard(context, exam);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: info),
                      const SizedBox(width: 20),
                      SizedBox(width: 240, child: qr),
                    ],
                  )
                else ...[
                  info,
                  const SizedBox(height: 16),
                  Center(child: qr),
                ],
                const Divider(height: 32),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.tonalIcon(
                      key: const Key('teacherStart'),
                      onPressed: _sending || finished
                          ? null
                          : () => _send(ExamCommand.start),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(context.tr('Bắt đầu', 'Start')),
                    ),
                    if (status?.paused ?? false)
                      FilledButton.icon(
                        key: const Key('teacherResume'),
                        onPressed: _sending || finished
                            ? null
                            : () => _send(ExamCommand.resume),
                        icon: const Icon(Icons.play_circle_outline),
                        label: Text(context.tr('Tiếp tục', 'Resume')),
                      )
                    else
                      OutlinedButton.icon(
                        key: const Key('teacherPause'),
                        onPressed: _sending || finished
                            ? null
                            : () => _send(ExamCommand.pause),
                        icon: const Icon(Icons.pause_circle_outline),
                        label: Text(context.tr('Tạm dừng', 'Pause')),
                      ),
                    OutlinedButton.icon(
                      key: const Key('teacherExtend'),
                      onPressed: _sending || finished ? null : _extend,
                      icon: const Icon(Icons.more_time),
                      label: Text(context.tr('Gia hạn', 'Extend')),
                    ),
                    OutlinedButton.icon(
                      key: const Key('teacherAnnounce'),
                      onPressed: _sending || finished ? null : _announce,
                      icon: const Icon(Icons.campaign_outlined),
                      label: Text(context.tr('Thông báo', 'Announce')),
                    ),
                    FilledButton.icon(
                      key: const Key('teacherFinish'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                      onPressed: _sending || finished ? null : _finish,
                      icon: const Icon(Icons.flag_outlined),
                      label: Text(context.tr('Kết thúc', 'Finish')),
                    ),
                    IconButton.filledTonal(
                      key: const Key('teacherRefresh'),
                      tooltip: context.tr('Cập nhật ngay', 'Refresh now'),
                      onPressed: _refreshing ? null : _refresh,
                      icon: _refreshing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Switch.adaptive(
                      value: _autoRefresh,
                      onChanged: (value) {
                        setState(() => _autoRefresh = value);
                        if (value) _startPolling();
                      },
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _autoRefresh
                          ? context.tr(
                              'Tự cập nhật mỗi 3 giây',
                              'Auto-refresh every 3 seconds',
                            )
                          : context.tr(
                              'Đã tắt tự cập nhật',
                              'Auto-refresh is off',
                            ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (_lastRefresh != null)
                      Text(
                        context.tr(
                          'Cập nhật ${_hhmmss(_lastRefresh!)}',
                          'Updated ${_hhmmss(_lastRefresh!)}',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSessionInfo(BuildContext context, TeacherExam exam) {
    final theme = Theme.of(context);
    final status = _status;
    final spec = status?.spec;
    final speedCalibration = spec == null
        ? SpeedCalibration.paris
        : calibrationForExam(spec);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.lan, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              context.tr('Mã vào thi', 'Join code'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (status?.finishedAt != null)
              Chip(
                avatar: const Icon(Icons.flag_outlined, size: 16),
                label: Text(context.tr('Đã kết thúc', 'Finished')),
              )
            else if (status?.paused ?? false)
              Chip(
                avatar: const Icon(Icons.pause, size: 16),
                label: Text(context.tr('Đang tạm dừng', 'Paused')),
              )
            else
              Chip(
                avatar: const Icon(Icons.circle, size: 12),
                label: Text(context.tr('Đang mở', 'Open')),
              ),
          ],
        ),
        const SizedBox(height: 8),
        SelectableText(
          exam.joinCode,
          key: const Key('teacherJoinCode'),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 8,
            color: theme.colorScheme.secondary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              label: Text(
                context.tr(
                  '${status?.spec.groups ?? 0} nhóm × '
                      '${status?.spec.groupSize ?? 0} từ',
                  '${status?.spec.groups ?? 0} groups × '
                      '${status?.spec.groupSize ?? 0} characters',
                ),
              ),
            ),
            Chip(
              label: Text(
                '${formatCalibratedSpeed(spec?.wpm ?? 0, calibration: speedCalibration, english: context.isEnglish)} · '
                '${(status?.spec.frequencyHz ?? 0).round()} Hz',
              ),
            ),
            Chip(
              label: Text(
                context.tr(
                  '${status?.spec.durationMinutes ?? 0} phút',
                  '${status?.spec.durationMinutes ?? 0} min',
                ),
              ),
            ),
            if (status?.rosterEnforced ?? false)
              Chip(
                avatar: const Icon(Icons.verified_user_outlined, size: 16),
                label: Text(context.tr('Theo danh sách', 'Roster enforced')),
              ),
            if (status?.endsAt != null)
              Chip(
                avatar: const Icon(Icons.timer_outlined, size: 16),
                label: Text(
                  context.tr(
                    'Hết giờ ${_hhmm(status!.endsAt!)}',
                    'Ends ${_hhmm(status.endsAt!)}',
                  ),
                ),
              ),
          ],
        ),
        if (spec != null) ...[
          const SizedBox(height: 8),
          SpeedCalibrationNote(
            key: const Key('teacherSpeedCalibrationNote'),
            wpm: spec.wpm,
            calibration: speedCalibration,
            unit: SpeedUnit.charactersPerMinute,
            contentType: SpeedContentType.mixed,
            farnsworthWpm:
                spec.farnsworthWpm != null && spec.farnsworthWpm! < spec.wpm
                ? spec.farnsworthWpm
                : null,
          ),
        ],
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: SelectableText(
                exam.joinUri,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            IconButton(
              key: const Key('teacherCopyJoinLink'),
              tooltip: context.tr('Sao chép liên kết', 'Copy link'),
              onPressed: () => _copy(
                exam.joinUri,
                context.tr('liên kết ca thi', 'exam link'),
              ),
              icon: const Icon(Icons.copy, size: 20),
            ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text(
            context.tr('Thông tin kết nối lại', 'Reconnect details'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            _CopyRow(
              label: context.tr('Mã ca thi', 'Exam code'),
              value: exam.joinCode,
              onCopy: () =>
                  _copy(exam.joinCode, context.tr('mã ca thi', 'exam code')),
            ),
            _CopyRow(
              label: context.tr('Mã giáo viên', 'Teacher code'),
              value: exam.teacherToken,
              onCopy: () => _copy(
                exam.teacherToken,
                context.tr('mã giáo viên', 'teacher code'),
              ),
            ),
            _CopyRow(
              label: context.tr('Máy chủ', 'Server'),
              value: exam.baseUri.toString(),
              onCopy: () => _copy(
                '${exam.baseUri}',
                context.tr('địa chỉ máy chủ', 'server address'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQrCard(BuildContext context, TeacherExam exam) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(8),
            child: QrImageView(
              key: const Key('teacherQr'),
              data: exam.joinUri,
              version: QrVersions.auto,
              size: 190,
              padding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('Quét để vào ca thi', 'Scan to join'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStats(BuildContext context) {
    final status = _status;
    final total = status?.candidates.length ?? _exam?.rosterSize ?? 0;
    final average = status?.averageScore;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _StatTile(
          label: context.tr('Thí sinh', 'Candidates'),
          value: '$total',
          icon: Icons.groups_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        _StatTile(
          label: context.tr('Đã vào', 'Joined'),
          value: '${status?.joinedCount ?? 0}',
          icon: Icons.login,
          color: AppColors.purple,
        ),
        _StatTile(
          label: context.tr('Đã nộp', 'Submitted'),
          value: '${status?.submittedCount ?? 0}',
          icon: Icons.upload_file,
          color: AppColors.green,
        ),
        _StatTile(
          label: context.tr('Điểm TB', 'Avg score'),
          value: average == null ? '—' : average.toStringAsFixed(1),
          icon: Icons.insights,
          color: AppColors.amber,
        ),
        _StatTile(
          label: context.tr('Mất focus', 'Focus losses'),
          value: '${status?.focusLosses ?? 0}',
          icon: Icons.visibility_off_outlined,
          color: (status?.focusLosses ?? 0) > 0
              ? AppColors.red
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ],
    );
  }

  Widget _buildCandidates(BuildContext context) {
    final theme = Theme.of(context);
    final candidates = _status?.candidates ?? const <TeacherCandidate>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.table_chart_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  context.tr('Danh sách thí sinh', 'Candidates'),
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  context.tr(
                    '${candidates.where((row) => row.hasSubmitted).length}/'
                        '${candidates.length} đã nộp',
                    '${candidates.where((row) => row.hasSubmitted).length}/'
                        '${candidates.length} submitted',
                  ),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  context.tr(
                    'Chưa có thí sinh. Danh sách sẽ xuất hiện khi thí sinh vào '
                        'thi hoặc khi bạn nạp roster trước.',
                    'No candidates yet. They appear here when they join, or '
                        'when you load a roster in advance.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        for (final row in candidates)
                          _CandidateTile(
                            row: row,
                            onReview: _loadingReview
                                ? null
                                : () => _reviewCandidate(row),
                          ),
                      ],
                    );
                  }
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columnSpacing: 24,
                      columns: [
                        DataColumn(label: Text(context.tr('SBD', 'ID'))),
                        DataColumn(
                          label: Text(context.tr('Họ tên', 'Full name')),
                        ),
                        DataColumn(
                          label: Text(context.tr('Vào thi', 'Joined')),
                        ),
                        DataColumn(
                          label: Text(context.tr('Nộp bài', 'Submitted')),
                        ),
                        DataColumn(label: Text(context.tr('Điểm', 'Score'))),
                        DataColumn(
                          label: Text(context.tr('Chữ ký', 'Signature')),
                        ),
                        DataColumn(label: Text(context.tr('Focus', 'Focus'))),
                        DataColumn(
                          label: Text(context.tr('Phúc khảo', 'Review')),
                        ),
                      ],
                      rows: [
                        for (final row in candidates)
                          DataRow(
                            cells: [
                              DataCell(Text(row.candidateNo)),
                              DataCell(
                                SizedBox(
                                  width: 180,
                                  child: Text(
                                    row.name.isEmpty ? '—' : row.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(_TimeCell(row.joinedAt)),
                              DataCell(_TimeCell(row.submittedAt)),
                              DataCell(
                                Text(
                                  row.score == null ? '—' : '${row.score}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: row.score == null
                                        ? theme.colorScheme.onSurfaceVariant
                                        : _scoreColor(row.score!),
                                  ),
                                ),
                              ),
                              DataCell(_VerifiedCell(result: row.result)),
                              DataCell(
                                Text(
                                  row.focusLosses == 0
                                      ? '—'
                                      : '${row.focusLosses}',
                                  style: TextStyle(
                                    color: row.focusLosses == 0
                                        ? theme.colorScheme.onSurfaceVariant
                                        : AppColors.red,
                                    fontWeight: row.focusLosses == 0
                                        ? FontWeight.w400
                                        : FontWeight.w700,
                                  ),
                                ),
                              ),
                              DataCell(
                                TextButton(
                                  key: Key('review-${row.candidateNo}'),
                                  onPressed: row.hasSubmitted && !_loadingReview
                                      ? () => _reviewCandidate(row)
                                      : null,
                                  child: Text(context.tr('Xem', 'View')),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  static Color _scoreColor(int score) {
    if (score >= 90) return AppColors.green;
    if (score >= 60) return AppColors.warning;
    return AppColors.red;
  }

  static String _hhmm(DateTime time) {
    final local = time.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  static String _hhmmss(DateTime time) {
    final local = time.toLocal();
    return '${_hhmm(local)}:${local.second.toString().padLeft(2, '0')}';
  }
}

class _ExtendDialog extends StatefulWidget {
  const _ExtendDialog();

  @override
  State<_ExtendDialog> createState() => _ExtendDialogState();
}

class _ExtendDialogState extends State<_ExtendDialog> {
  final TextEditingController _controller = TextEditingController(text: '5');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.tr('Gia hạn ca thi', 'Extend exam')),
      content: TextField(
        key: const Key('teacherExtendMinutes'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          labelText: context.tr('Số phút gia hạn', 'Minutes to add'),
          helperText: context.tr(
            'Từ 1 đến 120 phút',
            'Between 1 and 120 minutes',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final value = int.tryParse(_controller.text);
            if (value == null || value < 1 || value > 120) return;
            Navigator.of(context).pop(value);
          },
          child: Text(context.tr('Gia hạn', 'Extend')),
        ),
      ],
    );
  }
}

class _AnnounceDialog extends StatefulWidget {
  const _AnnounceDialog();

  @override
  State<_AnnounceDialog> createState() => _AnnounceDialogState();
}

class _AnnounceDialogState extends State<_AnnounceDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        context.tr('Thông báo tới thí sinh', 'Announce to candidates'),
      ),
      content: TextField(
        key: const Key('teacherAnnouncement'),
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        decoration: InputDecoration(
          labelText: context.tr('Nội dung thông báo', 'Announcement text'),
          hintText: context.tr(
            'Ví dụ: Còn 5 phút, kiểm tra bài làm.',
            'Example: 5 minutes left, check your answers.',
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Hủy', 'Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(text);
          },
          child: Text(context.tr('Gửi', 'Send')),
        ),
      ],
    );
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    required this.enabled,
    required this.min,
    required this.max,
    this.helperText,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool enabled;
  final int min;
  final int max;
  final String? helperText;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        helperText: helperText,
      ),
      validator: (value) {
        final parsed = int.tryParse(value ?? '');
        if (parsed == null || parsed < min || parsed > max) {
          return '$min–$max';
        }
        return null;
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 155,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile({required this.row, this.onReview});

  final TeacherCandidate row;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.35,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Chip(label: Text(row.candidateNo)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  row.name.isEmpty
                      ? context.tr('Chưa có tên', 'No name')
                      : row.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (row.score != null)
                Text(
                  '${row.score}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: _TeacherScreenState._scoreColor(row.score!),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MiniStatus(
                label: row.hasJoined
                    ? context.tr('Đã vào', 'Joined')
                    : context.tr('Chưa vào', 'Not joined'),
                active: row.hasJoined,
              ),
              _MiniStatus(
                label: row.hasSubmitted
                    ? context.tr('Đã nộp', 'Submitted')
                    : context.tr('Chưa nộp', 'Not submitted'),
                active: row.hasSubmitted,
              ),
              if (row.joinedAt != null)
                Text(
                  context.tr(
                    'vào ${_TeacherScreenState._hhmm(row.joinedAt!)}',
                    'joined ${_TeacherScreenState._hhmm(row.joinedAt!)}',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (row.focusLosses > 0)
                Text(
                  context.tr(
                    'mất focus ${row.focusLosses}',
                    'focus lost ${row.focusLosses}',
                  ),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.red,
                  ),
                ),
              if (row.result != null)
                Icon(
                  row.result!.verified ? Icons.verified : Icons.gpp_bad,
                  size: 16,
                  color: row.result!.verified ? AppColors.green : AppColors.red,
                ),
              TextButton(
                key: Key('review-${row.candidateNo}'),
                onPressed: row.hasSubmitted ? onReview : null,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(context.tr('Phúc khảo', 'Review')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStatus extends StatelessWidget {
  const _MiniStatus({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = active ? AppColors.green : theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell(this.time);

  final DateTime? time;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (time == null) {
      return Text(
        '—',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    return Text(_TeacherScreenState._hhmm(time!));
  }
}

class _VerifiedCell extends StatelessWidget {
  const _VerifiedCell({required this.result});

  final TeacherResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = result;
    if (row == null) {
      return Text(
        '—',
        style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    return Tooltip(
      message: row.verified
          ? context.tr('Chữ ký Ed25519 hợp lệ', 'Valid Ed25519 signature')
          : context.tr('Chữ ký không hợp lệ', 'Invalid signature'),
      child: Icon(
        row.verified ? Icons.verified : Icons.gpp_bad,
        size: 20,
        color: row.verified ? AppColors.green : AppColors.red,
      ),
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
          ),
        ),
        IconButton(
          tooltip: context.tr('Sao chép $label', 'Copy $label'),
          onPressed: onCopy,
          icon: const Icon(Icons.copy, size: 18),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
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

class _CandidateReviewDialog extends StatelessWidget {
  const _CandidateReviewDialog({required this.detail});

  final TeacherCandidateDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = detail.result;
    return AlertDialog(
      title: Row(
        children: [
          Chip(label: Text(detail.candidateNo)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              detail.name.isEmpty
                  ? context.tr(
                      'Thí sinh ${detail.candidateNo}',
                      'Candidate ${detail.candidateNo}',
                    )
                  : detail.name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (detail.score != null)
            Text(
              '${detail.score}',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: _TeacherScreenState._scoreColor(detail.score!),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    avatar: const Icon(Icons.upload_file, size: 16),
                    label: Text(
                      detail.submittedAt == null
                          ? context.tr('Chưa nộp', 'Not submitted')
                          : context.tr(
                              'Nộp ${_TeacherScreenState._hhmmss(detail.submittedAt!)}',
                              'Submitted ${_TeacherScreenState._hhmmss(detail.submittedAt!)}',
                            ),
                    ),
                  ),
                  Chip(
                    avatar: Icon(
                      result?.verified == true ? Icons.verified : Icons.gpp_bad,
                      size: 16,
                    ),
                    label: Text(
                      result == null
                          ? context.tr('Không có chữ ký', 'No signature')
                          : (result.verified
                                ? context.tr('Chữ ký hợp lệ', 'Valid signature')
                                : context.tr(
                                    'Chữ ký không hợp lệ',
                                    'Invalid signature',
                                  )),
                    ),
                  ),
                  if (detail.focusLosses > 0)
                    Chip(
                      avatar: const Icon(Icons.visibility_off, size: 16),
                      label: Text(
                        context.tr(
                          'Mất focus ${detail.focusLosses} lần',
                          'Focus lost ${detail.focusLosses} times',
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionTitle(context.tr('Đáp án của máy chủ', 'Server answer')),
              SelectableText(
                detail.answer,
                key: const Key('reviewAnswer'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              ),
              const SizedBox(height: 16),
              _SectionTitle(
                context.tr('Bài làm của thí sinh', 'Candidate answer'),
              ),
              SelectableText(
                detail.input.isEmpty
                    ? context.tr('(bỏ trống)', '(empty)')
                    : detail.input,
                key: const Key('reviewInput'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              ),
              const SizedBox(height: 16),
              _SectionTitle(
                context.tr(
                  'Đối chiếu từng ký tự',
                  'Character-by-character comparison',
                ),
              ),
              _DiffView(diff: detail.diff),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _LegendDot(
                    color: AppColors.green,
                    label: context.tr('Đúng', 'Correct'),
                  ),
                  _LegendDot(
                    color: AppColors.red,
                    label: context.tr('Sai / thừa', 'Wrong / extra'),
                  ),
                  _LegendDot(
                    color: AppColors.amber,
                    label: context.tr('Thiếu', 'Missing'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionTitle(
                context.tr('Nhật ký của thí sinh', 'Candidate log'),
              ),
              if (detail.audit.isEmpty)
                Text(
                  context.tr('Chưa có sự kiện.', 'No events yet.'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                for (final event in detail.audit) _AuditRow(event: event),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: detail.answer));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context.tr('Đã sao chép đáp án.', 'Answer copied.'),
                ),
              ),
            );
          },
          icon: const Icon(Icons.copy),
          label: Text(context.tr('Sao chép đáp án', 'Copy answer')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Đóng', 'Close')),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DiffView extends StatelessWidget {
  const _DiffView({required this.diff});

  final List<DiffSegment> diff;

  @override
  Widget build(BuildContext context) {
    if (diff.isEmpty) {
      return Text(
        context.tr('Không có dữ liệu đối chiếu.', 'No comparison data.'),
      );
    }
    return Wrap(
      spacing: 3,
      runSpacing: 6,
      children: [
        for (final segment in diff)
          Tooltip(
            message: switch (segment.kind) {
              DiffKind.match => context.tr('Đúng', 'Correct'),
              DiffKind.substitution => context.tr(
                'Nghe ${segment.expected} nhưng nhập ${segment.input}',
                'Heard ${segment.expected} but entered ${segment.input}',
              ),
              DiffKind.missing => context.tr(
                'Thiếu ${segment.expected}',
                'Missing ${segment.expected}',
              ),
              DiffKind.extra => context.tr(
                'Thừa ${segment.input}',
                'Extra ${segment.input}',
              ),
              DiffKind.transposition => context.tr(
                'Đảo thứ tự ${segment.expected} → ${segment.input}',
                'Swapped ${segment.expected} → ${segment.input}',
              ),
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: _diffColor(segment.kind).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: _diffColor(segment.kind).withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                _diffLabel(segment),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: _diffColor(segment.kind),
                  decoration: segment.kind == DiffKind.extra
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Color _diffColor(DiffKind kind) => switch (kind) {
    DiffKind.match => AppColors.green,
    DiffKind.substitution || DiffKind.extra => AppColors.red,
    DiffKind.missing || DiffKind.transposition => AppColors.warning,
  };

  static String _diffLabel(DiffSegment segment) => switch (segment.kind) {
    DiffKind.match => segment.expected,
    DiffKind.substitution => '${segment.expected}→${segment.input}',
    DiffKind.missing => segment.expected,
    DiffKind.extra => segment.input,
    DiffKind.transposition => '${segment.expected}↔${segment.input}',
  };
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.event});

  final TeacherAuditEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, label, color) = switch (event.action) {
      'exam.join' => (
        Icons.login,
        context.tr('Vào thi', 'Joined'),
        AppColors.purple,
      ),
      'exam.submit' => (
        Icons.upload_file,
        context.tr('Nộp bài', 'Submitted'),
        AppColors.green,
      ),
      'exam.review' => (
        Icons.fact_check_outlined,
        context.tr('Phúc khảo', 'Review'),
        AppColors.amber,
      ),
      'client.exam.focus_lost' => (
        Icons.visibility_off,
        context.tr('Mất focus', 'Focus lost'),
        AppColors.red,
      ),
      'client.exam.focus_resumed' => (
        Icons.visibility,
        context.tr('Quay lại', 'Returned'),
        AppColors.purple,
      ),
      'exam.command_ack' => (
        Icons.check_circle_outline,
        context.tr('Xác nhận lệnh', 'Command ack'),
        AppColors.purple,
      ),
      _ => (
        Icons.circle_outlined,
        event.action,
        theme.colorScheme.onSurfaceVariant,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          Text(
            _TeacherScreenState._hhmmss(event.at),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _PdfDialog extends StatelessWidget {
  const _PdfDialog({required this.path, required this.joinCode});

  final String path;
  final String joinCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
        context.tr('Báo cáo PDF ca thi $joinCode', 'Exam PDF report $joinCode'),
      ),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr(
                'Đã lưu báo cáo kết quả kèm chữ ký và số lần mất focus:',
                'Saved the result report with signatures and focus losses:',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                path,
                key: const Key('pdfPath'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: path));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context.tr('Đã sao chép đường dẫn PDF.', 'PDF path copied.'),
                ),
              ),
            );
          },
          icon: const Icon(Icons.copy),
          label: Text(context.tr('Sao chép đường dẫn', 'Copy path')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Đóng', 'Close')),
        ),
      ],
    );
  }
}

class _CsvDialog extends StatelessWidget {
  const _CsvDialog({required this.csv, required this.joinCode});

  final String csv;
  final String joinCode;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        context.tr('Kết quả ca thi $joinCode', 'Exam results $joinCode'),
      ),
      content: SizedBox(
        width: 640,
        height: 420,
        child: SingleChildScrollView(
          child: SelectableText(
            csv,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.tr('Đóng', 'Close')),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: csv));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  context.tr(
                    'Đã sao chép CSV vào bộ nhớ tạm.',
                    'CSV copied to the clipboard.',
                  ),
                ),
              ),
            );
          },
          icon: const Icon(Icons.copy),
          label: Text(context.tr('Sao chép CSV', 'Copy CSV')),
        ),
      ],
    );
  }
}
