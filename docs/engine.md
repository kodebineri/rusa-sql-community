# Engine & Data Layer — `lib/services/*`, `lib/models/*`

Companion to root `AGENTS.md`. Covers the local SQL engine, seed tables, query semantics,
the models, and the live PostgreSQL/MySQL/SQL Server services. The target widget-facing API is in
`docs/sql-api-contract.md`.

## The global (`lib/services/sql_engine.dart`)

```dart
SqlEngine databaseEngine = SampleSqlEngine.instance;
```

A **mutable top-level global** — the only way widgets access data. Defaults to the seeded
in-memory SQL engine; swapped to a `PostgresService`, `MysqlService` or `SqlServerService` on
connect and back on disconnect (always inside `setState`). Every view/modal imports this file. Synchronous
reads (`findRows`, `analyzeSchema`) must stay safe inside `build()`; all loading and mutation
is async and reports through `onDataChanged` / `onError`.

## The engine contract (`lib/services/database_engine.dart`)

- `abstract class SqlEngine` — the contract every data source implements.
- `abstract class SqlEngineBase implements SqlEngine` — shared mirror implementation used by
  `SampleSqlEngine`, `PostgresService`, `MysqlService` and `SqlServerService`.
- Public mirror: `List<SqlDatabase> databases`, `getDatabases()`, `getDatabase(name)`,
  `getSchema(db, schema)`, `getTable(db, schema, table)`, `loadDatabase(name)` (loads a
  database's schema/table catalogue on demand; a no-op for the sample engine).
- Synchronous reads: `findRows(db, schema, table, SqlQueryOptions)` and
  `analyzeSchema(db, schema, table)`.
- Async work: `loadRows`, `executeSql`, `insertRow`, `updateRow`, `deleteRow`, DDL
  (`createDatabase`, `dropDatabase`, `createTable`, `dropTable`, `renameTable`, `createView`,
  `updateView`), index create/drop, `applyColumnChange(db, schema, table, change)`, `reload`,
  `dispose`.
- Signals: `onDataChanged`, `onError`, `lastError`; `SqlEngineBase.notifyChanged()` and
  `reportError(error)` are the single place these are fired.
- Identity: `isLocal`, `connectionLabel`, `activeDatabase`.
- `generateId()` produces a stable-looking textual primary key for new local rows.

### Hierarchy

`SqlDatabase.schemas` → `SqlSchema.tables` → `SqlTable.rows`. PostgreSQL and SQL Server expose
server databases (PostgreSQL opens a connection per database on demand; SQL Server uses a single
connection with three-part `[db].[schema].[table]` names); MySQL/MariaDB exposes one database per
schema named after the database. Every table has a mutable `primaryKey` (empty when the live catalogue
reports no usable single-column row identity) and a `List<SqlColumn>`; `SqlRow` wraps a `Map` plus its
string primary key. Live services first look for a real primary key, then fall back to a single-column
unique index (preferring one named `id`). `SqlTable.canEdit` is false for views and tables without that
row identity, and `SqlTable.canInsert` is false only for views: a table with no primary key can still
take an INSERT, it just cannot have individual rows targeted for edit or delete afterwards. Individual
rows whose key value is NULL also have no row actions.

## `SampleSqlEngine` (`lib/services/sample_sql_engine.dart`)

- Singleton: `static final SampleSqlEngine instance = SampleSqlEngine.seeded();`
- `seedSampleData()` loads the Dart-literal mirror of the two root JSON files as SQL tables.
- `resetToDefaults()` re-runs the seed (live services override this to reload from the server).
- `isLocal == true`, `connectionLabel == 'Sample Data'`.
- Rows are plain maps keyed by column name; the original `_id` JSON key becomes the `id`
  primary-key column.

### Seed data (2 databases, 6 tables)

**Database `library`** (schema `public`)

| Table | Rows | Notes |
|---|---|---|
| `books` | 2 | `id`, `title`, `author`, `isbn`, `published_year`, `publisher_id`, `genre_ids`, `copies_available`, `rating` |
| `publishers` | 2 | `id`, `name`, `city`, `country`, `founded_year` |
| `genres` | 3 | `id`, `name`, `description` |

**Database `social_networks`** (schema `public`)

| Table | Rows | Notes |
|---|---|---|
| `users` | 2 | `id`, `username`, `email`, nested `profile`, `followers_count`, `created_at` |
| `posts` | 2 | `id`, `author_id`, `content`, `tags`, `likes_count`, `created_at` |
| `comments` | 2 | `id`, `post_id`, `author_id`, `text`, `created_at` |

**JSON ⇄ Dart mirroring (invariant 3):** `sample_library.json` feeds `library`,
`sample_social_network.json` feeds `social_networks`. The JSON files use extended JSON
(`{"$oid": …}`, `{"$date": …}`) and are **not loaded at runtime** — the Dart literals in
`seedSampleData()` are a hand-mirrored copy (`$oid` → textual `id`, `$date` → ISO-8601 with
`.000Z`). Edit both or neither.

## Query semantics (`lib/utils/sql_query.dart`)

`SqlQueryOptions` is mutable: `where`, `columns = '*'`, `orderBy`, `offset = 0`, `limit = 20`,
plus `copyWith(...)`. `queryTable(table, options)` applies WHERE → ORDER BY → OFFSET/LIMIT →
column selection and returns a `SqlQueryResult` (`rows`, `totalCount`, `executionTimeMs`,
`columns`, `message`, `hasMore`, `totalIsExact`). `totalCount` is the post-WHERE count before
pagination; `hasMore` reports whether a further OFFSET would return rows. Invalid input must
yield an empty result rather than throwing out of `build()`.

`executeSql(sql, {db, schema, maxRows, offset})` is paged when `maxRows` is supplied. The local
engine clamps a SELECT's LIMIT to `maxRows` and stacks `offset` with any OFFSET in the
statement. Live services wrap the SELECT in
`SELECT * FROM (<statement>) AS _rusa_limited LIMIT maxRows + 1 OFFSET offset`, or, for SQL Server,
`… ORDER BY (SELECT NULL) OFFSET offset ROWS FETCH NEXT maxRows + 1 ROWS ONLY`, then drop the
extra row and set `hasMore` — only one page is ever materialised. For those live pages
`totalIsExact` is false and `totalCount` is a lower bound (rows seen so far, plus one when
more remain). Both drivers time the statement with a `Stopwatch` and report it as
`SqlQueryResult.executionTimeMs`; `loadRows` records the round-trip in
`SqlTable.lastQueryMs` for the row views. The Query tab uses 200 rows per page; `executeSql`
called **without** `maxRows` is uncapped — that is how "Export everything" fetches beyond the
page. The sample engine follows the same rule: with no `maxRows` (and no `LIMIT` in the
statement) it returns every matching row. Raw SQL is the replacement for
the old aggregation pipeline builder, and the Query tab replaces the former docked SQL prompt.

Paging depends on `isReadOnlySqlStatement`, so it ignores leading whitespace and comments
(`-- …`, `/* … */`) before matching `SELECT | WITH | VALUES | TABLE | (`. Previously a comment
above the statement made the query uncapped: every row was fetched and Previous/Next
disappeared. `capSqlStatement` also surrounds the inner statement with newlines so a trailing
`-- comment` cannot comment out the closing `) AS _rusa_limited …`. All three live services call
`pagedQueryResult` (`utils/sql_result_limit.dart`) so the extra-row drop and the `hasMore`
maths live in one tested place.

## Importing rows

`importRows(db, schema, table, rows, {mode, conflict})` is the single write path
behind the Import dialog (JSON/CSV/SQL), so append/replace and duplicate handling
behave the same everywhere:

- `SqlImportMode.replace` deletes every existing row first; `append` keeps them.
- `SqlImportConflict.keepFirst` keeps the row already in the table and discards the
  imported duplicate; `keepLast` overwrites it (last write wins).
- PostgreSQL runs the batch inside `runTx`, using `DELETE` for replace and either
  `ON CONFLICT DO NOTHING` (keepFirst) or `ON CONFLICT (pk) DO UPDATE SET …`
  (keepLast). MySQL uses a `START TRANSACTION`/`COMMIT` pair with `INSERT IGNORE`
  or `ON DUPLICATE KEY UPDATE`. SQL Server uses `BEGIN TRANSACTION`/`COMMIT` with a
  primary-key existence check per row and `UPDATE` for keepLast (with rollback on error).
  Identity columns are omitted from inserts. The sample engine applies the same rules in Dart.
- `SqlImportResult` reports `written`, `skipped` and whether the table was `cleared`;
  the dialog shows them as `summary`. Tables without a usable row identity are
  rejected (`canEdit` is false).
- Every engine calls `onProgress(done, total)` after each row, including skipped
  duplicates. The sample engine yields every 25 rows so a large local import can
  repaint; live services already yield on each statement.

SQL input is parsed by `parseSqlInsertRows` (`lib/utils/sql_import_parser.dart`):
`INSERT INTO … (cols) VALUES (…), (…);` only, with strings/numbers/booleans/NULL,
`::type` casts, SQL Server `N'…'` literals and bracket-quoted identifiers; other statements
in a dump are ignored, and INSERTs without a column list fall back to the target table's
catalogue columns.

The Export dialog writes the same dialect with `buildSqlInsertStatements`
(`lib/utils/sql_export.dart`): one `INSERT` per row, escaped string literals,
`TRUE`/`FALSE`/`NULL`, ISO-8601 `DateTime`s and nested values as JSON text. For SQL Server
it brackets identifiers, prefixes strings with `N` and writes booleans as `1`/`0`. It
round-trips through the parser, so exported SQL can be imported again.

## Relations, triggers and functions

The catalogue load is best-effort for all three, like partitions:

- PostgreSQL: foreign keys from `pg_constraint` (with `confupdtype`/`confdeltype` mapped to
  `NO ACTION` / `RESTRICT` / `CASCADE` / `SET NULL` / `SET DEFAULT`), triggers from
  `pg_trigger` (decoding `tgtype` into timing + events, statement from `pg_get_triggerdef`),
  functions from `pg_proc` (`pg_get_functiondef`, identity arguments, result and language).
- MySQL/MariaDB: `information_schema.KEY_COLUMN_USAGE` + `REFERENTIAL_CONSTRAINTS`,
  `information_schema.TRIGGERS`, and `information_schema.ROUTINES` (the body is wrapped in a
  `CREATE FUNCTION` because MySQL does not expose the original `SHOW CREATE FUNCTION` text).
- SQL Server: `sys.foreign_keys` / `sys.foreign_key_columns`, `sys.triggers` /
  `sys.trigger_events` (with `OBJECT_DEFINITION`), and `sys.objects` / `sys.parameters` for
  scalar, inline and table-valued functions.
- Sample data seeds `books.publisher_id → publishers.id`, the social posts/comments FKs, three
  triggers and three functions (`set_updated_at`, `search_books`,
  `posts_search_vector_refresh`).

Functions load once per schema (only on the detailed pass, not while connecting) and live in
`SqlSchema.functions`; the sidebar lists them and `_openFunctionTab` shows their definition.
`SqlTable.relations` / `triggers` feed the Relations and Triggers tabs.

## `analyzeSchema` output

Returns `List<SchemaFieldStat>` — one entry per column, in catalogue order first and then
first-seen order from the rows. Per column:
- `name`/`path`, `types: List<SchemaFieldTypeStat>` (`{type, count, percentage}`); the
  declared SQL type is preferred, with runtime fallbacks `INTEGER | NUMERIC | BOOLEAN |
  ARRAY | JSON | TEXT | NULL`.
- `totalValues`, `missingCount`, `missingPercentage`, `distinctCount`, `sampleValues`
  (first 3), `min`/`max` (numeric only, else null).

Percentages are integer floors over the table's row count. The engine still exposes this for
raw diagnostics, but the **Structure** tab reads `SqlTable.columns` directly.

## Structure changes

`buildColumnAlterStatements(...)` in `lib/utils/sql_alter.dart` is the single source of truth for
column DDL. It takes a `SqlColumnChange` (`add`, `edit`, or `delete`) plus the active
`SqlDialect`, and returns the exact statements shown in `ColumnSqlConfirmationModal` and then
executed by `applyColumnChange`:

- PostgreSQL uses `ADD COLUMN`, `RENAME COLUMN`, `ALTER COLUMN … TYPE/SET/DROP NOT NULL/SET DEFAULT`,
  plus separate `COMMENT ON COLUMN` / `IS NULL` statements.
- MySQL/MariaDB uses one `ADD COLUMN` / `MODIFY COLUMN` clause per change (or `CHANGE COLUMN`
  when the name changes), with inline `COMMENT`.
- SQL Server emits separate statements: `sp_rename` for a name change, `ALTER COLUMN` for a
  type/nullability change, and a catalog lookup plus `ADD CONSTRAINT … DEFAULT` for defaults.
  Comments are stored as `MS_Description` extended properties via `sp_addextendedproperty`.
- Identifiers are quoted per dialect (`"..."`, `` `...` `` or `[...]`), and user-entered defaults
  are quoted unless they are already SQL literals/expressions (with `TRUE`/`FALSE`, `NOW()` and
  `CURRENT_DATE` mapped to T-SQL equivalents).

The sample engine applies changes to its in-memory mirror; live services reload the catalogue
after the statements succeed. Primary-key columns cannot be deleted, and the form keeps them
`NOT NULL`.

## Models (`lib/models/sql_models.dart`)

| Class | Purpose |
|---|---|
| `SqlDialect` | `postgres` (label `PostgreSQL`, scheme `postgresql`, port 5432) / `mysql` (label `MySQL / MariaDB`, scheme `mysql`, port 3306) / `sqlServer` (label `SQL Server`, scheme `sqlserver`, port 1433); `fromScheme` also accepts `mssql`/`sqlsrv`; `defaultDatabase`, `defaultProfileName` |
| `SqlImportMode` / `SqlImportConflict` / `SqlImportResult` | `append|replace`; `keepFirst|keepLast`; `written`, `skipped`, `cleared`, `summary`. Used by the Import dialog's options. |
| `SqlConnectionProfile` | `id, name, dialect, host, port, database, username, password, sslMode, uri, favorite, lastConnected, readOnly, legacy, ssh?`; `composeUri`, `parse`, `copyWith`, `toJson`/`fromJson` |
| `SshTunnelConfig` | `host, port, username, password, usePrivateKey, privateKeyPath, passphrase`; `isConfigured`, `validationError`, `copyWith`, `toJson`/`fromJson`. Stored beside the URI (an SSH tunnel is not part of a SQL connection string); `null` = direct connection. |
| `SqlColumn` | `name, type, nullable, isPrimaryKey, defaultValue, comment`; `copyWith` |
| `SqlColumnChange` | `kind` (`add`/`edit`/`delete`), `column`, `original`; factories `add`, `edit`, `delete` |
| `SqlRow` | `id` (string primary key) + mutable `data` map; `fromMap`, `operator []`, `toMap` |
| `SqlIndex` | `name, columns, unique, primary, sizeKb` |
| `SqlPartition` | `name, strategy, bounds, rowCount?, sizeKb?`; `copyWith`, `toJson`/`fromJson`. `bounds` stores the dialect's clause fragment (`FOR VALUES FROM … TO …` for PostgreSQL, `VALUES LESS THAN …` / `IN …` for MySQL). |
| `SqlRelation` | `name` (constraint), `column`, `foreignSchema`, `foreignTable`, `foreignColumn`, `onUpdate`, `onDelete` |
| `SqlTrigger` | `name`, `timing` (BEFORE/AFTER/INSTEAD OF), `events`, `statement`; `eventLabel` |
| `SqlFunction` | `name`, `schemaName`, `arguments`, `returnType`, `language`, `definition`; `qualifiedName`, `signature` |
| `SqlTable` | `name, schemaName, rows, columns, indexes, partitions, relations, triggers, isView, viewDefinition, viewDefinitionError, primaryKey, rowCount, isLoading, loadError, metadataLoaded, lastQueryMs` |
| `SqlSchema` | `name`, `tables` map, `functions` map, `tableList`, `functionList` |
| `SqlDatabase` | `name`, `schemas` map, `schemaList`, `allTables`, `allFunctions`, `schema()`, `table()`, `function()` |
| `SqlQueryOptions` / `SqlQueryResult` | see query semantics above |
| `SchemaFieldTypeStat` / `SchemaFieldStat` | see `analyzeSchema` above |

`SqlTable.viewDefinition` always stores the bare SELECT body, even when a live service
read a full `CREATE VIEW` statement from the catalog. PostgreSQL loads it with a
`pg_class`/`pg_namespace` lookup instead of a `regclass` cast, so schemas with punctuation
work. `buildViewDdl` renders `CREATE OR REPLACE VIEW … AS <SELECT>;` (or
`CREATE OR ALTER VIEW … AS <SELECT>;` on SQL Server) and `viewSelectStatement` normalizes input
before `createView`/`updateView`, so the engine never executes a doubly wrapped statement.

`refreshViewDefinition(db, schema, name)` (declared on `SqlEngine`, no-op in the sample
engine) reloads a single view's body on demand. The DDL tab calls it when the definition
is missing or previously failed, and its **Reload** action forces it again, so a view no
longer depends on the connect-time catalogue pass. If every catalog lookup fails,
`viewDefinitionError` carries the last server error into the DDL tab instead of a bare
empty `AS`.

`SqlConnectionProfile.fromJson` keeps profiles written by MongoDB-only builds and marks them
`legacy: true`; the connection dialog labels those unsupported instead of dropping them.
`lib/models/collection_tab.dart` still holds the per-tab UI state (database, schema, table,
active section, view mode, query options).

## Live services

### `PostgresService` (`lib/services/postgres_service.dart`)

- `class PostgresService extends SqlEngineBase`.
- `static Future<PostgresService> connect(SqlConnectionProfile profile)`,
  `static Future<void> test(SqlConnectionProfile profile)`.
- `test()` opens a connection and runs `SELECT 1`. `connect()` opens the primary connection and
  loads only database/schema/table **names**, so the modal closes quickly even on a large
  server. The shell then calls `reload()` in the background to add columns, primary keys,
  indexes, view definitions and (for tables) partition metadata; tables show a spinner
  (`SqlTable.isLoading`) until done.
- A table created by the name-only pass has `metadataLoaded = false` and empty
  columns/indexes/relations/triggers/partitions. Each live service sets `metadataLoaded = true`
  once its per-table metadata pass finishes, so the tabs can tell "not fetched yet" from
  "genuinely none" (`loadError` is still reported separately).
- **SSH tunnels** (`lib/services/ssh_tunnel.dart`): when `profile.ssh` is set, `connect()` and
  `test()` open an `SshTunnel` first (dartssh2, password or PEM key) and point the driver at
  `tunnel.localHost:tunnel.localPort`; every database is reached through that one session. The
  service closes the tunnel in `dispose()`. The database host/port are resolved from the SSH
  server, so the profile's `host` may be a private address.
- Maintains one `postgres` connection per database (`_connectionFor`), opened on demand.
- `reload()` is the full catalogue pass and preserves already-loaded tables while filling in
  metadata, so the background pass does not blank the sidebar.
- Expanding another database in the sidebar calls `loadDatabase(db)`: schema/table names load
  first, then columns/indexes/views in the background. Catalogue reads use `pg_namespace`,
  `pg_class` and `pg_attribute` rather than `information_schema`, which hides schemas, tables
  and columns the connected role has no privilege on and can make a staging server look empty.
  Row identity comes from `pg_index` (no primary key means a single-column `UNIQUE` index is
  used), with a second pass over `pg_indexes.indexdef` if that lookup is unavailable.
- `loadRows` builds a `SELECT` with `WHERE`/`ORDER BY`/`LIMIT`/`OFFSET` from `SqlQueryOptions`;
  `executeSql` runs the typed statement; mutations replay to the server then `notifyChanged()`.
- DDL uses `CREATE/DROP/ALTER TABLE`, `CREATE OR REPLACE VIEW`, index statements, and
  partition statements (`CREATE TABLE … PARTITION OF`, `ALTER TABLE … RENAME TO`,
  `DROP TABLE` for a partition). Partition metadata is best-effort: a catalog failure
  leaves `SqlTable.partitions` empty without failing the rest of the table load.

### `MysqlService` (`lib/services/mysql_service.dart`)

- `class MysqlService extends SqlEngineBase`.
- `static Future<MysqlService> connect(SqlConnectionProfile profile)`,
  `static Future<void> test(SqlConnectionProfile profile)`.
- One schema per database named after the database; `_query` wraps the `mysql1` connection.
- Uses the same fast-connect / background-detail pass as `PostgresService` (including
  `loadDatabase` when another database is expanded), and mirrors tables, columns, indexes,
  partitions and view definitions with the same async CRUD/DDL/query surface.
  Partition DDL uses `ALTER TABLE … ADD/DROP/REORGANIZE PARTITION`; HASH/KEY partitions cannot
  be renamed in place and the service surfaces that error verbatim.

### `SqlServerService` (`lib/services/sql_server_service.dart`)

- `class SqlServerService extends SqlEngineBase`.
- `static Future<SqlServerService> connect(SqlConnectionProfile profile)`,
  `static Future<void> test(SqlConnectionProfile profile)`.
- Uses the pure-Dart `mssql` package (TDS over TCP), so no native client library is needed on
  any target platform. Only SQL Server authentication is supported: username and password are
  required; Windows integrated authentication is not available.
- URI schemes `sqlserver://`, `mssql://` and `sqlsrv://`; default port 1433, default database
  `master`. TLS mapping: `disable` → no encryption, `prefer` → mandatory encryption that accepts
  a self-signed certificate, `require`/`strict`/`verify-full` → validated certificate.
- Follows the same fast-connect / background-detail pass as the other live services. The
  catalogue is read from `sys.*` views and `INFORMATION_SCHEMA.COLUMNS`; all identifiers are
  bracket-quoted and fully qualified. `sys.*` reads are qualified as `[db].sys.*` so they keep
  working for databases opened later via `loadDatabase` and after `executeSql` changes the
  connection's current database. Tables are addressed as `[db].[schema].[table]`. Identity
  columns are tracked and omitted from INSERTs. The service owns an optional `SshTunnel`,
  closed in `dispose()`.
- `loadRows` uses `ORDER BY … OFFSET n ROWS FETCH NEXT m ROWS ONLY`; `executeSql` issues `USE [db]`
  before the statement so unqualified names resolve against the selected database.
- DDL uses `CREATE/DROP TABLE`, `CREATE VIEW` / `CREATE OR ALTER VIEW`, `sp_rename`, index
  statements, and `MS_Description` extended properties. **Partitioning is not exposed** — SQL
  Server configures it with partition functions and schemes, so the three partition methods
  throw a `StateError` pointing the user to the Query tab and the UI hides the Partitions tab.

All three live services share `pickUniqueRowIdentity` / `applyRowIdentity` from
`lib/services/database_engine.dart`: when a table has no primary key, a single-column unique index
becomes its row identity. Partial and composite unique indexes are ignored. Rows whose key value is
NULL cannot be targeted by `WHERE key = ?`, so their edit/clone/delete controls stay hidden.

All three live services report driver failures through `reportError` (→ `onError`/`lastError`)
and let the connection modal show the returned message. Never invent legacy Mongo-style error
codes.

## Migration note

Legacy profiles from MongoDB-only builds survive in encrypted storage because
`appPreferences` calls `SqlConnectionProfile.fromJson` for every stored entry. They are kept
in the saved list with `legacy: true` and labelled unsupported in `ConnectionModal`; the user
can delete them or edit them into a valid PostgreSQL/MySQL/SQL Server profile.
