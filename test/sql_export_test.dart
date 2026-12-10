// Unit tests for the SQL INSERT serializer used by the Export dialog.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_export.dart';
import 'package:rusa_sql/utils/sql_import_parser.dart';

void main() {
  test('writes one INSERT per row with escaped literals', () {
    final sql = buildSqlInsertStatements(
      'books',
      const ['id', 'title', 'year', 'rating', 'active', 'note', 'meta'],
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'b1',
          'title': "O'Brien",
          'year': 2020,
          'rating': 4.5,
          'active': true,
          'note': null,
          'meta': <String, dynamic>{'tag': 'x'},
        },
        <String, dynamic>{
          'id': 'b2',
          'title': 'Second',
          'year': 2021,
          'rating': 3,
          'active': false,
          'note': 'done',
          'meta': const <dynamic>[],
        },
      ],
    );

    expect(
      sql,
      "INSERT INTO books (id, title, year, rating, active, note, meta) "
      "VALUES ('b1', 'O''Brien', 2020, 4.5, TRUE, NULL, '{\"tag\":\"x\"}');\n"
      "INSERT INTO books (id, title, year, rating, active, note, meta) "
      "VALUES ('b2', 'Second', 2021, 3, FALSE, 'done', '[]');",
    );
  });

  test('SQL Server export brackets identifiers and uses N-strings and 1/0', () {
    final sql = buildSqlInsertStatements(
      'books',
      const ['id', 'Display Name', 'active'],
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': "O'Brien",
          'Display Name': 'Second',
          'active': true,
        },
        <String, dynamic>{
          'id': 'b2',
          'active': false,
        },
      ],
      dialect: SqlDialect.sqlServer,
    );

    expect(
      sql,
      "INSERT INTO [books] ([id], [Display Name], [active]) "
      "VALUES (N'O''Brien', N'Second', 1);\n"
      "INSERT INTO [books] ([id], [Display Name], [active]) "
      "VALUES (N'b2', NULL, 0);",
    );
  });

  test('quotes identifiers only when needed and fills missing keys', () {
    final sql = buildSqlInsertStatements(
      'public.books',
      const ['id', 'Display Name'],
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 1},
      ],
    );

    expect(
      sql,
      'INSERT INTO "public.books" (id, "Display Name") VALUES (1, NULL);',
    );
  });

  test('serializes DateTime as an ISO string', () {
    final sql = buildSqlInsertStatements(
      'events',
      const ['id', 'created'],
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'e1',
          'created': DateTime.utc(2026, 11, 23, 10, 30),
        },
      ],
    );
    expect(sql, contains("'2026-11-23T10:30:00.000Z'"));
  });

  test('exported statements parse back into the original rows', () {
    final original = <Map<String, dynamic>>[
      <String, dynamic>{'id': '1', 'title': "O'Brien", 'rating': 4.5},
      <String, dynamic>{'id': '2', 'title': 'Two', 'rating': null},
    ];
    final sql = buildSqlInsertStatements(
      'books',
      const ['id', 'title', 'rating'],
      original,
    );

    expect(parseSqlInsertRows(sql), original);
  });

  test('returns an empty string for no rows or no columns', () {
    expect(buildSqlInsertStatements('t', const ['id'], const []), '');
    expect(
      buildSqlInsertStatements('t', const [], <Map<String, dynamic>>[
        <String, dynamic>{'id': 1},
      ]),
      '',
    );
  });

  group('buildSelectAllSql', () {
    test('qualifies the table the way each dialect expects', () {
      String ref(SqlDialect dialect) => buildSelectAllSql(
            dialect: dialect,
            database: 'library',
            schema: 'public',
            table: 'books',
          );

      // PostgreSQL resolves the schema inside the connected database.
      expect(ref(SqlDialect.postgres), 'SELECT * FROM public.books');
      // MySQL's database is its schema.
      expect(ref(SqlDialect.mysql), 'SELECT * FROM library.books');
      // SQL Server needs all three parts.
      expect(
        ref(SqlDialect.sqlServer),
        'SELECT * FROM [library].[public].[books]',
      );
    });

    test('quotes only the identifiers that need it', () {
      expect(
        buildSelectAllSql(
          dialect: SqlDialect.postgres,
          database: 'library',
          schema: 'public',
          table: 'books archive',
        ),
        'SELECT * FROM public."books archive"',
      );
    });

    test('carries the Rows view filter and sort, and never caps the rows', () {
      expect(
        buildSelectAllSql(
          dialect: SqlDialect.postgres,
          database: 'library',
          schema: 'public',
          table: 'books',
          where: 'rating >= 4.5',
          orderBy: 'rating DESC',
        ),
        'SELECT * FROM public.books WHERE rating >= 4.5 ORDER BY rating DESC',
      );
      // Blank fragments are omitted rather than emitted as dangling clauses.
      expect(
        buildSelectAllSql(
          dialect: SqlDialect.postgres,
          database: 'library',
          schema: 'public',
          table: 'books',
          where: '   ',
          orderBy: '',
        ),
        'SELECT * FROM public.books',
      );
    });
  });
}
