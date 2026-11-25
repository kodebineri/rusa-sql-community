// Unit tests for the CREATE TABLE and CREATE VIEW scripts shown in Show DDL.

import 'package:flutter_test/flutter_test.dart';

import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_ddl.dart';

void main() {
  SqlTable table() => SqlTable(
        name: 'books',
        schemaName: 'public',
        columns: const <SqlColumn>[
          SqlColumn(
            name: 'id',
            type: 'TEXT',
            nullable: false,
            isPrimaryKey: true,
            comment: 'Primary key',
          ),
          SqlColumn(name: 'title', type: 'VARCHAR(255)', nullable: false),
          SqlColumn(name: 'year', type: 'INTEGER', defaultValue: '0'),
        ],
        indexes: const <SqlIndex>[
          SqlIndex(
            name: 'books_pkey',
            columns: <String>['id'],
            primary: true,
            unique: true,
          ),
          SqlIndex(
            name: 'books_title_key',
            columns: <String>['title'],
            unique: true,
          ),
          SqlIndex(name: 'books_year_idx', columns: <String>['year']),
        ],
      );

  test('PostgreSQL DDL includes columns, primary key and indexes', () {
    final ddl = buildTableDdl(
      dialect: SqlDialect.postgres,
      database: 'library',
      table: table(),
    );

    expect(
      ddl,
      'CREATE TABLE "public"."books" (\n'
      '  "id" TEXT NOT NULL,\n'
      '  "title" VARCHAR(255) NOT NULL,\n'
      '  "year" INTEGER DEFAULT 0,\n'
      '  PRIMARY KEY ("id")\n'
      ');\n\n'
      'COMMENT ON COLUMN "public"."books"."id" IS \'Primary key\';\n\n'
      'CREATE UNIQUE INDEX "books_title_key" ON "public"."books" ("title");\n'
      'CREATE INDEX "books_year_idx" ON "public"."books" ("year");',
    );
  });

  test('MySQL DDL uses the database as namespace and inline comments', () {
    final ddl = buildTableDdl(
      dialect: SqlDialect.mysql,
      database: 'library',
      table: table(),
    );

    expect(
      ddl,
      'CREATE TABLE `library`.`books` (\n'
      '  `id` TEXT NOT NULL COMMENT \'Primary key\',\n'
      '  `title` VARCHAR(255) NOT NULL,\n'
      '  `year` INTEGER DEFAULT 0,\n'
      '  PRIMARY KEY (`id`)\n'
      ');\n\n'
      'CREATE UNIQUE INDEX `books_title_key` ON `library`.`books` (`title`);\n'
      'CREATE INDEX `books_year_idx` ON `library`.`books` (`year`);',
    );
  });

  test('SQL Server DDL uses brackets and extended-property comments', () {
    final ddl = buildTableDdl(
      dialect: SqlDialect.sqlServer,
      database: 'library',
      table: table(),
    );

    expect(
      ddl,
      'CREATE TABLE [library].[books] (\n'
      '  [id] TEXT NOT NULL,\n'
      '  [title] VARCHAR(255) NOT NULL,\n'
      '  [year] INTEGER DEFAULT 0,\n'
      '  PRIMARY KEY ([id])\n'
      ');\n\n'
      "EXEC sys.sp_addextendedproperty @name=N'MS_Description', "
      "@value=N'Primary key',"
      "@level0type=N'SCHEMA',@level0name='library',"
      "@level1type=N'TABLE',@level1name='books',"
      "@level2type=N'COLUMN',@level2name='id';\n\n"
      'CREATE UNIQUE INDEX [books_title_key] ON [library].[books] ([title]);\n'
      'CREATE INDEX [books_year_idx] ON [library].[books] ([year]);',
    );
  });

  test('primary key falls back to column flags then the tracked key', () {
    final flagged = SqlTable(
      name: 't',
      schemaName: 'public',
      columns: const <SqlColumn>[
        SqlColumn(name: 'a', type: 'TEXT', isPrimaryKey: true),
        SqlColumn(name: 'b', type: 'TEXT', isPrimaryKey: true),
      ],
    );
    expect(
      buildTableDdl(
        dialect: SqlDialect.postgres,
        database: 'db',
        table: flagged,
      ),
      contains('PRIMARY KEY ("a", "b")'),
    );

    final tracked = SqlTable(
      name: 't',
      schemaName: 'public',
      primaryKey: 'key',
      columns: const <SqlColumn>[SqlColumn(name: 'key', type: 'TEXT')],
    );
    expect(
      buildTableDdl(
        dialect: SqlDialect.postgres,
        database: 'db',
        table: tracked,
      ),
      contains('PRIMARY KEY ("key")'),
    );
  });

  test('identifiers with quotes are escaped', () {
    final ddl = buildTableDdl(
      dialect: SqlDialect.postgres,
      database: 'db',
      table: SqlTable(
        name: 'my"table',
        schemaName: 'public',
        columns: const <SqlColumn>[
          SqlColumn(name: 'a"b', type: 'TEXT'),
        ],
      ),
    );

    expect(ddl, contains('CREATE TABLE "public"."my""table"'));
    expect(ddl, contains('"a""b" TEXT'));
  });

  test('view DDL wraps the SELECT body once for PostgreSQL', () {
    expect(
      buildViewDdl(
        dialect: SqlDialect.postgres,
        database: 'library',
        schema: 'public',
        name: 'book_titles',
        definition: 'SELECT title FROM books',
      ),
      'CREATE OR REPLACE VIEW "public"."book_titles" AS\n'
      'SELECT title FROM books;',
    );

    expect(
      buildViewDdl(
        dialect: SqlDialect.postgres,
        database: 'library',
        schema: 'public',
        name: 'book_titles',
        definition: 'CREATE OR REPLACE VIEW "public"."book_titles" AS\n'
            '  SELECT title FROM books;',
      ),
      'CREATE OR REPLACE VIEW "public"."book_titles" AS\n'
      'SELECT title FROM books;',
    );
  });

  test('view DDL preserves a pretty-printed PostgreSQL SELECT', () {
    const select = 'SELECT s.id,\n'
        '  s.name\n'
        'FROM "service-campaign".segment s';
    expect(
      buildViewDdl(
        dialect: SqlDialect.postgres,
        database: 'db_cdp_staging',
        schema: 'service-campaign',
        name: 'segment_view',
        definition: select,
      ),
      'CREATE OR REPLACE VIEW "service-campaign"."segment_view" AS\n'
      '$select;',
    );
  });

  test('MySQL view DDL uses the database as namespace', () {
    expect(
      buildViewDdl(
        dialect: SqlDialect.mysql,
        database: 'library',
        schema: 'library',
        name: 'book_titles',
        definition: 'SELECT title FROM books',
      ),
      'CREATE OR REPLACE VIEW `library`.`book_titles` AS\n'
      'SELECT title FROM books;',
    );
  });

  test('SQL Server view DDL uses CREATE OR ALTER VIEW', () {
    expect(
      buildViewDdl(
        dialect: SqlDialect.sqlServer,
        database: 'library',
        schema: 'dbo',
        name: 'book_titles',
        definition: 'SELECT title FROM books',
      ),
      'CREATE OR ALTER VIEW [library].[book_titles] AS\n'
      'SELECT title FROM books;',
    );

    expect(
      buildViewDdl(
        dialect: SqlDialect.sqlServer,
        database: 'library',
        schema: 'dbo',
        name: 'book_titles',
        definition: 'CREATE VIEW [dbo].[v] AS\n  SELECT title FROM books;',
      ),
      'CREATE OR ALTER VIEW [library].[book_titles] AS\n'
      'SELECT title FROM books;',
    );
  });

  test('view DDL reports an unavailable definition', () {
    expect(
      buildViewDdl(
        dialect: SqlDialect.postgres,
        database: 'library',
        schema: 'public',
        name: 'book_titles',
        definition: '   ',
      ),
      '-- Definition not loaded for "public"."book_titles".\n'
      '-- Press Reload to fetch it from the server.',
    );

    expect(
      buildViewDdl(
        dialect: SqlDialect.postgres,
        database: 'library',
        schema: 'service-campaign',
        name: 'segment-view',
        definition: '',
        definitionError: 'Exception: relation does not exist\nDetail: typo',
      ),
      '-- Definition unavailable for "service-campaign"."segment-view": '
      'Exception: relation does not exist Detail: typo',
    );
  });

  test('viewSelectStatement accepts bare SELECT and catalog DDL', () {
    expect(viewSelectStatement('SELECT 1;'), 'SELECT 1');
    expect(
      viewSelectStatement(
        'CREATE VIEW "public"."v" AS\n  SELECT title FROM books;',
      ),
      'SELECT title FROM books',
    );
    expect(
      viewSelectStatement(
        'CREATE OR REPLACE VIEW "public"."v" AS\n  SELECT title FROM books;',
      ),
      'SELECT title FROM books',
    );
    expect(
      viewSelectStatement(
        'CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` '
        'SQL SECURITY DEFINER VIEW `library`.`v` '
        'AS select `title` from `books`;',
      ),
      'select `title` from `books`',
    );
    expect(viewSelectStatement('   '), '');
    expect(
      viewSelectStatement('-- Definition unavailable for "public"."v".'),
      '',
    );
    expect(
      viewSelectStatement(
        '-- Definition not loaded for "public"."v".\n'
        '-- Press Reload to fetch it from the server.',
      ),
      '',
    );
    expect(
      viewSelectStatement('-- a leading comment\nSELECT 1;'),
      'SELECT 1',
    );
  });
}
