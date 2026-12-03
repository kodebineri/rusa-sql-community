// Unit tests for the Insert Row template derived from a table's own columns.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_row_template.dart';

SqlColumn _col(
  String name,
  String type, {
  bool nullable = true,
  bool isPrimaryKey = false,
  String? defaultValue,
}) =>
    SqlColumn(
      name: name,
      type: type,
      nullable: nullable,
      isPrimaryKey: isPrimaryKey,
      defaultValue: defaultValue,
    );

void main() {
  final fixedClock = DateTime.utc(2026, 12, 3, 10, 30);

  test('template keys are the selected table columns, in catalogue order', () {
    final template = buildRowTemplate(
      columns: [
        _col('id', 'TEXT', nullable: false, isPrimaryKey: true),
        _col('name', 'TEXT', nullable: false),
        _col('city', 'TEXT', nullable: false),
        _col('country', 'TEXT', nullable: false),
        _col('founded_year', 'INTEGER', nullable: false),
      ],
      primaryKey: 'id',
      now: fixedClock,
    );

    expect(
      template.keys,
      ['id', 'name', 'city', 'country', 'founded_year'],
    );
    // The old fixed template leaked these into every table.
    expect(template.containsKey('title'), isFalse);
    expect(template.containsKey('status'), isFalse);
    expect(template.containsKey('created_at'), isFalse);
  });

  test('samples follow the column type of the table', () {
    final template = buildRowTemplate(
      columns: [
        _col('id', 'TEXT', nullable: false, isPrimaryKey: true),
        _col('title', 'TEXT', nullable: false),
        _col('isbn', 'TEXT', nullable: false),
        _col('genre_ids', 'TEXT[]', nullable: false),
        _col('copies_available', 'INTEGER', nullable: false),
        _col('rating', 'NUMERIC', nullable: false),
        _col('published_year', 'INTEGER', nullable: false),
        _col('in_print', 'BOOLEAN', nullable: false),
        _col('metadata', 'JSONB', nullable: false),
        _col('published_on', 'DATE', nullable: false),
        _col('created_at', 'TIMESTAMP WITH TIME ZONE', nullable: false),
      ],
      primaryKey: 'id',
      now: fixedClock,
    );

    expect(template['title'], 'New Title');
    expect(template['isbn'], '978-0-00-000000-0');
    expect(template['genre_ids'], isEmpty);
    expect(template['copies_available'], 0);
    expect(template['rating'], 0);
    expect(template['published_year'], 0);
    expect(template['in_print'], isFalse);
    expect(template['metadata'], isEmpty);
    expect(template['published_on'], '2026-12-03');
    expect(template['created_at'], '2026-12-03T10:30:00.000Z');
  });

  test('foreign-key columns reuse a reference already in the table', () {
    final rows = [
      SqlRow('b1', <String, dynamic>{
        'id': 'b1',
        'title': 'The Silent Horizon',
        'publisher_id': 'publisher-010',
      }),
    ];
    final template = buildRowTemplate(
      columns: [
        _col('id', 'TEXT', nullable: false, isPrimaryKey: true),
        _col('title', 'TEXT', nullable: false),
        _col('publisher_id', 'TEXT', nullable: false),
      ],
      primaryKey: 'id',
      rows: rows,
      now: fixedClock,
    );

    expect(template['publisher_id'], 'publisher-010');
    // The primary key is still fresh, never the existing row's key.
    expect(template['id'], isNot('b1'));
    // Non-reference text columns get a placeholder, not row data.
    expect(template['title'], 'New Title');
  });

  test('a server-assigned primary key is omitted from the template', () {
    final template = buildRowTemplate(
      columns: [
        _col(
          'id',
          'INTEGER',
          nullable: false,
          isPrimaryKey: true,
          defaultValue: "nextval('books_id_seq'::regclass)",
        ),
        _col('title', 'TEXT', nullable: false),
      ],
      primaryKey: 'id',
      now: fixedClock,
    );

    expect(template.containsKey('id'), isFalse);
    expect(template['title'], 'New Title');
  });

  test('an integer primary key without a default gets a numeric id', () {
    final template = buildRowTemplate(
      columns: [
        _col('book_id', 'BIGINT', nullable: false, isPrimaryKey: true),
        _col('title', 'TEXT', nullable: false),
      ],
      primaryKey: 'book_id',
      now: fixedClock,
    );

    expect(template.containsKey('book_id'), isTrue);
    expect(template['book_id'], isA<String>());
    expect(int.tryParse(template['book_id'] as String), isNotNull);
  });

  test('a text primary key keeps the hex id style', () {
    final template = buildRowTemplate(
      columns: [
        _col('id', 'TEXT', nullable: false, isPrimaryKey: true),
      ],
      primaryKey: 'id',
      now: fixedClock,
    );

    expect(template['id'], isA<String>());
    expect(int.tryParse(template['id'] as String), isNull);
  });

  test('missing catalogue columns fall back to the primary key only', () {
    final template = buildRowTemplate(
      columns: const <SqlColumn>[],
      primaryKey: 'id',
      now: fixedClock,
    );

    expect(template.keys, ['id']);
  });

  test('primary key detection trusts the table name over the column flag', () {
    // Live services set table.primaryKey but may not flag the column.
    expect(
      isPrimaryKeyColumn(_col('Book_ID', 'TEXT'), 'book_id'),
      isTrue,
    );
    expect(isPrimaryKeyColumn(_col('title', 'TEXT'), 'id'), isFalse);
    // The seeded sample columns do carry the flag.
    expect(
      isPrimaryKeyColumn(_col('id', 'TEXT', isPrimaryKey: true), ''),
      isTrue,
    );
  });

  test('integer types are recognised across dialects', () {
    for (final type in const <String>[
      'INTEGER',
      'BIGINT',
      'SMALLINT',
      'INT',
      'TINYINT(1)',
      'MEDIUMINT',
      'SERIAL',
      'BIGSERIAL',
    ]) {
      expect(isIntegerType(type), isTrue, reason: type);
    }
    for (final type in const <String>[
      'TEXT',
      'VARCHAR(255)',
      'NUMERIC',
      'BOOLEAN',
      'INTERVAL',
      'TIMESTAMP',
    ]) {
      expect(isIntegerType(type), isFalse, reason: type);
    }
  });

  test('no two inserts generate the same primary key', () {
    final columns = [
      _col('id', 'TEXT', nullable: false, isPrimaryKey: true),
    ];
    final first = buildRowTemplate(
      columns: columns,
      primaryKey: 'id',
      now: fixedClock,
    );
    final second = buildRowTemplate(
      columns: columns,
      primaryKey: 'id',
      now: fixedClock.add(const Duration(microseconds: 1)),
    );
    expect(first['id'], isNot(second['id']));
  });
}
