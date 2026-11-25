import '../models/sql_models.dart';
import '../utils/sql_query.dart';

/// Reports import progress as `(rows processed, total rows)`.
typedef SqlImportProgressCallback = void Function(int done, int total);

/// Picks a fallback row identity from single-column unique index candidates.
///
/// Callers must only pass indexes that are unique, non-partial and made of one
/// key column. A column named `id` wins; otherwise a `NOT NULL` candidate is
/// preferred over a nullable one. Rows whose key value is NULL cannot be
/// targeted by `WHERE key = ?`, so the row views hide their actions.
String? pickUniqueRowIdentity(
  List<String> candidates,
  List<SqlColumn> columns,
) {
  String? idCandidate;
  String? firstNotNull;
  String? firstAny;
  for (final candidate in candidates) {
    if (candidate.trim().isEmpty) continue;
    final index = columns.indexWhere(
      (column) => column.name.toLowerCase() == candidate.toLowerCase(),
    );
    if (index < 0) continue;
    final name = columns[index].name;
    if (name.toLowerCase() == 'id') idCandidate ??= name;
    if (!columns[index].nullable) firstNotNull ??= name;
    firstAny ??= name;
  }
  return idCandidate ?? firstNotNull ?? firstAny;
}

/// Marks [name] as [table]'s row identity and updates the matching column.
void applyRowIdentity(SqlTable table, List<SqlColumn> columns, String name) {
  final index = columns.indexWhere(
    (column) => column.name.toLowerCase() == name.toLowerCase(),
  );
  final key = index >= 0 ? columns[index].name : name;
  table.primaryKey = key;

  // Rows can be fetched before the catalogue finishes. Rebuild their ids from
  // the discovered key so edit/delete target the right row without a reload.
  for (var i = 0; i < table.rows.length; i++) {
    final row = table.rows[i];
    final value = row.data[key];
    if (value != null) table.rows[i] = SqlRow(value.toString(), row.data);
  }

  if (index >= 0) {
    columns[index] = columns[index].copyWith(
      nullable: false,
      isPrimaryKey: true,
    );
  }
}

/// Contract used by every data source in Rusa.
///
/// Widgets read synchronously during `build()`, so live services mirror their
/// server state into [databases] and expose async load/mutation methods that
/// call [onDataChanged] when the mirror is ready.
abstract class SqlEngine {
  List<SqlDatabase> get databases;

  List<SqlDatabase> getDatabases();
  SqlDatabase? getDatabase(String name);
  SqlSchema? getSchema(String db, String schema);
  SqlTable? getTable(String db, String schema, String table);

  /// Loads the schema/table catalogue for [database] on demand.
  ///
  /// Live services only fetch the connected database while connecting, so the
  /// sidebar calls this when another database is expanded. Engines that keep
  /// every database in memory (the sample engine) treat it as a no-op.
  Future<void> loadDatabase(String database);

  /// Synchronous read of the current mirror, after [loadRows].
  SqlQueryResult findRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options,
  );

  /// Fetches rows from the source into the mirror and returns the result.
  Future<SqlQueryResult> loadRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options, {
    bool force = false,
  });

  /// Executes raw SQL (used by the Query tab and the SQL console).
  ///
  /// When [maxRows] is supplied, SELECT results are fetched a page at a time:
  /// at most that many rows are materialised from [offset], and
  /// [SqlQueryResult.hasMore] reports whether another page exists. The SQL
  /// prompt calls this without either bound.
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  });

  List<SchemaFieldStat> analyzeSchema(String db, String schema, String table);

  Future<SqlRow> insertRow(
    String db,
    String schema,
    String table,
    Map<String, dynamic> values,
  );
  Future<bool> updateRow(
    String db,
    String schema,
    String table,
    String rowId,
    Map<String, dynamic> values,
  );
  Future<bool> deleteRow(String db, String schema, String table, String rowId);

  /// Writes [rows] into [table] in one operation.
  ///
  /// [mode] decides whether the existing rows are cleared first, and
  /// [conflict] decides which row survives a primary-key collision. Live
  /// services apply both server-side inside a transaction (PostgreSQL
  /// `ON CONFLICT`, MySQL `ON DUPLICATE KEY`/`INSERT IGNORE`).
  ///
  /// [onProgress] is called after each row is processed so the Import dialog
  /// can show a determinate progress bar.
  Future<SqlImportResult> importRows(
    String db,
    String schema,
    String table,
    List<Map<String, dynamic>> rows, {
    SqlImportMode mode,
    SqlImportConflict conflict,
    SqlImportProgressCallback? onProgress,
  });

  Future<void> createDatabase(String name);
  Future<void> dropDatabase(String name);
  Future<void> createTable(String db, String schema, String name);
  Future<void> dropTable(String db, String schema, String name);
  Future<void> renameTable(
    String db,
    String schema,
    String oldName,
    String newName,
  );
  Future<void> createView(
    String db,
    String schema,
    String name,
    String definition,
  );
  Future<void> updateView(
    String db,
    String schema,
    String name,
    String definition,
  );

  /// Loads (or refreshes) a view's SELECT body from the server catalog.
  ///
  /// On failure the implementation records the reason in
  /// [SqlTable.viewDefinitionError] instead of throwing, so the DDL tab can
  /// explain why the definition is unavailable.
  Future<void> refreshViewDefinition(String db, String schema, String name);

  Future<SqlIndex> createIndex(
    String db,
    String schema,
    String table,
    String name,
    List<String> columns, {
    bool unique = false,
  });
  Future<bool> dropIndex(String db, String schema, String table, String name);

  /// Partitions of a table (not available for views).
  Future<SqlPartition> createPartition(
    String db,
    String schema,
    String table,
    String name, {
    required String strategy,
    required String bounds,
  });

  /// Renames an existing partition. SQL engines generally cannot change a
  /// partition's bounds in place, so the update operation is a rename.
  Future<bool> renamePartition(
    String db,
    String schema,
    String table,
    String oldName,
    String newName,
  );

  Future<bool> dropPartition(
    String db,
    String schema,
    String table,
    String name,
  );

  /// Applies a structure edit from the Structure tab. Live services execute
  /// the generated ALTER statements; the sample engine updates its mirror.
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  );

  Future<void> reload();
  Future<void> dispose();

  void Function()? onDataChanged;
  void Function(String message)? onError;
  String? lastError;

  bool get isLocal;
  String get connectionLabel;
  String? get activeDatabase;
}

