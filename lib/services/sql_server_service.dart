import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:mssql/mssql.dart' as ms;

import '../models/sql_models.dart';
import '../utils/sql_alter.dart';
import '../utils/sql_ddl.dart';
import '../utils/sql_result_limit.dart';
import 'database_engine.dart';
import 'ssh_tunnel.dart';

/// Live Microsoft SQL Server connection.
///
/// The pure-Dart `mssql` driver speaks TDS directly, so this service works on
/// every platform Rusa ships without a native client library. SQL Server's
/// database → schema → table hierarchy maps directly onto the shared mirror;
/// all catalogue reads use `sys.*` views and all identifiers are bracket-quoted.
class SqlServerService extends SqlEngineBase {
  SqlServerService._(this.profile, this._connection, this._tunnel);

  final SqlConnectionProfile profile;
  final ms.MssqlConnection _connection;

  /// SSH jump host for this connection, when the profile uses one.
  final SshTunnel? _tunnel;

  /// Identity columns cannot be assigned explicitly on INSERT. Keyed by
  /// `db|schema|table` and filled during the catalogue pass.
  final Map<String, Set<String>> _identityColumns = <String, Set<String>>{};

  /// Databases whose columns/keys/indexes have already been loaded.
  final Set<String> _detailedDatabases = <String>{};

  bool _disposed = false;

  @override
  bool get isLocal => false;

  @override
  String get connectionLabel => '${profile.name} · SQL Server';

  @override
  String? get activeDatabase => _database;

  String get _database =>
      profile.database.trim().isEmpty ? 'master' : profile.database.trim();

  static ms.MssqlEncryptMode _encryptMode(String sslMode) =>
      switch (sslMode.toLowerCase()) {
        'disable' => ms.MssqlEncryptMode.disabled,
        'strict' || 'verify-full' || 'verifyfull' => ms.MssqlEncryptMode.strict,
        _ => ms.MssqlEncryptMode.mandatory,
      };

  /// `prefer` keeps the connection encrypted but accepts a self-signed
  /// certificate, mirroring the permissive intent of the shared SSL setting.
  static bool _trustCertificate(String sslMode) =>
      sslMode.toLowerCase() == 'prefer';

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

  static Future<ms.MssqlConnection> _open(
    SqlConnectionProfile profile, {
    SshTunnel? tunnel,
    String? database,
    String applicationName = 'Rusa SQL',
  }) {
    final user = profile.username.trim();
    if (user.isEmpty || profile.password.isEmpty) {
      throw StateError(
        'SQL Server requires SQL Server authentication (username and password).',
      );
    }
    return ms.MssqlConnection.connect(
      host: tunnel?.localHost ?? profile.host,
      port: tunnel?.localPort ?? profile.port,
      user: user,
      password: profile.password,
      database: database ??
          (profile.database.trim().isEmpty ? 'master' : profile.database.trim()),
      applicationName: applicationName,
      encryptMode: _encryptMode(profile.sslMode),
      trustServerCertificate: _trustCertificate(profile.sslMode),
      timeout: const Duration(seconds: 30),
    );
  }

  static Future<void> test(SqlConnectionProfile profile) async {
    final tunnel = await _openTunnel(profile);
    try {
      final connection = await _open(
        profile,
        tunnel: tunnel,
        applicationName: 'Rusa SQL connectivity test',
      );
      try {
        await connection.query('SELECT 1');
      } finally {
        await connection.close();
      }
    } finally {
      await tunnel?.close();
    }
  }

  static Future<SqlServerService> connect(SqlConnectionProfile profile) async {
    final tunnel = await _openTunnel(profile);
    try {
      final connection = await _open(profile, tunnel: tunnel);
      final service = SqlServerService._(profile, connection, tunnel);
      try {
        // Names only: the shell fills in columns, keys and indexes with a
        // background reload so the connection dialog closes promptly.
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

  Future<ms.MssqlResult> _query(
    String sql, [
    List<Object?> parameters = const <Object?>[],
  ]) {
    if (_disposed) throw StateError('SQL Server connection is closed.');
    final named = <String, Object?>{
      for (var i = 0; i < parameters.length; i++) 'p$i': parameters[i],
    };
    return _connection.query(sql, named);
  }

  static String _q(String identifier) =>
      '[${identifier.replaceAll(']', ']]')}]';

