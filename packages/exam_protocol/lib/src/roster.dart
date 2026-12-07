/// Candidate rosters for LAN exams, including CSV import.
library;

/// One candidate listed by the teacher before the exam starts.
final class RosterEntry {
  /// Creates a roster entry.
  const RosterEntry({required this.candidateNo, this.name = ''});

  /// Creates an entry from JSON.
  factory RosterEntry.fromJson(Map<String, Object?> json) {
    final candidateNo = (json['candidateNo'] ?? '').toString().trim();
    if (candidateNo.isEmpty) {
      throw const FormatException('candidateNo must be a non-empty string');
    }
    return RosterEntry(
      candidateNo: candidateNo,
      name: (json['name'] ?? '').toString().trim(),
    );
  }

  /// Student number used to join (`SBD`).
  final String candidateNo;

  /// Display name; may be empty when the roster only has numbers.
  final String name;

  /// Serializes the entry for the wire and teacher status.
  Map<String, Object?> toJson() => {'candidateNo': candidateNo, 'name': name};
}

/// Parses a teacher roster from CSV.
///
/// The first column is the candidate number and the optional second column is
/// the name. A header row (`candidateNo,name`, `SBD,Họ tên`, …) is skipped.
/// Fields may be quoted with `"` and embedded quotes are written as `""`.
///
/// Throws [FormatException] for an unterminated quote, a missing candidate
/// number, a duplicate number, or more than [maxCandidates] rows.
List<RosterEntry> parseCandidateCsv(String csv, {int maxCandidates = 500}) {
  final text = csv.startsWith('\uFEFF') ? csv.substring(1) : csv;
  final rows = _parseCsvRows(text);
  final entries = <RosterEntry>[];
  final seen = <String>{};
  var first = true;

  for (final row in rows) {
    final cells = [for (final cell in row) cell.trim()];
    if (cells.every((cell) => cell.isEmpty)) continue;
    if (first) {
      first = false;
      if (_isHeader(cells)) continue;
    }

    final candidateNo = cells.first;
    if (candidateNo.isEmpty) {
      throw const FormatException('candidateNo must not be empty');
    }
    if (candidateNo.length > 32) {
      throw FormatException('candidateNo is too long: $candidateNo');
    }
    final name = cells.length > 1 ? cells[1] : '';
    if (name.length > 120) {
      throw FormatException('candidate name is too long for $candidateNo');
    }
    if (!seen.add(candidateNo)) {
      throw FormatException('duplicate candidateNo: $candidateNo');
    }
    entries.add(RosterEntry(candidateNo: candidateNo, name: name));
    if (entries.length > maxCandidates) {
      throw FormatException('roster is larger than $maxCandidates candidates');
    }
  }

  return List.unmodifiable(entries);
}

bool _isHeader(List<String> cells) {
  final key = cells.first.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
  return key == 'candidateno' ||
      key == 'sbd' ||
      key == 'sobaodanh' ||
      key == 'sốbáodanh' ||
      key == 'no' ||
      key == 'number' ||
      key == 'id';
}

List<List<String>> _parseCsvRows(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var index = 0;

  void endField() {
    row.add(field.toString());
    field.clear();
  }

  void endRow() {
    endField();
    rows.add(row);
    row = <String>[];
  }

  while (index < input.length) {
    final char = input[index];
    if (inQuotes) {
      if (char == '"') {
        if (index + 1 < input.length && input[index + 1] == '"') {
          field.write('"');
          index += 2;
          continue;
        }
        inQuotes = false;
        index++;
        continue;
      }
      field.write(char);
      index++;
      continue;
    }

    if (char == '"') {
      inQuotes = true;
      index++;
      continue;
    }
    if (char == ',') {
      endField();
      index++;
      continue;
    }
    if (char == '\r' || char == '\n') {
      endRow();
      index +=
          char == '\r' && index + 1 < input.length && input[index + 1] == '\n'
          ? 2
          : 1;
      continue;
    }
    field.write(char);
    index++;
  }

  if (inQuotes) {
    throw const FormatException('unterminated quoted CSV field');
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    endRow();
  }
  return rows;
}
