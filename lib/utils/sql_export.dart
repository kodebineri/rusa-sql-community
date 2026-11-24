/// Serializes rows into `INSERT INTO … VALUES …;` statements.
///
/// This is the inverse of `parseSqlInsertRows`: the output can be pasted back
/// into the Import dialog, or run in a SQL client. One statement is emitted per
/// row so a large result never becomes a single huge statement.
library;

import 'dart:convert';

/// Builds INSERT statements for [rows].
///
/// [columns] is the column order, normally the union of every row's keys.
/// Missing keys are written as `NULL`.
String buildSqlInsertStatements(
  String table,
  Iterable<String> columns,
  Iterable<Map<String, dynamic>> rows,
) {
  final columnList = columns.toList();
  if (columnList.isEmpty || rows.isEmpty) return '';
  final names = columnList.map(_sqlIdentifier).join(', ');
  final target = _sqlIdentifier(table);
  final buffer = StringBuffer();
  for (final row in rows) {
    final values = columnList
        .map((key) => _sqlLiteral(row.containsKey(key) ? row[key] : null))
        .join(', ');
    buffer.writeln('INSERT INTO $target ($names) VALUES ($values);');
  }
  return buffer.toString().trimRight();
}

/// Bare identifiers work on both PostgreSQL and MySQL; quote only when the
/// name needs it (spaces, reserved words, mixed case, …).
String _sqlIdentifier(String name) =>
    RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)
        ? name
        : '"${name.replaceAll('"', '""')}"';

String _sqlLiteral(Object? value) {
  if (value == null) return 'NULL';
  if (value is bool) return value ? 'TRUE' : 'FALSE';
  if (value is num) return '$value';
  if (value is DateTime) return _sqlString(value.toIso8601String());
  if (value is Map || value is List) {
    // Keep nested data as JSON text, the same representation CSV uses.
    return _sqlString(jsonEncode(value));
  }
  return _sqlString('$value');
}

String _sqlString(String text) => "'${text.replaceAll("'", "''")}'";
