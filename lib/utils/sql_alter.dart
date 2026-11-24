/// Builds the exact `ALTER TABLE` statements shown in the Structure confirmation
/// modal and executed by the engine. Keeping generation in one place means the
/// preview can never drift from what is actually sent to the server.
library;

import '../models/sql_models.dart';

/// Returns the statements needed to apply [change] to [table].
///
/// PostgreSQL keeps comments in a separate `COMMENT ON COLUMN` statement,
/// while MySQL/MariaDB carries everything in one `MODIFY COLUMN` clause.
List<String> buildColumnAlterStatements({
  required SqlDialect dialect,
  required String db,
  required String schema,
  required String table,
  required SqlColumnChange change,
}) {
  final isPostgres = dialect == SqlDialect.postgres;
  final namespace =
      isPostgres ? (schema.isEmpty ? db : schema) : (db.isEmpty ? schema : db);
  final ref = isPostgres
      ? '${_pgIdent(namespace)}.${_pgIdent(table)}'
      : '${_myIdent(namespace)}.${_myIdent(table)}';
  String ident(String name) => isPostgres ? _pgIdent(name) : _myIdent(name);
  String? literal(String? raw) => _sqlLiteral(raw);

  final column = change.column;
  final original = change.original;

  switch (change.kind) {
    case SqlColumnChangeKind.add:
      final statements = <String>[
        if (isPostgres)
          'ALTER TABLE $ref ADD COLUMN ${ident(column.name)} ${column.type}'
              '${column.nullable ? '' : ' NOT NULL'}'
              '${_defaultClause(literal(column.defaultValue))};'
        else
          'ALTER TABLE $ref ADD COLUMN ${ident(column.name)} ${column.type}'
              ' ${column.nullable ? 'NULL' : 'NOT NULL'}'
              '${_defaultClause(literal(column.defaultValue))}'
              '${_myCommentClause(column.comment)};',
      ];
      if (isPostgres && _hasText(column.comment)) {
        statements.add(_pgComment(ref, ident(column.name), column.comment));
      }
      return statements;

    case SqlColumnChangeKind.delete:
      return <String>['ALTER TABLE $ref DROP COLUMN ${ident(column.name)};'];

    case SqlColumnChangeKind.edit:
      if (original == null) return const <String>[];
      final name = column.name;
      final statements = <String>[];
      if (isPostgres) {
        if (original.name != name) {
          statements.add(
            'ALTER TABLE $ref RENAME COLUMN ${ident(original.name)} '
            'TO ${ident(name)};',
          );
        }
        if (_normalized(original.type) != _normalized(column.type)) {
          statements.add(
            'ALTER TABLE $ref ALTER COLUMN ${ident(name)} '
            'TYPE ${column.type};',
          );
        }
        if (original.nullable != column.nullable) {
          statements.add(
            'ALTER TABLE $ref ALTER COLUMN ${ident(name)} '
            '${column.nullable ? 'DROP NOT NULL' : 'SET NOT NULL'};',
          );
        }
        final before = _normalized(original.defaultValue);
        final after = _normalized(column.defaultValue);
        if (before != after) {
          final value = literal(column.defaultValue);
          statements.add(
            'ALTER TABLE $ref ALTER COLUMN ${ident(name)} '
            '${value == null ? 'DROP DEFAULT' : 'SET DEFAULT $value'};',
          );
        }
        if (_normalized(original.comment) != _normalized(column.comment)) {
          statements.add(
            _normalized(column.comment).isEmpty
                ? 'COMMENT ON COLUMN $ref.${ident(name)} IS NULL;'
                : _pgComment(ref, ident(name), column.comment),
          );
        }
      } else {
        // MariaDB (and older MySQL) rename a column with CHANGE COLUMN, while
        // MODIFY only changes the definition of an existing name.
        final action = original.name != name
            ? 'CHANGE COLUMN ${ident(original.name)} ${ident(name)}'
            : 'MODIFY COLUMN ${ident(name)}';
        statements.add(
          'ALTER TABLE $ref $action ${column.type}'
          ' ${column.nullable ? 'NULL' : 'NOT NULL'}'
          '${_defaultClause(literal(column.defaultValue))}'
          '${_myCommentClause(column.comment)};',
        );
      }
      return statements;
  }
}

String _pgIdent(String name) => '"${name.replaceAll('"', '""')}"';

String _myIdent(String name) => '`${name.replaceAll('`', '``')}`';

String _sqlString(String value) => "'${value.replaceAll("'", "''")}'";

String _pgComment(String ref, String column, String? comment) =>
    'COMMENT ON COLUMN $ref.$column IS ${_sqlString(comment ?? '')};';

String _myCommentClause(String? comment) =>
    comment == null || comment.isEmpty ? '' : ' COMMENT ${_sqlString(comment)}';

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

String _defaultClause(String? literal) =>
    literal == null ? '' : ' DEFAULT $literal';

String _normalized(String? value) => value?.trim() ?? '';

/// Quotes user-entered defaults unless they are already SQL expressions
/// (numbers, booleans, NULL, function calls or quoted literals).
String? _sqlLiteral(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final value = raw.trim();
  final upper = value.toUpperCase();
  if (upper == 'NULL' ||
      upper == 'TRUE' ||
      upper == 'FALSE' ||
      upper == 'CURRENT_TIMESTAMP' ||
      upper == 'CURRENT_DATE' ||
      upper.startsWith('NOW(') ||
      upper.startsWith('(') ||
      value.startsWith("'") ||
      double.tryParse(value) != null) {
    return value;
  }
  return _sqlString(value);
}
