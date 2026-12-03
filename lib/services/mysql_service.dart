import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:mysql1/mysql1.dart' as mysql;

import '../models/sql_models.dart';
import '../utils/sql_alter.dart';
import '../utils/sql_ddl.dart';
import '../utils/sql_result_limit.dart';
import 'database_engine.dart';
import 'ssh_tunnel.dart';

/// Live MySQL / MariaDB connection.
///
/// MySQL has no separate schema namespace: its "databases" are the schemas.
/// To keep one navigation model for both drivers, Rusa shows
/// database → schema → table for MySQL too, with a single schema named after
/// the database.
class MysqlService extends SqlEngineBase {
  MysqlService._(this.profile, this._connection, this._tunnel);

  final SqlConnectionProfile profile;
  final mysql.MySqlConnection _connection;

  /// SSH jump host for this connection, when the profile uses one.
  final SshTunnel? _tunnel;

  /// Databases whose columns/keys/indexes have already been loaded.
  final Set<String> _detailedDatabases = <String>{};

  bool _disposed = false;

  @override
  bool get isLocal => false;

  @override
  String get connectionLabel => '${profile.name} · MySQL';

  @override
  String? get activeDatabase => profile.database;

  static mysql.ConnectionSettings _settings(
    SqlConnectionProfile profile, {
    SshTunnel? tunnel,
  }) =>
      mysql.ConnectionSettings(
        host: tunnel?.localHost ?? profile.host,
        port: tunnel?.localPort ?? profile.port,
        user: profile.username.isEmpty ? null : profile.username,
        password: profile.password.isEmpty ? null : profile.password,
        db: profile.database.isEmpty ? null : profile.database,
        useSSL: profile.sslMode.toLowerCase() != 'disable',
        timeout: const Duration(seconds: 30),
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
      final connection = await mysql.MySqlConnection.connect(
          _settings(profile, tunnel: tunnel));
      try {
        await connection.query('SELECT 1');
      } finally {
        await connection.close();
      }
    } finally {
      await tunnel?.close();
    }
  }

  static Future<MysqlService> connect(SqlConnectionProfile profile) async {
    final tunnel = await _openTunnel(profile);
    try {
      final connection = await mysql.MySqlConnection.connect(
          _settings(profile, tunnel: tunnel));
      final service = MysqlService._(profile, connection, tunnel);
      try {
        // Names only, so the connection modal closes quickly; the shell fills
        // in columns, keys and indexes with a background reload afterwards.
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

  Future<mysql.Result> _query(
    String sql, [
    List<Object?> parameters = const [],
  ]) {
    if (_disposed) throw StateError('MySQL connection is closed.');
    return _connection.query(sql, parameters);
  }

  static String _q(String identifier) =>
      '`${identifier.replaceAll('`', '``')}`';

  static String _tableRef(String db, String table) => '${_q(db)}.${_q(table)}';

  @override
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  ) async {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.mysql,
      db: db,
      schema: schema,
      table: table,
      change: change,
    );
    try {
      for (final statement in statements) {
        await _query(statement);
      }
      await _loadColumns(db, schema.isEmpty ? db : schema, table);
      notifyChanged();
    } catch (error) {
      reportError(error);
      rethrow;
    }
  }

  @override
  Future<void> reload() => _reloadCatalogue(details: true);

  @override
  Future<void> loadDatabase(String database) async {
    final target = getDatabase(database);
    if (_disposed || target == null) return;

    if (target.allTables.isNotEmpty) {
      if (_detailedDatabases.contains(database)) return;
      await _loadTables(database, details: true);
      if (!_disposed) {
        _detailedDatabases.add(database);
        notifyChanged();
      }
      return;
    }

    // Names first, then metadata in the background so the expanded tree is
    // usable while columns, keys and indexes are still loading.
    await _loadTables(database, details: false);
    if (_disposed) return;
    notifyChanged();
    unawaited(_loadTables(database, details: true).then((_) {
      if (!_disposed) {
        _detailedDatabases.add(database);
        notifyChanged();
      }
    }));
  }

  /// Lists databases and (optionally) fills in table metadata. See
  /// `PostgresService._reloadCatalogue` for why connect uses `details: false`.
  Future<void> _reloadCatalogue({required bool details}) async {
    if (_disposed) return;
    try {
      final result = await _query('SHOW DATABASES');
      final existing = <String, SqlDatabase>{
        for (final db in databases) db.name: db,
      };
      databases = [
        for (final row in result)
          if (row[0] != null)
            existing.putIfAbsent(
              row[0].toString(),
              () => SqlDatabase(row[0].toString(), <String, SqlSchema>{
                row[0].toString(): SqlSchema(row[0].toString()),
              }),
            ),
      ];
      final connectedDb = profile.database.isEmpty ? 'mysql' : profile.database;
      await _loadTables(connectedDb, details: details);
      if (details) _detailedDatabases.add(connectedDb);
      notifyChanged();
    } catch (error) {
      reportError(error);
      rethrow;
    }
  }

  Future<void> _loadTables(String database, {required bool details}) async {
    final target = getDatabase(database);
    if (target == null || _disposed) return;
    final schemaName = target.schemaList.first.name;
    final schema = target.schema(schemaName)!;
    final result = await _query(
      'SELECT table_name, table_type FROM information_schema.tables '
      'WHERE table_schema = ? ORDER BY table_name',
      <Object?>[database],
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
          // The name is known but the catalogue details are not yet.
          metadataLoaded: false,
        ),
      );
      if (!details) continue;
      table.isLoading = true;
      table.loadError = null;
      try {
        await _loadColumns(database, schemaName, name);
        await _loadIndexes(database, schemaName, name);
        if (isView) {
          await _loadViewDefinition(database, name, schemaName: schemaName);
        } else {
          await _loadPartitions(database, name);
          await _loadRelations(database, schemaName, name);
          await _loadTriggers(database, schemaName, name);
        }
        table.metadataLoaded = true;
      } catch (error) {
        table.loadError = error.toString();
      }
      table.isLoading = false;
      notifyChanged();
    }
    if (details) await _loadFunctions(database, schemaName);
  }

  /// Foreign keys of a table (`information_schema`).
  Future<void> _loadRelations(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT k.CONSTRAINT_NAME, k.COLUMN_NAME, k.REFERENCED_TABLE_SCHEMA, '
        'k.REFERENCED_TABLE_NAME, k.REFERENCED_COLUMN_NAME, '
        'r.UPDATE_RULE, r.DELETE_RULE '
        'FROM information_schema.KEY_COLUMN_USAGE k '
        'JOIN information_schema.REFERENTIAL_CONSTRAINTS r '
        '  ON r.CONSTRAINT_SCHEMA = k.CONSTRAINT_SCHEMA '
        '  AND r.CONSTRAINT_NAME = k.CONSTRAINT_NAME '
        'WHERE k.TABLE_SCHEMA = ? AND k.TABLE_NAME = ? '
        '  AND k.REFERENCED_TABLE_NAME IS NOT NULL '
        'ORDER BY k.CONSTRAINT_NAME',
        <Object?>[schemaName, tableName],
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
              onUpdate: row[5]?.toString() ?? 'NO ACTION',
              onDelete: row[6]?.toString() ?? 'NO ACTION',
            ),
        ]);
    } catch (_) {
      // Best-effort: relations are optional metadata.
    }
  }

  /// Triggers of a table (`information_schema.TRIGGERS`).
  Future<void> _loadTriggers(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT TRIGGER_NAME, ACTION_TIMING, EVENT_MANIPULATION, '
        'ACTION_STATEMENT '
        'FROM information_schema.TRIGGERS '
        'WHERE TRIGGER_SCHEMA = ? AND EVENT_OBJECT_TABLE = ? '
        'ORDER BY TRIGGER_NAME',
        <Object?>[schemaName, tableName],
      );
      table.triggers
        ..clear()
        ..addAll(<SqlTrigger>[
          for (final row in result)
            SqlTrigger(
              name: row[0]?.toString() ?? '',
              timing: row[1]?.toString() ?? 'AFTER',
              events: <String>[row[2]?.toString() ?? ''],
              statement: row[3]?.toString() ?? '',
            ),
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
      final result = await _query(
        'SELECT ROUTINE_NAME, DTD_IDENTIFIER, ROUTINE_DEFINITION, '
        'EXTERNAL_LANGUAGE '
        'FROM information_schema.ROUTINES '
        "WHERE ROUTINE_SCHEMA = ? AND ROUTINE_TYPE = 'FUNCTION' "
        'ORDER BY ROUTINE_NAME',
        <Object?>[schemaName],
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
                  arguments: '()',
                  returnType: row[1]?.toString() ?? '',
                  language: row[3]?.toString() ?? 'sql',
                  definition: _functionDefinition(
                    schemaName,
                    row[0]!.toString(),
                    row[1]?.toString() ?? '',
                    row[2]?.toString() ?? '',
                  ),
                ),
              ),
        ]);
    } catch (_) {
      // Best-effort: functions are optional metadata.
    }
  }

  /// MySQL exposes routine bodies as `ROUTINE_DEFINITION`; wrap it in a
  /// `CREATE FUNCTION` so the Function tab has something to show.
  static String _functionDefinition(
    String schemaName,
    String name,
    String returnType,
    String body,
  ) {
    if (body.trim().isEmpty) return '';
    return 'CREATE FUNCTION `$schemaName`.`$name`()\n'
        'RETURNS $returnType\n'
        'BEGIN\n'
        '  ${body.trim()}\n'
        'END;';
  }

  Future<void> _loadColumns(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _query(
      'SELECT column_name, column_type, is_nullable, column_default, '
      'column_comment FROM information_schema.columns '
      'WHERE table_schema = ? AND table_name = ? ORDER BY ordinal_position',
      <Object?>[database, tableName],
    );
    final columns = <SqlColumn>[];
    for (final row in result) {
      columns.add(
        SqlColumn(
          name: row[0]?.toString() ?? '',
          type: (row[1]?.toString() ?? 'text').toUpperCase(),
          nullable: row[2]?.toString().toUpperCase() == 'YES',
          defaultValue: row[3]?.toString(),
          comment: row[4]?.toString(),
        ),
      );
    }
    table.columns
      ..clear()
      ..addAll(columns);

    String? identity;
    final pk = await _query(
      "SELECT column_name FROM information_schema.key_column_usage "
      "WHERE table_schema = ? AND table_name = ? AND constraint_name = 'PRIMARY' "
      "ORDER BY ordinal_position",
      <Object?>[database, tableName],
    );
    if (pk.isNotEmpty) {
      final name = pk.first[0]?.toString() ?? '';
      if (name.isNotEmpty) identity = name;
    }

    // A UNIQUE index is not a PRIMARY KEY, but a single-column unique index is
    // still a usable row locator when the table has no primary key. Rows whose
    // key is NULL simply do not get row actions.
    if (identity == null || identity.isEmpty) {
      try {
        final unique = await _query(
          'SELECT k.column_name FROM information_schema.statistics k '
          'JOIN ('
          '  SELECT index_name FROM information_schema.statistics '
          '  WHERE table_schema = ? AND table_name = ? AND non_unique = 0 '
          '  GROUP BY index_name HAVING COUNT(*) = 1'
          ') single ON single.index_name = k.index_name '
          'WHERE k.table_schema = ? AND k.table_name = ? '
          'AND k.non_unique = 0 AND k.index_name <> \'PRIMARY\' '
          'ORDER BY k.index_name',
          <Object?>[database, tableName, database, tableName],
        );
        identity = pickUniqueRowIdentity(
          [for (final row in unique) row[0]?.toString() ?? ''],
          table.columns,
        );
      } catch (_) {
        // Tables without a usable row identity stay read-only in the UI.
      }
    }
    if (identity != null && identity.isNotEmpty) {
      applyRowIdentity(table, table.columns, identity);
    }
  }

  Future<void> _loadIndexes(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _query(
      'SELECT index_name, column_name, non_unique '
      'FROM information_schema.statistics '
      'WHERE table_schema = ? AND table_name = ? '
      'ORDER BY index_name, seq_in_index',
      <Object?>[database, tableName],
    );
    final byName = <String, SqlIndex>{};
    for (final row in result) {
      final name = row[0]?.toString() ?? '';
      final column = row[1]?.toString() ?? '';
      final nonUnique = (row[2] as num?) ?? 1;
      final index = byName.putIfAbsent(
        name,
        () => SqlIndex(
          name: name,
          columns: <String>[],
          unique: nonUnique == 0,
          primary: name == 'PRIMARY',
        ),
      );
      if (column.isNotEmpty) index.columns.add(column);
    }
    table.indexes
      ..clear()
      ..addAll(byName.values);
  }

  /// Reads partition metadata from `information_schema.PARTITIONS`. Missing or
  /// unavailable metadata leaves an empty list rather than failing the table.
  Future<void> _loadPartitions(String database, String tableName) async {
    final table = getTable(database, database, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT partition_name, partition_method, partition_description, '
        'table_rows, data_length FROM information_schema.PARTITIONS '
        'WHERE table_schema = ? AND table_name = ? '
        'AND partition_name IS NOT NULL '
        'ORDER BY partition_ordinal_position',
        <Object?>[database, tableName],
      );
      final partitions = <SqlPartition>[];
      for (final row in result) {
        final name = row[0]?.toString() ?? '';
        if (name.isEmpty) continue;
        final method = (row[1]?.toString() ?? 'RANGE').toUpperCase();
        final description = row[2]?.toString() ?? '';
        final bounds = switch (method) {
          'LIST' => 'IN ($description)',
          'RANGE' => 'VALUES LESS THAN ($description)',
          _ => '',
        };
        partitions.add(
          SqlPartition(
            name: name,
            strategy: method,
            bounds: bounds,
            rowCount: (row[3] as num?)?.toInt(),
            sizeKb: (row[4] as num?) == null
                ? null
                : (row[4] as num).toInt() ~/ 1024,
          ),
        );
      }
      table.partitions
        ..clear()
        ..addAll(partitions);
    } catch (_) {
      // Partition metadata is best-effort; the catalogue still loads.
    }
  }

  @override
  Future<void> refreshViewDefinition(
    String db,
    String schema,
    String name,
  ) async {
    await _loadViewDefinition(
      db.isEmpty ? profile.database : db,
      name,
      schemaName: schema,
    );
    notifyChanged();
  }

  Future<void> _loadViewDefinition(
    String database,
    String name, {
    String? schemaName,
  }) async {
    final view = schemaName == null
        ? getDatabase(database)?.schema(database)?.tables[name]
        : getTable(database, schemaName, name);
    try {
      final result = await _query(
        'SHOW CREATE VIEW ${_tableRef(database, name)}',
      );
      if (result.isEmpty) {
        view?.viewDefinitionError = 'SHOW CREATE VIEW returned no rows';
        return;
      }
      final definition = result.first[1]?.toString() ?? '';
      if (definition.trim().isEmpty) {
        view?.viewDefinitionError =
            'SHOW CREATE VIEW returned an empty definition';
        return;
      }
      view?.viewDefinition = viewSelectStatement(definition);
      view?.viewDefinitionError = null;
    } catch (error) {
      view?.viewDefinitionError = error.toString();
    }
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
    var target = getTable(db, schema, table);
    if (target == null) {
      await loadDatabase(db);
      target = getTable(db, schema, table);
      if (target == null) return const SqlQueryResult();
    }
    final loadedTable = target;

    final columns = options.columns.trim().isEmpty ? '*' : options.columns;
    final where = options.where.trim().isEmpty ? '' : ' WHERE ${options.where}';
    final orderBy =
        options.orderBy.trim().isEmpty ? '' : ' ORDER BY ${options.orderBy}';
    final limit = options.limit > 0 ? ' LIMIT ${options.limit}' : '';
    final offset = options.offset > 0 ? ' OFFSET ${options.offset}' : '';

    try {
      final result = await _query(
        'SELECT $columns FROM ${_tableRef(db, table)}$where$orderBy$limit$offset',
      );
      final count = await _query(
        'SELECT count(*) FROM ${_tableRef(db, table)}$where',
      );
      final rows = result
          .map(
            (row) => SqlRow.fromMap(
              _normalizeMap(row.toColumnMap()),
              primaryKey: loadedTable.primaryKey,
            ),
          )
          .toList();
      target.rows
        ..clear()
        ..addAll(rows);
      target.rowCount = (count.first[0] as num?)?.toInt() ?? rows.length;
      target.loadError = null;
      target.isLoading = false;
      stopwatch.stop();
      target.lastQueryMs = stopwatch.elapsedMicroseconds / 1000.0;
      notifyChanged();
      return SqlQueryResult(
        rows: rows,
        totalCount: target.rowCount!,
        executionTimeMs: stopwatch.elapsedMicroseconds / 1000.0,
        columns: <SqlColumn>[
          for (final field in result.fields)
            SqlColumn(name: field.name ?? '', type: 'TEXT'),
        ],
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
    if (database.isNotEmpty) {
      await _query('USE ${_q(database)}');
    }
    final rowCap = maxRows ?? 0;
    final pageOffset = offset ?? 0;
    final capped = maxRows != null && isReadOnlySqlStatement(sql);
    final statement = capped
        ? capSqlStatement(sql, rowCap, offset: pageOffset)
        : normalizeSqlStatement(sql);
    final stopwatch = Stopwatch()..start();
    try {
      final result = await _query(statement);
      stopwatch.stop();
      final fetched = result
          .map((row) => SqlRow.fromMap(_normalizeMap(row.toColumnMap())))
          .toList();
      return pagedQueryResult(
        fetched: fetched,
        columns: <SqlColumn>[
          for (final field in result.fields)
            SqlColumn(name: field.name ?? '', type: 'TEXT'),
        ],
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
    if (!target.canInsert) {
      throw StateError('Table $table is a view and cannot be written to.');
    }
    final keys = values.keys.toList();
    if (keys.isEmpty) throw StateError('No columns to insert');
    final placeholders = List.filled(keys.length, '?').join(', ');
    final result = await _query(
      'INSERT INTO ${_tableRef(db, table)} (${keys.map(_q).join(', ')}) '
      'VALUES ($placeholders)',
      [for (final key in keys) values[key]],
    );
    final id = result.insertId?.toString() ??
        values[target.primaryKey]?.toString() ??
        generateId();
    await loadRows(db, schema, table, const SqlQueryOptions());
    return SqlRow(id, values);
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
    if (target == null || values.isEmpty || !target.canEdit) return false;
    final keys = values.keys.toList();
    final assignments = [for (final key in keys) '${_q(key)} = ?'].join(', ');
    await _query(
      'UPDATE ${_tableRef(db, table)} SET $assignments '
      'WHERE ${_q(target.primaryKey)} = ?',
      [...values.values, rowId],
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
    await _query(
      'DELETE FROM ${_tableRef(db, table)} WHERE ${_q(target.primaryKey)} = ?',
      <Object?>[rowId],
    );
    await loadRows(db, schema, table, const SqlQueryOptions());
    return true;
  }

  @override
  Future<void> createDatabase(String name) async {
    await _query('CREATE DATABASE ${_q(name)}');
    databases.add(
      SqlDatabase(name, <String, SqlSchema>{name: SqlSchema(name)}),
    );
    notifyChanged();
  }

  @override
  Future<void> dropDatabase(String name) async {
    await _query('DROP DATABASE ${_q(name)}');
    databases.removeWhere((db) => db.name == name);
    notifyChanged();
  }

  @override
  Future<void> createTable(String db, String schema, String name) async {
    await _query(
      'CREATE TABLE ${_tableRef(db, name)} (${_q('id')} VARCHAR(36) PRIMARY KEY)',
    );
    getDatabase(db)?.schema(schema)?.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      columns: const <SqlColumn>[
        SqlColumn(
          name: 'id',
          type: 'VARCHAR(36)',
          nullable: false,
          isPrimaryKey: true,
        ),
      ],
    );
    notifyChanged();
  }

  @override
  Future<void> dropTable(String db, String schema, String name) async {
    await _query('DROP TABLE ${_tableRef(db, name)}');
    getDatabase(db)?.schema(schema)?.tables.remove(name);
    notifyChanged();
  }

  @override
  Future<void> renameTable(
    String db,
    String schema,
    String oldName,
    String newName,
  ) async {
    await _query(
      'ALTER TABLE ${_tableRef(db, oldName)} RENAME TO ${_q(newName)}',
    );
    final table = getDatabase(db)?.schema(schema)?.tables.remove(oldName);
    if (table != null) getDatabase(db)?.schema(schema)?.tables[newName] = table;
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
    await _query('CREATE VIEW ${_tableRef(db, name)} AS $select');
    getDatabase(db)?.schema(schema)?.tables[name] = SqlTable(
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
    await _query(
      'CREATE OR REPLACE VIEW ${_tableRef(db, name)} AS $select',
    );
    getTable(db, schema, name)?.viewDefinition = select;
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
    await _query(
      'CREATE ${unique ? 'UNIQUE ' : ''}INDEX ${_q(name)} '
      'ON ${_tableRef(db, table)} (${columns.map(_q).join(', ')})',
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
    await _query('DROP INDEX ${_q(name)} ON ${_tableRef(db, table)}');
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
    await _query(
      'ALTER TABLE ${_tableRef(db, table)} '
      'ADD PARTITION (PARTITION ${_q(name)} $clause)',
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
    final target = getTable(db, schema, table);
    final index = target?.partitions.indexWhere((p) => p.name == oldName) ?? -1;
    if (index < 0) return false;
    final partition = target!.partitions[index];
    final method = partition.strategy.toUpperCase();
    if (method == 'HASH' || method == 'KEY' || partition.bounds.isEmpty) {
      throw StateError(
        'MySQL cannot rename $method partitions in place; drop and recreate it.',
      );
    }
    await _query(
      'ALTER TABLE ${_tableRef(db, table)} REORGANIZE PARTITION '
      '${_q(oldName)} INTO (PARTITION ${_q(newName)} ${partition.bounds})',
    );
    target.partitions[index] = partition.copyWith(name: newName);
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
    await _query(
      'ALTER TABLE ${_tableRef(db, table)} DROP PARTITION ${_q(name)}',
    );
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
    final ref = _tableRef(db, table);
    final pk = target.primaryKey;
    var written = 0;
    var skipped = 0;
    await _query('START TRANSACTION');
    try {
      if (mode == SqlImportMode.replace) {
        await _query('DELETE FROM $ref');
      }
      for (var i = 0; i < rows.length; i++) {
        try {
          final data = Map<String, dynamic>.from(rows[i]);
          if (data.isEmpty) {
            skipped++;
            continue;
          }
          final keys = data.keys.toList();
          final columns = keys.map(_q).join(', ');
          final placeholders = List.filled(keys.length, '?').join(', ');
          final keyword = conflict == SqlImportConflict.keepFirst
              ? 'INSERT IGNORE'
              : 'INSERT';
          var statement =
              '$keyword INTO $ref ($columns) VALUES ($placeholders)';
          final updatable = keys.where((key) => key != pk).toList();
          if (conflict == SqlImportConflict.keepLast && updatable.isNotEmpty) {
            final assignments = updatable
                .map((key) => '${_q(key)} = VALUES(${_q(key)})')
                .join(', ');
            statement += ' ON DUPLICATE KEY UPDATE $assignments';
          }
          final result = await _query(
            statement,
            <Object?>[for (final key in keys) data[key]],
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
      await _query('COMMIT');
    } catch (error) {
      try {
        await _query('ROLLBACK');
      } catch (_) {}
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
    await _connection.close();
    await _tunnel?.close();
  }
}
