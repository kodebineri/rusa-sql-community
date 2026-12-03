/// Models for the SQL side of Rusa.
///
/// Rusa is a SQL client: a connection targets a server, which exposes
/// databases (PostgreSQL/SQL Server) or schemas (MySQL/MariaDB), which in turn
/// contain schemas (PostgreSQL/SQL Server) and tables. Rows are plain maps keyed by column name;
/// the primary key is tracked separately so edits can be replayed safely.
library;

/// Supported database servers.
enum SqlDialect {
  postgres('PostgreSQL', 'postgresql', 5432),
  mysql('MySQL / MariaDB', 'mysql', 3306),
  sqlServer('SQL Server', 'sqlserver', 1433);

  const SqlDialect(this.label, this.scheme, this.defaultPort);

  final String label;
  final String scheme;
  final int defaultPort;

  /// Accepts the common URI schemes used for Microsoft SQL Server.
  static SqlDialect fromScheme(String scheme) {
    final normalized = scheme.toLowerCase();
    if (normalized == 'mysql' || normalized == 'mariadb') {
      return SqlDialect.mysql;
    }
    if (const <String>{'sqlserver', 'mssql', 'sqlsrv'}.contains(normalized)) {
      return SqlDialect.sqlServer;
    }
    return SqlDialect.postgres;
  }

  /// Database selected when a URI omits the path.
  String get defaultDatabase => switch (this) {
        SqlDialect.postgres => 'postgres',
        SqlDialect.sqlServer => 'master',
        SqlDialect.mysql => '',
      };

  /// Name suggested for a profile parsed from a bare URI.
  String get defaultProfileName => switch (this) {
        SqlDialect.postgres => 'PostgreSQL Server',
        SqlDialect.mysql => 'MySQL / MariaDB Server',
        SqlDialect.sqlServer => 'SQL Server',
      };
}

/// A SQL column as reported by the server catalogue.
class SqlColumn {
  const SqlColumn({
    required this.name,
    required this.type,
    this.nullable = true,
    this.isPrimaryKey = false,
    this.defaultValue,
    this.comment,
  });

  final String name;
  final String type;
  final bool nullable;
  final bool isPrimaryKey;
  final String? defaultValue;
  final String? comment;

  /// True when the catalogue reports a `DEFAULT` (or sequence/identity) for
  /// this column, so an INSERT can leave it to the server.
  bool get hasDefault {
    final value = defaultValue?.trim();
    return value != null && value.isNotEmpty;
  }

  SqlColumn copyWith({
    String? name,
    String? type,
    bool? nullable,
    bool? isPrimaryKey,
    String? defaultValue,
    String? comment,
    bool clearDefaultValue = false,
    bool clearComment = false,
  }) {
    return SqlColumn(
      name: name ?? this.name,
      type: type ?? this.type,
      nullable: nullable ?? this.nullable,
      isPrimaryKey: isPrimaryKey ?? this.isPrimaryKey,
      defaultValue:
          clearDefaultValue ? null : (defaultValue ?? this.defaultValue),
      comment: clearComment ? null : (comment ?? this.comment),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'type': type,
        'nullable': nullable,
        'isPrimaryKey': isPrimaryKey,
        'defaultValue': defaultValue,
        'comment': comment,
      };

  factory SqlColumn.fromJson(Map<String, dynamic> json) => SqlColumn(
        name: json['name'] as String? ?? '',
        type: json['type'] as String? ?? 'TEXT',
        nullable: json['nullable'] as bool? ?? true,
        isPrimaryKey: json['isPrimaryKey'] as bool? ?? false,
        defaultValue: json['defaultValue'] as String?,
        comment: json['comment'] as String?,
      );
}

/// The kind of structure edit the user is confirming before it is applied.
enum SqlColumnChangeKind { add, edit, delete }

/// A pending column change. [original] is the catalogue entry before an edit
/// or delete; [column] is the desired entry (or the entry being removed).
class SqlColumnChange {
  const SqlColumnChange._({
    required this.kind,
    required this.column,
    this.original,
  });

