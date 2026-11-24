import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:postgres/postgres.dart' as pg;

import '../models/sql_models.dart';
import '../utils/sql_alter.dart';
import '../utils/sql_ddl.dart';
import '../utils/sql_result_limit.dart';
import 'database_engine.dart';
import 'ssh_tunnel.dart';

/// Live PostgreSQL connection.
///
/// PostgreSQL connections are database-scoped, so the service keeps one
/// connection per database it has opened. The sidebar can therefore show the
/// full database → schema → table hierarchy while reads stay synchronous.
class PostgresService extends SqlEngineBase {
  PostgresService._(this.profile, pg.Connection primary, this._tunnel)
      : _connections = <String, pg.Connection>{profile.database: primary};

  final SqlConnectionProfile profile;

  /// SSH jump host for this connection, when the profile uses one.
  final SshTunnel? _tunnel;

  final Map<String, pg.Connection> _connections;
  bool _disposed = false;

  @override
  bool get isLocal => false;

  @override
  String get connectionLabel => '${profile.name} · PostgreSQL';

  @override
  String? get activeDatabase => profile.database;

  static pg.SslMode _sslMode(String mode) {
    switch (mode.toLowerCase()) {
      case 'disable':
        return pg.SslMode.disable;
      case 'verify-full':
      case 'verifyfull':
        return pg.SslMode.verifyFull;
      default:
        return pg.SslMode.require;
    }
  }

  static pg.Endpoint _endpoint(
    SqlConnectionProfile profile, {
    String? database,
    SshTunnel? tunnel,
  }) =>
      pg.Endpoint(
        host: tunnel?.localHost ?? profile.host,
        port: tunnel?.localPort ?? profile.port,
        database: database ?? profile.database,
        username: profile.username.isEmpty ? null : profile.username,
        password: profile.password.isEmpty ? null : profile.password,
      );

  /// Opens the SSH tunnel for [profile], or `null` when it has none.
  static Future<SshTunnel?> _openTunnel(
    SqlConnectionProfile profile,
  ) async {
    final ssh = profile.ssh;
    if (ssh == null) return null;
    return SshTunnel.open(
      ssh,
      remoteHost: profile.host,
      remotePort: profile.port,
    );
  }

  static Future<void> test(SqlConnectionProfile profile) async {
    final tunnel = await _openTunnel(profile);
    try {
      final connection = await pg.Connection.open(
        _endpoint(profile, tunnel: tunnel),
        settings: pg.ConnectionSettings(
          applicationName: 'Rusa SQL connectivity test',
          connectTimeout: const Duration(seconds: 15),
          queryTimeout: const Duration(seconds: 10),
          sslMode: _sslMode(profile.sslMode),
        ),
      );
      try {
        await connection.execute('SELECT 1');
      } finally {
        await connection.close();
      }
    } finally {
      await tunnel?.close();
    }
  }

  static Future<PostgresService> connect(SqlConnectionProfile profile) async {
    final tunnel = await _openTunnel(profile);
    try {
      final connection = await pg.Connection.open(
        _endpoint(profile, tunnel: tunnel),
        settings: pg.ConnectionSettings(
          applicationName: 'Rusa SQL',
          connectTimeout: const Duration(seconds: 20),
          queryTimeout: const Duration(seconds: 60),
          sslMode: _sslMode(profile.sslMode),
        ),
      );
      final service = PostgresService._(profile, connection, tunnel);
      try {
        // Keep the modal responsive: only names are needed to draw the
        // sidebar. Columns, keys and indexes are filled by the background
        // reload that the app shell starts once the modal has closed.
        await service._reloadCatalogue(details: false);
      } catch (_) {
        await service.dispose();
        rethrow;
      }
      return service;
    } catch (_) {
      await tunnel?.close();
      rethrow;
    }
  }

  Future<pg.Connection> _connectionFor(String database) async {
    final existing = _connections[database];
    if (existing != null) return existing;
    final connection = await pg.Connection.open(
      _endpoint(profile, database: database, tunnel: _tunnel),
      settings: pg.ConnectionSettings(
        applicationName: 'Rusa SQL',
        connectTimeout: const Duration(seconds: 20),
        queryTimeout: const Duration(seconds: 60),
        sslMode: _sslMode(profile.sslMode),
      ),
    );
    _connections[database] = connection;
    return connection;
  }

