import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Saves [bytes] under the user documents directory and returns the full path.
///
/// The report is written to `sangmorse/reports/` so the teacher can find it with
/// the system file manager on Windows and Android.
Future<String> saveReportToDocuments(
  Uint8List bytes,
  String fileName,
) async {
  final directory = await getApplicationDocumentsDirectory();
  final folder = Directory(
    '${directory.path}${Platform.pathSeparator}sangmorse'
    '${Platform.pathSeparator}reports',
  );
  await folder.create(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
