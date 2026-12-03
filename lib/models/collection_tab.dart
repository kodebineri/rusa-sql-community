import 'sql_models.dart';

/// A single open table tab in the main pane.
///
/// A tab is identified by database, schema and table. Besides the target it
/// points at, a tab remembers the UI state (section tab, row view mode and
/// query options) that is restored whenever the tab is re-activated, so
/// switching back to a tab feels exactly like leaving it.
class CollectionTab {
  String dbName;
  String schemaName;
  String tableName;

  /// Section tab: rows, sql, schema, indexes or ddl.
  ///
  /// The section identifier is kept as a string so it can be persisted with
  /// the rest of the tab state.
  String activeSection;

  /// Row view mode: tree, json or table.
  String docViewMode;

  /// Where / columns / order / paging options for this table.
  SqlQueryOptions queryOptions;

  /// True for a standalone SQL tab (header **SQL** action).
  ///
  /// A SQL tab shows only the query editor and its results: no table header,
  /// no Rows/Query/Structure/Indexes/Partitions/DDL section tabs. It still
  /// points at a database/schema/table so the default SELECT and the engine
  /// calls have a target.
  final bool isSqlTab;

  /// True for a stored-function tab (sidebar → Functions).
  ///
  /// [tableName] holds the function name and the tab shows only its
  /// definition, with no Rows/Query/Structure section tabs.
  final bool isFunctionTab;

  /// Editor buffer for a SQL tab. `null` means "never edited", so the tab
  /// starts from the generated `SELECT`; `''` is a deliberately cleared editor.
  String? sqlText;

  /// Last executed statement and its result, restored when the tab comes back.
  String? lastSql;
  SqlQueryResult? lastResult;
  int lastResultPage;

  CollectionTab({
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    this.activeSection = 'rows',
    this.docViewMode = 'table',
    this.isSqlTab = false,
    this.isFunctionTab = false,
    this.sqlText,
    this.lastSql,
    this.lastResult,
    this.lastResultPage = 0,
    SqlQueryOptions? queryOptions,
  }) : queryOptions = queryOptions ?? const SqlQueryOptions();

  /// Copy constructor: produces an independent tab with the same target and
  /// UI state (query options are immutable and shared safely).
  CollectionTab.from(CollectionTab other)
      : dbName = other.dbName,
        schemaName = other.schemaName,
        tableName = other.tableName,
        activeSection = other.activeSection,
        docViewMode = other.docViewMode,
        isSqlTab = other.isSqlTab,
        isFunctionTab = other.isFunctionTab,
        sqlText = other.sqlText,
        lastSql = other.lastSql,
        lastResult = other.lastResult,
        lastResultPage = other.lastResultPage,
        queryOptions = other.queryOptions;

  /// Returns a copy with the supplied fields replaced.
  CollectionTab copyWith({
    String? dbName,
    String? schemaName,
    String? tableName,
    String? activeSection,
    String? docViewMode,
    bool? isSqlTab,
    bool? isFunctionTab,
    SqlQueryOptions? queryOptions,
  }) =>
      CollectionTab(
        dbName: dbName ?? this.dbName,
        schemaName: schemaName ?? this.schemaName,
        tableName: tableName ?? this.tableName,
        activeSection: activeSection ?? this.activeSection,
        docViewMode: docViewMode ?? this.docViewMode,
        isSqlTab: isSqlTab ?? this.isSqlTab,
        isFunctionTab: isFunctionTab ?? this.isFunctionTab,
        sqlText: sqlText,
        lastSql: lastSql,
        lastResult: lastResult,
        lastResultPage: lastResultPage,
        queryOptions: queryOptions ?? this.queryOptions,
      );

  /// Whether this tab points at `db`.`schema`.`table`.
  bool isSameTarget(String db, String schema, String table) =>
      dbName == db && schemaName == schema && tableName == table;
}
