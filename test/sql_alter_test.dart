// Unit tests for the SQL preview shown before a Structure change is applied.

import 'package:flutter_test/flutter_test.dart';

import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_alter.dart';

void main() {
  const column = SqlColumn(
    name: 'display name',
    type: 'VARCHAR(255)',
    nullable: false,
    defaultValue: "'anonymous'",
    comment: "User's public name",
  );

  test('PostgreSQL add quotes identifiers and emits a comment statement', () {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.postgres,
      db: 'library',
      schema: 'public',
      table: 'users',
      change: SqlColumnChange.add(column),
    );

    expect(statements, <String>[
      'ALTER TABLE "public"."users" ADD COLUMN "display name" VARCHAR(255) '
          'NOT NULL DEFAULT \'anonymous\';',
      'COMMENT ON COLUMN "public"."users"."display name" IS '
          '\'User\'\'s public name\';',
    ]);
  });

  test('PostgreSQL edit emits each changed attribute and clears comments', () {
    const original = SqlColumn(
      name: 'old_name',
      type: 'TEXT',
      nullable: true,
      defaultValue: '0',
      comment: 'Old comment',
    );
    const updated = SqlColumn(
      name: 'new_name',
      type: 'INTEGER',
      nullable: false,
    );

    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.postgres,
      db: 'library',
      schema: 'public',
      table: 'books',
      change: SqlColumnChange.edit(original, updated),
    );

    expect(statements, <String>[
      'ALTER TABLE "public"."books" RENAME COLUMN "old_name" TO "new_name";',
      'ALTER TABLE "public"."books" ALTER COLUMN "new_name" TYPE INTEGER;',
      'ALTER TABLE "public"."books" ALTER COLUMN "new_name" SET NOT NULL;',
      'ALTER TABLE "public"."books" ALTER COLUMN "new_name" DROP DEFAULT;',
      'COMMENT ON COLUMN "public"."books"."new_name" IS NULL;',
    ]);
  });

  test('MySQL add uses backticks and inline COMMENT', () {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.mysql,
      db: 'library',
      schema: 'library',
      table: 'books',
      change: SqlColumnChange.add(column),
    );

    expect(statements, <String>[
      'ALTER TABLE `library`.`books` ADD COLUMN `display name` VARCHAR(255) '
          'NOT NULL DEFAULT \'anonymous\' COMMENT \'User\'\'s public name\';',
    ]);
  });

  test('MySQL rename uses CHANGE COLUMN with the full definition', () {
    const original = SqlColumn(name: 'old', type: 'TEXT', nullable: true);
    const updated =
        SqlColumn(name: 'new', type: 'VARCHAR(50)', nullable: false);

    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.mysql,
      db: 'library',
      schema: 'library',
      table: 'books',
      change: SqlColumnChange.edit(original, updated),
    );

    expect(statements, <String>[
      'ALTER TABLE `library`.`books` CHANGE COLUMN `old` `new` VARCHAR(50) '
          'NOT NULL;',
    ]);
  });

  test('SQL Server add uses brackets and MS_Description extended properties', () {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.sqlServer,
      db: 'library',
      schema: 'dbo',
      table: 'users',
      change: SqlColumnChange.add(column),
    );

    expect(statements.first, startsWith('ALTER TABLE [library].[dbo].[users] '));
    expect(
      statements.first,
      'ALTER TABLE [library].[dbo].[users] ADD [display name] VARCHAR(255) '
      "NOT NULL DEFAULT 'anonymous';",
    );
    expect(statements, hasLength(3));
    expect(statements[1], contains('sys.sp_dropextendedproperty'));
    expect(statements[2], contains('sys.sp_addextendedproperty'));
    expect(statements[2], contains(r"@value=N'User''s public name'"));
  });

  test('SQL Server edit emits sp_rename, ALTER COLUMN and default constraint',
      () {
    const original = SqlColumn(name: 'old', type: 'VARCHAR(50)', nullable: true);
    const updated = SqlColumn(
      name: 'new',
      type: 'NVARCHAR(100)',
      nullable: false,
      defaultValue: '0',
    );

    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.sqlServer,
      db: 'library',
      schema: 'dbo',
      table: 'users',
      change: SqlColumnChange.edit(original, updated),
    );

    expect(
      statements[0],
      "EXEC sp_rename '[library].[dbo].[users].[old]', 'new', 'COLUMN';",
    );
    expect(
      statements[1],
      'ALTER TABLE [library].[dbo].[users] ALTER COLUMN [new] '
      'NVARCHAR(100) NOT NULL;',
    );
    expect(statements[2], contains('sys.default_constraints'));
    expect(
      statements[3],
      'ALTER TABLE [library].[dbo].[users] ADD CONSTRAINT [DF_users_new] '
      'DEFAULT 0 FOR [new];',
    );
    expect(statements, hasLength(4));
  });

  test('SQL Server delete drops the default constraint before the column', () {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.sqlServer,
      db: 'library',
      schema: 'dbo',
      table: 'users',
      change: SqlColumnChange.delete(column),
    );

    expect(statements, hasLength(2));
    expect(statements.first, contains('sys.default_constraints'));
    expect(
      statements.last,
      'ALTER TABLE [library].[dbo].[users] DROP COLUMN [display name];',
    );
  });

  test('delete quotes the column for the active dialect', () {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.mysql,
      db: 'library',
      schema: 'library',
      table: 'books',
      change: SqlColumnChange.delete(column),
    );

    expect(statements, <String>[
      'ALTER TABLE `library`.`books` DROP COLUMN `display name`;',
    ]);
  });
}
