// Unit tests for the hard per-page cap applied to raw Query tab statements.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_result_limit.dart';

void main() {
  test('capSqlStatement wraps SELECT in a bounded subquery', () {
    expect(
      capSqlStatement('SELECT * FROM books ORDER BY title;', 200),
      'SELECT * FROM (\nSELECT * FROM books ORDER BY title\n) AS _rusa_limited\n'
      'LIMIT 201',
    );
  });

  test('capSqlStatement adds the page OFFSET after the cap', () {
    expect(
      capSqlStatement('SELECT * FROM books', 200, offset: 400),
      'SELECT * FROM (\nSELECT * FROM books\n) AS _rusa_limited\n'
      'LIMIT 201 OFFSET 400',
    );
  });

  test('capSqlStatement emits T-SQL OFFSET/FETCH for SQL Server', () {
    expect(
      capSqlStatement(
        'SELECT * FROM books ORDER BY title;',
        200,
        offset: 400,
        dialect: SqlDialect.sqlServer,
      ),
      'SELECT * FROM (\nSELECT * FROM books ORDER BY title\n) AS _rusa_limited\n'
      'ORDER BY (SELECT NULL)\n'
      'OFFSET 400 ROWS FETCH NEXT 201 ROWS ONLY',
    );
    expect(
      capSqlStatement(
        'UPDATE books SET rating = 4 WHERE id = 1;',
        200,
        dialect: SqlDialect.sqlServer,
      ),
      'UPDATE books SET rating = 4 WHERE id = 1',
    );
  });

  test('capSqlStatement leaves non-SELECT statements untouched', () {
    expect(
      capSqlStatement('UPDATE books SET rating = 4 WHERE id = 1;', 200),
      'UPDATE books SET rating = 4 WHERE id = 1',
    );
  });

  test('leading comments do not disable paging', () {
    const commented = '-- report\n/* second line */\nSELECT * FROM books';
    expect(isReadOnlySqlStatement(commented), isTrue);
    expect(
      capSqlStatement(commented, 200, offset: 200),
      'SELECT * FROM (\n-- report\n/* second line */\nSELECT * FROM books\n'
      ') AS _rusa_limited\nLIMIT 201 OFFSET 200',
    );
    expect(stripLeadingSqlComments(commented), 'SELECT * FROM books');
  });

  test('a trailing line comment cannot swallow the wrapper', () {
    expect(
      capSqlStatement('SELECT * FROM books -- newest first', 10),
      'SELECT * FROM (\nSELECT * FROM books -- newest first\n) AS _rusa_limited\n'
      'LIMIT 11',
    );
  });

  test('CTE, VALUES and parenthesised unions are paged', () {
    for (final sql in <String>[
      'WITH t AS (SELECT 1) SELECT * FROM t',
      "VALUES (1), (2)",
      '(SELECT 1) UNION (SELECT 2)',
    ]) {
      expect(isReadOnlySqlStatement(sql), isTrue, reason: sql);
    }
    expect(isReadOnlySqlStatement('DELETE FROM books'), isFalse);
  });

  test('pagedQueryResult drops the look-ahead row and reports more pages', () {
    final fetched = <SqlRow>[
      for (var i = 0; i < 3; i++) SqlRow('r$i', <String, dynamic>{'id': 'r$i'}),
    ];
    final first = pagedQueryResult(
      fetched: fetched,
      columns: const <SqlColumn>[SqlColumn(name: 'id', type: 'TEXT')],
      capped: true,
      rowCap: 2,
      offset: 0,
    );
    expect(first.rows, hasLength(2));
    expect(first.hasMore, isTrue);
    expect(first.totalCount, 3);
    expect(first.totalIsExact, isFalse);

    final last = pagedQueryResult(
      fetched: fetched.take(2).toList(),
      columns: const <SqlColumn>[],
      capped: true,
      rowCap: 2,
      offset: 2,
    );
    expect(last.rows, hasLength(2));
    expect(last.hasMore, isFalse);
    expect(last.totalCount, 4);

    final uncapped = pagedQueryResult(
      fetched: fetched,
      columns: const <SqlColumn>[],
      capped: false,
      rowCap: 2,
      offset: 0,
    );
    expect(uncapped.rows, hasLength(3));
    expect(uncapped.hasMore, isFalse);
    expect(uncapped.totalIsExact, isTrue);
  });
}
