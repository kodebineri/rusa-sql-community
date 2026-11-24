/// Builds the `CREATE TABLE` script shown by the Show DDL tab.
///
/// Kept in one place so the displayed DDL is a faithful, dialect-aware picture
/// of the catalogue mirror (columns, primary key and indexes) rather than a
/// hand-built string in a widget.
library;

import '../models/sql_models.dart';

/// Returns a `CREATE TABLE` statement for [table], followed by statements for
/// its indexes. Column comments use the dialect's native syntax.
String buildTableDdl({
  required SqlDialect dialect,
  required String database,
  required SqlTable table,
}) {
  final isPostgres = dialect == SqlDialect.postgres;
  final namespace = isPostgres
      ? (table.schemaName.isEmpty ? database : table.schemaName)
      : (database.isEmpty ? table.schemaName : database);
  final ref = isPostgres
      ? '${_pgIdent(namespace)}.${_pgIdent(table.name)}'
      : '${_myIdent(namespace)}.${_myIdent(table.name)}';
  String ident(String name) => isPostgres ? _pgIdent(name) : _myIdent(name);

  final definitions = <String>[];
  final comments = <String>[];
  for (final column in table.columns) {
    final definition = StringBuffer(ident(column.name))
      ..write(' ${column.type}')
      ..write(column.nullable ? '' : ' NOT NULL');
    final value = _sqlLiteral(column.defaultValue);
    if (value != null) definition.write(' DEFAULT $value');
    if (!isPostgres && _hasText(column.comment)) {
      definition.write(" COMMENT ${_sqlString(column.comment!)}");
    }
    definitions.add(definition.toString());
    if (isPostgres && _hasText(column.comment)) {
      comments.add(
        'COMMENT ON COLUMN $ref.${ident(column.name)} '
        'IS ${_sqlString(column.comment!)};',
      );
    }
  }

  final primaryColumns = _primaryColumns(table);
  if (primaryColumns.isNotEmpty) {
    definitions.add(
      'PRIMARY KEY (${primaryColumns.map(ident).join(', ')})',
    );
  }

  final buffer = StringBuffer()
    ..write('CREATE TABLE $ref (\n')
    ..write(definitions.map((definition) => '  $definition').join(',\n'))
    ..write('\n);');
  if (comments.isNotEmpty) {
    buffer.write('\n\n${comments.join('\n')}');
  }
  final indexes = <String>[
    for (final index in table.indexes)
      if (!index.primary && index.columns.isNotEmpty)
        'CREATE ${index.unique ? 'UNIQUE ' : ''}INDEX ${ident(index.name)} '
            'ON $ref (${index.columns.map(ident).join(', ')});',
  ];
  if (indexes.isNotEmpty) {
    buffer.write('\n\n${indexes.join('\n')}');
  }
  return buffer.toString();
}

/// Builds the `CREATE OR REPLACE VIEW` statement shown by the Show DDL tab.
///
/// [definition] is normally the bare SELECT body, but a full `CREATE VIEW`
/// statement is accepted too and normalized before it is rendered.
String buildViewDdl({
  required SqlDialect dialect,
  required String database,
  required String schema,
  required String name,
  required String definition,
  String? definitionError,
}) {
  final isPostgres = dialect == SqlDialect.postgres;
  final namespace = isPostgres
      ? (schema.isEmpty ? database : schema)
      : (database.isEmpty ? schema : database);
  final ref = isPostgres
      ? '${_pgIdent(namespace)}.${_pgIdent(name)}'
      : '${_myIdent(namespace)}.${_myIdent(name)}';
  final select = viewSelectStatement(definition);
  if (select.isEmpty) {
    final detail = definitionError?.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (detail == null || detail.isEmpty) {
      return '-- Definition not loaded for $ref.\n'
          '-- Press Reload to fetch it from the server.';
    }
    return '-- Definition unavailable for $ref: $detail';
  }
  return 'CREATE OR REPLACE VIEW $ref AS\n$select;';
}

/// Returns the SELECT body from a view definition.
///
/// Accepts either a bare `SELECT …` or a complete statement from a catalog
/// (`SHOW CREATE VIEW` on MySQL, `pg_get_viewdef` on PostgreSQL), so the engine
/// can always execute `CREATE [OR REPLACE] VIEW … AS <returned text>`.
String viewSelectStatement(String source) {
  var text = source.trim();
  if (text.isEmpty) return '';

  // Ignore leading line comments, including the placeholder emitted when a
  // catalog definition could not be loaded.
  text = text.replaceFirst(RegExp(r'^(?:--[^\n]*(?:\n\s*)?)+'), '').trim();
  if (text.isEmpty) return '';

  final prefix = RegExp(
    r'^\s*CREATE\s+(?:OR\s+REPLACE\s+)?'
    r'(?:ALGORITHM\s*=\s*\S+\s+)?'
    r'(?:DEFINER\s*=\s*\S+\s+)?'
    r'(?:SQL\s+SECURITY\s+\S+\s+)?'
    r'VIEW\s+.+?\s+AS\s+',
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(text);
  if (prefix != null) text = text.substring(prefix.end);

  return text.replaceFirst(RegExp(r';\s*$'), '').trim();
}

/// Primary-key columns from the catalogue's primary index, falling back to the
/// column flags and then the table's tracked primary key.
List<String> _primaryColumns(SqlTable table) {
  final columns = <String>[];
  void add(String name) {
    if (!columns.contains(name)) columns.add(name);
  }

  for (final index in table.indexes) {
    if (index.primary) index.columns.forEach(add);
  }
  if (columns.isEmpty) {
    for (final column in table.columns) {
      if (column.isPrimaryKey) add(column.name);
    }
  }
  if (columns.isEmpty && table.hasPrimaryKey) {
    add(table.primaryKey);
  }
  return columns;
}

String _pgIdent(String name) => '"${name.replaceAll('"', '""')}"';

String _myIdent(String name) => '`${name.replaceAll('`', '``')}`';

String _sqlString(String value) => "'${value.replaceAll("'", "''")}'";

bool _hasText(String? value) => value != null && value.trim().isNotEmpty;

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
