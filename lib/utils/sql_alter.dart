/// Builds the exact `ALTER TABLE` statements shown in the Structure confirmation
/// modal and executed by the engine. Keeping generation in one place means the
/// preview can never drift from what is actually sent to the server.
library;

import '../models/sql_models.dart';

/// Returns the statements needed to apply [change] to [table].
///
/// PostgreSQL keeps comments in a separate `COMMENT ON COLUMN` statement and
/// can alter several column properties in one clause. MySQL/MariaDB carries
/// everything in one `MODIFY COLUMN` clause. SQL Server needs separate
/// `ALTER COLUMN` / constraint statements and stores comments as
/// `MS_Description` extended properties.
List<String> buildColumnAlterStatements({
  required SqlDialect dialect,
  required String db,
  required String schema,
  required String table,
  required SqlColumnChange change,
}) {
  final isPostgres = dialect == SqlDialect.postgres;
  final isSqlServer = dialect == SqlDialect.sqlServer;
  final namespace = isPostgres
      ? (schema.isEmpty ? db : schema)
      : (db.isEmpty ? schema : db);
  String ident(String name) => switch (dialect) {
        SqlDialect.postgres => _pgIdent(name),
        SqlDialect.sqlServer => _msIdent(name),
        SqlDialect.mysql => _myIdent(name),
      };
  final ref = '${ident(namespace)}.${ident(table)}';
  String? literal(String? raw) => _sqlLiteral(raw, dialect);

  final column = change.column;
  final original = change.original;

  if (isSqlServer) {
    final qualifiedRef = db.isEmpty
        ? ref
        : '${ident(db)}.${ident(schema)}.${ident(table)}';
    return _sqlServerStatements(qualifiedRef, schema, table, change, literal);
  }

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

/// SQL Server cannot combine rename, type and constraint changes in one
/// `ALTER TABLE`, so emit the exact statements the driver will run in order.
List<String> _sqlServerStatements(
  String ref,
  String schema,
  String table,
  SqlColumnChange change,
  String? Function(String?) literal,
) {
  final column = change.column;
  final original = change.original;
  final statements = <String>[];

  switch (change.kind) {
    case SqlColumnChangeKind.add:
      statements.add(
        'ALTER TABLE $ref ADD ${_msIdent(column.name)} ${column.type}'
        ' ${column.nullable ? 'NULL' : 'NOT NULL'}'
        '${_defaultClause(literal(column.defaultValue))};',
      );
      statements.addAll(_msCommentStatements(
        schema,
        table,
        column.name,
        column.comment,
      ));
      return statements;

    case SqlColumnChangeKind.delete:
      statements.addAll(_msDropDefault(ref, column.name));
      statements.add('ALTER TABLE $ref DROP COLUMN ${_msIdent(column.name)};');
      return statements;

    case SqlColumnChangeKind.edit:
      if (original == null) return statements;
      if (original.name != column.name) {
        statements.add(
          'EXEC sp_rename ${_sqlString('$ref.${_msIdent(original.name)}')}, '
          "${_sqlString(column.name)}, 'COLUMN';",
        );
      }
      if (_normalized(original.type) != _normalized(column.type) ||
          original.nullable != column.nullable) {
        statements.add(
          'ALTER TABLE $ref ALTER COLUMN ${_msIdent(column.name)} '
          '${column.type} ${column.nullable ? 'NULL' : 'NOT NULL'};',
        );
      }
      if (_normalized(original.defaultValue) !=
          _normalized(column.defaultValue)) {
        statements.addAll(_msDropDefault(ref, column.name));
        final value = literal(column.defaultValue);
        if (value != null) {
          statements.add(
            'ALTER TABLE $ref ADD CONSTRAINT '
            '${_msIdent('DF_${table}_${column.name}')} '
            'DEFAULT $value FOR ${_msIdent(column.name)};',
          );
        }
      }
      if (_normalized(original.comment) != _normalized(column.comment)) {
        statements.addAll(
          _msCommentStatements(schema, table, column.name, column.comment),
        );
      }
      return statements;
  }
}

/// Drops a default constraint by looking it up in the catalogue, so the
/// generated SQL works even when the constraint has a system-generated name.
List<String> _msDropDefault(String ref, String column) {
  final refLiteral = _sqlString(ref);
  final columnLiteral = _sqlString(column);
  return <String>[
    'DECLARE @dc nvarchar(128); '
    'SELECT @dc = d.name FROM sys.default_constraints d '
    "WHERE d.parent_object_id = OBJECT_ID($refLiteral) "
    'AND d.parent_column_id = COLUMNPROPERTY(OBJECT_ID($refLiteral), '
    "$columnLiteral, 'ColumnID'); "
    'IF @dc IS NOT NULL EXEC(\'ALTER TABLE $ref DROP CONSTRAINT \' + '
    'QUOTENAME(@dc));',
  ];
}

/// `MS_Description` is the extended property SQL Server Management Studio uses
/// for column descriptions, so the Structure form stays meaningful there too.
List<String> _msCommentStatements(
  String schema,
  String table,
  String column,
  String? comment,
) {
  final args =
      "@level0type=N'SCHEMA',@level0name=${_sqlString(schema)},"
      '@level1type=N\'TABLE\',@level1name=${_sqlString(table)},'
      "@level2type=N'COLUMN',@level2name=${_sqlString(column)}";
  final objectRef = '${_msIdent(schema)}.${_msIdent(table)}';
  final objectLiteral = _sqlString(objectRef);
  final where =
      "WHERE class = 1 AND name = 'MS_Description' "
      'AND major_id = OBJECT_ID($objectLiteral) '
      'AND minor_id = COLUMNPROPERTY(OBJECT_ID($objectLiteral), '
      "${_sqlString(column)}, 'ColumnID')";
  final drop =
      "IF EXISTS (SELECT 1 FROM sys.extended_properties $where) "
      "EXEC sys.sp_dropextendedproperty @name=N'MS_Description', $args;";
  if (!_hasText(comment)) return <String>[drop];
  return <String>[
    drop,
    'EXEC sys.sp_addextendedproperty @name=N\'MS_Description\', '
    '@value=N${_sqlString(comment!)}, $args;',
  ];
}

String _pgIdent(String name) => '"${name.replaceAll('"', '""')}"';

String _myIdent(String name) => '`${name.replaceAll('`', '``')}`';

String _msIdent(String name) => '[${name.replaceAll(']', ']]')}]';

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
String? _sqlLiteral(String? raw, SqlDialect dialect) {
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
    if (dialect == SqlDialect.sqlServer) {
      if (upper == 'TRUE') return '1';
      if (upper == 'FALSE') return '0';
      if (upper == 'CURRENT_DATE') return 'CAST(GETDATE() AS date)';
      if (upper.startsWith('NOW(')) return 'GETDATE()';
    }
    return value;
  }
  return _sqlString(value);
}