  Future<pg.Result> _execute(
    String sql, {
    List<Object?> parameters = const <Object?>[],
    String? database,
  }) async {
    if (_disposed) throw StateError('PostgreSQL connection is closed.');
    final connection = await _connectionFor(database ?? profile.database);
    return connection.execute(sql, parameters: parameters);
  }

  static String _q(String identifier) =>
      '"${identifier.replaceAll('"', '""')}"';

  static String _tableRef(String schema, String table) =>
      '${_q(schema)}.${_q(table)}';

  @override
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  ) async {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.postgres,
      db: db,
      schema: schema,
      table: table,
      change: change,
    );
    final database = db.isEmpty ? profile.database : db;
    try {
      for (final statement in statements) {
        await _execute(statement, database: database);
      }
      await _loadColumns(database, schema, table);
      notifyChanged();
    } catch (error) {
      reportError(error);
      rethrow;
    }
  }

  @override
  Future<void> reload() => _reloadCatalogue(details: true);

  /// Lists databases and (optionally) fills in table metadata.
  ///
  /// `connect()` uses `details: false` so the modal closes after a few cheap
  /// catalogue queries; the shell then calls `reload()` in the background to
  /// load columns, keys and indexes while the sidebar shows spinners.
  Future<void> _reloadCatalogue({required bool details}) async {
    if (_disposed) return;
    try {
      final dbResult = await _execute(
        'SELECT datname FROM pg_database WHERE datistemplate = false ORDER BY datname',
      );
      final existing = <String, SqlDatabase>{
        for (final db in databases) db.name: db,
      };
      databases = [
        for (final row in dbResult)
          existing.putIfAbsent(
            row[0]?.toString() ?? '',
            () => SqlDatabase(row[0]?.toString() ?? ''),
          ),
      ]..removeWhere((db) => db.name.isEmpty);

      // The connected database is always populated; others load when opened.
      await _loadDatabase(profile.database, details: details);
      notifyChanged();
    } catch (error) {
      reportError(error);
      rethrow;
    }
  }

  Future<void> _loadDatabase(String database, {required bool details}) async {
    final target = getDatabase(database);
    if (target == null || _disposed) return;
    try {
      final schemaResult = await _execute(
        "SELECT schema_name FROM information_schema.schemata "
        "WHERE schema_name NOT IN ('pg_catalog', 'information_schema') "
        "AND schema_name NOT LIKE 'pg_toast%' AND schema_name NOT LIKE 'pg_temp%' "
        "ORDER BY schema_name",
        database: database,
      );
      for (final row in schemaResult) {
        final schemaName = row[0]?.toString() ?? '';
        if (schemaName.isNotEmpty) {
          target.schemas.putIfAbsent(schemaName, () => SqlSchema(schemaName));
        }
      }
      for (final schema in target.schemaList) {
        if (_disposed) return;
        await _loadTables(database, schema.name, details: details);
      }
    } catch (error) {
      reportError(error);
    }
  }

  Future<void> _loadTables(
    String database,
    String schemaName, {
    required bool details,
  }) async {
    final schema = getSchema(database, schemaName);
    if (schema == null || _disposed) return;
    final result = await _execute(
      'SELECT table_name, table_type FROM information_schema.tables '
      'WHERE table_schema = \$1 ORDER BY table_name',
      parameters: <Object?>[schemaName],
      database: database,
    );
    for (final row in result) {
      if (_disposed) return;
      final name = row[0]?.toString() ?? '';
      if (name.isEmpty) continue;
      final isView = row[1]?.toString().toUpperCase() == 'VIEW';
      final table = schema.tables.putIfAbsent(
        name,
        () => SqlTable(
          name: name,
          schemaName: schemaName,
          isView: isView,
          primaryKey: '',
          isLoading: true,
        ),
      );
      if (!details) continue;
      table.isLoading = true;
      table.loadError = null;
      try {
        await _loadColumns(database, schemaName, name);
        await _loadIndexes(database, schemaName, name);
        if (isView) {
          await refreshViewDefinition(database, schemaName, name);
        } else {
          await _loadPartitions(database, schemaName, name);
          await _loadRelations(database, schemaName, name);
          await _loadTriggers(database, schemaName, name);
        }
      } catch (error) {
        table.loadError = error.toString();
      }
      table.isLoading = false;
      notifyChanged();
    }
    if (details) await _loadFunctions(database, schemaName);
  }

  /// Foreign keys of a table (`pg_constraint`, first column of each key).
  Future<void> _loadRelations(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _execute(
        'SELECT c.conname, a.attname, fn.nspname, fc.relname, fa.attname, '
        'c.confupdtype, c.confdeltype '
        'FROM pg_catalog.pg_constraint c '
        'JOIN pg_catalog.pg_class t ON t.oid = c.conrelid '
        'JOIN pg_catalog.pg_namespace n ON n.oid = t.relnamespace '
        'JOIN pg_catalog.pg_class fc ON fc.oid = c.confrelid '
        'JOIN pg_catalog.pg_namespace fn ON fn.oid = fc.relnamespace '
        'JOIN pg_catalog.pg_attribute a '
        '  ON a.attrelid = c.conrelid AND a.attnum = c.conkey[1] '
        'JOIN pg_catalog.pg_attribute fa '
        '  ON fa.attrelid = c.confrelid AND fa.attnum = c.confkey[1] '
        "WHERE c.contype = 'f' AND n.nspname = \$1 AND t.relname = \$2 "
        'ORDER BY c.conname',
        parameters: <Object?>[schemaName, tableName],
        database: database,
      );
      table.relations
        ..clear()
        ..addAll(<SqlRelation>[
          for (final row in result)
            SqlRelation(
              name: row[0]?.toString() ?? '',
              column: row[1]?.toString() ?? '',
              foreignSchema: row[2]?.toString() ?? '',
              foreignTable: row[3]?.toString() ?? '',
              foreignColumn: row[4]?.toString() ?? '',
              onUpdate: _referentialAction(row[5]?.toString()),
              onDelete: _referentialAction(row[6]?.toString()),
            ),
        ]);
    } catch (_) {
      // Best-effort: relations are optional metadata.
    }
  }

  /// Triggers of a table, decoded from `pg_trigger.tgtype`.
  Future<void> _loadTriggers(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _execute(
        'SELECT t.tgname, t.tgtype, pg_catalog.pg_get_triggerdef(t.oid, true) '
        'FROM pg_catalog.pg_trigger t '
        'JOIN pg_catalog.pg_class c ON c.oid = t.tgrelid '
        'JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace '
        'WHERE NOT t.tgisinternal AND n.nspname = \$1 AND c.relname = \$2 '
        'ORDER BY t.tgname',
        parameters: <Object?>[schemaName, tableName],
        database: database,
      );
      table.triggers
        ..clear()
        ..addAll(<SqlTrigger>[
          for (final row in result) _triggerFromCatalog(row),
        ]);
    } catch (_) {
      // Best-effort: triggers are optional metadata.
    }
  }

  /// Stored functions of a schema.
  Future<void> _loadFunctions(String database, String schemaName) async {
    final schema = getSchema(database, schemaName);
    if (schema == null) return;
    try {
      final result = await _execute(
        'SELECT p.proname, '
        'pg_catalog.pg_get_function_identity_arguments(p.oid), '
        'pg_catalog.pg_get_function_result(p.oid), '
        'l.lanname, pg_catalog.pg_get_functiondef(p.oid) '
        'FROM pg_catalog.pg_proc p '
        'JOIN pg_catalog.pg_namespace n ON n.oid = p.pronamespace '
        'JOIN pg_catalog.pg_language l ON l.oid = p.prolang '
        "WHERE n.nspname = \$1 AND p.prokind IN ('f', 'p') "
        'ORDER BY p.proname',
        parameters: <Object?>[schemaName],
        database: database,
      );
      schema.functions
        ..clear()
        ..addEntries(<MapEntry<String, SqlFunction>>[
          for (final row in result)
            if ((row[0]?.toString() ?? '').isNotEmpty)
              MapEntry(
                row[0]!.toString(),
                SqlFunction(
                  name: row[0]!.toString(),
                  schemaName: schemaName,
                  arguments: '(${row[1]?.toString() ?? ''})',
                  returnType: row[2]?.toString() ?? '',
                  language: row[3]?.toString() ?? 'sql',
                  definition: row[4]?.toString() ?? '',
                ),
              ),
        ]);
    } catch (_) {
      // Best-effort: functions are optional metadata.
    }
  }

  static String _referentialAction(String? code) => switch (code) {
        'a' => 'NO ACTION',
        'r' => 'RESTRICT',
        'c' => 'CASCADE',
        'n' => 'SET NULL',
        'd' => 'SET DEFAULT',
        _ => 'NO ACTION',
      };

  static SqlTrigger _triggerFromCatalog(List<Object?> row) {
    final type = int.tryParse(row[1]?.toString() ?? '') ?? 0;
    final timing = (type & 2) != 0
        ? 'BEFORE'
        : ((type & 64) != 0 ? 'INSTEAD OF' : 'AFTER');
    final events = <String>[
      if ((type & 4) != 0) 'INSERT',
      if ((type & 8) != 0) 'DELETE',
      if ((type & 16) != 0) 'UPDATE',
      if ((type & 32) != 0) 'TRUNCATE',
    ];
    final definition = row[2]?.toString() ?? '';
    final executeIndex = definition.toUpperCase().indexOf(' EXECUTE ');
    return SqlTrigger(
      name: row[0]?.toString() ?? '',
      timing: timing,
      events: events,
      statement: executeIndex >= 0
          ? definition.substring(executeIndex + 1).trim()
          : definition,
    );
  }

  Future<void> _loadColumns(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _execute(
      'SELECT column_name, data_type, is_nullable, column_default '
      'FROM information_schema.columns '
      'WHERE table_schema = \$1 AND table_name = \$2 '
      'ORDER BY ordinal_position',
      parameters: <Object?>[schemaName, tableName],
      database: database,
    );
    final comments = <String, String>{};
    try {
      final commentRows = await _execute(
        'SELECT a.attname, pg_catalog.col_description(a.attrelid, a.attnum) '
        'FROM pg_catalog.pg_attribute a '
        'WHERE a.attrelid = \$1::regclass AND a.attnum > 0 '
        'AND NOT a.attisdropped',
        parameters: <Object?>[_tableRef(schemaName, tableName)],
        database: database,
      );
      for (final row in commentRows) {
        final value = row[1]?.toString();
        if (value != null && value.isNotEmpty) {
          comments[row[0]?.toString() ?? ''] = value;
        }
      }
    } catch (_) {
      // Comments are optional metadata; keep the catalogue usable without them.
    }
    final columns = <SqlColumn>[];
    for (final row in result) {
      final name = row[0]?.toString() ?? '';
      columns.add(
        SqlColumn(
          name: name,
          type: (row[1]?.toString() ?? 'text').toUpperCase(),
          nullable: row[2]?.toString().toUpperCase() == 'YES',
          defaultValue: row[3]?.toString(),
          comment: comments[name],
        ),
      );
    }
    table.columns
      ..clear()
      ..addAll(columns);

    try {
      final pk = await _execute(
        'SELECT a.attname FROM pg_index i '
        'JOIN pg_attribute a ON a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey) '
        'WHERE i.indrelid = \$1::regclass AND i.indisprimary',
        parameters: <Object?>['$_tableRef(schemaName, tableName)'],
        database: database,
      );
      if (pk.isNotEmpty) {
        final name = pk.first[0]?.toString() ?? 'id';
        table.primaryKey = name;
        for (final column in table.columns) {
          if (column.name == name) {
            // SqlColumn fields are final; rebuild the matching entry.
            final index = table.columns.indexWhere((c) => c.name == name);
            table.columns[index] = SqlColumn(
              name: column.name,
              type: column.type,
              nullable: false,
              isPrimaryKey: true,
              defaultValue: column.defaultValue,
              comment: column.comment,
            );
            break;
          }
        }
      }
    } catch (_) {
      // Tables without a primary key simply stay read-only in the UI.
    }
  }

  Future<void> _loadIndexes(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _execute(
      'SELECT indexname, indexdef FROM pg_indexes '
      'WHERE schemaname = \$1 AND tablename = \$2 ORDER BY indexname',
      parameters: <Object?>[schemaName, tableName],
      database: database,
    );
    final indexes = <SqlIndex>[];
    for (final row in result) {
      final name = row[0]?.toString() ?? '';
      final definition = row[1]?.toString() ?? '';
      final columnsMatch = RegExp(r'\(([^)]*)\)').firstMatch(definition);
      final columns = columnsMatch?.group(1)?.split(',') ?? const <String>[];
      indexes.add(
        SqlIndex(
          name: name,
          columns: columns
              .map((c) => c.trim().replaceAll(RegExp(r'[" ]'), ''))
              .where((c) => c.isNotEmpty)
              .toList(),
          unique: definition.toUpperCase().contains('UNIQUE INDEX'),
          primary: definition.toUpperCase().contains('PRIMARY KEY'),
        ),
      );
    }
    table.indexes
      ..clear()
      ..addAll(indexes);
  }

  /// Reads the partitions of a PostgreSQL partitioned table. Non-partitioned
  /// tables simply get an empty list; a catalog error must not blank the rest
  /// of the table's metadata.
  Future<void> _loadPartitions(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final ref = _tableRef(schemaName, tableName);
      final strategyResult = await _execute(
        'SELECT partstrat FROM pg_partitioned_table '
        'WHERE partrelid = \$1::regclass',
        parameters: <Object?>[ref],
        database: database,
      );
      if (strategyResult.isEmpty) {
        table.partitions.clear();
        return;
      }
      final code = strategyResult.first[0]?.toString();
      final strategy = switch (code) {
        'l' => 'LIST',
        'h' => 'HASH',
        _ => 'RANGE',
      };
      final result = await _execute(
        'SELECT c.relname, pg_get_expr(c.relpartbound, c.oid, true) '
        'FROM pg_inherits i JOIN pg_class c ON c.oid = i.inhrelid '
        'WHERE i.inhparent = \$1::regclass AND c.relispartition '
        'ORDER BY c.relname',
        parameters: <Object?>[ref],
        database: database,
      );
      final partitions = <SqlPartition>[
        for (final row in result)
          SqlPartition(
            name: row[0]?.toString() ?? '',
            strategy: strategy,
            bounds: row[1]?.toString() ?? '',
          ),
      ];
      table.partitions
        ..clear()
        ..addAll(partitions);
    } catch (_) {
      // Partition metadata is best-effort; columns and indexes still load.
    }
  }

  @override
  Future<void> refreshViewDefinition(
    String db,
    String schema,
    String name,
  ) async {
    final database = db.isEmpty ? profile.database : db;
    await _loadViewDefinition(database, schema, name);
    notifyChanged();
  }

  Future<void> _loadViewDefinition(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    // Try increasingly direct catalog lookups. A failure used to be swallowed
    // and left an empty definition; keep the last error so the DDL tab can
    // show why the definition is unavailable.
    Object? lastError;
    final queries = <MapEntry<String, List<Object?>>>[
      MapEntry(
        'SELECT pg_catalog.pg_get_viewdef(c.oid, true) '
        'FROM pg_catalog.pg_class AS c '
        'JOIN pg_catalog.pg_namespace AS n ON n.oid = c.relnamespace '
        "WHERE n.nspname = \$1 AND c.relname = \$2 AND c.relkind IN ('v', 'm')",
        <Object?>[schemaName, tableName],
      ),
      MapEntry(
        'SELECT definition FROM pg_catalog.pg_views '
        'WHERE schemaname = \$1 AND viewname = \$2',
        <Object?>[schemaName, tableName],
      ),
      MapEntry(
        'SELECT pg_catalog.pg_get_viewdef(\$1::pg_catalog.regclass, true)',
        <Object?>['$_tableRef(schemaName, tableName)'],
      ),
    ];
    for (final query in queries) {
      try {
        final result = await _execute(
          query.key,
          parameters: query.value,
          database: database,
        );
        if (result.isEmpty) {
          lastError ??= 'No catalog row matched "$schemaName.$tableName"';
          continue;
        }
        final definition = result.first[0]?.toString() ?? '';
        if (definition.trim().isNotEmpty) {
          table.viewDefinition = viewSelectStatement(definition);
          table.viewDefinitionError = null;
          return;
        }
        lastError ??= 'The catalog returned an empty definition';
      } catch (error) {
        lastError = error;
      }
    }
    table.viewDefinitionError = lastError?.toString() ??
        'The catalog has no view named "$schemaName.$tableName" in database '
            '$database';
  }

  @override
  Future<SqlQueryResult> loadRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options, {
    bool force = false,
  }) async {
    final stopwatch = Stopwatch()..start();
    final target = getTable(db, schema, table);
    if (target == null) return const SqlQueryResult();
    // Make sure the database's schema tree exists before querying it.
    if (getDatabase(db)!.schemas.isEmpty) {
      await _loadDatabase(db, details: true);
    }

    final safeColumns = options.columns.trim().isEmpty ? '*' : options.columns;
    final where = options.where.trim().isEmpty ? '' : ' WHERE ${options.where}';
    final orderBy =
        options.orderBy.trim().isEmpty ? '' : ' ORDER BY ${options.orderBy}';
    final limit = options.limit > 0 ? ' LIMIT ${options.limit}' : '';
    final offset = options.offset > 0 ? ' OFFSET ${options.offset}' : '';
    final ref = _tableRef(schema, table);

    try {
      final result = await _execute(
        'SELECT $safeColumns FROM $ref$where$orderBy$limit$offset',
        database: db,
      );
      final countResult = await _execute(
        'SELECT count(*) FROM $ref$where',
        database: db,
      );
      final columns = <SqlColumn>[];
      for (final column in result.schema.columns) {
        columns.add(SqlColumn(name: column.columnName ?? '', type: 'TEXT'));
      }
      final rows = result
          .map(
            (row) => SqlRow.fromMap(
              _normalizeMap(row.toColumnMap()),
              primaryKey: target.primaryKey,
            ),
          )
          .toList();
      target.rows
        ..clear()
        ..addAll(rows);
      target.rowCount = (countResult.first[0] as num?)?.toInt() ?? rows.length;
      target.loadError = null;
      target.isLoading = false;
      stopwatch.stop();
      target.lastQueryMs = stopwatch.elapsedMicroseconds / 1000.0;
      notifyChanged();
      return SqlQueryResult(
        rows: rows,
        totalCount: target.rowCount!,
        executionTimeMs: stopwatch.elapsedMicroseconds / 1000.0,
        columns: columns.isEmpty ? target.columns : columns,
      );
    } catch (error) {
      target.loadError = error.toString();
      target.isLoading = false;
      reportError(error);
      notifyChanged();
      return SqlQueryResult(message: error.toString());
    }
  }

  @override
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  }) async {
    final database = db ?? profile.database;
    final rowCap = maxRows ?? 0;
    final pageOffset = offset ?? 0;
    final capped = maxRows != null && isReadOnlySqlStatement(sql);
    final statement = capped
        ? capSqlStatement(sql, rowCap, offset: pageOffset)
        : normalizeSqlStatement(sql);
    final stopwatch = Stopwatch()..start();
    try {
      final result = await _execute(statement, database: database);
      stopwatch.stop();
      final columns = <SqlColumn>[
        for (final column in result.schema.columns)
          SqlColumn(name: column.columnName ?? '', type: 'TEXT'),
      ];
      final fetched = result
          .map((row) => SqlRow.fromMap(_normalizeMap(row.toColumnMap())))
          .toList();
      return pagedQueryResult(
        fetched: fetched,
        columns: columns,
        capped: capped,
        rowCap: rowCap,
        offset: pageOffset,
        executionTimeMs: stopwatch.elapsedMicroseconds / 1000.0,
      );
    } catch (error) {
      reportError(error);
      return SqlQueryResult(message: error.toString());
    }
  }

  @override
  Future<SqlRow> insertRow(
    String db,
    String schema,
    String table,
    Map<String, dynamic> values,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (!target.canEdit) {
      throw StateError('Table $table is read-only (no primary key).');
    }
    final data = _denormalize(values);
    final keys = data.keys.toList();
    if (keys.isEmpty) throw StateError('No columns to insert');
    final placeholders = List.generate(
      keys.length,
      (i) => '\$${i + 1}',
    ).join(', ');
    final ref = _tableRef(schema, table);
    final result = await _execute(
      'INSERT INTO $ref (${keys.map(_q).join(', ')}) VALUES ($placeholders) RETURNING *',
      parameters: [for (final key in keys) data[key]],
      database: db,
    );
    final row = SqlRow.fromMap(
      _normalizeMap(result.first.toColumnMap()),
      primaryKey: target.primaryKey,
    );
    await loadRows(db, schema, table, const SqlQueryOptions());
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
    final data = _denormalize(values);
    if (data.isEmpty) return false;
    final keys = data.keys.toList();
    final assignments = [
      for (var i = 0; i < keys.length; i++) '${_q(keys[i])} = \$${i + 1}',
    ].join(', ');
    await _execute(
      'UPDATE ${_tableRef(schema, table)} SET $assignments '
      'WHERE ${_q(target.primaryKey)} = \$${keys.length + 1}',
      parameters: [...data.values, rowId],
      database: db,
    );
    await loadRows(db, schema, table, const SqlQueryOptions());
    return true;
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
    await _execute(
      'DELETE FROM ${_tableRef(schema, table)} '
      'WHERE ${_q(target.primaryKey)} = \$1',
      parameters: <Object?>[rowId],
      database: db,
    );
    await loadRows(db, schema, table, const SqlQueryOptions());
    return true;
  }

  Future<void> _createSchemaIfMissing(String db, String schema) async {
    await _execute('CREATE SCHEMA IF NOT EXISTS ${_q(schema)}', database: db);
    getDatabase(db)?.schemas.putIfAbsent(schema, () => SqlSchema(schema));
  }

  @override
  Future<void> createDatabase(String name) async {
    await _execute('CREATE DATABASE ${_q(name)}');
    databases.add(SqlDatabase(name));
    notifyChanged();
  }

  @override
  Future<void> dropDatabase(String name) async {
    await _execute('DROP DATABASE ${_q(name)}');
    databases.removeWhere((db) => db.name == name);
    _connections.remove(name)?.close();
    notifyChanged();
  }

  @override
  Future<void> createTable(String db, String schema, String name) async {
    await _createSchemaIfMissing(db, schema);
    await _execute(
      'CREATE TABLE ${_tableRef(schema, name)} (${_q('id')} TEXT PRIMARY KEY)',
      database: db,
    );
    getSchema(db, schema)!.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      columns: const <SqlColumn>[
        SqlColumn(
          name: 'id',
          type: 'TEXT',
          nullable: false,
          isPrimaryKey: true,
        ),
      ],
    );
    notifyChanged();
  }

  @override
  Future<void> dropTable(String db, String schema, String name) async {
    await _execute('DROP TABLE ${_tableRef(schema, name)}', database: db);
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
    await _execute(
      'ALTER TABLE ${_tableRef(schema, oldName)} RENAME TO ${_q(newName)}',
      database: db,
    );
    final table = getSchema(db, schema)?.tables.remove(oldName);
    if (table != null) getSchema(db, schema)!.tables[newName] = table;
    notifyChanged();
  }

  @override
  Future<void> createView(
    String db,
    String schema,
    String name,
    String definition,
  ) async {
    final select = viewSelectStatement(definition);
    await _createSchemaIfMissing(db, schema);
    await _execute(
      'CREATE VIEW ${_tableRef(schema, name)} AS $select',
      database: db,
    );
    getSchema(db, schema)!.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      isView: true,
      viewDefinition: select,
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
    final select = viewSelectStatement(definition);
    await _execute(
      'CREATE OR REPLACE VIEW ${_tableRef(schema, name)} AS $select',
      database: db,
    );
    final table = getTable(db, schema, name);
    table?.viewDefinition = select;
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
    await _execute(
      'CREATE ${unique ? 'UNIQUE ' : ''}INDEX ${_q(name)} '
      'ON ${_tableRef(schema, table)} (${columns.map(_q).join(', ')})',
      database: db,
    );
    final index = SqlIndex(name: name, columns: columns, unique: unique);
    getTable(db, schema, table)?.indexes.add(index);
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
    await _execute('DROP INDEX ${_tableRef(schema, name)}', database: db);
    getTable(db, schema, table)?.indexes.removeWhere((i) => i.name == name);
    notifyChanged();
    return true;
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
    final clause = bounds.trim();
    if (clause.isEmpty) throw StateError('Partition bounds are required');
    await _execute(
      'CREATE TABLE ${_tableRef(schema, name)} PARTITION OF '
      '${_tableRef(schema, table)} $clause',
      database: db,
    );
    final partition = SqlPartition(
      name: name,
      strategy: strategy,
      bounds: clause,
    );
    getTable(db, schema, table)?.partitions.add(partition);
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
    await _execute(
      'ALTER TABLE ${_tableRef(schema, oldName)} RENAME TO ${_q(newName)}',
      database: db,
    );
    final target = getTable(db, schema, table);
    final index = target?.partitions.indexWhere((p) => p.name == oldName) ?? -1;
    if (index < 0) return false;
    target!.partitions[index] =
        target.partitions[index].copyWith(name: newName);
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
    await _execute('DROP TABLE ${_tableRef(schema, name)}', database: db);
    final target = getTable(db, schema, table);
    final removed = target?.partitions.where((p) => p.name == name).length ?? 0;
    target?.partitions.removeWhere((p) => p.name == name);
    notifyChanged();
    return removed > 0;
  }

  Map<String, dynamic> _normalizeMap(Map<String, dynamic> source) => {
        for (final entry in source.entries)
          entry.key: _normalizeValue(entry.value),
      };

  dynamic _normalizeValue(dynamic value) {
    if (value is DateTime) return value.toUtc().toIso8601String();
    if (value is Uint8List) return base64.encode(value);
    if (value is List) return value.map(_normalizeValue).toList();
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          entry.key.toString(): _normalizeValue(entry.value),
      };
    }
    return value;
  }

  Map<String, dynamic> _denormalize(Map<String, dynamic> source) => {
        for (final entry in source.entries)
          entry.key: entry.value is String &&
                  RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(entry.value as String)
              ? DateTime.tryParse(entry.value as String)
              : entry.value,
      };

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
    final connection = await _connectionFor(db);
    final ref = _tableRef(schema, table);
    final pk = target.primaryKey;
    var written = 0;
    var skipped = 0;
    try {
      await connection.runTx((session) async {
        if (mode == SqlImportMode.replace) {
          await session.execute('DELETE FROM $ref');
        }
        for (var i = 0; i < rows.length; i++) {
          try {
            final data = _denormalize(rows[i]);
            if (data.isEmpty) {
              skipped++;
              continue;
            }
            final keys = data.keys.toList();
            final columns = keys.map(_q).join(', ');
            final placeholders = <String>[
              for (var p = 0; p < keys.length; p++) '\$${p + 1}',
            ].join(', ');
            var statement =
                'INSERT INTO $ref ($columns) VALUES ($placeholders)';
            final updatable = keys.where((key) => key != pk).toList();
            if (conflict == SqlImportConflict.keepFirst) {
              statement += ' ON CONFLICT DO NOTHING';
            } else if (updatable.isEmpty) {
              statement += ' ON CONFLICT (${_q(pk)}) DO NOTHING';
            } else {
              final assignments = updatable
                  .map((key) => '${_q(key)} = EXCLUDED.${_q(key)}')
                  .join(', ');
              statement +=
                  ' ON CONFLICT (${_q(pk)}) DO UPDATE SET $assignments';
            }
            final result = await session.execute(
              statement,
              parameters: <Object?>[for (final key in keys) data[key]],
            );
            if (result.affectedRows > 0) {
              written++;
            } else {
              skipped++;
            }
          } finally {
            onProgress?.call(i + 1, rows.length);
          }
        }
      });
    } catch (error) {
      reportError(error);
      rethrow;
    }
    await loadRows(db, schema, table, const SqlQueryOptions());
    notifyChanged();
    return SqlImportResult(
      written: written,
      skipped: skipped,
      cleared: mode == SqlImportMode.replace,
    );
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final connection in _connections.values) {
      try {
        await connection.close();
      } catch (_) {}
    }
    _connections.clear();
    await _tunnel?.close();
  }
}
