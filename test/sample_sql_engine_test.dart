// Unit tests for the bundled, offline SQL engine.

import 'package:flutter_test/flutter_test.dart';

import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/services/sql_engine.dart';

void main() {
  setUp(() async {
    await databaseEngine.reload();
  });

  tearDown(() async {
    await databaseEngine.reload();
  });

  test('seed exposes two databases with public schemas and sample tables', () {
    expect(databaseEngine.isLocal, isTrue);
    expect(databaseEngine.connectionLabel, 'Sample Data');
    expect(
      databaseEngine.getDatabases().map((db) => db.name).toList(),
      <String>['library', 'social_networks'],
    );

    final books = databaseEngine.getTable('library', 'public', 'books')!;
    final users = databaseEngine.getTable(
      'social_networks',
      'public',
      'users',
    )!;
    expect(books.rows, hasLength(50));
    expect(books.primaryKey, 'id');
    expect(books.indexes.first.primary, isTrue);
    expect(users.rows, hasLength(50));
    expect(
      databaseEngine.getDatabase('library')!.schemaList.single.name,
      'public',
    );
  });

  test('findRows applies WHERE, ORDER BY, projection and paging', () {
    final result = databaseEngine.findRows(
      'library',
      'public',
      'books',
      const SqlQueryOptions(
        where: 'published_year > 2020',
        columns: 'title, published_year',
        orderBy: 'published_year DESC',
        offset: 0,
        limit: 10,
      ),
    );

    expect(result.totalCount, 1);
    expect(result.rows, hasLength(1));
    expect(result.rows.single.data, <String, dynamic>{
      'title': 'Algorithms of the Mind',
      'published_year': 2022,
    });
  });

  test(
    'executeSql handles SELECT and SHOW, and reports unsupported verbs',
    () async {
      final selected = await databaseEngine.executeSql(
        "SELECT title FROM books WHERE author LIKE '%Vance%'",
        db: 'library',
        schema: 'public',
      );
      expect(selected.totalCount, 1);
      expect(selected.rows.single.data['title'], 'Algorithms of the Mind');

      final tables = await databaseEngine.executeSql(
        'SHOW TABLES FROM library',
        db: 'library',
      );
      expect(tables.rows.map((row) => row.data['table']).toList(), <String>[
        'books',
        'publishers',
        'genres',
      ]);

      final unsupported = await databaseEngine.executeSql(
        "UPDATE books SET title = 'Nope'",
        db: 'library',
      );
      expect(unsupported.rows, isEmpty);
      expect(unsupported.message, contains('Only SELECT and SHOW'));
    },
  );

  test('executeSql result columns follow the SELECT projection', () async {
    final result = await databaseEngine.executeSql(
      'SELECT title, author, published_year, rating FROM books '
      'WHERE rating >= 4.5 ORDER BY rating DESC',
      db: 'library',
      schema: 'public',
    );

    // The grid renders `result.columns`, so an unselected column (the primary
    // key, here) must not appear as an all-NULL column.
    expect(result.columns.map((column) => column.name).toList(), <String>[
      'title',
      'author',
      'published_year',
      'rating',
    ]);
    expect(result.columns.first.type, 'TEXT');
    expect(result.columns.last.type, 'NUMERIC');
    for (final row in result.rows) {
      expect(row.data.keys, isNot(contains('id')));
    }

    final wildcard = await databaseEngine.executeSql(
      'SELECT * FROM books',
      db: 'library',
      schema: 'public',
    );
    expect(
      wildcard.columns.map((column) => column.name).toList(),
      databaseEngine
          .getTable('library', 'public', 'books')!
          .columns
          .map((column) => column.name)
          .toList(),
    );
  });

  test('executeSql honours bare and AS column aliases', () async {
    final result = await databaseEngine.executeSql(
      'SELECT title AS book, rating score FROM books',
      db: 'library',
      schema: 'public',
    );

    expect(result.columns.map((column) => column.name).toList(),
        <String>['book', 'score']);
    expect(result.rows.first.data['book'], isNotNull);
    expect(result.rows.first.data['score'], isNotNull);
  });

  test('executeSql pages through capped Query tab results', () async {
    await databaseEngine.createTable('library', 'public', 'large');
    final table = databaseEngine.getTable('library', 'public', 'large')!;
    for (var i = 0; i < 250; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }

    final firstPage = await databaseEngine.executeSql(
      'SELECT * FROM large',
      db: 'library',
      schema: 'public',
      maxRows: 200,
    );
    expect(firstPage.rows, hasLength(200));
    expect(firstPage.totalCount, 250);
    expect(firstPage.hasMore, isTrue);
    expect(firstPage.totalIsExact, isTrue);

    final secondPage = await databaseEngine.executeSql(
      'SELECT * FROM large',
      db: 'library',
      schema: 'public',
      maxRows: 200,
      offset: 200,
    );
    expect(secondPage.rows, hasLength(50));
    expect(secondPage.totalCount, 250);
    expect(secondPage.hasMore, isFalse);

    final explicitLimit = await databaseEngine.executeSql(
      'SELECT * FROM large LIMIT 50',
      db: 'library',
      schema: 'public',
      maxRows: 200,
    );
    expect(explicitLimit.rows, hasLength(50));
    expect(explicitLimit.totalCount, 50);
    expect(explicitLimit.hasMore, isFalse);
  });

  test('importRows reports progress for every row', () async {
    await databaseEngine.createTable('library', 'public', 'progress_target');
    final progress = <(int, int)>[];
    await databaseEngine.importRows(
      'library',
      'public',
      'progress_target',
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'a'},
        <String, dynamic>{'id': 'b'},
        <String, dynamic>{'id': 'c'},
      ],
      onProgress: (done, total) => progress.add((done, total)),
    );

    expect(progress, <(int, int)>[(1, 3), (2, 3), (3, 3)]);
  });

  test('importRows appends, resolves duplicates and replaces', () async {
    await databaseEngine.createTable('library', 'public', 'import_target');
    final table =
        databaseEngine.getTable('library', 'public', 'import_target')!;
    table.rows.addAll(<SqlRow>[
      SqlRow('a', <String, dynamic>{'id': 'a', 'name': 'first'}),
      SqlRow('b', <String, dynamic>{'id': 'b', 'name': 'second'}),
    ]);

    // keepFirst: the existing duplicate wins, the new row is added.
    var result = await databaseEngine.importRows(
      'library',
      'public',
      'import_target',
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'a', 'name': 'ignored'},
        <String, dynamic>{'id': 'c', 'name': 'third'},
      ],
      conflict: SqlImportConflict.keepFirst,
    );
    expect(result.written, 1);
    expect(result.skipped, 1);
    expect(result.cleared, isFalse);
    expect(
      table.rows.firstWhere((row) => row.id == 'a').data['name'],
      'first',
    );

    // keepLast: the imported duplicate overwrites the existing row.
    result = await databaseEngine.importRows(
      'library',
      'public',
      'import_target',
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'a', 'name': 'last'},
        <String, dynamic>{'id': 'b', 'name': 'patched'},
      ],
      conflict: SqlImportConflict.keepLast,
    );
    expect(result.written, 2);
    expect(result.skipped, 0);
    expect(
      table.rows.firstWhere((row) => row.id == 'a').data['name'],
      'last',
    );

    // replace: every existing row is removed first.
    result = await databaseEngine.importRows(
      'library',
      'public',
      'import_target',
      <Map<String, dynamic>>[
        <String, dynamic>{'id': 'only', 'name': 'single'},
      ],
      mode: SqlImportMode.replace,
      conflict: SqlImportConflict.keepLast,
    );
    expect(result.cleared, isTrue);
    expect(result.written, 1);
    expect(table.rows.map((row) => row.id).toList(), <String>['only']);
    expect(table.rowCount, 1);
  });

  test(
    'a table without a primary key accepts inserts but not row edits',
    () async {
      await databaseEngine.createTable('library', 'public', 'logs');
      final logs = databaseEngine.getTable('library', 'public', 'logs')!;
      logs.primaryKey = '';
      expect(logs.canEdit, isFalse);
      expect(logs.canInsert, isTrue);

      final inserted = await databaseEngine.insertRow(
        'library',
        'public',
        'logs',
        <String, dynamic>{'message': 'started'},
      );
      expect(logs.rows, hasLength(1));
      expect(logs.rows.first.data['message'], 'started');
      // No row identity exists, so the row is not addressable.
      expect(inserted.id, isEmpty);
      // A synthetic `id` must not be invented for a keyless table.
      expect(logs.rows.first.data.containsKey('id'), isFalse);

      // Edit/delete still need a primary key and stay unavailable.
      expect(
        await databaseEngine.updateRow(
          'library',
          'public',
          'logs',
          inserted.id,
          <String, dynamic>{'message': 'now'},
        ),
        isFalse,
      );
      expect(
        await databaseEngine.deleteRow(
          'library',
          'public',
          'logs',
          inserted.id,
        ),
        isFalse,
      );
      expect(logs.rows.first.data['message'], 'started');
    },
  );

  test(
    'insert, update and delete mutate the live table and reload restores it',
    () async {
      final books = databaseEngine.getTable('library', 'public', 'books')!;
      final initialTitles = books.rows.map((row) => row.data['title']).toList();

      final inserted = await databaseEngine.insertRow(
        'library',
        'public',
        'books',
        <String, dynamic>{'title': 'New Book', 'published_year': 2026},
      );
      expect(books.rows, hasLength(51));
      expect(books.rows.first.id, inserted.id);
      expect(books.rowCount, 51);

      expect(
        await databaseEngine.updateRow(
          'library',
          'public',
          'books',
          inserted.id,
          <String, dynamic>{'title': 'Renamed Book'},
        ),
        isTrue,
      );
      expect(books.rows.first.data['title'], 'Renamed Book');

      expect(
        await databaseEngine.deleteRow(
          'library',
          'public',
          'books',
          inserted.id,
        ),
        isTrue,
      );
      expect(
        await databaseEngine.deleteRow(
          'library',
          'public',
          'books',
          inserted.id,
        ),
        isFalse,
      );
      expect(books.rows, hasLength(50));

      await databaseEngine.reload();
      expect(
        databaseEngine
            .getTable('library', 'public', 'books')!
            .rows
            .map((row) => row.data['title'])
            .toList(),
        initialTitles,
      );
    },
  );

  test(
    'applyColumnChange adds, edits and deletes sample table columns',
    () async {
      final books = databaseEngine.getTable('library', 'public', 'books')!;
      await databaseEngine.applyColumnChange(
        'library',
        'public',
        'books',
        SqlColumnChange.add(
          const SqlColumn(name: 'shelf', type: 'TEXT', defaultValue: "'main'"),
        ),
      );
      expect(books.column('shelf'), isNotNull);
      expect(books.rows.every((row) => row.data['shelf'] == 'main'), isTrue);

      final shelf = books.column('shelf')!;
      await databaseEngine.applyColumnChange(
        'library',
        'public',
        'books',
        SqlColumnChange.edit(
          shelf,
          shelf.copyWith(name: 'location', comment: 'Shelf location'),
        ),
      );
      expect(books.column('shelf'), isNull);
      expect(books.column('location')?.comment, 'Shelf location');
      expect(books.rows.first.data.containsKey('shelf'), isFalse);
      expect(books.rows.first.data['location'], 'main');

      await databaseEngine.applyColumnChange(
        'library',
        'public',
        'books',
        SqlColumnChange.delete(books.column('location')!),
      );
      expect(books.column('location'), isNull);
      expect(books.rows.first.data.containsKey('location'), isFalse);
    },
  );

  test('analyzeSchema reports column types, counts and numeric bounds', () {
    final stats = databaseEngine.analyzeSchema('library', 'public', 'books');
    final title = stats.firstWhere((stat) => stat.name == 'title');
    final year = stats.firstWhere((stat) => stat.name == 'published_year');

    expect(title.totalValues, 50);
    expect(title.distinctCount, 50);
    expect(title.types.single.type, 'TEXT');
    expect(year.types.single.type, 'INTEGER');
    expect(year.min, 1998);
    expect(year.max, 2022);
  });

  test('DDL helpers create, rename and drop database objects', () async {
    await databaseEngine.createDatabase('scratch');
    await databaseEngine.createTable('scratch', 'public', 'notes');
    final index = await databaseEngine.createIndex(
      'scratch',
      'public',
      'notes',
      'notes_title_idx',
      const <String>['title'],
    );
    expect(index.name, 'notes_title_idx');

    await databaseEngine.createView(
      'scratch',
      'public',
      'note_titles',
      'SELECT title FROM notes',
    );
    final view = databaseEngine.getTable('scratch', 'public', 'note_titles')!;
    expect(view.isView, isTrue);
    expect(view.viewDefinition, 'SELECT title FROM notes');

    await databaseEngine.renameTable('scratch', 'public', 'notes', 'memos');
    expect(databaseEngine.getTable('scratch', 'public', 'memos'), isNotNull);
    expect(
      await databaseEngine.dropIndex(
        'scratch',
        'public',
        'memos',
        'notes_title_idx',
      ),
      isTrue,
    );
    await databaseEngine.dropDatabase('scratch');
    expect(databaseEngine.getDatabase('scratch'), isNull);
  });

  test('partitions can be created, renamed and dropped', () async {
    final books = databaseEngine.getTable('library', 'public', 'books')!;
    expect(books.partitions.map((p) => p.name), <String>[
      'books_2022',
      'books_2023',
    ]);

    final created = await databaseEngine.createPartition(
      'library',
      'public',
      'books',
      'books_2024',
      strategy: 'RANGE',
      bounds: "FOR VALUES FROM ('2024-01-01') TO ('2025-01-01')",
    );
    expect(created.bounds, contains('2024-01-01'));
    expect(books.partitions.map((p) => p.name).last, 'books_2024');

    await expectLater(
      databaseEngine.createPartition(
        'library',
        'public',
        'books',
        'books_2024',
        strategy: 'RANGE',
        bounds: 'FOR VALUES FROM (1) TO (2)',
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      await databaseEngine.renamePartition(
        'library',
        'public',
        'books',
        'books_2024',
        'books_latest',
      ),
      isTrue,
    );
    expect(
      books.partitions.map((p) => p.name),
      contains('books_latest'),
    );

    expect(
      await databaseEngine.dropPartition(
        'library',
        'public',
        'books',
        'books_latest',
      ),
      isTrue,
    );
    expect(books.partitions.map((p) => p.name), <String>[
      'books_2022',
      'books_2023',
    ]);
  });
}
