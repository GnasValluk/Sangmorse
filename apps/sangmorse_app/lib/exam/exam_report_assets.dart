import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exam_report.dart';
import 'teacher_client.dart';

const String _regularFontAsset = 'assets/fonts/BeVietnamPro-Regular.ttf';
const String _boldFontAsset = 'assets/fonts/BeVietnamPro-Bold.ttf';

/// Builds the report with the bundled Be Vietnam Pro font so names keep their
/// Vietnamese diacritics. [bundle] is injectable for tests.
Future<Uint8List> buildExamReportPdfFromAssets(
  TeacherStatus status, {
  AssetBundle? bundle,
  DateTime? generatedAt,
}) async {
  final assets = bundle ?? rootBundle;
  final regular = pw.Font.ttf(await assets.load(_regularFontAsset));
  final bold = pw.Font.ttf(await assets.load(_boldFontAsset));
  return buildExamReportPdf(
    status: status,
    regularFont: regular,
    boldFont: bold,
    generatedAt: generatedAt,
  );
}
