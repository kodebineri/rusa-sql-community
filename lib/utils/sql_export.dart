/// Serializes rows into `INSERT INTO … VALUES …;` statements.
///
/// This is the inverse of `parseSqlInsertRows`: the output can be pasted back
/// into the Import dialog, or run in a SQL client. One statement is emitted per
/// row so a large result never becomes a single huge statement.
library;

import 'dart:convert';

import '../models/sql_models.dart';

/// Builds INSERT statements for [rows].
///
/// [columns] is the column order, normally the union of every row's keys.
/// Missing keys are written as `NULL`.
///
/// This is the in-memory convenience wrapper. The export dialog uses
/// [sqlInsertStatement] per row inside a stream, so a large export never builds
/// the whole string at once (see `lib/services/row_exporter.dart`).
String buildSqlInsertStatements(
  String table,
  Iterable<String> columns,
  Iterable<Map<String, dynamic>> rows, {
  SqlDialect dialect = SqlDialect.postgres,
}) {
  final columnList = columns.toList();
  if (columnList.isEmpty || rows.isEmpty) return '';
  return rows
      .map((row) => sqlInsertStatement(table, columnList, row, dialect: dialect))
      .join('\n');
}

/// One `INSERT INTO … VALUES (…);` statement for a single [row].
///
/// Shared by the joined-up [buildSqlInsertStatements] above and the streamed
/// exporter, so both produce byte-identical output.
String sqlInsertStatement(
  String table,
  List<String> columns,
  Map<String, dynamic> row, {
  SqlDialect dialect = SqlDialect.postgres,
}) {
  if (columns.isEmpty) return '';
  final names = columns.map((c) => sqlIdentifier(c, dialect)).join(', ');
  final target = sqlIdentifier(table, dialect);
  final values = columns
      .map((key) => sqlLiteral(row.containsKey(key) ? row[key] : null,
          dialect: dialect))
      .join(', ');
  return 'INSERT INTO $target ($names) VALUES ($values);';
}

/// Quotes [name] for [dialect] only when it needs quoting.
String sqlIdentifier(String name, SqlDialect dialect) {
  if (dialect == SqlDialect.sqlServer) {
    return '[${name.replaceAll(']', ']]')}]';
  }
  return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)
      ? name
      : '"${name.replaceAll('"', '""')}"';
}

/// Renders [value] as a SQL literal for [dialect].
String sqlLiteral(Object? value, {SqlDialect dialect = SqlDialect.postgres}) {
  if (value is bool && dialect == SqlDialect.sqlServer) {
    return value ? '1' : '0';
  }
  return _sqlLiteral(value, unicodeStrings: dialect == SqlDialect.sqlServer);
}

String _sqlLiteral(Object? value, {bool unicodeStrings = false}) {
  if (value == null) return 'NULL';
  if (value is bool) return value ? 'TRUE' : 'FALSE';
  if (value is num) return '$value';
  if (value is DateTime) {
    return _sqlString(value.toIso8601String(), unicodeStrings: unicodeStrings);
  }
  if (value is Map || value is List) {
    // Keep nested data as JSON text, the same representation CSV uses.
    return _sqlString(jsonEncode(value), unicodeStrings: unicodeStrings);
  }
  return _sqlString('$value', unicodeStrings: unicodeStrings);
}

String _sqlString(String text, {bool unicodeStrings = false}) =>
    "${unicodeStrings ? 'N' : ''}'${text.replaceAll("'", "''")}'";
