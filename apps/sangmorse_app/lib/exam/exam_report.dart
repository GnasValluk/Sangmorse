import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'teacher_client.dart';

const PdfColor _navy = PdfColor.fromInt(0xFF0B1F33);
const PdfColor _purple = PdfColor.fromInt(0xFF6D28D9);
const PdfColor _green = PdfColor.fromInt(0xFF2E7D32);
const PdfColor _amber = PdfColor.fromInt(0xFFF9A825);
const PdfColor _red = PdfColor.fromInt(0xFFC62828);

/// Builds a printable A4 results report for one exam.
///
/// Pass [regularFont] and [boldFont] to embed a Unicode font such as Be
/// Vietnam Pro; without them the PDF falls back to Helvetica, which only
/// covers Latin-1 and cannot render Vietnamese diacritics.
Future<Uint8List> buildExamReportPdf({
  required TeacherStatus status,
  pw.Font? regularFont,
  pw.Font? boldFont,
  DateTime? generatedAt,
}) async {
  final regular = regularFont ?? pw.Font.helvetica();
  final bold = boldFont ?? pw.Font.helveticaBold();
  final created = generatedAt ?? DateTime.now();
  final document = pw.Document(
    title: 'Báo cáo ca thi ${status.joinCode}',
    author: 'Sangmorse',
    creator: 'Sangmorse',
    subject: status.spec.title,
  );

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 28, 32, 28),
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      header: (context) => context.pageNumber == 1
          ? pw.SizedBox()
          : pw.Container(
              alignment: pw.Alignment.centerRight,
              margin: const pw.EdgeInsets.only(bottom: 8),
              child: pw.Text(
                'Sangmorse · Ca thi ${status.joinCode}',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey600,
                ),
              ),
            ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 10),
        child: pw.Text(
          'Sangmorse · Trang ${context.pageNumber}/${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ),
      build: (context) => [
        _titleBlock(status),
        pw.SizedBox(height: 14),
        _statsRow(status),
        pw.SizedBox(height: 18),
        _candidateTable(status),
        pw.SizedBox(height: 16),
        pw.Text(
          'Kết quả được máy chủ LAN chấm và ký Ed25519. Chữ ký "Sai" nghĩa là '
          'bản ghi đã bị sửa hoặc khóa công khai không khớp.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Xuất lúc ${_dateTime(created)} · '
          '${status.candidates.length} thí sinh · '
          '${status.submittedCount} đã nộp',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ],
    ),
  );

  return document.save();
}

