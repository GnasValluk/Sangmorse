import 'dart:async';

import 'package:exam_protocol/exam_protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:morse_core/morse_core.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:ui_kit/ui_kit.dart';

import '../exam/exam_report_assets.dart';
import '../exam/exam_report_writer.dart';
import '../exam/teacher_client.dart';
import '../exam/teacher_session_store.dart';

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
  final TextEditingController _titleController = TextEditingController(
    text: 'Ca thi Morse',
  );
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
  String? _error;
  String? _notice;
  DateTime? _lastRefresh;

  @override
  void initState() {
    super.initState();
    _rosterController.addListener(_onRosterChanged);
    unawaited(_restoreSession());
  }

  /// Restores the last teacher session saved before the app was closed.
  Future<void> _restoreSession() async {
    final saved = await _sessions.read();
    if (!mounted || saved == null || _exam != null || _creating) return;
    setState(() {
      _exam = saved;
      _notice = 'Đã khôi phục ca thi ${saved.joinCode}.';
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
      setState(() => _error = 'Nhập địa chỉ máy chủ và cổng hợp lệ.');
      return;
    }
    final preview = _rosterPreview();
    if (preview.error != null) {
      setState(() => _error = 'Danh sách thí sinh lỗi: ${preview.error}');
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
        _notice =
            'Đã tạo ca thi ${exam.joinCode}. Mời thí sinh quét mã QR để vào.';
      });
      unawaited(_persistSession(exam));
      _startPolling();
      await _refresh();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _error = 'Không tạo được ca thi: $error';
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
        if (!silent) _error = 'Không cập nhật được trạng thái: $error';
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
        _error = 'Không gửi được lệnh: $error';
      });
    }
  }

  String _commandLabel(String type, int recipients) {
    final label = switch (type) {
      ExamCommand.start => 'Đã bắt đầu ca thi',
      ExamCommand.pause => 'Đã tạm dừng ca thi',
      ExamCommand.resume => 'Đã tiếp tục ca thi',
      ExamCommand.extend => 'Đã gia hạn ca thi',
      ExamCommand.announce => 'Đã gửi thông báo',
      ExamCommand.finish => 'Đã kết thúc ca thi',
      _ => 'Đã gửi lệnh',
    };
    return '$label · $recipients thiết bị nhận.';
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
        title: const Text('Kết thúc ca thi?'),
        content: const Text(
          'Máy chủ sẽ khóa ca thi và app của thí sinh tự nộp bài. '
          'Thao tác này không thể hoàn tác.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Kết thúc'),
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
        _error = 'Không xuất được kết quả: $error';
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
        _error = 'Không xuất được PDF: $error';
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
        _error = 'Không mở được bài phúc khảo: $error';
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
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Đã sao chép $label.')));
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
        title: const Text('Ca thi LAN'),
        actions: [
          if (exam != null)
            IconButton(
              tooltip: 'Tạo ca thi khác',
              onPressed: _creating ? null : _resetSession,
              icon: const Icon(Icons.add_circle_outline),
            ),
          IconButton(
            key: const Key('teacherExportPdf'),
            tooltip: 'Xuất PDF',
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
            tooltip: 'Xuất CSV',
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
      body: SafeArea(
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
                        ? 'Mở ca thi trên mạng LAN.'
                        : 'Ca thi ${exam.joinCode} đang mở.',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tạo ca, in mã QR cho thí sinh, theo dõi vào thi và nộp bài, '
                    'gửi lệnh tạm dừng/gia hạn và xuất kết quả đã ký.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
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
                      color: AppColors.teal,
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
                    'Máy chủ và đề thi',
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
                      decoration: const InputDecoration(
                        labelText: 'Địa chỉ máy chủ',
                        hintText: '192.168.1.10',
                        prefixIcon: Icon(Icons.lan_outlined),
                      ),
                      validator: (value) =>
                          (value ?? '').trim().isEmpty ? 'Nhập địa chỉ' : null,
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
                      decoration: const InputDecoration(
                        labelText: 'Cổng',
                        prefixIcon: Icon(Icons.settings_ethernet),
                      ),
                      validator: (value) => (int.tryParse(value ?? '') ?? 0) > 0
                          ? null
                          : 'Cổng sai',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('teacherTitle'),
                controller: _titleController,
                enabled: !_creating,
                decoration: const InputDecoration(
                  labelText: 'Tên ca thi',
                  prefixIcon: Icon(Icons.assignment_outlined),
                ),
                validator: (value) =>
                    (value ?? '').trim().isEmpty ? 'Nhập tên ca thi' : null,
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 720;
                  final fields = <Widget>[
                    _NumberField(
                      key: const Key('teacherGroups'),
                      controller: _groupsController,
                      label: 'Số nhóm',
                      icon: Icons.tag,
                      enabled: !_creating,
                      min: 1,
                      max: 100,
                    ),
                    _NumberField(
                      key: const Key('teacherGroupSize'),
                      controller: _groupSizeController,
                      label: 'Từ/nhóm',
                      icon: Icons.short_text,
                      enabled: !_creating,
                      min: 1,
                      max: 20,
                    ),
                    _NumberField(
                      key: const Key('teacherWpm'),
                      controller: _wpmController,
                      label: 'Tốc độ (WPM)',
                      icon: Icons.speed,
                      enabled: !_creating,
                      min: 5,
                      max: 40,
                      helperText: '1 WPM ≈ 5 chữ/phút',
                    ),
                    _NumberField(
                      key: const Key('teacherDuration'),
                      controller: _durationController,
                      label: 'Thời gian (phút)',
                      icon: Icons.timer_outlined,
                      enabled: !_creating,
                      min: 1,
                      max: 180,
                    ),
                    _NumberField(
                      key: const Key('teacherFrequency'),
                      controller: _frequencyController,
                      label: 'Âm sắc (Hz)',
                      icon: Icons.graphic_eq,
                      enabled: !_creating,
                      min: 300,
                      max: 1000,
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
                'Kiểu chữ số',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<NumeralStyle>(
                key: const Key('teacherNumeralStyle'),
                segments: const [
                  ButtonSegment(
                    value: NumeralStyle.full,
                    label: Text('Số đầy đủ'),
                  ),
                  ButtonSegment(
                    value: NumeralStyle.abbreviated,
                    label: Text('Số tắt'),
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
                title: const Text('Giãn cách Farnsworth'),
                subtitle: const Text(
                  'Giữ tốc độ ký tự, nới khoảng nghỉ cho người mới.',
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
                    label: 'Tốc độ hiệu dụng',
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
                      'Danh sách thí sinh (SBD, họ tên)',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _creating ? null : _pasteRoster,
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Dán CSV'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Mỗi dòng “SBD,Họ tên”. Để trống nếu cho phép thí sinh tự nhập '
                'SBD khi vào thi.',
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
                      ? '${preview.count} thí sinh'
                      : 'Không giới hạn danh sách',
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
                    _creating ? 'Đang tạo ca thi…' : 'Tạo ca thi trên máy chủ',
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
      setState(() => _error = 'Bộ nhớ tạm không có nội dung CSV.');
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
                      label: const Text('Bắt đầu'),
                    ),
                    if (status?.paused ?? false)
                      FilledButton.icon(
                        key: const Key('teacherResume'),
                        onPressed: _sending || finished
                            ? null
                            : () => _send(ExamCommand.resume),
                        icon: const Icon(Icons.play_circle_outline),
                        label: const Text('Tiếp tục'),
                      )
                    else
                      OutlinedButton.icon(
                        key: const Key('teacherPause'),
                        onPressed: _sending || finished
                            ? null
                            : () => _send(ExamCommand.pause),
                        icon: const Icon(Icons.pause_circle_outline),
                        label: const Text('Tạm dừng'),
                      ),
                    OutlinedButton.icon(
                      key: const Key('teacherExtend'),
                      onPressed: _sending || finished ? null : _extend,
                      icon: const Icon(Icons.more_time),
                      label: const Text('Gia hạn'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('teacherAnnounce'),
                      onPressed: _sending || finished ? null : _announce,
                      icon: const Icon(Icons.campaign_outlined),
                      label: const Text('Thông báo'),
                    ),
                    FilledButton.icon(
                      key: const Key('teacherFinish'),
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.colorScheme.error,
                        foregroundColor: theme.colorScheme.onError,
                      ),
                      onPressed: _sending || finished ? null : _finish,
                      icon: const Icon(Icons.flag_outlined),
                      label: const Text('Kết thúc'),
                    ),
                    IconButton.filledTonal(
                      key: const Key('teacherRefresh'),
                      tooltip: 'Cập nhật ngay',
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
                          ? 'Tự cập nhật mỗi 3 giây'
                          : 'Đã tắt tự cập nhật',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (_lastRefresh != null)
                      Text(
                        'Cập nhật ${_hhmmss(_lastRefresh!)}',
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.lan, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              'Mã vào thi',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            if (status?.finishedAt != null)
              const Chip(
                avatar: Icon(Icons.flag_outlined, size: 16),
                label: Text('Đã kết thúc'),
              )
            else if (status?.paused ?? false)
              const Chip(
                avatar: Icon(Icons.pause, size: 16),
                label: Text('Đang tạm dừng'),
              )
            else
              const Chip(
                avatar: Icon(Icons.circle, size: 12),
                label: Text('Đang mở'),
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
                '${status?.spec.groups ?? 0} nhóm × '
                '${status?.spec.groupSize ?? 0} từ',
              ),
            ),
            Chip(
              label: Text(
                '${formatSpeed(status?.spec.wpm ?? 0)} · '
                '${(status?.spec.frequencyHz ?? 0).round()} Hz',
              ),
            ),
            Chip(label: Text('${status?.spec.durationMinutes ?? 0} phút')),
            if (status?.rosterEnforced ?? false)
              const Chip(
                avatar: Icon(Icons.verified_user_outlined, size: 16),
                label: Text('Theo danh sách'),
              ),
            if (status?.endsAt != null)
              Chip(
                avatar: const Icon(Icons.timer_outlined, size: 16),
                label: Text('Hết giờ ${_hhmm(status!.endsAt!)}'),
              ),
          ],
        ),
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
              tooltip: 'Sao chép liên kết',
              onPressed: () => _copy(exam.joinUri, 'liên kết ca thi'),
              icon: const Icon(Icons.copy, size: 20),
            ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Text(
            'Thông tin kết nối lại',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            _CopyRow(
              label: 'Mã ca thi',
              value: exam.joinCode,
              onCopy: () => _copy(exam.joinCode, 'mã ca thi'),
            ),
            _CopyRow(
              label: 'Mã giáo viên',
              value: exam.teacherToken,
              onCopy: () => _copy(exam.teacherToken, 'mã giáo viên'),
            ),
            _CopyRow(
              label: 'Máy chủ',
              value: exam.baseUri.toString(),
              onCopy: () => _copy('${exam.baseUri}', 'địa chỉ máy chủ'),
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
            'Quét để vào ca thi',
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
          label: 'Thí sinh',
          value: '$total',
          icon: Icons.groups_outlined,
          color: Theme.of(context).colorScheme.primary,
        ),
        _StatTile(
          label: 'Đã vào',
          value: '${status?.joinedCount ?? 0}',
          icon: Icons.login,
          color: AppColors.teal,
        ),
        _StatTile(
          label: 'Đã nộp',
          value: '${status?.submittedCount ?? 0}',
          icon: Icons.upload_file,
          color: AppColors.green,
        ),
        _StatTile(
          label: 'Điểm TB',
          value: average == null ? '—' : average.toStringAsFixed(1),
          icon: Icons.insights,
          color: AppColors.amber,
        ),
        _StatTile(
          label: 'Mất focus',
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
                  'Danh sách thí sinh',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  '${candidates.where((row) => row.hasSubmitted).length}/'
                  '${candidates.length} đã nộp',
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
                  'Chưa có thí sinh. Danh sách sẽ xuất hiện khi thí sinh vào '
                  'thi hoặc khi bạn nạp roster trước.',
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
                      columns: const [
                        DataColumn(label: Text('SBD')),
                        DataColumn(label: Text('Họ tên')),
                        DataColumn(label: Text('Vào thi')),
                        DataColumn(label: Text('Nộp bài')),
                        DataColumn(label: Text('Điểm')),
                        DataColumn(label: Text('Chữ ký')),
                        DataColumn(label: Text('Focus')),
                        DataColumn(label: Text('Phúc khảo')),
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
                                  child: const Text('Xem'),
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
      title: const Text('Gia hạn ca thi'),
      content: TextField(
        key: const Key('teacherExtendMinutes'),
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(
          labelText: 'Số phút gia hạn',
          helperText: 'Từ 1 đến 120 phút',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            final value = int.tryParse(_controller.text);
            if (value == null || value < 1 || value > 120) return;
            Navigator.of(context).pop(value);
          },
          child: const Text('Gia hạn'),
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
      title: const Text('Thông báo tới thí sinh'),
      content: TextField(
        key: const Key('teacherAnnouncement'),
        controller: _controller,
        autofocus: true,
        minLines: 3,
        maxLines: 5,
        maxLength: 500,
        decoration: const InputDecoration(
          labelText: 'Nội dung thông báo',
          hintText: 'Ví dụ: Còn 5 phút, kiểm tra bài làm.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isEmpty) return;
            Navigator.of(context).pop(text);
          },
          child: const Text('Gửi'),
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
                  row.name.isEmpty ? 'Chưa có tên' : row.name,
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
                label: row.hasJoined ? 'Đã vào' : 'Chưa vào',
                active: row.hasJoined,
              ),
              _MiniStatus(
                label: row.hasSubmitted ? 'Đã nộp' : 'Chưa nộp',
                active: row.hasSubmitted,
              ),
              if (row.joinedAt != null)
                Text(
                  'vào ${_TeacherScreenState._hhmm(row.joinedAt!)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (row.focusLosses > 0)
                Text(
                  'mất focus ${row.focusLosses}',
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
                child: const Text('Phúc khảo'),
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
      message: row.verified ? 'Chữ ký Ed25519 hợp lệ' : 'Chữ ký không hợp lệ',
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
          tooltip: 'Sao chép $label',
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
                  ? 'Thí sinh ${detail.candidateNo}'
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
                          ? 'Chưa nộp'
                          : 'Nộp ${_TeacherScreenState._hhmmss(detail.submittedAt!)}',
                    ),
                  ),
                  Chip(
                    avatar: Icon(
                      result?.verified == true ? Icons.verified : Icons.gpp_bad,
                      size: 16,
                    ),
                    label: Text(
                      result == null
                          ? 'Không có chữ ký'
                          : (result.verified
                                ? 'Chữ ký hợp lệ'
                                : 'Chữ ký không hợp lệ'),
                    ),
                  ),
                  if (detail.focusLosses > 0)
                    Chip(
                      avatar: const Icon(Icons.visibility_off, size: 16),
                      label: Text('Mất focus ${detail.focusLosses} lần'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              _SectionTitle('Đáp án của máy chủ'),
              SelectableText(
                detail.answer,
                key: const Key('reviewAnswer'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              ),
              const SizedBox(height: 16),
              _SectionTitle('Bài làm của thí sinh'),
              SelectableText(
                detail.input.isEmpty ? '(bỏ trống)' : detail.input,
                key: const Key('reviewInput'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15),
              ),
              const SizedBox(height: 16),
              _SectionTitle('Đối chiếu từng ký tự'),
              _DiffView(diff: detail.diff),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: const [
                  _LegendDot(color: AppColors.green, label: 'Đúng'),
                  _LegendDot(color: AppColors.red, label: 'Sai / thừa'),
                  _LegendDot(color: AppColors.amber, label: 'Thiếu'),
                ],
              ),
              const SizedBox(height: 16),
              _SectionTitle('Nhật ký của thí sinh'),
              if (detail.audit.isEmpty)
                Text(
                  'Chưa có sự kiện.',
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
              const SnackBar(content: Text('Đã sao chép đáp án.')),
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép đáp án'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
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
      return const Text('Không có dữ liệu đối chiếu.');
    }
    return Wrap(
      spacing: 3,
      runSpacing: 6,
      children: [
        for (final segment in diff)
          Tooltip(
            message: switch (segment.kind) {
              DiffKind.match => 'Đúng',
              DiffKind.substitution =>
                'Nghe ${segment.expected} nhưng nhập ${segment.input}',
              DiffKind.missing => 'Thiếu ${segment.expected}',
              DiffKind.extra => 'Thừa ${segment.input}',
              DiffKind.transposition =>
                'Đảo thứ tự ${segment.expected} → ${segment.input}',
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
    DiffKind.missing || DiffKind.transposition => AppColors.amber,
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
      'exam.join' => (Icons.login, 'Vào thi', AppColors.teal),
      'exam.submit' => (Icons.upload_file, 'Nộp bài', AppColors.green),
      'exam.review' => (
        Icons.fact_check_outlined,
        'Phúc khảo',
        AppColors.amber,
      ),
      'client.exam.focus_lost' => (
        Icons.visibility_off,
        'Mất focus',
        AppColors.red,
      ),
      'client.exam.focus_resumed' => (
        Icons.visibility,
        'Quay lại',
        AppColors.teal,
      ),
      'exam.command_ack' => (
        Icons.check_circle_outline,
        'Xác nhận lệnh',
        AppColors.teal,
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
      title: Text('Báo cáo PDF ca thi $joinCode'),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Đã lưu báo cáo kết quả kèm chữ ký và số lần mất focus:',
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
              const SnackBar(content: Text('Đã sao chép đường dẫn PDF.')),
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép đường dẫn'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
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
      title: Text('Kết quả ca thi $joinCode'),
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
          child: const Text('Đóng'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: csv));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Đã sao chép CSV vào bộ nhớ tạm.')),
            );
          },
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép CSV'),
        ),
      ],
    );
  }
}