/// Shared implementation for the sample engine and the live SQL services.
abstract class SqlEngineBase implements SqlEngine {
  @override
  List<SqlDatabase> databases = <SqlDatabase>[];

  @override
  void Function()? onDataChanged;

  @override
  void Function(String message)? onError;

  @override
  String? lastError;

  /// Sample data stores view definitions inline, so there is nothing to fetch.
  @override
  Future<void> refreshViewDefinition(
    String db,
    String schema,
    String name,
  ) async {}

  @override
  List<SqlDatabase> getDatabases() => databases;

  @override
  SqlDatabase? getDatabase(String name) {
    for (final db in databases) {
      if (db.name == name) return db;
    }
    return null;
  }

  @override
  SqlSchema? getSchema(String db, String schema) =>
      getDatabase(db)?.schema(schema);

  /// Local mirrors already contain every database; live services override this.
  @override
  Future<void> loadDatabase(String database) async {}

  @override
  SqlTable? getTable(String db, String schema, String table) =>
      getDatabase(db)?.table(schema, table);

  @override
  SqlQueryResult findRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options,
  ) {
    final target = getTable(db, schema, table);
    if (target == null) return const SqlQueryResult();
    return queryTable(target, options);
  }

  @override
  List<SchemaFieldStat> analyzeSchema(String db, String schema, String table) {
    final target = getTable(db, schema, table);
    if (target == null || target.rows.isEmpty) return <SchemaFieldStat>[];

    final orderedNames = <String>[];
    for (final column in target.columns) {
      if (!orderedNames.contains(column.name)) orderedNames.add(column.name);
    }
    for (final row in target.rows) {
      for (final key in row.data.keys) {
        if (!orderedNames.contains(key)) orderedNames.add(key);
      }
    }

    final result = <SchemaFieldStat>[];
    for (final name in orderedNames) {
      final values = <dynamic>[];
      for (final row in target.rows) {
        if (row.data.containsKey(name)) values.add(row.data[name]);
      }
      final counts = <String, int>{};
      for (final value in values) {
        final type = _sqlType(value, target.column(name)?.type);
        counts[type] = (counts[type] ?? 0) + 1;
      }
      final distinct = <String>{};
      for (final value in values) {
        distinct.add(value.toString());
      }
      final stats = <SchemaFieldTypeStat>[];
      for (final entry in counts.entries) {
        stats.add(
          SchemaFieldTypeStat(
            type: entry.key,
            count: entry.value,
            percentage: (entry.value * 100 / target.rows.length).floor(),
          ),
        );
      }
      final numeric = values.whereType<num>().toList()..sort();
      result.add(
        SchemaFieldStat(
          name: name,
          path: name,
          types: stats,
          totalValues: values.length,
          missingCount: target.rows.length - values.length,
          missingPercentage:
              ((target.rows.length - values.length) * 100 / target.rows.length)
                  .floor(),
          distinctCount: distinct.length,
          sampleValues: values.take(3).toList(),
          min: numeric.isEmpty ? null : numeric.first,
          max: numeric.isEmpty ? null : numeric.last,
        ),
      );
    }
    return result;
  }

  String _sqlType(dynamic value, String? declared) {
    if (value == null) return 'NULL';
    if (value is bool) return 'BOOLEAN';
    if (value is int) return 'INTEGER';
    if (value is num) return 'NUMERIC';
    if (value is List) return 'ARRAY';
    if (value is Map) return 'JSON';
    if (declared != null && declared.isNotEmpty) return declared;
    return 'TEXT';
  }

  void notifyChanged() {
    onDataChanged?.call();
  }

  void reportError(Object error) {
    lastError = error.toString();
    onError?.call(lastError!);
  }

  /// Generates a stable-looking textual primary key for new rows.
  String generateId() {
    final millis = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
    final random = DateTime.now().microsecondsSinceEpoch.remainder(0xfffff);
    return '${millis.padLeft(8, '0')}${random.toRadixString(16).padLeft(5, '0')}';
  }
}