pw.Widget _titleBlock(TeacherStatus status) {
  return pw.Container(
    padding: const pw.EdgeInsets.all(16),
    decoration: const pw.BoxDecoration(
      color: _navy,
      borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'SANGMORSE · BÁO CÁO CA THI',
          style: pw.TextStyle(
            fontSize: 9,
            letterSpacing: 1.4,
            color: const PdfColor.fromInt(0xFF8FD9D1),
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Text(
          status.spec.title.isEmpty
              ? 'Ca thi ${status.joinCode}'
              : status.spec.title,
          style: pw.TextStyle(
            fontSize: 20,
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Mã vào thi ${status.joinCode} · ${_dateTime(status.createdAt)}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey300),
        ),
        pw.SizedBox(height: 10),
        pw.Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            _titleFact(
              'Đề',
              '${status.spec.groups} nhóm × ${status.spec.groupSize} ký tự',
            ),
            _titleFact(
              'Tốc độ',
              '${status.spec.wpm.round()} WPM'
                  '${status.spec.farnsworthWpm == null ? '' : ' · Farnsworth ${status.spec.farnsworthWpm!.round()}'}',
            ),
            _titleFact('Thời lượng', '${status.spec.durationMinutes} phút'),
            _titleFact('Âm sắc', '${status.spec.frequencyHz.round()} Hz'),
            _titleFact(
              'Bắt đầu',
              status.startedAt == null ? '—' : _dateTime(status.startedAt!),
            ),
            _titleFact(
              'Kết thúc',
              status.finishedAt == null
                  ? 'Đang mở'
                  : _dateTime(status.finishedAt!),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _titleFact(String label, String value) {
  return pw.RichText(
    text: pw.TextSpan(
      children: [
        pw.TextSpan(
          text: '$label: ',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey400),
        ),
        pw.TextSpan(
          text: value,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.white),
        ),
      ],
    ),
  );
}

pw.Widget _statsRow(TeacherStatus status) {
  final average = status.averageScore;
  return pw.Row(
    children: [
      _statBox('Thí sinh', '${status.candidates.length}', _purple),
      pw.SizedBox(width: 8),
      _statBox('Đã vào', '${status.joinedCount}', _purple),
      pw.SizedBox(width: 8),
      _statBox('Đã nộp', '${status.submittedCount}', _green),
      pw.SizedBox(width: 8),
      _statBox(
        'Điểm TB',
        average == null ? '—' : average.toStringAsFixed(1),
        _amber,
      ),
      pw.SizedBox(width: 8),
      _statBox('Mất focus', '${status.focusLosses}', _red),
    ],
  );
}

pw.Widget _statBox(String label, String value, PdfColor color) {
  return pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: pw.BoxDecoration(
        color: PdfColor(color.red, color.green, color.blue, 0.08),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(
          color: PdfColor(color.red, color.green, color.blue, 0.4),
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
          ),
          pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    ),
  );
}

pw.Widget _candidateTable(TeacherStatus status) {
  return pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    columnWidths: const {
      0: pw.FixedColumnWidth(32),
      1: pw.FlexColumnWidth(2.6),
      2: pw.FixedColumnWidth(46),
      3: pw.FixedColumnWidth(46),
      4: pw.FixedColumnWidth(38),
      5: pw.FixedColumnWidth(56),
      6: pw.FixedColumnWidth(40),
    },
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _navy),
        children: [
          for (final label in const [
            'SBD',
            'Họ tên',
            'Vào thi',
            'Nộp bài',
            'Điểm',
            'Chữ ký',
            'Focus',
          ])
            _cell(
              label,
              bold: true,
              color: PdfColors.white,
              align: pw.TextAlign.center,
            ),
        ],
      ),
      for (var index = 0; index < status.candidates.length; index++)
        _candidateRow(status.candidates[index], index),
    ],
  );
}

pw.TableRow _candidateRow(TeacherCandidate row, int index) {
  return pw.TableRow(
    decoration: pw.BoxDecoration(
      color: index.isEven ? PdfColors.white : PdfColors.grey50,
    ),
    children: [
      _cell(row.candidateNo, align: pw.TextAlign.center),
      _cell(row.name.isEmpty ? '—' : row.name),
      _cell(_hhmm(row.joinedAt), align: pw.TextAlign.center),
      _cell(_hhmm(row.submittedAt), align: pw.TextAlign.center),
      _cell(
        row.score == null ? '—' : '${row.score}',
        bold: true,
        color: _scoreColor(row.score),
        align: pw.TextAlign.center,
      ),
      _cell(
        row.result == null ? '—' : (row.result!.verified ? 'Hợp lệ' : 'Sai'),
        color: row.result == null
            ? PdfColors.grey600
            : (row.result!.verified ? _green : _red),
        align: pw.TextAlign.center,
      ),
      _cell(
        row.focusLosses == 0 ? '—' : '${row.focusLosses}',
        color: row.focusLosses == 0 ? PdfColors.grey600 : _red,
        align: pw.TextAlign.center,
      ),
    ],
  );
}

pw.Widget _cell(
  String text, {
  bool bold = false,
  PdfColor? color,
  pw.TextAlign align = pw.TextAlign.left,
}) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
    child: pw.Text(
      text,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color ?? PdfColors.black,
      ),
    ),
  );
}

PdfColor _scoreColor(int? score) {
  if (score == null) return PdfColors.grey600;
  if (score >= 90) return _green;
  if (score >= 60) return _amber;
  return _red;
}

String _hhmm(DateTime? time) {
  if (time == null) return '—';
  final local = time.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

String _dateTime(DateTime time) {
  final local = time.toLocal();
  return '${_two(local.day)}/${_two(local.month)}/${local.year} '
      '${_two(local.hour)}:${_two(local.minute)}';
}

String _two(int value) => value.toString().padLeft(2, '0');