  factory SqlColumnChange.add(SqlColumn column) =>
      SqlColumnChange._(kind: SqlColumnChangeKind.add, column: column);

  factory SqlColumnChange.edit(SqlColumn original, SqlColumn column) =>
      SqlColumnChange._(
        kind: SqlColumnChangeKind.edit,
        original: original,
        column: column,
      );

  factory SqlColumnChange.delete(SqlColumn column) =>
      SqlColumnChange._(kind: SqlColumnChangeKind.delete, column: column);

  final SqlColumnChangeKind kind;
  final SqlColumn? original;
  final SqlColumn column;

  String? get originalName => original?.name;
}

/// One row of a table. [id] is the string form of its primary key.
class SqlRow {
  SqlRow(this.id, Map<String, dynamic> data)
      : data = Map<String, dynamic>.from(data);

  final String id;
  final Map<String, dynamic> data;

  factory SqlRow.fromMap(Map<String, dynamic> map, {String primaryKey = 'id'}) {
    final raw = map[primaryKey] ?? map['_id'];
    return SqlRow(raw?.toString() ?? '', map);
  }

  dynamic operator [](String key) => data[key];

  Map<String, dynamic> toMap() => Map<String, dynamic>.from(data);
}

/// How an import treats the rows already in the table.
enum SqlImportMode {
  /// Keep existing rows and add the imported ones.
  append,

  /// Delete every existing row first, then write the imported ones.
  replace,
}

/// Which side wins when an imported row uses a primary key that already
/// exists.
enum SqlImportConflict {
  /// Keep the row already in the table; discard the imported duplicate.
  keepFirst,

  /// Overwrite the existing row with the imported one (last write wins).
  keepLast,
}

/// Outcome of [SqlEngine.importRows].
class SqlImportResult {
  const SqlImportResult({
    this.written = 0,
    this.skipped = 0,
    this.cleared = false,
  });

  /// Rows inserted or updated.
  final int written;

  /// Duplicate rows discarded because [SqlImportConflict.keepFirst] was used.
  final int skipped;

  /// True when [SqlImportMode.replace] removed the existing rows first.
  final bool cleared;

  String get summary {
    final parts = <String>[
      if (cleared) 'replaced the existing rows',
      'wrote $written ${written == 1 ? 'row' : 'rows'}',
      if (skipped > 0) 'skipped $skipped duplicate${skipped == 1 ? '' : 's'}',
    ];
    return parts.join(', ');
  }
}

/// An index or key on a SQL table.
class SqlIndex {
  const SqlIndex({
    required this.name,
    required this.columns,
    this.unique = false,
    this.primary = false,
    this.sizeKb = 0,
  });

  final String name;
  final List<String> columns;
  final bool unique;
  final bool primary;
  final int sizeKb;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'columns': columns,
        'unique': unique,
        'primary': primary,
        'sizeKb': sizeKb,
      };

