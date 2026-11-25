# SQL migration API contract (work in progress)

All new code uses `lib/models/sql_models.dart` and `lib/services/sql_engine.dart`.

## Engine

- Global: `SqlEngine databaseEngine` from `lib/services/sql_engine.dart`.
- `SqlEngineBase` in `lib/services/database_engine.dart` holds the synchronous
  mirror: `List<SqlDatabase> databases`, `getDatabase`, `getSchema`, `getTable`,
  `findRows`, `analyzeSchema`.
- Async methods all return Futures and call `notifyChanged()` when the mirror
  changes: `loadRows`, `executeSql(sql, {db, schema, maxRows, offset})`,
  `insertRow`, `updateRow`, `deleteRow`, DDL,
  `applyColumnChange(db, schema, table, SqlColumnChange)`,
  `createPartition(db, schema, table, name, strategy:, bounds:)`,
  `renamePartition(db, schema, table, oldName, newName)`,
  `dropPartition(db, schema, table, name)`, `reload`, `dispose`.
  `maxRows`/`offset` give the Query tab bounded, paginated SELECT results.
- `onDataChanged` / `onError` / `lastError` exist for the shell.
- Live services: `PostgresService.connect(profile)`, `PostgresService.test(profile)`,
  `MysqlService.connect(profile)`, `MysqlService.test(profile)`,
  `SqlServerService.connect(profile)`, `SqlServerService.test(profile)`.
- `SqlConnectionProfile` owns dialect/host/port/database/user/password/sslMode/uri.
  `SqlConnectionProfile.parse(uri)` and `.copyWith(...)` are available. `SqlDialect.sqlServer`
  accepts `sqlserver://`, `mssql://` and `sqlsrv://` (port 1433, database `master`).

## Hierarchy

- `SqlDatabase.schemas` → `SqlSchema.tables` → `SqlTable.rows`.
- MySQL exposes one schema per database, named after the database.
- PostgreSQL exposes all server databases; a service opens a connection per
  database on demand.
- SQL Server exposes all server databases with schemas such as `dbo`; the service uses
  `[db].[schema].[table]` names on one connection. Partition management is not exposed.
- Every table has a mutable `primaryKey` (default `id`), `List<SqlColumn>`, `List<SqlIndex>`
  and `List<SqlPartition>` (views have no partitions).

## Widget callbacks (target shapes)

```
CompassSidebar({
  required List<SqlDatabase> databases,
  required String? selectedDb,
  required String? selectedSchema,
  required String? selectedTable,
  required void Function(String db, String schema, String table) onOpenTable,
  required VoidCallback onRefresh,
  ValueChanged<String>? onCreateDatabase,
  void Function(String db, String schema)? onCreateTable,
  ValueChanged<String>? onRenameDatabase,
  void Function(String db, String schema, String oldName, String newName)? onRenameTable,
  ValueChanged<String>? onDropDatabase,
  void Function(String db, String schema, String table)? onDropTable,
})

CompassQueryBar({
  required SqlQueryOptions options,
  required ValueChanged<SqlQueryOptions> onChangeOptions,
  required VoidCallback onExecute,
  required VoidCallback onReset,
  required bool isOptionsExpanded,
  required ValueChanged<bool> onToggleOptions,
  VoidCallback? onOpenOverflow,
  bool isTouch = false,
})
```

Document views keep their existing class names but take `SqlTable` + `List<SqlRow>`:

```
DocumentTreeView(table: ..., rows: ..., onEditRow: ..., onDeleteRow: ..., onCloneRow: ...)
DocumentJsonView(table: ..., rows: ..., onUpdateRow: ...)
DocumentTableView(table: ..., rows: ..., onEditRow: ..., onDeleteRow: ...)
IndexesView(table: ..., onCreateIndex: ..., onDropIndex: ...)
PartitionsView(table: ..., onCreatePartition: ..., onRenamePartition: ..., onDropPartition: ...)
StructureView(table: ..., onAddColumn: ..., onEditColumn: ..., onDeleteColumn: ...)
```

`AggregationsView` becomes a raw SQL query view:
```
SqlQueryView(db, schema, table, initialSql, onResult)
```

All user-visible text uses SQL terms: database, schema, table, row, column,
index, partition, view. No "MongoDB", "ObjectId", "mongosh", "collection", or "document".
