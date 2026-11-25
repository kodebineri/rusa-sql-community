// Unit tests for the shared row-identity helper used by the live catalogues.

import 'package:flutter_test/flutter_test.dart';

import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/services/database_engine.dart';

void main() {
  List<SqlColumn> columns(List<(String, bool)> specs) => [
        for (final (name, nullable) in specs)
          SqlColumn(name: name, type: 'TEXT', nullable: nullable),
      ];

  test('unique row identity prefers a column named id', () {
    final cols = columns(const [
      ('code', false),
      ('id', false),
    ]);

    expect(pickUniqueRowIdentity(const ['code', 'id'], cols), 'id');
  });

  test('unique row identity prefers a non-null candidate', () {
    final cols = columns(const [
      ('nullable_code', true),
      ('code', false),
    ]);

    expect(pickUniqueRowIdentity(const ['nullable_code', 'code'], cols), 'code');
  });

  test('unique row identity still accepts a nullable id', () {
    final cols = columns(const [('id', true)]);

    expect(pickUniqueRowIdentity(const ['id'], cols), 'id');
  });

  test('unique row identity returns null without a matching column', () {
    final cols = columns(const [('code', false)]);

    expect(pickUniqueRowIdentity(const ['missing', 'ghost'], cols), isNull);
  });

  test('applyRowIdentity resolves casing and rekeys already loaded rows', () {
    final table = SqlTable(
      name: 'items',
      schemaName: 'public',
      primaryKey: '',
      rows: [SqlRow('', <String, dynamic>{'uuid': 'abc'})],
    );
    final cols = columns(const [('uuid', false)]);

    applyRowIdentity(table, cols, 'UUID');

    expect(table.primaryKey, 'uuid');
    expect(table.canEdit, isTrue);
    expect(table.rows.single.id, 'abc');
    expect(cols.single.isPrimaryKey, isTrue);
    expect(cols.single.nullable, isFalse);
  });
}