  factory SqlIndex.fromJson(Map<String, dynamic> json) => SqlIndex(
        name: json['name'] as String? ?? '',
        columns: (json['columns'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
        unique: json['unique'] as bool? ?? false,
        primary: json['primary'] as bool? ?? false,
        sizeKb: json['sizeKb'] as int? ?? 0,
      );
}

/// A foreign-key relation pointing at another table.
///
/// [name] is the constraint name; [column] is the local column, and the
/// `foreign*` fields name the referenced side. [onUpdate] / [onDelete] hold the
/// referential actions exactly as the server reports them (`NO ACTION`,
/// `CASCADE`, `SET NULL`, `RESTRICT`, `SET DEFAULT`).
class SqlRelation {
  const SqlRelation({
    required this.name,
    required this.column,
    required this.foreignSchema,
    required this.foreignTable,
    required this.foreignColumn,
    this.onUpdate = 'NO ACTION',
    this.onDelete = 'NO ACTION',
  });

  final String name;
  final String column;
  final String foreignSchema;
  final String foreignTable;
  final String foreignColumn;
  final String onUpdate;
  final String onDelete;

  String get foreignReference => '$foreignSchema.$foreignTable';
}

/// A trigger defined on a table.
class SqlTrigger {
  const SqlTrigger({
    required this.name,
    this.timing = 'AFTER',
    this.events = const <String>[],
    this.statement = '',
  });

  final String name;

  /// `BEFORE`, `AFTER` or `INSTEAD OF`.
  final String timing;

  /// `INSERT` / `UPDATE` / `DELETE` / `TRUNCATE`.
  final List<String> events;

  /// The executed function call or body, as reported by the server.
  final String statement;

  String get eventLabel => events.isEmpty ? '—' : events.join(' OR ');
}

/// A stored function (or procedure) in a schema.
class SqlFunction {
  const SqlFunction({
    required this.name,
    required this.schemaName,
    this.arguments = '',
    this.returnType = '',
    this.language = 'sql',
    this.definition = '',
  });

  final String name;
  final String schemaName;

  /// The identity arguments, e.g. `(p_id text)`.
  final String arguments;
  final String returnType;
  final String language;

  /// `CREATE FUNCTION …` text; may be synthesized when the server will not
  /// return the original body.
  final String definition;

  String get qualifiedName => '$schemaName.$name';
  String get signature => '$name$arguments';
}

/// One partition of a partitioned SQL table.
///
/// [bounds] is the dialect's partition clause fragment: PostgreSQL's
/// `FOR VALUES FROM (...) TO (...)` or MySQL's `VALUES LESS THAN (...)` /
/// `IN (...)`. [strategy] is the partitioning method (RANGE/LIST/HASH/KEY).
class SqlPartition {
  const SqlPartition({
    required this.name,
    this.strategy = 'RANGE',
    this.bounds = '',
    this.rowCount,
    this.sizeKb,
  });

  final String name;
  final String strategy;
  final String bounds;
  final int? rowCount;
  final int? sizeKb;

  SqlPartition copyWith({
    String? name,
    String? strategy,
    String? bounds,
    int? rowCount,
    int? sizeKb,
  }) {
    return SqlPartition(
      name: name ?? this.name,
      strategy: strategy ?? this.strategy,
      bounds: bounds ?? this.bounds,
      rowCount: rowCount ?? this.rowCount,
      sizeKb: sizeKb ?? this.sizeKb,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'name': name,
        'strategy': strategy,
        'bounds': bounds,
        'rowCount': rowCount,
        'sizeKb': sizeKb,
      };

  factory SqlPartition.fromJson(Map<String, dynamic> json) => SqlPartition(
        name: json['name'] as String? ?? '',
        strategy: json['strategy'] as String? ?? 'RANGE',
        bounds: json['bounds'] as String? ?? '',
        rowCount: json['rowCount'] as int?,
        sizeKb: json['sizeKb'] as int?,
      );
}

/// A SQL table or view inside a schema.
class SqlTable {
  SqlTable({
    required this.name,
    required this.schemaName,
    List<SqlRow>? rows,
    List<SqlColumn>? columns,
    List<SqlIndex>? indexes,
    List<SqlPartition>? partitions,
    List<SqlRelation>? relations,
    List<SqlTrigger>? triggers,
    this.isView = false,
    this.viewDefinition,
    this.primaryKey = 'id',
    this.rowCount,
    this.isLoading = false,
    this.loadError,
    this.metadataLoaded = true,
  })   // Copy every list so callers can pass `const` literals and the engine
  // can still append (e.g. `_syncColumns` after an insert/import).
  : rows = List<SqlRow>.of(rows ?? const <SqlRow>[]),
        columns = List<SqlColumn>.of(columns ?? const <SqlColumn>[]),
        indexes = List<SqlIndex>.of(indexes ?? const <SqlIndex>[]),
        partitions =
            List<SqlPartition>.of(partitions ?? const <SqlPartition>[]),
        relations = List<SqlRelation>.of(relations ?? const <SqlRelation>[]),
        triggers = List<SqlTrigger>.of(triggers ?? const <SqlTrigger>[]);

  final String name;
  final String schemaName;
  final List<SqlRow> rows;
  final List<SqlColumn> columns;
  final List<SqlIndex> indexes;
  final List<SqlPartition> partitions;
  final List<SqlRelation> relations;
  final List<SqlTrigger> triggers;
  final bool isView;
  String? viewDefinition;
  String? viewDefinitionError;
  String primaryKey;
  int? rowCount;
  bool isLoading;
  String? loadError;

  /// True once the server catalogue has reported this table's columns, keys,
  /// indexes and other metadata.
  ///
  /// A live table exists in the mirror as soon as its *name* is known, with
  /// `isLoading: true` and empty lists. Without this flag the Structure,
  /// Indexes, Relations, Triggers, Partitions and DDL tabs cannot tell "the
  /// server has not answered yet" from "this table genuinely has none", and
  /// would flash a misleading empty state. Always true for the sample engine
  /// and for tables created locally.
  bool metadataLoaded;

  /// How long the last row load took, in milliseconds.
  ///
  /// Live services measure the server round-trip; the row views report it as
  /// the query time instead of re-timing the synchronous mirror read.
  double lastQueryMs = 0;

  String get qualifiedName => '$schemaName.$name';

  /// True when this table has a usable primary-key column.
  bool get hasPrimaryKey => primaryKey.trim().isNotEmpty;

  /// True only when rows can be inserted/updated/deleted safely.
  ///
  /// A table without a discovered single-column row identity — a primary key
  /// or a single-column unique index — has no stable way to target one row in
  /// this client, so its rows cannot be edited or deleted.
  ///
  /// Inserting does *not* need that identity: a new row is written, never
  /// targeted. Use [canInsert] for that, and check [isView] to keep views
  /// read-only.
  bool get canEdit => !isView && hasPrimaryKey;

  /// True when a new row can be inserted.
  ///
  /// Unlike [canEdit], this does not require a primary key. A table with no
  /// single-column row identity can still accept an INSERT; it just cannot
  /// have individual rows edited or deleted afterwards.
  bool get canInsert => !isView;

  SqlColumn? column(String name) {
    for (final column in columns) {
      if (column.name.toLowerCase() == name.toLowerCase()) return column;
    }
    return null;
  }
}

/// A schema (a namespace of tables, views and functions) inside a database.
class SqlSchema {
  SqlSchema(
    this.name, [
    Map<String, SqlTable>? tables,
    Map<String, SqlFunction>? functions,
  ])  : tables = tables ?? <String, SqlTable>{},
        functions = functions ?? <String, SqlFunction>{};

  final String name;
  final Map<String, SqlTable> tables;
  final Map<String, SqlFunction> functions;

  List<SqlTable> get tableList => tables.values.toList();
  List<SqlFunction> get functionList => functions.values.toList();
}

/// A database visible on a server.
class SqlDatabase {
  SqlDatabase(this.name, [Map<String, SqlSchema>? schemas])
      : schemas = schemas ?? <String, SqlSchema>{};

  final String name;
  final Map<String, SqlSchema> schemas;

  List<SqlSchema> get schemaList => schemas.values.toList();

  List<SqlTable> get allTables => [
        for (final schema in schemas.values) ...schema.tableList,
      ];

  List<SqlFunction> get allFunctions => [
        for (final schema in schemas.values) ...schema.functionList,
      ];

  SqlSchema? schema(String name) => schemas[name];

  SqlFunction? function(String schemaName, String functionName) =>
      schemas[schemaName]?.functions[functionName];

  SqlTable? table(String schemaName, String tableName) =>
      schemas[schemaName]?.tables[tableName];
}

/// SSH jump-host settings for a database connection.
///
/// The tunnel is optional: a `null` [SqlConnectionProfile.ssh] means the
/// driver connects to [SqlConnectionProfile.host] directly.
class SshTunnelConfig {
  const SshTunnelConfig({
    this.host = '',
    this.port = 22,
    this.username = '',
    this.password = '',
    this.usePrivateKey = false,
    this.privateKeyPath = '',
    this.passphrase = '',
  });

  final String host;
  final int port;
  final String username;

  /// Password authentication (ignored when [usePrivateKey] is true).
  final String password;

  /// True to authenticate with a private-key file instead of a password.
  final bool usePrivateKey;

  /// Path to an OpenSSH/PKCS#1/SEC1 private key on this device.
  final String privateKeyPath;

  /// Passphrase for an encrypted private key.
  final String passphrase;

  /// Whether the fields needed to open the tunnel are present.
  bool get isConfigured =>
      host.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      (usePrivateKey ? privateKeyPath.trim().isNotEmpty : password.isNotEmpty);

  /// Human-readable reason the settings are incomplete, or `null`.
  String? get validationError {
    if (host.trim().isEmpty) return 'Enter the SSH host.';
    if (port < 1 || port > 65535) return 'SSH port must be 1–65535.';
    if (username.trim().isEmpty) return 'Enter the SSH username.';
    if (usePrivateKey) {
      if (privateKeyPath.trim().isEmpty) {
        return 'Choose a private key file for SSH authentication.';
      }
    } else if (password.isEmpty) {
      return 'Enter the SSH password (or switch to a private key).';
    }
    return null;
  }

  SshTunnelConfig copyWith({
    String? host,
    int? port,
    String? username,
    String? password,
    bool? usePrivateKey,
    String? privateKeyPath,
    String? passphrase,
  }) =>
      SshTunnelConfig(
        host: host ?? this.host,
        port: port ?? this.port,
        username: username ?? this.username,
        password: password ?? this.password,
        usePrivateKey: usePrivateKey ?? this.usePrivateKey,
        privateKeyPath: privateKeyPath ?? this.privateKeyPath,
        passphrase: passphrase ?? this.passphrase,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'host': host,
        'port': port,
        'username': username,
        'password': password,
        'usePrivateKey': usePrivateKey,
        'privateKeyPath': privateKeyPath,
        'passphrase': passphrase,
      };

  factory SshTunnelConfig.fromJson(Map<String, dynamic> json) =>
      SshTunnelConfig(
        host: json['host'] as String? ?? '',
        port: json['port'] as int? ?? 22,
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
        usePrivateKey: json['usePrivateKey'] as bool? ?? false,
        privateKeyPath: json['privateKeyPath'] as String? ?? '',
        passphrase: json['passphrase'] as String? ?? '',
      );
}

/// A saved connection. [uri] is kept as the canonical editable string; the
/// structured fields make it possible to show a proper advanced form and to
/// pass explicit parameters to the drivers.
class SqlConnectionProfile {
  SqlConnectionProfile({
    required this.id,
    required this.name,
    required this.dialect,
    required this.host,
    required this.port,
    required this.database,
    this.username = '',
    this.password = '',
    this.sslMode = 'require',
    String? uri,
    this.favorite = false,
    this.lastConnected,
    this.readOnly = false,
    this.legacy = false,
    this.ssh,
  }) : uri = uri ??
            composeUri(
              dialect: dialect,
              host: host,
              port: port,
              database: database,
              username: username,
              password: password,
              sslMode: sslMode,
            );

  final String id;
  final String name;
  final SqlDialect dialect;
  final String host;
  final int port;
  final String database;
  final String username;
  final String password;
  final String sslMode;
  final String uri;
  final bool favorite;
  final String? lastConnected;
  final bool readOnly;

  /// True for a profile written by a MongoDB-only build. Kept so upgrading
  /// users do not silently lose the entry; the UI offers to delete it.
  final bool legacy;

  /// Optional SSH jump host. `null` connects straight to [host]:[port].
  final SshTunnelConfig? ssh;

  static String composeUri({
    required SqlDialect dialect,
    required String host,
    required int port,
    required String database,
    required String username,
    required String password,
    required String sslMode,
  }) {
    final credentials = username.isEmpty
        ? ''
        : '${Uri.encodeComponent(username)}'
            '${password.isEmpty ? '' : ':${Uri.encodeComponent(password)}'}@';
    final dbPath = database.isEmpty ? '' : '/${Uri.encodeComponent(database)}';
    // Always encode the mode so `disable` survives a URI round-trip. The safe
    // default lives in [parse], not in omission of the query parameter.
    final ssl = '?sslmode=${Uri.encodeComponent(sslMode)}';
    return '${dialect.scheme}://$credentials$host:$port$dbPath$ssl';
  }

  /// Best-effort parse of a standard PostgreSQL/MySQL/SQL Server URL. Unknown
  /// options are ignored so the advanced form stays usable.
  static SqlConnectionProfile parse(
    String raw, {
    String? id,
    String? name,
    bool favorite = false,
    String? lastConnected,
    bool readOnly = false,
  }) {
    final text = raw.trim();
    final schemeEnd = text.indexOf('://');
    final dialect = schemeEnd < 0
        ? SqlDialect.postgres
        : SqlDialect.fromScheme(text.substring(0, schemeEnd));
    var rest = schemeEnd < 0 ? text : text.substring(schemeEnd + 3);

    String username = '';
    String password = '';
    final at = rest.lastIndexOf('@');
    if (at >= 0) {
      final credentials = rest.substring(0, at);
      rest = rest.substring(at + 1);
      final colon = credentials.indexOf(':');
      if (colon < 0) {
        username = Uri.decodeComponent(credentials);
      } else {
        username = Uri.decodeComponent(credentials.substring(0, colon));
        password = Uri.decodeComponent(credentials.substring(colon + 1));
      }
    }

    var sslMode = 'require';
    final question = rest.indexOf('?');
    if (question >= 0) {
      final query = Uri.splitQueryString(rest.substring(question + 1));
      sslMode = query['sslmode'] ?? query['ssl-mode'] ?? sslMode;
      rest = rest.substring(0, question);
    }

    var host = 'localhost';
    var port = dialect.defaultPort;
    var database = dialect.defaultDatabase;

    final slash = rest.indexOf('/');
    if (slash >= 0) {
      if (slash + 1 < rest.length) {
        database = Uri.decodeComponent(rest.substring(slash + 1));
      }
      rest = rest.substring(0, slash);
    }
    final hostPort = rest.split(',').first;
    final colon = hostPort.lastIndexOf(':');
    if (colon >= 0) {
      host = hostPort.substring(0, colon);
      port = int.tryParse(hostPort.substring(colon + 1)) ?? dialect.defaultPort;
    } else if (hostPort.isNotEmpty) {
      host = hostPort;
    }

    return SqlConnectionProfile(
      id: id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: name ?? dialect.defaultProfileName,
      dialect: dialect,
      host: host,
      port: port,
      database: database,
      username: username,
      password: password,
      sslMode: sslMode,
      uri: text,
      favorite: favorite,
      lastConnected: lastConnected,
      readOnly: readOnly,
    );
  }

  SqlConnectionProfile copyWith({
    String? id,
    String? name,
    SqlDialect? dialect,
    String? host,
    int? port,
    String? database,
    String? username,
    String? password,
    String? sslMode,
    String? uri,
    bool? favorite,
    String? lastConnected,
    bool? readOnly,
    bool? legacy,
    SshTunnelConfig? ssh,
    bool clearSsh = false,
  }) =>
      SqlConnectionProfile(
        id: id ?? this.id,
        name: name ?? this.name,
        dialect: dialect ?? this.dialect,
        host: host ?? this.host,
        port: port ?? this.port,
        database: database ?? this.database,
        username: username ?? this.username,
        password: password ?? this.password,
        sslMode: sslMode ?? this.sslMode,
        uri: uri ?? this.uri,
        favorite: favorite ?? this.favorite,
        lastConnected: lastConnected ?? this.lastConnected,
        readOnly: readOnly ?? this.readOnly,
        legacy: legacy ?? this.legacy,
        ssh: clearSsh ? null : (ssh ?? this.ssh),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'dialect': dialect.name,
        'host': host,
        'port': port,
        'database': database,
        'username': username,
        'password': password,
        'sslMode': sslMode,
        'uri': uri,
        'favorite': favorite,
        'lastConnected': lastConnected,
        'readOnly': readOnly,
        'legacy': legacy,
        if (ssh != null) 'ssh': ssh!.toJson(),
      };

  factory SqlConnectionProfile.fromJson(Map<String, dynamic> json) {
    final uri = json['uri'] as String? ?? '';
    final dialectName = json['dialect'] as String?;
    if (dialectName == null || dialectName.isEmpty) {
      // MongoDB-only build: keep the entry visible but mark it unsupported.
      final legacyUri = uri.isEmpty ? 'postgresql://localhost:5432' : uri;
      final parsed = SqlConnectionProfile.parse(
        legacyUri,
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? 'Legacy profile',
        favorite: json['favorite'] as bool? ?? false,
        lastConnected: json['lastConnected'] as String?,
        readOnly: json['readOnly'] as bool? ?? false,
      );
      return parsed.copyWith(
        host: uri.contains('mongodb://') ? 'localhost' : parsed.host,
        port: uri.contains('mongodb://') ? 5432 : parsed.port,
        legacy: true,
      );
    }
    final dialect = SqlDialect.values.firstWhere(
      (d) => d.name == dialectName,
      orElse: () => SqlDialect.postgres,
    );
    return SqlConnectionProfile(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'SQL Server',
      dialect: dialect,
      host: json['host'] as String? ?? 'localhost',
      port: json['port'] as int? ?? dialect.defaultPort,
      database: json['database'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      sslMode: json['sslMode'] as String? ?? 'require',
      uri: uri,
      favorite: json['favorite'] as bool? ?? false,
      lastConnected: json['lastConnected'] as String?,
      readOnly: json['readOnly'] as bool? ?? false,
      legacy: json['legacy'] as bool? ?? false,
      ssh: json['ssh'] is Map<String, dynamic>
          ? SshTunnelConfig.fromJson(json['ssh'] as Map<String, dynamic>)
          : null,
    );
  }
}

/// User-editable query for a table. These strings are SQL fragments.
class SqlQueryOptions {
  const SqlQueryOptions({
    this.where = '',
    this.columns = '*',
    this.orderBy = '',
    this.offset = 0,
    this.limit = 20,
  });

  final String where;
  final String columns;
  final String orderBy;
  final int offset;
  final int limit;

  bool get isEmpty =>
      where.trim().isEmpty && orderBy.trim().isEmpty && columns.trim().isEmpty;

  SqlQueryOptions copyWith({
    String? where,
    String? columns,
    String? orderBy,
    int? offset,
    int? limit,
  }) =>
      SqlQueryOptions(
        where: where ?? this.where,
        columns: columns ?? this.columns,
        orderBy: orderBy ?? this.orderBy,
        offset: offset ?? this.offset,
        limit: limit ?? this.limit,
      );
}

/// Result of a query or a raw SQL statement.
class SqlQueryResult {
  const SqlQueryResult({
    this.rows = const <SqlRow>[],
    this.totalCount = 0,
    this.executionTimeMs = 0,
    this.columns = const <SqlColumn>[],
    this.message,
    this.hasMore = false,
    this.totalIsExact = true,
  });

  final List<SqlRow> rows;

  /// Rows in the logical result set. Exact for the sample engine; for a live
  /// paged query this is the number of rows seen so far plus one when
  /// [hasMore] is true.
  final int totalCount;
  final double executionTimeMs;
  final List<SqlColumn> columns;
  final String? message;

  /// True when the result was truncated (a further page exists on the source).
  final bool hasMore;

  /// False for a live paged query, where [totalCount] is only a lower bound.
  final bool totalIsExact;
}

/// Per-column statistics for the Schema tab.
class SchemaFieldTypeStat {
  const SchemaFieldTypeStat({
    required this.type,
    required this.count,
    required this.percentage,
  });

  final String type;
  final int count;
  final int percentage;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'type': type,
        'count': count,
        'percentage': percentage,
      };
}

class SchemaFieldStat {
  const SchemaFieldStat({
    required this.name,
    required this.path,
    required this.types,
    required this.totalValues,
    required this.missingCount,
    required this.missingPercentage,
    required this.distinctCount,
    required this.sampleValues,
    this.min,
    this.max,
  });

  final String name;
  final String path;
  final List<SchemaFieldTypeStat> types;
  final int totalValues;
  final int missingCount;
  final int missingPercentage;
  final int distinctCount;
  final List<dynamic> sampleValues;
  final dynamic min;
  final dynamic max;
}