  /// Qualifies a system catalog view with its database so metadata reads keep
  /// working after `USE` in the Query tab or while expanding another database.
  static String _sys(String database, String view) =>
      '${_q(database)}.sys.$view';

  static String _literal(String text) =>
      "'${text.replaceAll("'", "''")}'";

  static String _tableRef(String db, String schema, String table) =>
      '${_q(db)}.${_q(schema)}.${_q(table)}';

  static String _schemaTableRef(String schema, String table) =>
      '${_q(schema)}.${_q(table)}';

  static String _key(String db, String schema, String table) =>
      '$db|$schema|$table';

  @override
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  ) async {
    final statements = buildColumnAlterStatements(
      dialect: SqlDialect.sqlServer,
      db: db,
      schema: schema,
      table: table,
      change: change,
    );
    try {
      for (final statement in statements) {
        await _query(statement);
      }
      await _loadColumns(db, schema, table);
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

    if (target.schemaList.isNotEmpty) {
      if (_detailedDatabases.contains(database)) return;
      await _loadDatabase(database, details: true);
      if (!_disposed) {
        _detailedDatabases.add(database);
        notifyChanged();
      }
      return;
    }

    // Names first, then metadata in the background so the expanded tree is
    // usable while columns, keys and indexes are still loading.
    await _loadDatabase(database, details: false);
    if (_disposed) return;
    notifyChanged();
    unawaited(_loadDatabase(database, details: true).then((_) {
      if (!_disposed) {
        _detailedDatabases.add(database);
        notifyChanged();
      }
    }));
  }

  Future<void> _reloadCatalogue({required bool details}) async {
    if (_disposed) return;
    try {
      final result = await _query(
        "SELECT name FROM sys.databases WHERE state_desc = 'ONLINE' "
        'ORDER BY name',
      );
      final existing = <String, SqlDatabase>{
        for (final db in databases) db.name: db,
      };
      databases = [
        for (final row in result.rows)
          existing.putIfAbsent(
            row[0]?.toString() ?? '',
            () => SqlDatabase(row[0]?.toString() ?? ''),
          ),
      ]..removeWhere((db) => db.name.isEmpty);
      await _loadDatabase(_database, details: details);
      if (details) _detailedDatabases.add(_database);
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
      final result = await _query(
        "SELECT name FROM ${_sys(database, "schemas")} WHERE name NOT IN ('sys', "
        "'INFORMATION_SCHEMA') AND name NOT LIKE 'db_%' ORDER BY name",
      );
      for (final row in result.rows) {
        final name = row[0]?.toString() ?? '';
        if (name.isNotEmpty) {
          target.schemas.putIfAbsent(name, () => SqlSchema(name));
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
    final result = await _query(
      "SELECT name, type_desc FROM ${_sys(database, "objects")} "
      "WHERE type IN ('U', 'V') "
      'AND schema_id = (SELECT schema_id FROM ${_sys(database, "schemas")} '
      'WHERE name = @p0) ORDER BY name',
      <Object?>[schemaName],
    );
    for (final row in result.rows) {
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
          await _loadViewDefinition(database, schemaName, name);
        } else {
          await _loadPartitions(database, schemaName, name);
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

  Future<void> _loadColumns(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _query(
      'SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE, COLUMN_DEFAULT, '
      'CHARACTER_MAXIMUM_LENGTH, NUMERIC_PRECISION, NUMERIC_SCALE '
      'FROM ${_q(database)}.INFORMATION_SCHEMA.COLUMNS '
      'WHERE TABLE_SCHEMA = @p0 AND TABLE_NAME = @p1 '
      'ORDER BY ORDINAL_POSITION',
      <Object?>[schemaName, tableName],
    );
    final columns = <SqlColumn>[
      for (final row in result.rows)
        SqlColumn(
          name: row[0]?.toString() ?? '',
          type: _catalogType(row[1], row[4], row[5], row[6]),
          nullable: row[2]?.toString().toUpperCase() == 'YES',
          defaultValue: row[3]?.toString(),
        ),
    ];

    final objectRef = _tableRef(database, schemaName, tableName);
    try {
      final comments = await _query(
        'SELECT c.name, ep.value FROM ${_sys(database, "columns")} c '
        'LEFT JOIN ${_sys(database, "extended_properties")} ep ON ep.class = 1 '
        'AND ep.major_id = c.object_id AND ep.minor_id = c.column_id '
        "AND ep.name = 'MS_Description' "
        'WHERE c.object_id = OBJECT_ID(@p0)',
        <Object?>[objectRef],
      );
      final byName = <String, String>{
        for (final row in comments.rows)
          if (row[1] != null) row[0]?.toString() ?? '': row[1]!.toString(),
      };
      for (var i = 0; i < columns.length; i++) {
        final comment = byName[columns[i].name];
        if (comment != null) {
          columns[i] = columns[i].copyWith(comment: comment);
        }
      }
    } catch (_) {
      // Descriptions are optional metadata.
    }

    String? identity;
    try {
      final pk = await _query(
        'SELECT c.name FROM ${_sys(database, "index_columns")} ic '
        'JOIN ${_sys(database, "indexes")} i ON i.object_id = ic.object_id '
        'AND i.index_id = ic.index_id '
        'JOIN ${_sys(database, "columns")} c ON c.object_id = ic.object_id '
        'AND c.column_id = ic.column_id '
        'WHERE i.object_id = OBJECT_ID(@p0) AND i.is_primary_key = 1 '
        'ORDER BY ic.key_ordinal',
        <Object?>[objectRef],
      );
      if (pk.rows.isNotEmpty) {
        final name = pk.rows.first[0]?.toString() ?? '';
        if (name.isNotEmpty) identity = name;
      }
    } catch (_) {
      // Fall back to a unique NOT NULL index below.
    }

    // A UNIQUE index is not a PRIMARY KEY, but a single-column unique index is
    // still a usable row locator when the table has no primary key. Rows whose
    // key is NULL simply do not get row actions.
    if (identity == null || identity.isEmpty) {
      try {
        final unique = await _query(
          'SELECT c.name FROM ${_sys(database, "indexes")} i '
          'JOIN ${_sys(database, "index_columns")} ic '
          '  ON ic.object_id = i.object_id AND ic.index_id = i.index_id '
          'JOIN ${_sys(database, "columns")} c '
          '  ON c.object_id = ic.object_id AND c.column_id = ic.column_id '
          'WHERE i.object_id = OBJECT_ID(@p0) AND i.is_unique = 1 '
          'AND i.is_primary_key = 0 AND i.is_disabled = 0 '
          'AND ic.key_ordinal = 1 '
          'AND NOT EXISTS ('
          'SELECT 1 FROM ${_sys(database, "index_columns")} ic2 '
          'WHERE ic2.object_id = i.object_id '
          'AND ic2.index_id = i.index_id AND ic2.key_ordinal > 1) '
          'ORDER BY i.name',
          <Object?>[objectRef],
        );
        identity = pickUniqueRowIdentity(
          [for (final row in unique.rows) row[0]?.toString() ?? ''],
          columns,
        );
      } catch (_) {
        // Tables without a usable row identity stay read-only in the UI.
      }
    }
    if (identity != null && identity.isNotEmpty) {
      applyRowIdentity(table, columns, identity);
    }

    final identities = <String>{};
    try {
      final identityResult = await _query(
        'SELECT name FROM ${_sys(database, "columns")} '
        'WHERE object_id = OBJECT_ID(@p0) AND is_identity = 1',
        <Object?>[objectRef],
      );
      for (final row in identityResult.rows) {
        final name = row[0]?.toString();
        if (name != null && name.isNotEmpty) identities.add(name);
      }
    } catch (_) {
      // Identity metadata is best-effort; inserts then supply every column.
    }
    _identityColumns[_key(database, schemaName, tableName)] = identities;

    table.columns
      ..clear()
      ..addAll(columns);
  }

  /// Formats the catalog's base type plus length/precision into a DDL type.
  static String _catalogType(Object? base, Object? length, Object? precision,
      Object? scale) {
    final type = (base?.toString() ?? 'NVARCHAR').toUpperCase();
    if (const <String>{
      'CHAR',
      'VARCHAR',
      'NCHAR',
      'NVARCHAR',
      'BINARY',
      'VARBINARY',
    }.contains(type)) {
      final size = (length as num?)?.toInt() ?? -1;
      if (size < 0) return '$type(MAX)';
      final count = type.startsWith('N') ? size ~/ 2 : size;
      return '$type($count)';
    }
    if (type == 'DECIMAL' || type == 'NUMERIC') {
      final p = (precision as num?)?.toInt() ?? 18;
      final s = (scale as num?)?.toInt() ?? 0;
      return '$type($p,$s)';
    }
    return type;
  }

  Future<void> _loadIndexes(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    final result = await _query(
      'SELECT i.name, c.name, i.is_unique, i.is_primary_key '
      'FROM ${_sys(database, "indexes")} i '
      'LEFT JOIN ${_sys(database, "index_columns")} ic '
      '  ON i.object_id = ic.object_id AND i.index_id = ic.index_id '
      'LEFT JOIN ${_sys(database, "columns")} c '
      '  ON c.object_id = ic.object_id AND c.column_id = ic.column_id '
      'WHERE i.object_id = OBJECT_ID(@p0) AND i.name IS NOT NULL '
      'ORDER BY i.name, ic.key_ordinal',
      <Object?>['${_q(database)}.${_q(schemaName)}.${_q(tableName)}'],
    );
    final byName = <String, SqlIndex>{};
    for (final row in result.rows) {
      final name = row[0]?.toString() ?? '';
      final column = row[1]?.toString() ?? '';
      final index = byName.putIfAbsent(
        name,
        () => SqlIndex(
          name: name,
          columns: <String>[],
          unique: row[2] == 1 || row[2] == true,
          primary: row[3] == 1 || row[3] == true,
        ),
      );
      if (column.isNotEmpty) index.columns.add(column);
    }
    table.indexes
      ..clear()
      ..addAll(byName.values);
  }

  Future<void> _loadRelations(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT fk.name, pc.name, rs.name, ro.name, rc.name, '
        'fk.update_referential_action_desc, fk.delete_referential_action_desc '
        'FROM ${_sys(database, "foreign_keys")} fk '
        'JOIN ${_sys(database, "foreign_key_columns")} fkc '
        '  ON fkc.constraint_object_id = fk.object_id '
        'JOIN ${_sys(database, "columns")} pc '
        '  ON pc.object_id = fkc.parent_object_id '
        '  AND pc.column_id = fkc.parent_column_id '
        'JOIN ${_sys(database, "objects")} ro '
        '  ON ro.object_id = fkc.referenced_object_id '
        'JOIN ${_sys(database, "schemas")} rs ON rs.schema_id = ro.schema_id '
        'JOIN ${_sys(database, "columns")} rc '
        '  ON rc.object_id = fkc.referenced_object_id '
        '  AND rc.column_id = fkc.referenced_column_id '
        'WHERE fk.parent_object_id = OBJECT_ID(@p0) '
        'ORDER BY fk.name, fkc.constraint_column_id',
        <Object?>['${_q(database)}.${_q(schemaName)}.${_q(tableName)}'],
      );
      table.relations
        ..clear()
        ..addAll(<SqlRelation>[
          for (final row in result.rows)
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

  static String _referentialAction(String? value) =>
      (value?.replaceAll('_', ' ') ?? 'NO ACTION').toUpperCase();

  Future<void> _loadTriggers(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT t.name, t.is_instead_of_trigger, te.type_desc, '
        'OBJECT_DEFINITION(t.object_id) '
        'FROM ${_sys(database, "triggers")} t '
        'JOIN ${_sys(database, "trigger_events")} te '
        '  ON te.object_id = t.object_id '
        'WHERE t.parent_id = OBJECT_ID(@p0) ORDER BY t.name, te.type_desc',
        <Object?>['${_q(database)}.${_q(schemaName)}.${_q(tableName)}'],
      );
      final byName = <String, SqlTrigger>{};
      for (final row in result.rows) {
        final name = row[0]?.toString() ?? '';
        final trigger = byName.putIfAbsent(
          name,
          () => SqlTrigger(
            name: name,
            timing: row[1] == 1 || row[1] == true ? 'INSTEAD OF' : 'AFTER',
            events: <String>[],
            statement: row[3]?.toString() ?? '',
          ),
        );
        final event = row[2]?.toString() ?? '';
        if (event.isNotEmpty && !trigger.events.contains(event)) {
          trigger.events.add(event);
        }
      }
      table.triggers
        ..clear()
        ..addAll(byName.values);
    } catch (_) {
      // Best-effort: triggers are optional metadata.
    }
  }

  Future<void> _loadFunctions(String database, String schemaName) async {
    final schema = getSchema(database, schemaName);
    if (schema == null) return;
    try {
      final result = await _query(
        'SELECT o.name, '
        "STUFF((SELECT ', ' + p.name + ' ' + t.name "
        'FROM ${_sys(database, "parameters")} p '
        'JOIN ${_sys(database, "types")} t '
        '  ON t.user_type_id = p.user_type_id '
        'WHERE p.object_id = o.object_id '
        "AND p.parameter_id > 0 FOR XML PATH('')), 1, 2, '') AS arguments, "
        'rt.name AS return_type, '
        'OBJECT_DEFINITION(o.object_id) AS definition '
        'FROM ${_sys(database, "objects")} o '
        'JOIN ${_sys(database, "schemas")} s ON s.schema_id = o.schema_id '
        'LEFT JOIN ${_sys(database, "parameters")} r '
        '  ON r.object_id = o.object_id AND r.parameter_id = 0 '
        'LEFT JOIN ${_sys(database, "types")} rt '
        '  ON rt.user_type_id = r.return_type_id '
        "WHERE s.name = @p0 AND o.type IN ('FN', 'IF', 'TF') "
        'ORDER BY o.name',
        <Object?>[schemaName],
      );
      schema.functions
        ..clear()
        ..addEntries(<MapEntry<String, SqlFunction>>[
          for (final row in result.rows)
            if ((row[0]?.toString() ?? '').isNotEmpty)
              MapEntry(
                row[0]!.toString(),
                SqlFunction(
                  name: row[0]!.toString(),
                  schemaName: schemaName,
                  arguments: '(${row[1]?.toString() ?? ''})',
                  returnType: row[2]?.toString() ?? '',
                  language: 'sql',
                  definition: row[3]?.toString() ?? '',
                ),
              ),
        ]);
    } catch (_) {
      // Best-effort: functions are optional metadata.
    }
  }

  /// SQL Server partitioning is configured with partition functions and
  /// schemes rather than per-table partition definitions. Show what exists.
  Future<void> _loadPartitions(
    String database,
    String schemaName,
    String tableName,
  ) async {
    final table = getTable(database, schemaName, tableName);
    if (table == null) return;
    try {
      final result = await _query(
        'SELECT p.partition_number, p.rows, pf.name, pf.type_desc '
        'FROM ${_sys(database, "partitions")} p '
        'JOIN ${_sys(database, "indexes")} i ON i.object_id = p.object_id '
        'AND i.index_id = p.index_id '
        'LEFT JOIN ${_sys(database, "partition_schemes")} ps '
        '  ON ps.data_space_id = i.data_space_id '
        'LEFT JOIN ${_sys(database, "partition_functions")} pf '
        '  ON pf.function_id = ps.function_id '
        'WHERE p.object_id = OBJECT_ID(@p0) AND p.index_id IN (0, 1) '
        'ORDER BY p.partition_number',
        <Object?>['${_q(database)}.${_q(schemaName)}.${_q(tableName)}'],
      );
      table.partitions
        ..clear()
        ..addAll(<SqlPartition>[
          for (final row in result.rows)
            SqlPartition(
              name: 'Partition ${row[0]?.toString() ?? ''}',
              strategy: row[3]?.toString() ?? 'RANGE',
              bounds: row[2]?.toString() ?? '',
              rowCount: (row[1] as num?)?.toInt(),
            ),
        ]);
    } catch (_) {
      // Partition metadata is best-effort.
    }
  }

  @override
  Future<void> refreshViewDefinition(
    String db,
    String schema,
    String name,
  ) async {
    await _loadViewDefinition(db.isEmpty ? _database : db, schema, name);
    notifyChanged();
  }

  Future<void> _loadViewDefinition(
    String database,
    String schemaName,
    String viewName,
  ) async {
    final view = getTable(database, schemaName, viewName);
    if (view == null) return;
    try {
      final result = await _query(
        'SELECT OBJECT_DEFINITION(OBJECT_ID(@p0)) AS definition',
        <Object?>['${_q(database)}.${_q(schemaName)}.${_q(viewName)}'],
      );
      final definition = result.rows.isEmpty
          ? ''
          : result.rows.first[0]?.toString() ?? '';
      if (definition.trim().isEmpty) {
        view.viewDefinitionError = 'The catalog returned an empty definition';
        return;
      }
      view.viewDefinition = viewSelectStatement(definition);
      view.viewDefinitionError = null;
    } catch (error) {
      view.viewDefinitionError = error.toString();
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
    final target = getTable(db, schema, table);
    if (target == null) return const SqlQueryResult();
    if (getDatabase(db)?.schemas.isEmpty ?? true) {
      await _loadDatabase(db, details: true);
    }

    final columns = options.columns.trim().isEmpty ? '*' : options.columns;
    final where = options.where.trim().isEmpty ? '' : ' WHERE ${options.where}';
    final orderBy = options.orderBy.trim();
    String paging = '';
    if (options.limit > 0) {
      paging = ' ORDER BY ${orderBy.isEmpty ? '(SELECT NULL)' : orderBy} '
          'OFFSET ${options.offset} ROWS '
          'FETCH NEXT ${options.limit} ROWS ONLY';
    } else if (options.offset > 0) {
      paging = ' ORDER BY ${orderBy.isEmpty ? '(SELECT NULL)' : orderBy} '
          'OFFSET ${options.offset} ROWS';
    }
    final ref = _tableRef(db, schema, table);

    try {
      final result = await _query('SELECT $columns FROM $ref$where$paging');
      final count = await _query('SELECT COUNT(*) AS total FROM $ref$where');
      final rows = result.rows
          .map(
            (row) => SqlRow.fromMap(
              _rowMap(row),
              primaryKey: target.primaryKey,
            ),
          )
          .toList();
      target.rows
        ..clear()
        ..addAll(rows);
      target.rowCount = (count.rows.first[0] as num?)?.toInt() ?? rows.length;
      target.loadError = null;
      target.isLoading = false;
      stopwatch.stop();
      target.lastQueryMs = stopwatch.elapsedMicroseconds / 1000.0;
      notifyChanged();
      return SqlQueryResult(
        rows: rows,
        totalCount: target.rowCount!,
        executionTimeMs: stopwatch.elapsedMicroseconds / 1000.0,
        columns: result.rows.isEmpty
            ? target.columns
            : <SqlColumn>[
                for (final name in result.rows.first.columnNames)
                  SqlColumn(name: name, type: 'TEXT'),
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
    final database = (db ?? profile.database).trim();
    if (database.isNotEmpty) await _query('USE ${_q(database)}');
    final rowCap = maxRows ?? 0;
    final pageOffset = offset ?? 0;
    final capped = maxRows != null && isReadOnlySqlStatement(sql);
    final statement = capped
        ? capSqlStatement(
            sql,
            rowCap,
            offset: pageOffset,
            dialect: SqlDialect.sqlServer,
          )
        : normalizeSqlStatement(sql);
    final stopwatch = Stopwatch()..start();
    try {
      final result = await _query(statement);
      stopwatch.stop();
      final fetched = result.rows
          .map((row) => SqlRow.fromMap(_rowMap(row)))
          .toList();
      return pagedQueryResult(
        fetched: fetched,
        columns: result.rows.isEmpty
            ? const <SqlColumn>[]
            : <SqlColumn>[
                for (final name in result.rows.first.columnNames)
                  SqlColumn(name: name, type: 'TEXT'),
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
    final identity = _identityColumns[_key(db, schema, table)] ??
        const <String>{};
    final data = <String, dynamic>{
      for (final entry in values.entries)
        if (!identity.contains(entry.key)) entry.key: entry.value,
    };
    if (data.isEmpty) throw StateError('No columns to insert');
    final keys = data.keys.toList();
    final placeholders = List.generate(keys.length, (i) => '@p$i').join(', ');
    final result = await _query(
      'INSERT INTO ${_tableRef(db, schema, table)} '
      '(${keys.map(_q).join(', ')}) OUTPUT INSERTED.* VALUES ($placeholders)',
      [for (final key in keys) data[key]],
    );
    final inserted = result.rows.isEmpty
        ? data
        : _rowMap(result.rows.first);
    await loadRows(db, schema, table, const SqlQueryOptions());
    return SqlRow.fromMap(inserted, primaryKey: target.primaryKey);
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
    final assignments = [
      for (var i = 0; i < keys.length; i++) '${_q(keys[i])} = @p$i',
    ].join(', ');
    await _query(
      'UPDATE ${_tableRef(db, schema, table)} SET $assignments '
      'WHERE ${_q(target.primaryKey)} = @p${keys.length}',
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
      'DELETE FROM ${_tableRef(db, schema, table)} '
      'WHERE ${_q(target.primaryKey)} = @p0',
      <Object?>[rowId],
    );
    await loadRows(db, schema, table, const SqlQueryOptions());
    return true;
  }

  @override
  Future<void> createDatabase(String name) async {
    await _query('CREATE DATABASE ${_q(name)}');
    databases.add(SqlDatabase(name));
    notifyChanged();
  }

  @override
  Future<void> dropDatabase(String name) async {
    await _query('DROP DATABASE ${_q(name)}');
    databases.removeWhere((db) => db.name == name);
    notifyChanged();
  }

  Future<void> _ensureSchema(String db, String schema) async {
    await _query(
      'IF SCHEMA_ID(${_literal(schema)}) IS NULL '
      "EXEC('CREATE SCHEMA ${_q(schema).replaceAll("'", "''")}')",
    );
    getDatabase(db)?.schemas.putIfAbsent(schema, () => SqlSchema(schema));
  }

  @override
  Future<void> createTable(String db, String schema, String name) async {
    await _ensureSchema(db, schema);
    await _query(
      'CREATE TABLE ${_tableRef(db, schema, name)} '
      '(${_q('id')} NVARCHAR(36) NOT NULL PRIMARY KEY)',
    );
    getSchema(db, schema)?.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      columns: const <SqlColumn>[
        SqlColumn(name: 'id', type: 'NVARCHAR(36)', nullable: false,
            isPrimaryKey: true),
      ],
    );
    notifyChanged();
  }

  @override
  Future<void> dropTable(String db, String schema, String name) async {
    await _query('DROP TABLE ${_tableRef(db, schema, name)}');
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
    await _query('USE ${_q(db)}');
    await _query(
      'EXEC sp_rename @p0, @p1',
      <Object?>[_schemaTableRef(schema, oldName), newName],
    );
    final table = getSchema(db, schema)?.tables.remove(oldName);
    if (table != null) getSchema(db, schema)?.tables[newName] = table;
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
    await _ensureSchema(db, schema);
    await _query('USE ${_q(db)}');
    await _query(
      'CREATE VIEW ${_schemaTableRef(schema, name)} AS $select',
    );
    getSchema(db, schema)?.tables[name] = SqlTable(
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
    await _query('USE ${_q(db)}');
    await _query(
      'CREATE OR ALTER VIEW ${_schemaTableRef(schema, name)} AS $select',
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
      'ON ${_tableRef(db, schema, table)} (${columns.map(_q).join(', ')})',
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
    await _query(
      'DROP INDEX ${_q(name)} ON ${_tableRef(db, schema, table)}',
    );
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
    throw StateError(
      'SQL Server partitioning is managed with partition functions and '
      'partition schemes. Use the Query tab to run the DDL.',
    );
  }

  @override
  Future<bool> renamePartition(
    String db,
    String schema,
    String table,
    String oldName,
    String newName,
  ) async {
    throw StateError(
      'SQL Server partition schemes cannot be renamed here. Use the Query tab '
      'to run the DDL.',
    );
  }

  @override
  Future<bool> dropPartition(
    String db,
    String schema,
    String table,
    String name,
  ) async {
    throw StateError(
      'SQL Server partition schemes cannot be dropped here. Use the Query tab '
      'to run the DDL.',
    );
  }

  Map<String, dynamic> _rowMap(ms.MssqlRow row) => <String, dynamic>{
        for (var i = 0; i < row.length; i++)
          row.columnNames[i]: _normalizeValue(row.valueAt(i)),
      };

  dynamic _normalizeValue(dynamic value) {
    if (value is DateTime) return value.toUtc().toIso8601String();
    if (value is Uint8List) return base64.encode(value);
    if (value is List) {
      return value.map(_normalizeValue).toList();
    }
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
    final ref = _tableRef(db, schema, table);
    final pk = target.primaryKey;
    final identity = _identityColumns[_key(db, schema, table)] ??
        const <String>{};
    var written = 0;
    var skipped = 0;
    await _query('BEGIN TRANSACTION');
    try {
      if (mode == SqlImportMode.replace) {
        await _query('DELETE FROM $ref');
      }
      for (var i = 0; i < rows.length; i++) {
        try {
          final data = <String, dynamic>{
            for (final entry in rows[i].entries)
              if (!identity.contains(entry.key)) entry.key: entry.value,
          };
          if (data.isEmpty) {
            skipped++;
            continue;
          }
          final keys = data.keys.toList();
          final keyValue = data[pk];
          if (keyValue != null && !identity.contains(pk)) {
            final existing = await _query(
              'SELECT 1 AS found FROM $ref WHERE ${_q(pk)} = @p0',
              <Object?>[keyValue],
            );
            if (existing.rows.isNotEmpty) {
              if (conflict == SqlImportConflict.keepFirst) {
                skipped++;
                continue;
              }
              final updatable = keys.where((key) => key != pk).toList();
              if (updatable.isEmpty) {
                skipped++;
                continue;
              }
              final assignments = [
                for (var p = 0; p < updatable.length; p++)
                  '${_q(updatable[p])} = @p$p',
              ].join(', ');
              final result = await _query(
                'UPDATE $ref SET $assignments WHERE ${_q(pk)} = @p'
                '${updatable.length}',
                [
                  for (final key in updatable) data[key],
                  keyValue,
                ],
              );
              if (result.rowsAffected > 0) {
                written++;
              } else {
                skipped++;
              }
              continue;
            }
          }
          final placeholders = List.generate(keys.length, (i) => '@p$i');
          final result = await _query(
            'INSERT INTO $ref (${keys.map(_q).join(', ')}) '
            'VALUES (${placeholders.join(', ')})',
            [for (final key in keys) data[key]],
          );
          if (result.rowsAffected > 0 || result.rows.isNotEmpty) {
            written++;
          } else {
            skipped++;
          }
        } finally {
          onProgress?.call(i + 1, rows.length);
        }
      }
      await _query('COMMIT TRANSACTION');
    } catch (error) {
      try {
        await _query('ROLLBACK TRANSACTION');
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
