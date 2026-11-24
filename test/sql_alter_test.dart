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
