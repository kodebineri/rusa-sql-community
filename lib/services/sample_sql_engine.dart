import '../models/sql_models.dart';
import '../utils/sql_ddl.dart';
import '../utils/sql_query.dart';
import '../utils/sql_result_limit.dart';
import 'database_engine.dart';

/// Bundled offline SQL data.
///
/// The two sample datasets mirror `sample_library.json` and
/// `sample_social_network.json` in the repository root. They are exposed as
/// SQL databases with a `public` schema, primary-keyed by `id`, so the whole
/// UI can be explored without a server.
class SampleSqlEngine extends SqlEngineBase {
  static final SampleSqlEngine instance = SampleSqlEngine.seeded();

  SampleSqlEngine();

  factory SampleSqlEngine.seeded() => SampleSqlEngine()..seedSampleData();

  @override
  bool get isLocal => true;

  @override
  String get connectionLabel => 'Sample Data';

  @override
  String? get activeDatabase => null;

  void seedSampleData() {
    final books = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a001',
        'title': 'The Silent Horizon',
        'author': 'Elena Rostova',
        'isbn': '978-3-16-148410-0',
        'published_year': 2019,
        'publisher_id': '60c72b2f9b1d8b0015f8a010',
        'genre_ids': ['60c72b2f9b1d8b0015f8a020', '60c72b2f9b1d8b0015f8a021'],
        'copies_available': 4,
        'rating': 4.5,
      },
      {
        'id': '60c72b2f9b1d8b0015f8a002',
        'title': 'Algorithms of the Mind',
        'author': 'Dr. Marcus Vance',
        'isbn': '978-1-23-456789-7',
        'published_year': 2022,
        'publisher_id': '60c72b2f9b1d8b0015f8a011',
        'genre_ids': ['60c72b2f9b1d8b0015f8a022'],
        'copies_available': 2,
        'rating': 4.8,
      },
    ];
    final publishers = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a010',
        'name': 'Apex Academic Press',
        'city': 'Boston',
        'country': 'USA',
        'founded_year': 1985,
      },
      {
        'id': '60c72b2f9b1d8b0015f8a011',
        'name': 'Vanguard Publishing House',
        'city': 'London',
        'country': 'UK',
        'founded_year': 2001,
      },
    ];
    final genres = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a020',
        'name': 'Science Fiction',
        'description':
            'Speculative fiction dealing with imaginative and futuristic concepts.',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a021',
        'name': 'Mystery',
        'description':
            'Fiction revolving around the solution of a crime or secrets.',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a022',
        'name': 'Technology',
        'description':
            'Non-fiction works discussing computing, artificial intelligence, and software.',
      },
    ];
    final users = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a030',
        'username': 'coder_sam',
        'email': 'samuel.dev@example.com',
        'profile': {
          'display_name': 'Sam Thorne',
          'bio': 'Building scalable systems and drinking espresso.',
          'location': 'Seattle, WA',
        },
        'followers_count': 342,
        'created_at': '2023-01-15T08:30:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a031',
        'username': 'design_maya',
        'email': 'maya.art@example.com',
        'profile': {
          'display_name': 'Maya Lin',
          'bio': 'UI/UX enthusiast and digital illustrator.',
          'location': 'Toronto, Canada',
        },
        'followers_count': 1280,
        'created_at': '2023-03-22T14:15:00.000Z',
      },
    ];
    final posts = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a040',
        'author_id': '60c72b2f9b1d8b0015f8a030',
        'content': 'Just ran my first SQL join and loving the flexibility.',
        'tags': ['sql', 'database', 'backend'],
        'likes_count': 42,
        'created_at': '2023-10-01T10:00:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a041',
        'author_id': '60c72b2f9b1d8b0015f8a031',
        'content':
            "Minimalist design isn't about removing features—it's about removing friction.",
        'tags': ['design', 'ux', 'product'],
        'likes_count': 115,
        'created_at': '2023-10-02T16:45:00.000Z',
      },
    ];
    final comments = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a050',
        'post_id': '60c72b2f9b1d8b0015f8a040',
        'author_id': '60c72b2f9b1d8b0015f8a031',
        'text':
            'Congrats Sam! Joins are a game changer once you get indexing right.',
        'created_at': '2023-10-01T10:15:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a051',
        'post_id': '60c72b2f9b1d8b0015f8a041',
        'author_id': '60c72b2f9b1d8b0015f8a030',
        'text': '100% agree. Simple interfaces hide complex engineering.',
        'created_at': '2023-10-02T17:05:00.000Z',
      },
    ];

    final library = SqlSchema('public');
    library.tables['books'] = _table(
      'books',
      'public',
      books,
      indexes: [
        const SqlIndex(
          name: 'books_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'books_isbn_key', columns: ['isbn'], unique: true),
        const SqlIndex(
          name: 'books_publisher_id_idx',
          columns: ['publisher_id'],
        ),
      ],
    );
    library.tables['publishers'] = _table(
      'publishers',
      'public',
      publishers,
      indexes: [
        const SqlIndex(
          name: 'publishers_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'publishers_name_idx', columns: ['name']),
      ],
    );
    library.tables['genres'] = _table(
      'genres',
      'public',
      genres,
      indexes: [
        const SqlIndex(
          name: 'genres_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'genres_name_idx', columns: ['name']),
      ],
    );

    final social = SqlSchema('public');
    social.tables['users'] = _table(
      'users',
      'public',
      users,
      indexes: [
        const SqlIndex(
          name: 'users_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(
          name: 'users_username_key',
          columns: ['username'],
          unique: true,
        ),
        const SqlIndex(
          name: 'users_email_key',
          columns: ['email'],
          unique: true,
        ),
      ],
    );
    social.tables['posts'] = _table(
      'posts',
      'public',
      posts,
      indexes: [
        const SqlIndex(
          name: 'posts_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'posts_author_id_idx', columns: ['author_id']),
      ],
    );
    social.tables['comments'] = _table(
      'comments',
      'public',
      comments,
      indexes: [
        const SqlIndex(
          name: 'comments_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'comments_post_id_idx', columns: ['post_id']),
      ],
    );

    // Foreign keys, triggers and functions are SQL-only metadata, so they have
    // no counterpart in the two sample JSON files.
    library.tables['books']!.relations.add(
      const SqlRelation(
        name: 'books_publisher_id_fkey',
        column: 'publisher_id',
        foreignSchema: 'public',
        foreignTable: 'publishers',
        foreignColumn: 'id',
        onUpdate: 'CASCADE',
        onDelete: 'SET NULL',
      ),
    );
    social.tables['posts']!.relations.add(
      const SqlRelation(
        name: 'posts_author_id_fkey',
        column: 'author_id',
        foreignSchema: 'public',
        foreignTable: 'users',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
    );
    social.tables['comments']!.relations.addAll(const <SqlRelation>[
      SqlRelation(
        name: 'comments_post_id_fkey',
        column: 'post_id',
        foreignSchema: 'public',
        foreignTable: 'posts',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
      SqlRelation(
        name: 'comments_author_id_fkey',
        column: 'author_id',
        foreignSchema: 'public',
        foreignTable: 'users',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
    ]);

    library.tables['books']!.triggers.add(
      const SqlTrigger(
        name: 'books_updated_at',
        timing: 'BEFORE',
        events: <String>['UPDATE'],
        statement: 'EXECUTE FUNCTION set_updated_at()',
      ),
    );
    social.tables['users']!.triggers.add(
      const SqlTrigger(
        name: 'users_updated_at',
        timing: 'BEFORE',
        events: <String>['UPDATE'],
        statement: 'EXECUTE FUNCTION set_updated_at()',
      ),
    );
    social.tables['posts']!.triggers.add(
      const SqlTrigger(
        name: 'posts_search_vector',
        timing: 'AFTER',
        events: <String>['INSERT', 'UPDATE'],
        statement: 'EXECUTE FUNCTION posts_search_vector_refresh()',
      ),
    );

    library.functions['set_updated_at'] = const SqlFunction(
      name: 'set_updated_at',
      schemaName: 'public',
      arguments: '()',
      returnType: 'trigger',
      language: 'plpgsql',
      definition: 'CREATE FUNCTION public.set_updated_at() RETURNS trigger\n'
          'LANGUAGE plpgsql AS \$\$\n'
          'BEGIN\n'
          '  NEW.updated_at := now();\n'
          '  RETURN NEW;\n'
          'END;\n'
          '\$\$;',
    );
    library.functions['search_books'] = const SqlFunction(
      name: 'search_books',
      schemaName: 'public',
      arguments: '(needle text)',
      returnType: 'SETOF books',
      language: 'sql',
      definition: 'CREATE FUNCTION public.search_books(needle text)\n'
          'RETURNS SETOF books\n'
          'LANGUAGE sql STABLE AS \$\$\n'
          '  SELECT * FROM books\n'
          '  WHERE title ILIKE \'%\' || needle || \'%\';\n'
          '\$\$;',
    );
    social.functions['posts_search_vector_refresh'] = const SqlFunction(
      name: 'posts_search_vector_refresh',
      schemaName: 'public',
      arguments: '()',
      returnType: 'trigger',
      language: 'plpgsql',
      definition:
          'CREATE FUNCTION public.posts_search_vector_refresh() RETURNS trigger\n'
          'LANGUAGE plpgsql AS \$\$\n'
          'BEGIN\n'
          '  NEW.search_vector := to_tsvector(NEW.content);\n'
          '  RETURN NEW;\n'
          'END;\n'
          '\$\$;',
    );

    // Partition metadata is SQL-only, so it has no counterpart in the two
    // sample JSON files.
    library.tables['books']!.partitions.addAll(const <SqlPartition>[
      SqlPartition(
        name: 'books_2022',
        strategy: 'RANGE',
        bounds: "FOR VALUES FROM ('2022-01-01') TO ('2023-01-01')",
        rowCount: 1,
        sizeKb: 24,
      ),
      SqlPartition(
        name: 'books_2023',
        strategy: 'RANGE',
        bounds: "FOR VALUES FROM ('2023-01-01') TO ('2024-01-01')",
        rowCount: 1,
        sizeKb: 16,
      ),
    ]);

    databases = [
      SqlDatabase('library', <String, SqlSchema>{'public': library}),
      SqlDatabase('social_networks', <String, SqlSchema>{'public': social}),
    ];
  }

  SqlTable _table(
    String name,
    String schema,
    List<Map<String, dynamic>> maps, {
    List<SqlIndex> indexes = const <SqlIndex>[],
  }) {
    final rows = [
      for (final map in maps) SqlRow.fromMap(Map<String, dynamic>.from(map)),
    ];
    return SqlTable(
      name: name,
      schemaName: schema,
      rows: rows,
      columns: _columnsFrom(rows),
      indexes: List<SqlIndex>.from(indexes),
      rowCount: rows.length,
    );
  }

  List<SqlColumn> _columnsFrom(List<SqlRow> rows) {
    final columns = <SqlColumn>[
      const SqlColumn(
        name: 'id',
        type: 'TEXT',
        nullable: false,
        isPrimaryKey: true,
      ),
    ];
    for (final row in rows) {
      for (final entry in row.data.entries) {
        if (columns.any((c) => c.name == entry.key)) continue;
        columns.add(
          SqlColumn(
            name: entry.key,
            type: _inferType(entry.value),
            nullable: entry.value == null,
          ),
        );
      }
    }
    return columns;
  }

  String _inferType(dynamic value) {
    if (value is bool) return 'BOOLEAN';
    if (value is int) return 'INTEGER';
    if (value is num) return 'NUMERIC';
    if (value is List) return 'TEXT[]';
    if (value is Map) return 'JSONB';
    return 'TEXT';
  }

  @override
  SqlQueryResult findRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options,
  ) {
    final target = getTable(db, schema, table);
    if (target == null) return const SqlQueryResult();
    // Sample rows are already in memory, so the timing is the mirror query
    // itself (microseconds) rather than a server round-trip.
    return queryTable(target, options, timed: true);
  }

  @override
  Future<SqlQueryResult> loadRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options, {
    bool force = false,
  }) async {
    final result = findRows(db, schema, table, options);
    getTable(db, schema, table)?.lastQueryMs = result.executionTimeMs;
    return result;
  }

  @override
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  }) async {
    // Comments above the statement must not stop the SELECT from parsing
    // (paging and the LIMIT/OFFSET clauses depend on this match).
    final statement = stripLeadingSqlComments(normalizeSqlStatement(sql));
    final pageOffset = offset ?? 0;
    final lower = statement.toLowerCase();

    if (lower == 'show databases' || lower == 'show databases;') {
      final rows = databases
          .map((d) => SqlRow(d.name, <String, dynamic>{'database': d.name}))
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }
    if (lower.startsWith('show schemas')) {
      final target = _databaseNamed(
        db ?? _databaseFromShow(statement) ?? 'library',
      );
      final rows = (target?.schemaList ?? <SqlSchema>[])
          .map((s) => SqlRow(s.name, <String, dynamic>{'schema': s.name}))
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }
    if (lower.startsWith('show tables')) {
      final target = _databaseNamed(
        db ?? _databaseFromShow(statement) ?? 'library',
      );
      final schemaName = schema ?? 'public';
      final rows = (target?.schema(schemaName)?.tableList ?? <SqlTable>[])
          .map(
            (t) => SqlRow(t.name, <String, dynamic>{
              'table': t.name,
              'schema': t.schemaName,
              'type': t.isView ? 'VIEW' : 'TABLE',
            }),
          )
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }

    final match = RegExp(
      r'^select\s+(.+?)\s+from\s+([A-Za-z0-9_.`"]+)(?:\s+where\s+(.+?))?'
      r'(?:\s+order\s+by\s+(.+?))?(?:\s+limit\s+(\d+))?'
      r'(?:\s+offset\s+(\d+))?$',
      caseSensitive: false,
    ).firstMatch(statement);
    if (match == null) {
      return const SqlQueryResult(
        message:
            'Only SELECT and SHOW statements are available in sample data.',
      );
    }

    final target = _resolveTable(match.group(2)!, db: db, schema: schema);
    if (target == null) {
      return const SqlQueryResult(message: 'Unknown table in sample data.');
    }
    final parsedLimit = int.tryParse(match.group(5) ?? '');
    final parsedOffset = int.tryParse(match.group(6) ?? '') ?? 0;
    final effectiveOffset = parsedOffset + pageOffset;
    final options = SqlQueryOptions(
      columns: match.group(1)!.trim(),
      where: match.group(3) ?? '',
      orderBy: match.group(4) ?? '',
      limit: _boundedLimit(parsedLimit, maxRows),
      offset: effectiveOffset,
    );
    final result = queryTable(target, options, timed: true);
    if (maxRows == null) return result;

    // An explicit LIMIT defines the end of the logical result set; without one
    // the whole filtered table is the result. Page offsets stack with the
    // statement's own OFFSET so paging never escapes the user's query.
    final userEnd =
        parsedLimit == null ? result.totalCount : parsedOffset + parsedLimit;
    final logicalTotal =
        userEnd < result.totalCount ? userEnd : result.totalCount;
    return SqlQueryResult(
      rows: result.rows,
      totalCount: logicalTotal,
      executionTimeMs: result.executionTimeMs,
      columns: result.columns,
      hasMore: effectiveOffset + result.rows.length < logicalTotal,
      totalIsExact: true,
    );
  }

  int _boundedLimit(int? requested, int? maxRows) {
    // No cap and no LIMIT means "every row" — the export-everything path calls
    // `executeSql` without `maxRows`. `queryTable` treats 0 as unlimited.
    final limit = requested ?? maxRows ?? 0;
    if (maxRows != null && limit > maxRows) return maxRows;
    return limit;
  }

  SqlDatabase? _databaseNamed(String name) {
    for (final database in databases) {
      if (database.name.toLowerCase() == name.toLowerCase()) return database;
    }
    return null;
  }

  String? _databaseFromShow(String statement) {
    final match = RegExp(
      r'\bfrom\s+([A-Za-z0-9_]+)',
      caseSensitive: false,
    ).firstMatch(statement);
    return match?.group(1);
  }

  SqlTable? _resolveTable(String raw, {String? db, String? schema}) {
    final parts = raw
        .replaceAll('`', '')
        .replaceAll('"', '')
        .split('.')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    if (parts.length >= 3) {
      return _databaseNamed(parts[parts.length - 3])
          ?.table(parts[parts.length - 2], parts.last);
    }
    if (parts.length == 2) {
      final database = _databaseNamed(db ?? 'library');
      return database?.table(parts.first, parts.last) ??
          database?.table('public', parts.last);
    }
    for (final database in databases) {
      final found = database.table(schema ?? 'public', parts.first);
      if (found != null) return found;
    }
    return null;
  }

  @override
  Future<SqlImportResult> importRows(
    String db,
    String schema,
    String table,
    List<Map<String, dynamic>> rows, {
    SqlImportMode mode = SqlImportMode.append,
    SqlImportConflict conflict = SqlImportConflict.keepLast,
    SqlImportProgressCallback? onProgress,
  }) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $db.$schema.$table');
    if (!target.canEdit) {
      throw StateError('Table $table is read-only (no primary key).');
    }
    final pk = target.primaryKey;
    final cleared = mode == SqlImportMode.replace;
    if (cleared) target.rows.clear();
    final byId = <String, SqlRow>{for (final row in target.rows) row.id: row};
    var written = 0;
    var skipped = 0;
    for (var i = 0; i < rows.length; i++) {
      final values = rows[i];
      final data = Map<String, dynamic>.from(values);
      final rawId = data[pk];
      final id = rawId == null || rawId.toString().isEmpty
          ? generateId()
          : rawId.toString();
      data[pk] = id;
      final existing = byId[id];
      if (existing != null) {
        if (conflict == SqlImportConflict.keepFirst) {
          skipped++;
        } else {
          existing.data
            ..clear()
            ..addAll(data);
          written++;
        }
      } else {
        final row = SqlRow(id, data);
        target.rows.add(row);
        byId[id] = row;
        written++;
      }
      final done = i + 1;
      onProgress?.call(done, rows.length);
      // Let the shell paint the progress bar during large local imports.
      if (done % 25 == 0 && done < rows.length) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    target.rowCount = target.rows.length;
    _syncColumns(target);
    notifyChanged();
    return SqlImportResult(
      written: written,
      skipped: skipped,
      cleared: cleared,
    );
  }

  @override
  Future<SqlRow> insertRow(
    String db,
    String schema,
    String table,
    Map<String, dynamic> values,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $db.$schema.$table');
    if (!target.canEdit) {
      throw StateError('Table $table is read-only (no primary key).');
    }
    final data = Map<String, dynamic>.from(values);
    data.putIfAbsent(target.primaryKey, () => generateId());
    final row = SqlRow(data[target.primaryKey].toString(), data);
    target.rows.insert(0, row);
    target.rowCount = target.rows.length;
    _syncColumns(target);
    notifyChanged();
    return row;
  }

  @override
  Future<bool> updateRow(
    String db,
    String schema,
    String table,
    String rowId,
    Map<String, dynamic> values,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null || !target.canEdit) return false;
    for (final row in target.rows) {
      if (row.id == rowId) {
        row.data.addAll(values);
        row.data[target.primaryKey] = rowId;
        _syncColumns(target);
        notifyChanged();
        return true;
      }
    }
    return false;
  }

  @override
  Future<bool> deleteRow(
    String db,
    String schema,
    String table,
    String rowId,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null || !target.canEdit) return false;
    final before = target.rows.length;
    target.rows.removeWhere((row) => row.id == rowId);
    target.rowCount = target.rows.length;
    final removed = before - target.rows.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  void _syncColumns(SqlTable table) {
    for (final row in table.rows) {
      for (final key in row.data.keys) {
        if (!table.columns.any((c) => c.name == key)) {
          table.columns.add(
            SqlColumn(name: key, type: _inferType(row.data[key])),
          );
        }
      }
    }
  }

  @override
  Future<void> createDatabase(String name) async {
    if (getDatabase(name) != null) {
      throw StateError('Database already exists: $name');
    }
    databases.add(
      SqlDatabase(name, <String, SqlSchema>{'public': SqlSchema('public')}),
    );
    notifyChanged();
  }

  @override
  Future<void> dropDatabase(String name) async {
    databases.removeWhere((db) => db.name == name);
    notifyChanged();
  }

  @override
  Future<void> createTable(String db, String schema, String name) async {
    final target = getSchema(db, schema) ??
        (getDatabase(db)?.schemas['public'] ??
            (throw StateError('Unknown database: $db')));
    if (target.tables.containsKey(name)) {
      throw StateError('Table already exists: $name');
    }
    final table = SqlTable(
      name: name,
      schemaName: target.name,
      columns: const <SqlColumn>[
        SqlColumn(
          name: 'id',
          type: 'TEXT',
          nullable: false,
          isPrimaryKey: true,
        ),
      ],
      indexes: <SqlIndex>[
        SqlIndex(
          name: '${name}_pkey',
          columns: const ['id'],
          primary: true,
          unique: true,
        ),
      ],
    );
    target.tables[name] = table;
    notifyChanged();
  }

  @override
  Future<void> dropTable(String db, String schema, String name) async {
    getSchema(db, schema)?.tables.remove(name);
    notifyChanged();
  }

  @override
  Future<void> renameTable(
    String db,
    String schema,
    String oldName,
    String newName,
  ) async {
    final target = getSchema(db, schema);
    final table = target?.tables.remove(oldName);
    if (table == null) throw StateError('Unknown table: $oldName');
    target!.tables[newName] = table;
    notifyChanged();
  }

  @override
  Future<void> createView(
    String db,
    String schema,
    String name,
    String definition,
  ) async {
    final target = getSchema(db, schema);
    if (target == null) throw StateError('Unknown schema: $db.$schema');
    target.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      isView: true,
      viewDefinition: viewSelectStatement(definition),
    );
    notifyChanged();
  }

  @override
  Future<void> updateView(
    String db,
    String schema,
    String name,
    String definition,
  ) async {
    final table = getTable(db, schema, name);
    if (table == null) throw StateError('Unknown view: $name');
    table.viewDefinition = viewSelectStatement(definition);
    notifyChanged();
  }

  @override
  Future<SqlIndex> createIndex(
    String db,
    String schema,
    String table,
    String name,
    List<String> columns, {
    bool unique = false,
  }) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.indexes.any((index) => index.name == name)) {
      throw StateError('Index already exists: $name');
    }
    final index = SqlIndex(name: name, columns: columns, unique: unique);
    target.indexes.add(index);
    notifyChanged();
    return index;
  }

  @override
  Future<bool> dropIndex(
    String db,
    String schema,
    String table,
    String name,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) return false;
    final before = target.indexes.length;
    target.indexes.removeWhere((index) => index.name == name);
    final removed = before - target.indexes.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  SqlTable _partitionTarget(String db, String schema, String table) {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.isView) throw StateError('Views cannot be partitioned: $table');
    return target;
  }

  @override
  Future<SqlPartition> createPartition(
    String db,
    String schema,
    String table,
    String name, {
    required String strategy,
    required String bounds,
  }) async {
    final target = _partitionTarget(db, schema, table);
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('Partition name is required');
    if (target.partitions.any((partition) => partition.name == trimmed)) {
      throw StateError('Partition already exists: $trimmed');
    }
    final partition = SqlPartition(
      name: trimmed,
      strategy: strategy,
      bounds: bounds.trim(),
    );
    target.partitions.add(partition);
    notifyChanged();
    return partition;
  }

  @override
  Future<bool> renamePartition(
    String db,
    String schema,
    String table,
    String oldName,
    String newName,
  ) async {
    final target = _partitionTarget(db, schema, table);
    final trimmed = newName.trim();
    if (trimmed.isEmpty) throw StateError('Partition name is required');
    if (target.partitions.any((partition) => partition.name == trimmed)) {
      throw StateError('Partition already exists: $trimmed');
    }
    final index = target.partitions.indexWhere((p) => p.name == oldName);
    if (index < 0) return false;
    final old = target.partitions[index];
    target.partitions[index] = old.copyWith(name: trimmed);
    notifyChanged();
    return true;
  }

  @override
  Future<bool> dropPartition(
    String db,
    String schema,
    String table,
    String name,
  ) async {
    final target = _partitionTarget(db, schema, table);
    final before = target.partitions.length;
    target.partitions.removeWhere((partition) => partition.name == name);
    final removed = before - target.partitions.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  @override
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.isView) {
      throw StateError('Cannot change columns of view: $table');
    }
    final name = change.column.name.trim();
    if (name.isEmpty) throw StateError('Column name is required');

    switch (change.kind) {
      case SqlColumnChangeKind.add:
        if (target.column(name) != null) {
          throw StateError('Column already exists: $name');
        }
        target.columns.add(change.column.copyWith(name: name));
        _setSampleDefault(target, name, change.column.defaultValue);
        break;
      case SqlColumnChangeKind.edit:
        final original = change.original;
        if (original == null) throw StateError('Missing original column');
        final index = target.columns.indexWhere((c) => c.name == original.name);
        if (index < 0) throw StateError('Unknown column: ${original.name}');
        if (name != original.name && target.column(name) != null) {
          throw StateError('Column already exists: $name');
        }
        target.columns[index] = change.column.copyWith(name: name);
        if (name != original.name) {
          for (final row in target.rows) {
            final hadValue = row.data.containsKey(original.name);
            final value = row.data.remove(original.name);
            if (hadValue) row.data[name] = value;
          }
          if (target.primaryKey == original.name) target.primaryKey = name;
          for (final index in target.indexes) {
            final at = index.columns.indexOf(original.name);
            if (at >= 0) index.columns[at] = name;
          }
        }
        final clearedDefault = original.defaultValue != null &&
            (change.column.defaultValue == null ||
                change.column.defaultValue!.trim().isEmpty);
        if (clearedDefault) {
          for (final row in target.rows) {
            if (row.data.containsKey(name)) row.data[name] = null;
          }
        }
        _setSampleDefault(target, name, change.column.defaultValue);
        break;
      case SqlColumnChangeKind.delete:
        if (target.primaryKey == name) {
          throw StateError('Cannot delete primary key column: $name');
        }
        target.columns.removeWhere((c) => c.name == name);
        for (final row in target.rows) {
          row.data.remove(name);
        }
        break;
    }
    _syncColumns(target);
    target.rowCount = target.rows.length;
    notifyChanged();
  }

  void _setSampleDefault(SqlTable table, String name, String? raw) {
    if (raw == null || raw.trim().isEmpty) return;
    final value = _parseSampleLiteral(raw);
    if (value == null) return;
    for (final row in table.rows) {
      row.data.putIfAbsent(name, () => value);
    }
  }

  dynamic _parseSampleLiteral(String raw) {
    final text = raw.trim();
    if (text.length >= 2 && text.startsWith("'") && text.endsWith("'")) {
      return text.substring(1, text.length - 1).replaceAll("''", "'");
    }
    final upper = text.toUpperCase();
    if (upper == 'TRUE') return true;
    if (upper == 'FALSE') return false;
    final integer = int.tryParse(text);
    if (integer != null) return integer;
    final number = double.tryParse(text);
    if (number != null) return number;
    return text;
  }

  @override
  Future<void> reload() async {
    seedSampleData();
    notifyChanged();
  }

  @override
  Future<void> dispose() async {}
}
