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
String buildSqlInsertStatements(
  String table,
  Iterable<String> columns,
  Iterable<Map<String, dynamic>> rows, {
  SqlDialect dialect = SqlDialect.postgres,
}) {
  final columnList = columns.toList();
  if (columnList.isEmpty || rows.isEmpty) return '';
  String identifier(String name) => dialect == SqlDialect.sqlServer
      ? '[${name.replaceAll(']', ']]')}]'
      : RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name)
          ? name
          : '"${name.replaceAll('"', '""')}"';
  String literal(Object? value) {
    if (value is bool && dialect == SqlDialect.sqlServer) {
      return value ? '1' : '0';
    }
    return _sqlLiteral(value, unicodeStrings: dialect == SqlDialect.sqlServer);
  }

  final names = columnList.map(identifier).join(', ');
  final target = identifier(table);
  final buffer = StringBuffer();
  for (final row in rows) {
    final values = columnList
        .map((key) => literal(row.containsKey(key) ? row[key] : null))
        .join(', ');
    buffer.writeln('INSERT INTO $target ($names) VALUES ($values);');
  }
  return buffer.toString().trimRight();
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
