/// Parses `INSERT INTO … VALUES …` statements into row maps for the import
/// dialog.
///
/// Only literal values are supported (strings, numbers, booleans, NULL, and
/// `::type` casts). Other statements in a dump (`SET`, `CREATE TABLE`, …) are
/// ignored so pasting a whole `.sql` file works; expressions inside `VALUES`
/// (e.g. `now()`) are kept as their raw text.
library;

/// Thrown when the SQL input contains no usable `INSERT` statements.
class SqlImportParseException implements Exception {
  const SqlImportParseException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Extracts the rows inserted by [sql].
///
/// [tableColumns] is used for statements that omit the column list, so those
/// values map onto the target table in catalogue order.
List<Map<String, dynamic>> parseSqlInsertRows(
  String sql, {
  List<String>? tableColumns,
}) {
  final statements = _splitStatements(_stripComments(sql));
  final rows = <Map<String, dynamic>>[];
  var insertCount = 0;

  for (final statement in statements) {
    final trimmed = statement.trim();
    if (trimmed.isEmpty) continue;
    final match = _insertPattern.firstMatch(trimmed);
    if (match == null) continue;
    insertCount++;

    final rawColumns = match.group(1)?.trim();
    final columns = rawColumns == null || rawColumns.isEmpty
        ? tableColumns
        : _splitTopLevel(rawColumns)
            .map((column) => _unquoteIdentifier(column.trim()))
            .toList();
    if (columns == null || columns.isEmpty) {
      throw const SqlImportParseException(
        'INSERT statements without a column list need a target table with '
        'known columns.',
      );
    }

    final valuesPart = match.group(2)!;
    for (final tuple in _splitTuples(valuesPart)) {
      final values =
          _splitTopLevel(tuple).map((value) => _parseLiteral(value)).toList();
      if (values.length != columns.length) {
        throw SqlImportParseException(
          'Column/value count mismatch: ${columns.length} columns but '
          '${values.length} values in "$trimmed".',
        );
      }
      rows.add(<String, dynamic>{
        for (var i = 0; i < columns.length; i++) columns[i]: values[i],
      });
    }
  }

  if (insertCount == 0) {
    throw const SqlImportParseException(
      'No INSERT statements were found. Use '
      'INSERT INTO table (columns) VALUES (...);',
    );
  }
  return rows;
}

final RegExp _insertPattern = RegExp(
  r'^insert\s+(?:into\s+)?[^\s(]+\s*(?:\(([^)]*)\))?\s*values\s*([\s\S]+)$',
  caseSensitive: false,
);

/// Removes `--` and `/* */` comments without touching quoted text.
String _stripComments(String sql) {
  final out = StringBuffer();
  var i = 0;
  while (i < sql.length) {
    final char = sql[i];
    if (char == "'" || char == '"' || char == '`') {
      final quote = char;
      out.write(char);
      i++;
      while (i < sql.length) {
        out.write(sql[i]);
        if (sql[i] == quote) {
          if (i + 1 < sql.length && sql[i + 1] == quote) {
            out.write(sql[i + 1]);
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (char == '-' && i + 1 < sql.length && sql[i + 1] == '-') {
      while (i < sql.length && sql[i] != '\n') {
        i++;
      }
      continue;
    }
    if (char == '/' && i + 1 < sql.length && sql[i + 1] == '*') {
      i += 2;
      while (i + 1 < sql.length && !(sql[i] == '*' && sql[i + 1] == '/')) {
        i++;
      }
      i += 2;
      continue;
    }
    out.write(char);
    i++;
  }
  return out.toString();
}

List<String> _splitStatements(String sql) {
  final statements = <String>[];
  final buffer = StringBuffer();
  var i = 0;
  while (i < sql.length) {
    final char = sql[i];
    if (char == "'" || char == '"' || char == '`') {
      final quote = char;
      buffer.write(char);
      i++;
      while (i < sql.length) {
        buffer.write(sql[i]);
        if (sql[i] == quote) {
          if (i + 1 < sql.length && sql[i + 1] == quote) {
            buffer.write(sql[i + 1]);
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (char == ';') {
      statements.add(buffer.toString());
      buffer.clear();
      i++;
      continue;
    }
    buffer.write(char);
    i++;
  }
  if (buffer.toString().trim().isNotEmpty) statements.add(buffer.toString());
  return statements;
}

/// Splits `a, b, c` on commas outside quotes and parentheses.
List<String> _splitTopLevel(String text) {
  final parts = <String>[];
  final buffer = StringBuffer();
  var depth = 0;
  var i = 0;
  while (i < text.length) {
    final char = text[i];
    if (char == "'" || char == '"' || char == '`') {
      final quote = char;
      buffer.write(char);
      i++;
      while (i < text.length) {
        buffer.write(text[i]);
        if (text[i] == quote) {
          if (i + 1 < text.length && text[i + 1] == quote) {
            buffer.write(text[i + 1]);
            i += 2;
            continue;
          }
          i++;
          break;
        }
        i++;
      }
      continue;
    }
    if (char == '(' || char == '[') depth++;
    if (char == ')' || char == ']') depth--;
    if (char == ',' && depth == 0) {
      parts.add(buffer.toString().trim());
      buffer.clear();
      i++;
      continue;
    }
    buffer.write(char);
    i++;
  }
  final last = buffer.toString().trim();
  if (last.isNotEmpty) parts.add(last);
  return parts;
}

/// Splits `(1, 'a'), (2, 'b')` into `1, 'a'` and `2, 'b'`.
List<String> _splitTuples(String valuesPart) {
  final tuples = <String>[];
  var depth = 0;
  var start = -1;
  var i = 0;
  while (i < valuesPart.length) {
    final char = valuesPart[i];
    if (char == "'" || char == '"' || char == '`') {
      final quote = char;
      i++;
      while (i < valuesPart.length) {
        if (valuesPart[i] == quote) {
          if (i + 1 < valuesPart.length && valuesPart[i + 1] == quote) {
            i += 2;
            continue;
          }
          break;
        }
        i++;
      }
      i++;
      continue;
    }
    if (char == '(') {
      depth++;
      if (depth == 1) start = i + 1;
    } else if (char == ')') {
      depth--;
      if (depth == 0 && start >= 0) {
        tuples.add(valuesPart.substring(start, i));
        start = -1;
      }
    }
    i++;
  }
  if (tuples.isEmpty) {
    throw const SqlImportParseException(
      'VALUES must contain at least one parenthesised row.',
    );
  }
  return tuples;
}

String _unquoteIdentifier(String identifier) {
  final text = identifier.trim();
  if (text.length >= 2 &&
      ((text.startsWith('"') && text.endsWith('"')) ||
          (text.startsWith('`') && text.endsWith('`')) ||
          (text.startsWith('[') && text.endsWith(']')))) {
    return text.substring(1, text.length - 1);
  }
  return text;
}

final RegExp _stringLiteral =
    RegExp(r"^(?:[EeNn])?'((?:[^']|'')*)'(?:\s*::[\w\s.\[\]\x22]+)?$");
final RegExp _quotedLiteral = RegExp(r'^"((?:[^"]|"")*)"$');
final RegExp _integerLiteral = RegExp(r'^(-?\d+)(?:\s*::[\w\s.\[\]]+)?$');
final RegExp _numberLiteral =
    RegExp(r'^(-?\d+\.\d+(?:[eE][+-]?\d+)?)(?:\s*::[\w\s.\[\]]+)?$');

dynamic _parseLiteral(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final lower = text.toLowerCase();
  if (lower == 'null') return null;
  if (lower == 'true') return true;
  if (lower == 'false') return false;

  final string = _stringLiteral.firstMatch(text);
  if (string != null) return string.group(1)!.replaceAll("''", "'");
  final quoted = _quotedLiteral.firstMatch(text);
  if (quoted != null) return quoted.group(1)!.replaceAll('""', '"');
  final integer = _integerLiteral.firstMatch(text);
  if (integer != null) return int.tryParse(integer.group(1)!);
  final number = _numberLiteral.firstMatch(text);
  if (number != null) return double.tryParse(number.group(1)!);

  // Expressions such as now() or ARRAY[...] are kept verbatim.
  return text;
}
