/// Helpers for bounding raw SQL results before a driver materialises them.
library;

import '../models/sql_models.dart';

final RegExp _trailingSemicolon = RegExp(r';\s*$');
final RegExp _leadingComments = RegExp(
  r'^(?:\s+|--[^\n]*(?:\n|$)|/\*[\s\S]*?\*/)+',
);
final RegExp _readOnlyQueryStart = RegExp(
  r'^(?:SELECT|WITH|VALUES|TABLE)\b|^\(',
  caseSensitive: false,
);

/// Removes a single trailing semicolon so a statement can be wrapped safely.
String normalizeSqlStatement(String sql) =>
    sql.trim().replaceFirst(_trailingSemicolon, '');

/// Drops leading whitespace and comments (`-- …` and `/* … */`).
///
/// Comments above a statement are common in pasted SQL and must not hide the
/// fact that the statement is a SELECT: that check decides whether results are
/// paged at all.
String stripLeadingSqlComments(String sql) =>
    sql.replaceFirst(_leadingComments, '').trimLeft();

/// Whether [sql] is a read-only query (SELECT/CTE/VALUES/TABLE) that can be
/// wrapped in a subquery. Leading comments are ignored.
bool isReadOnlySqlStatement(String sql) => _readOnlyQueryStart.hasMatch(
      stripLeadingSqlComments(normalizeSqlStatement(sql)),
    );

/// Wraps a read-only statement so at most [maxRows] rows reach the client from
/// [offset].
///
/// One extra row is requested so the caller can report that more results exist;
/// the extra row is dropped after the driver returns. Non-SELECT statements are
/// passed through unchanged.
///
/// The inner statement is surrounded by newlines so a trailing `-- comment`
/// cannot swallow the closing parenthesis and paging clause. SQL Server has no
/// `LIMIT`, so it uses `OFFSET … FETCH NEXT …` in the outer query; the neutral
/// `ORDER BY` is required by T-SQL (an inner `ORDER BY` is retained by SQL
/// Server for simple derived tables).
String capSqlStatement(
  String sql,
  int maxRows, {
  int offset = 0,
  SqlDialect dialect = SqlDialect.postgres,
}) {
  final statement = normalizeSqlStatement(sql);
  if (!isReadOnlySqlStatement(statement)) return statement;
  if (dialect == SqlDialect.sqlServer) {
    return 'SELECT * FROM (\n$statement\n) AS _rusa_limited\n'
        'ORDER BY (SELECT NULL)\n'
        'OFFSET $offset ROWS FETCH NEXT ${maxRows + 1} ROWS ONLY';
  }
  final offsetClause = offset > 0 ? ' OFFSET $offset' : '';
  return 'SELECT * FROM (\n$statement\n) AS _rusa_limited\n'
      'LIMIT ${maxRows + 1}$offsetClause';
}

/// Builds one page of a [`SqlQueryResult`] from the rows a capped query
/// returned.
///
/// [fetched] holds up to `rowCap + 1` rows: the extra row is the "there is
/// another page" signal and is dropped here.
SqlQueryResult pagedQueryResult({
  required List<SqlRow> fetched,
  required List<SqlColumn> columns,
  required bool capped,
  required int rowCap,
  required int offset,
  double executionTimeMs = 0,
}) {
  final hasMore = capped && fetched.length > rowCap;
  final rows = hasMore ? fetched.sublist(0, rowCap) : fetched;
  final totalCount =
      capped ? offset + rows.length + (hasMore ? 1 : 0) : rows.length;
  return SqlQueryResult(
    rows: rows,
    totalCount: totalCount,
    executionTimeMs: executionTimeMs,
    columns: columns,
    message: rows.isEmpty ? 'Statement executed.' : null,
    hasMore: hasMore,
    totalIsExact: !capped,
  );
}
