// Unit tests for the SQL import parser used by the Import dialog.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/utils/sql_import_parser.dart';

void main() {
  test('parses column lists, multiple tuples and literal types', () {
    final rows = parseSqlInsertRows(
      "INSERT INTO books (id, title, year, rating, active, note) VALUES "
      "('b1', 'O''Brien', 2020, 4.5, TRUE, NULL), "
      "('b2', 'Second', 2021, 3, FALSE, 'x'::text);",
    );

    expect(rows, hasLength(2));
    expect(rows.first, <String, dynamic>{
      'id': 'b1',
      'title': "O'Brien",
      'year': 2020,
      'rating': 4.5,
      'active': true,
      'note': null,
    });
    expect(rows[1]['id'], 'b2');
    expect(rows[1]['note'], 'x');
  });

  test('parses SQL Server N-prefixed strings and bracketed identifiers', () {
    final rows = parseSqlInsertRows(
      'INSERT INTO [dbo].[books] ([id], [title], [active]) VALUES '
      "(N'b1', N'O''Brien', 1), (N'b2', N'Second', 0);",
    );

    expect(rows, hasLength(2));
    expect(rows.first, <String, dynamic>{
      'id': 'b1',
      'title': "O'Brien",
      'active': 1,
    });
    expect(rows[1], <String, dynamic>{
      'id': 'b2',
      'title': 'Second',
      'active': 0,
    });
  });

  test('uses the table columns when INSERT omits the column list', () {
    final rows = parseSqlInsertRows(
      "insert into books values (1, 'a')",
      tableColumns: const ['id', 'title'],
    );
    expect(rows.single, <String, dynamic>{'id': 1, 'title': 'a'});
  });

  test('ignores comments and non-INSERT statements in a dump', () {
    const sql = '''
-- header
SET client_encoding = 'UTF8';
/* a block comment; with a semicolon */
CREATE TABLE t (id int);
INSERT INTO t (id) VALUES (1);
INSERT INTO t (id) VALUES (2);
''';
    expect(
      parseSqlInsertRows(sql).map((row) => row['id']).toList(),
      <int>[1, 2],
    );
  });

  test('handles quoted identifiers and schema-qualified names', () {
    final rows = parseSqlInsertRows(
      'INSERT INTO "service-campaign"."segment" ("id", `name`) '
      "VALUES ('s1', 'x')",
    );
    expect(rows.single, <String, dynamic>{'id': 's1', 'name': 'x'});
  });

  test('keeps unsupported expressions verbatim', () {
    final rows = parseSqlInsertRows(
      'INSERT INTO t (id, created) VALUES (1, now())',
    );
    expect(rows.single['created'], 'now()');
  });

  test('reports missing INSERTs, arity mismatches and missing columns', () {
    expect(
      () => parseSqlInsertRows('SELECT 1'),
      throwsA(isA<SqlImportParseException>()),
    );
    expect(
      () => parseSqlInsertRows('INSERT INTO t (a, b) VALUES (1)'),
      throwsA(isA<SqlImportParseException>()),
    );
    expect(
      () => parseSqlInsertRows('INSERT INTO t VALUES (1)'),
      throwsA(isA<SqlImportParseException>()),
    );
    expect(
      () => parseSqlInsertRows('INSERT INTO t (a) VALUES ()'),
      throwsA(isA<SqlImportParseException>()),
    );
  });
}
