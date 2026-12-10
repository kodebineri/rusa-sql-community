import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import 'icons/compass_svg_icons.dart';
import 'models/collection_tab.dart';
import 'models/sql_models.dart';
import 'services/app_preferences.dart';
import 'services/database_engine.dart';
import 'services/mysql_service.dart';
import 'services/postgres_service.dart';
import 'services/sample_sql_engine.dart';
import 'services/sql_engine.dart';
import 'services/sql_server_service.dart';

import 'theme/compass_colors.dart';
import 'theme/compass_density.dart';
import 'theme/compass_theme.dart';
import 'theme/compass_theme_presets.dart';
import 'theme/compass_typography.dart';
import 'utils/sql_ddl.dart';
import 'utils/sql_export.dart';
import 'widgets/collection_tab_bar.dart';
import 'widgets/compass_header.dart';
import 'widgets/compass_hover.dart';
import 'widgets/compass_icon_button.dart';
import 'widgets/compass_query_bar.dart';
import 'widgets/compass_sidebar.dart';
import 'widgets/compass_spinner.dart';

import 'widgets/modals/about_modal.dart';
import 'widgets/modals/compass_action_sheet.dart';
import 'widgets/modals/compass_modal.dart';
import 'widgets/modals/column_modal.dart';
import 'widgets/modals/column_sql_confirmation_modal.dart';
import 'widgets/modals/connection_modal.dart';
import 'widgets/modals/create_collection_modal.dart';
import 'widgets/modals/create_database_modal.dart';
import 'widgets/modals/create_index_modal.dart';
import 'widgets/modals/delete_document_modal.dart';
import 'widgets/modals/drop_collection_modal.dart';
import 'widgets/modals/drop_database_modal.dart';
import 'widgets/modals/drop_index_modal.dart';
import 'widgets/modals/eula_modal.dart';
import 'widgets/modals/export_scope_modal.dart';
import 'widgets/modals/import_export_modal.dart';
import 'widgets/modals/insert_document_modal.dart';

import 'widgets/modals/drop_partition_modal.dart';
import 'widgets/modals/onboarding_modal.dart';
import 'widgets/modals/partition_modal.dart';
import 'widgets/modals/privacy_policy_modal.dart';
import 'widgets/modals/rename_modal.dart';
import 'widgets/views/aggregations_view.dart';
import 'widgets/views/document_json_view.dart';
import 'widgets/views/document_table_view.dart';
import 'widgets/views/document_tree_view.dart';
import 'widgets/views/indexes_view.dart';
import 'widgets/views/partitions_view.dart';
import 'widgets/views/relations_view.dart';
import 'widgets/views/tab_status_views.dart';
import 'widgets/views/triggers_view.dart';
import 'widgets/views/show_ddl_view.dart';
import 'widgets/views/structure_view.dart';

void main() {
  // The app intentionally avoids MaterialApp/WidgetsApp, which normally install
  // the default text-editing shortcuts (Backspace, arrow keys, Home/End,
  // Ctrl+C/V...). Without this, bare EditableText fields accept typed
  // characters but ignore those editing keys.
  runApp(const DefaultTextEditingShortcuts(child: CompassApp()));
}

/// Root Rusa application — an independent PostgreSQL/MySQL/SQL Server database client.
class CompassApp extends StatefulWidget {
  const CompassApp({super.key});

  @override
  State<CompassApp> createState() => _CompassAppState();
}

class _CompassAppState extends State<CompassApp> {
  /// The app-level [Overlay] created in [build]. Transient dialogs must be
  /// inserted through this key: [State.context] sits *above* that overlay, so
  /// `Overlay.of(context)` finds no overlay and throws.
  final GlobalKey<OverlayState> _overlayKey = GlobalKey<OverlayState>();

  bool? _eulaAccepted;
  bool _onboardingDone = false;
  bool _isOnboardingOpen = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    StoredPreferences stored;
    try {
      stored = await appPreferences.load();
    } catch (_) {
      stored = const StoredPreferences(
        eulaAccepted: false,
        onboardingDone: false,
      );
    }
    if (!mounted) return;
    final showTour = stored.shouldShowOnboarding;
    setState(() {
      _eulaAccepted = stored.eulaAccepted;
      _onboardingDone = stored.onboardingDone;
      _themeVariant = CompassThemeVariant.fromName(stored.themeVariantName);
      if (stored.savedConnections != null) {
        _savedConnections = stored.savedConnections!;
      }
      _isOnboardingOpen = showTour;
      _isConnectModalOpen = !showTour;
    });
  }

  void _finishOnboarding({required bool dontShowAgain}) {
    final needsConsent = _eulaAccepted != true;
    setState(() {
      _eulaAccepted = true;
      _onboardingDone = dontShowAgain;
      _isOnboardingOpen = false;
      // Do not drop a first-run user on the bundled sample database: open the
      // connection dialog instead. A replay from a live session keeps its
      // connection and does not re-open the dialog.
      _isConnectModalOpen = _connection == null;
    });
    if (needsConsent) unawaited(appPreferences.setEulaAccepted(true));
    unawaited(appPreferences.setOnboardingDone(dontShowAgain));
  }

  void _showOnboarding() => setState(() => _isOnboardingOpen = true);

  void _selectTheme(CompassThemeVariant variant) {
    setState(() => _themeVariant = variant);
    unawaited(appPreferences.setThemeVariant(variant.name));
  }

  void _showInfoDialog(String title, String message, {String? copyValue}) {
    final overlay = _overlayKey.currentState;
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        final theme = CompassTheme.of(context);
        var copied = false;
        return CompassDensity.forWidth(
          width: MediaQuery.sizeOf(context).width,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => entry.remove(),
                  child: Container(color: const Color(0x80000000)),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.bgPanel,
                        borderRadius: BorderRadius.circular(10.0),
                        border: Border.all(color: theme.border, width: 1.0),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 12.0,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: CompassTypography.header(
                              color: theme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8.0),
                          Text(
                            message,
                            style: CompassTypography.bodyRegular(
                              color: theme.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 16.0),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (copyValue != null) ...[
                                StatefulBuilder(
                                  builder: (context, setLocalState) =>
                                      CompassSecondaryButton(
                                    label: copied ? 'Copied' : 'Copy link',
                                    onTap: () {
                                      Clipboard.setData(
                                        ClipboardData(text: copyValue),
                                      );
                                      setLocalState(() => copied = true);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8.0),
                              ],
                              CompassHover(
                                onTap: () => entry.remove(),
                                semanticLabel: 'OK',
                                builder: (hovered) => Container(
                                  constraints: BoxConstraints(
                                    minHeight:
                                        CompassDensity.of(context).minTapTarget,
                                  ),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14.0,
                                    vertical: 6.0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: hovered
                                        ? theme.accentHover
                                        : theme.accent,
                                    borderRadius: BorderRadius.circular(6.0),
                                  ),
                                  child: Text(
                                    'OK',
                                    style: CompassTypography.header(
                                      color: theme.onAccent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    overlay.insert(entry);
  }

  static final Uri _bugReportUri = Uri.parse(
    'https://github.com/kodebineri/rusasql/issues',
  );

  Future<bool> _openBugReportInBrowser() async {
    for (final mode in <LaunchMode>[
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        if (await launchUrl(_bugReportUri, mode: mode)) return true;
      } catch (_) {}
    }
    return false;
  }

  Future<void> _handleReportBug() async {
    final opened = await _openBugReportInBrowser();
    if (opened || !mounted) return;
    _showInfoDialog(
      'Report Bug',
      'Could not open a browser. Please open an issue at $_bugReportUri',
      copyValue: _bugReportUri.toString(),
    );
  }

  // ---------------------------------------------------------------------------
  // Connection / engine state
  // ---------------------------------------------------------------------------

  CompassThemeVariant _themeVariant = CompassThemeVariant.defaultVariant;

  SqlConnectionProfile? _connection;

  /// Non-null while the UI is backed by a live PostgreSQL, MySQL or SQL Server database.
  SqlEngine? _liveService;

  /// The bundled sample engine speaks PostgreSQL-flavoured SQL; live sessions
  /// use the dialect from the connection profile.
  SqlDialect get _activeDialect => _connection?.dialect ?? SqlDialect.postgres;

  bool _isConnectModalOpen = false;

  bool _isMobileSidebarOpen = false;
  bool _isHeaderActionsOpen = false;
  bool _isEulaModalOpen = false;
  bool _isAboutModalOpen = false;
  bool _isPrivacyPolicyModalOpen = false;
  bool _isQueryActionsOpen = false;
  bool _isQueryOptionsExpanded = false;

  bool _isTouchLayout = false;
  double _windowWidth = 1440.0;
  bool get _isCompactLayout => _windowWidth < 900.0;

  List<SqlConnectionProfile> _savedConnections = [
    SqlConnectionProfile.parse(
      'postgresql://localhost:5432/postgres',
      id: '1',
      name: 'Local PostgreSQL',
    ).copyWith(favorite: true),
    SqlConnectionProfile.parse(
      'mysql://localhost:3306/',
      id: '2',
      name: 'Local MySQL',
    ).copyWith(favorite: true),
  ];

  // Modal flags and payloads.
  bool _isCreateDbModalOpen = false;
  bool _isCreateTableModalOpen = false;
  String _createTableDb = '';
  String _createTableSchema = 'public';

  bool _isCreateIndexModalOpen = false;

  /// Structure form + SQL preview. The form closes before [change] is applied.
  bool _isColumnModalOpen = false;
  SqlColumn? _editingColumn;
  SqlColumnChange? _pendingColumnChange;

  bool _isRenameModalOpen = false;
  RenameTarget _renameType = RenameTarget.table;
  String _renameDbName = '';
  String? _renameSchemaName;
  String? _renameObjectName;

  bool _isDropDbModalOpen = false;
  String _dropDbName = '';

  bool _isDropTableModalOpen = false;
  String _dropTableDb = '';
  String _dropTableSchema = 'public';
  String _dropTableName = '';
  bool _dropTableIsView = false;
  int _dropTableRowCount = 0;
  int _dropTableIndexesCount = 0;

  bool _isDropIndexModalOpen = false;
  String _dropIndexName = '';

  bool _isPartitionModalOpen = false;
  SqlPartition? _editingPartition;

  bool _isDropPartitionModalOpen = false;
  String _dropPartitionName = '';

  bool _isDeleteRowModalOpen = false;
  String _deleteRowId = '';
  SqlRow? _deleteRowTarget;

  bool _isRowModalOpen = false;
  SqlRow? _editingRow;
  SqlRow? _clonedRow;

  bool _isImportExportModalOpen = false;
  ImportExportMode _importExportMode = ImportExportMode.export;

  /// Non-null when the export modal was opened from a Query tab result or a
  /// Rows-view page instead of the whole table.
  List<SqlRow>? _exportedQueryRows;

  /// Title override for the export modal ("Export Result" / "… (all rows)").
  String? _exportedQueryTitle;

  /// Table name written into an export opened from the Rows view, so SQL
  /// `INSERT` statements keep targeting the real table (query results use
  /// `query_result` instead).
  String? _exportedRowsTableName;

  /// Export-scope confirmation (current page vs every row).
  bool _isExportScopeModalOpen = false;
  SqlQueryResult? _exportScopeResult;
  bool _isExportingAll = false;
  String? _exportScopeError;

  /// True when the export-scope dialog was opened from the Rows view rather
  /// than a Query tab result; it changes what "everything" has to read.
  bool _exportScopeFromRows = false;

  /// The rows on screen in the Rows view (already sorted for display), which is
  /// what "current page" exports.
  List<SqlRow>? _exportScopePageRows;

  /// SQL fragment handed to the Query tab by a view's "Open in Query" action.
  String? _pendingSql;

  /// True while the DDL tab is fetching a view definition from the server.
  bool _loadingViewDefinition = false;

  /// True while the rows view is fetching a page from a live server.
  bool _rowsLoading = false;

  /// Guards against out-of-order page responses.
  int _rowsLoadToken = 0;

  String _selectedDbName = 'library';
  String _selectedSchemaName = 'public';
  String _selectedTableName = 'books';

  /// rows | sql | structure | indexes | partitions | ddl
  String _activeTab = 'rows';
  String _docViewMode = 'table';
  SqlQueryOptions _queryOptions = const SqlQueryOptions();

  final List<CollectionTab> _openTabs = [
    CollectionTab(dbName: 'library', schemaName: 'public', tableName: 'books'),
  ];
  int _activeTabIndex = 0;

  // ---------------------------------------------------------------------------
  // Tab navigation
  // ---------------------------------------------------------------------------

  void _saveActiveTabState() {
    if (_activeTabIndex < 0 || _activeTabIndex >= _openTabs.length) return;
    final tab = _openTabs[_activeTabIndex];
    tab.activeSection = _activeTab;
    tab.docViewMode = _docViewMode;
    tab.queryOptions = _queryOptions;
  }

  void _activateTabIndex(int index) {
    if (index < 0 || index >= _openTabs.length) return;
    _saveActiveTabState();
    _activeTabIndex = index;
    final tab = _openTabs[index];
    _selectedDbName = tab.dbName;
    _selectedSchemaName = tab.schemaName;
    _selectedTableName = tab.tableName;
    final target = databaseEngine.getTable(
      tab.dbName,
      tab.schemaName,
      tab.tableName,
    );
    // Tabs saved before the Schema → Structure rename still carry 'schema'.
    final savedSection =
        tab.activeSection == 'schema' ? 'structure' : tab.activeSection;
    // DDL is valid for tables and views alike; Relations/Triggers/Partitions
    // only for tables.
    final tableOnly = savedSection == 'partitions' ||
        savedSection == 'relations' ||
        savedSection == 'triggers';
    // SQL Server uses partition functions/schemes instead of per-table
    // partitions, so that section is not offered for a live SQL Server session.
    final sectionUnavailable = tableOnly
        ? (target?.isView ?? true) ||
            (_activeDialect == SqlDialect.sqlServer &&
                savedSection == 'partitions')
        : savedSection == 'ddl' && target == null;
    // SQL and function tabs have no sections.
    _activeTab = tab.isFunctionTab
        ? 'ddl'
        : (tab.isSqlTab ? 'sql' : (sectionUnavailable ? 'rows' : savedSection));
    _docViewMode = tab.docViewMode;
    _queryOptions = tab.queryOptions;
    if (_activeTab == 'ddl') _ensureViewDefinition();
  }

  void _selectTab(String tabKey) {
    setState(() => _activeTab = tabKey);
    if (tabKey == 'ddl') _ensureViewDefinition();
  }

  /// Fetches a view's definition when the DDL tab needs it.
  ///
  /// The connect-time catalogue pass is best-effort, so a view can reach the
  /// DDL tab without a definition (or with a stale error). Loading on demand
  /// keeps the tab correct without reconnecting.
  void _ensureViewDefinition({bool force = false}) {
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final name = _selectedTableName;
    final table = databaseEngine.getTable(db, schema, name);
    if (table == null || !table.isView) return;
    if (!force &&
        (table.viewDefinition ?? '').trim().isNotEmpty &&
        table.viewDefinitionError == null) {
      return;
    }
    if (_loadingViewDefinition) return;
    setState(() {
      _loadingViewDefinition = true;
      table.viewDefinitionError = null;
    });
    unawaited(() async {
      try {
        await databaseEngine.refreshViewDefinition(db, schema, name);
      } catch (error) {
        table.viewDefinitionError = error.toString();
      } finally {
        if (mounted) {
          setState(() => _loadingViewDefinition = false);
        }
      }
    }());
  }

  /// Opens (or focuses) a tab showing a stored function's definition.
  void _openFunctionTab(String db, String schema, String name) {
    final existing = _openTabs.indexWhere(
      (t) => t.isFunctionTab && t.isSameTarget(db, schema, name),
    );
    if (existing >= 0) {
      setState(() => _activateTabIndex(existing));
      return;
    }
    _saveActiveTabState();
    _openTabs.add(
      CollectionTab(
        dbName: db,
        schemaName: schema,
        tableName: name,
        activeSection: 'ddl',
        isFunctionTab: true,
      ),
    );
    setState(() => _activateTabIndex(_openTabs.length - 1));
  }

  void _openTableTab(String db, String schema, String table) {
    // SQL and function tabs may point at the same name but are different
    // views, so they must never swallow the sidebar's table request.
    final existing = _openTabs.indexWhere(
      (t) =>
          !t.isSqlTab && !t.isFunctionTab && t.isSameTarget(db, schema, table),
    );
    if (existing >= 0) {
      _activateTabIndex(existing);
      _loadTableData(db, schema, table);
      return;
    }
    _saveActiveTabState();
    _openTabs.add(
      CollectionTab(dbName: db, schemaName: schema, tableName: table),
    );
    _activateTabIndex(_openTabs.length - 1);
    _loadTableData(db, schema, table);
  }

  /// Loads one page of a live table into the synchronous mirror.
  ///
  /// The query options carry the WHERE/ORDER BY/LIMIT/OFFSET, so the server
  /// returns exactly the page being displayed. Paging therefore re-queries
  /// instead of slicing the mirror (which only ever holds one page).
  void _loadTableData(
    String db,
    String schema,
    String table, {
    bool force = false,
  }) {
    if (_liveService == null || db.isEmpty || table.isEmpty) return;
    final token = ++_rowsLoadToken;
    if (!_rowsLoading) setState(() => _rowsLoading = true);
    unawaited(() async {
      try {
        await databaseEngine.loadRows(
          db,
          schema,
          table,
          _queryOptions,
          force: force,
        );
      } catch (_) {
        // loadRows reports failures through the table's loadError.
      } finally {
        if (mounted && token == _rowsLoadToken) {
          setState(() => _rowsLoading = false);
        }
      }
    }());
  }

  void _removeTabAt(int index) {
    if (index < 0 || index >= _openTabs.length) return;
    final wasActive = index == _activeTabIndex;
    _openTabs.removeAt(index);
    if (_openTabs.isEmpty) {
      _activeTabIndex = -1;
      _selectedDbName = '';
      _selectedSchemaName = 'public';
      _selectedTableName = '';
      _activeTab = 'rows';
      _docViewMode = 'table';
      _queryOptions = const SqlQueryOptions();
      return;
    }
    if (wasActive) {
      _activeTabIndex = -1;
      _activateTabIndex(
        index >= _openTabs.length ? _openTabs.length - 1 : index,
      );
    } else if (index < _activeTabIndex) {
      _activeTabIndex--;
    }
  }

  void _closeTabsMatching(bool Function(CollectionTab tab) test) {
    final indices = [
      for (var i = _openTabs.length - 1; i >= 0; i--)
        if (test(_openTabs[i])) i,
    ];
    for (final i in indices) {
      _removeTabAt(i);
    }
  }

  void _resetTabsTo(String db, String schema, String table) {
    _openTabs
      ..clear()
      ..add(CollectionTab(dbName: db, schemaName: schema, tableName: table));
    _activeTabIndex = -1;
    _activateTabIndex(0);
  }

  // ---------------------------------------------------------------------------
  // Connection handlers
  // ---------------------------------------------------------------------------

  Future<SqlEngine> _connect(SqlConnectionProfile profile) =>
      switch (profile.dialect) {
        SqlDialect.mysql => MysqlService.connect(profile),
        SqlDialect.postgres => PostgresService.connect(profile),
        SqlDialect.sqlServer => SqlServerService.connect(profile),
      };

  Future<String?> _handleConnectProfile(SqlConnectionProfile profile) async {
    SqlEngine connected;
    try {
      connected = await _connect(profile).timeout(const Duration(seconds: 45));
    } catch (err) {
      return _formatConnectError(err);
    }

    if (!mounted) {
      await _disposeService(connected);
      return null;
    }

    _disposeLiveService();
    _liveService = connected;
    connected.onDataChanged = () {
      if (mounted) setState(() {});
    };
    connected.onError =
        (message) => debugPrint('${profile.dialect.label} error: $message');

    final dbs = connected.getDatabases();
    SqlDatabase? firstDb;
    for (final db in dbs) {
      if (db.allTables.isNotEmpty) {
        firstDb = db;
        break;
      }
    }
    firstDb ??= dbs.isEmpty ? null : dbs.first;
    final firstSchema = firstDb?.schemaList.firstOrNull;
    SqlTable? firstTable;
    for (final schema in firstDb?.schemaList ?? const <SqlSchema>[]) {
      if (schema.tableList.isNotEmpty) {
        firstTable = schema.tableList.first;
        break;
      }
    }

    setState(() {
      databaseEngine = connected;
      _connection = profile;
      _resetTabsTo(
        firstDb?.name ?? '',
        firstSchema?.name ?? 'public',
        firstTable?.name ?? '',
      );
      _isConnectModalOpen = false;
    });
    if (firstTable != null) {
      _loadTableData(firstDb!.name, firstSchema!.name, firstTable.name);
    }
    // Connect only fetched database/schema/table names so the dialog closes
    // promptly. Fill in columns, keys and indexes now, with live sidebar
    // updates; the service reports failures through onError.
    unawaited(connected.reload().catchError((Object _) {}));
    return null;
  }

  Future<String?> _handleTestConnection(SqlConnectionProfile profile) async {
    try {
      switch (profile.dialect) {
        case SqlDialect.mysql:
          await MysqlService.test(profile);
        case SqlDialect.postgres:
          await PostgresService.test(profile);
        case SqlDialect.sqlServer:
          await SqlServerService.test(profile);
      }
      return null;
    } catch (err) {
      return _formatConnectError(err);
    }
  }

  void _disposeLiveService() {
    final service = _liveService;
    if (service == null) return;
    service.onDataChanged = null;
    service.onError = null;
    unawaited(service.dispose());
    _liveService = null;
  }

  Future<void> _disposeService(SqlEngine service) async {
    service.onDataChanged = null;
    service.onError = null;
    await service.dispose();
  }

  /// Turns a driver/socket exception into a concise, user-facing message.
  String _formatConnectError(Object error) {
    final text = error.toString().replaceFirst('Exception: ', '');
    if (text.contains('Connection refused') ||
        text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('Connection timed out') ||
        text.contains('TimeoutException')) {
      return 'Could not reach the database server. Check the host, port, '
          'network access and TLS settings.';
    }
    if (text.toLowerCase().contains('authentication failed') ||
        text.toLowerCase().contains('bad auth') ||
        text.contains('password authentication failed')) {
      return 'Authentication failed. Check the username and password.';
    }
    return text;
  }

  void _handleSaveConnection(SqlConnectionProfile profile) {
    setState(() {
      final byId = _savedConnections.indexWhere((c) => c.id == profile.id);
      final byUri = _savedConnections.indexWhere((c) => c.uri == profile.uri);
      final existingIndex = byId >= 0 ? byId : byUri;
      if (existingIndex >= 0) {
        _savedConnections[existingIndex] = profile;
      } else {
        _savedConnections = [..._savedConnections, profile];
      }
    });
    unawaited(appPreferences.setSavedConnections(List.of(_savedConnections)));
  }

  void _handleDeleteConnection(String id) {
    setState(() {
      _savedConnections = _savedConnections.where((c) => c.id != id).toList();
    });
    unawaited(appPreferences.setSavedConnections(List.of(_savedConnections)));
  }

  void _handleConnectSampleData() {
    _disposeLiveService();
    unawaited(SampleSqlEngine.instance.reload());
    setState(() {
      databaseEngine = SampleSqlEngine.instance;
      _connection = SqlConnectionProfile(
        id: 'sample-data',
        name: 'Sample Data',
        dialect: SqlDialect.postgres,
        host: 'localhost',
        port: 5432,
        database: 'library',
        uri: 'postgresql://localhost:5432/library',
        lastConnected: 'Just now',
      );
      _resetTabsTo('library', 'public', 'books');
      _isConnectModalOpen = false;
    });
  }

  void _handleDisconnect() {
    _disposeLiveService();
    setState(() {
      databaseEngine = SampleSqlEngine.instance;
      _connection = null;
      _resetTabsTo('library', 'public', 'books');
      // Bring the connection dialog back instead of presenting the local
      // sample database as if it were the user's connection.
      _isConnectModalOpen = true;
    });
  }

  void _handleResetData() {
    final engine = databaseEngine;
    if (_liveService != null) {
      unawaited(
        engine.reload().then((_) {
          if (mounted) setState(() {});
        }),
      );
      return;
    }
    unawaited(
      engine.reload().then((_) {
        if (mounted) {
          setState(() {
            _resetTabsTo('library', 'public', 'books');
          });
        }
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // Database / table / index mutations
  // ---------------------------------------------------------------------------

  void _runAsync(Future<void> Function() action, String what) {
    unawaited(
      action().catchError((Object err) {
        if (mounted) {
          _showInfoDialog(
            '$what failed',
            err.toString().replaceFirst('Exception: ', ''),
          );
        }
      }),
    );
  }

  void _openCreateDb() => setState(() => _isCreateDbModalOpen = true);

  void _handleCreateDb(String dbName, String schemaName) {
    _runAsync(() => databaseEngine.createDatabase(dbName), 'Create database');
    setState(() {
      _isCreateDbModalOpen = false;
      _openTableTab(dbName, schemaName.isEmpty ? 'public' : schemaName, '');
    });
  }

  void _openCreateTable([String? db, String? schema]) {
    setState(() {
      _createTableDb = db ??
          (_selectedDbName.isNotEmpty
              ? _selectedDbName
              : (databaseEngine.getDatabases().firstOrNull?.name ?? ''));
      _createTableSchema = schema ?? _selectedSchemaName;
      _isCreateTableModalOpen = true;
    });
  }

  void _handleCreateTable(String db, String schema, String table) {
    setState(() {
      _isCreateTableModalOpen = false;
      _openTableTab(db, schema, table);
    });
  }

  void _openRenameDb(String dbName) {
    setState(() {
      _renameType = RenameTarget.database;
      _renameDbName = dbName;
      _renameSchemaName = null;
      _renameObjectName = null;
      _isRenameModalOpen = true;
    });
  }

  void _openRenameTable(
    String db,
    String schema,
    String table, {
    bool isView = false,
  }) {
    setState(() {
      _renameType = isView ? RenameTarget.view : RenameTarget.table;
      _renameDbName = db;
      _renameSchemaName = schema;
      _renameObjectName = table;
      _isRenameModalOpen = true;
    });
  }

  String? _handleRename(String newName) {
    if (newName.isEmpty) return 'Enter a name.';
    final oldName = _renameObjectName;
    switch (_renameType) {
      case RenameTarget.database:
        return 'Renaming a database is not supported by this connection.';
      case RenameTarget.schema:
        return 'Renaming a schema is not supported by this connection.';
      case RenameTarget.view:
        return 'Renaming a view is not supported by this connection.';
      case RenameTarget.table:
        if (oldName == null) return 'No table selected.';
        _runAsync(
          () => databaseEngine.renameTable(
            _renameDbName,
            _renameSchemaName ?? 'public',
            oldName,
            newName,
          ),
          'Rename table',
        );
        setState(() {
          for (final tab in _openTabs) {
            if (!tab.isFunctionTab &&
                tab.dbName == _renameDbName &&
                tab.schemaName == _renameSchemaName &&
                tab.tableName == oldName) {
              tab.tableName = newName;
            }
          }
          if (_selectedDbName == _renameDbName &&
              _selectedSchemaName == _renameSchemaName &&
              _selectedTableName == oldName) {
            _selectedTableName = newName;
          }
        });
        return null;
    }
  }

  void _openDropDb(String dbName) {
    setState(() {
      _dropDbName = dbName;
      _isDropDbModalOpen = true;
    });
  }

  void _confirmDropDb() {
    final dropped = _dropDbName;
    _runAsync(() => databaseEngine.dropDatabase(dropped), 'Drop database');
    setState(() {
      _isDropDbModalOpen = false;
      _closeTabsMatching((tab) => tab.dbName == dropped);
      if (_openTabs.isEmpty) {
        final first = databaseEngine
            .getDatabases()
            .where((db) => db.name != dropped)
            .firstOrNull;
        final schema = first?.schemaList.firstOrNull;
        final table = schema?.tableList.firstOrNull;
        if (first != null && schema != null && table != null) {
          _openTableTab(first.name, schema.name, table.name);
        }
      }
    });
  }

  void _openDropTable(
    String db,
    String schema,
    String table, {
    bool isView = false,
  }) {
    final target = databaseEngine.getTable(db, schema, table);
    setState(() {
      _dropTableDb = db;
      _dropTableSchema = schema;
      _dropTableName = table;
      _dropTableIsView = isView;
      _dropTableRowCount = target?.rows.length ?? 0;
      _dropTableIndexesCount = target?.indexes.length ?? 0;
      _isDropTableModalOpen = true;
    });
  }

  void _confirmDropTable() {
    final db = _dropTableDb;
    final schema = _dropTableSchema;
    final table = _dropTableName;
    _runAsync(
      () => databaseEngine.dropTable(db, schema, table),
      'Drop ${_dropTableIsView ? 'view' : 'table'}',
    );
    setState(() {
      _isDropTableModalOpen = false;
      // A function tab can share the name but is not affected by dropping a
      // table/view.
      _closeTabsMatching(
        (tab) => !tab.isFunctionTab && tab.isSameTarget(db, schema, table),
      );
    });
  }

  void _confirmDropIndex() {
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    final name = _dropIndexName;
    _runAsync(() async {
      await databaseEngine.dropIndex(db, schema, table, name);
    }, 'Drop index');
    setState(() => _isDropIndexModalOpen = false);
  }

  void _confirmDropPartition() {
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    final name = _dropPartitionName;
    _runAsync(() async {
      await databaseEngine.dropPartition(db, schema, table, name);
    }, 'Drop partition');
    setState(() => _isDropPartitionModalOpen = false);
  }

  void _openCreatePartition() {
    setState(() {
      _editingPartition = null;
      _isPartitionModalOpen = true;
    });
  }

  void _openRenamePartition(SqlPartition partition) {
    setState(() {
      _editingPartition = partition;
      _isPartitionModalOpen = true;
    });
  }

  void _openAddColumn() {
    setState(() {
      _editingColumn = null;
      _isColumnModalOpen = true;
    });
  }

  void _openEditColumn(SqlColumn column) {
    setState(() {
      _editingColumn = column;
      _isColumnModalOpen = true;
    });
  }

  void _requestColumnChange(SqlColumnChange change) {
    setState(() {
      _isColumnModalOpen = false;
      _pendingColumnChange = change;
    });
  }

  void _closeColumnConfirmation() =>
      setState(() => _pendingColumnChange = null);

  void _confirmColumnChange() {
    final change = _pendingColumnChange;
    if (change == null) return;
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    final dialect = _activeDialect;
    setState(() => _pendingColumnChange = null);
    _runAsync(() async {
      await databaseEngine.applyColumnChange(db, schema, table, change);
      if (mounted) setState(() {});
    }, '${dialect.label} structure change');
  }

  // ---------------------------------------------------------------------------
  // Row CRUD
  // ---------------------------------------------------------------------------

  void _openInsertRow() {
    if (_currentTable?.canInsert != true) return;
    setState(() {
      _editingRow = null;
      _clonedRow = null;
      _isRowModalOpen = true;
    });
  }

  void _openEditRow(SqlRow row) {
    if (_currentTable?.canEdit != true) return;
    setState(() {
      _clonedRow = null;
      _editingRow = row;
      _isRowModalOpen = true;
    });
  }

  String? _handleInsertRow(Map<String, dynamic> values) {
    if (_selectedDbName.isEmpty || _selectedTableName.isEmpty) {
      return 'No table selected.';
    }
    // Inserting only needs a writable table; a primary key is what row edits
    // and deletes need, not the write itself.
    if (_currentTable?.canInsert != true) {
      return 'This view is read-only.';
    }
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    try {
      if (_editingRow != null && _clonedRow == null) {
        final id = _editingRow!.id;
        if (id.isEmpty) return 'This row has no primary key and is read-only.';
        _runAsync(
          () => databaseEngine
              .updateRow(db, schema, table, id, values)
              .then((_) => _reloadRowsPage()),
          'Update row',
        );
      } else {
        _runAsync(
          () => databaseEngine
              .insertRow(db, schema, table, values)
              .then((_) => _reloadRowsPage()),
          'Insert row',
        );
      }
    } catch (err) {
      return '$err';
    }
    setState(() {
      _editingRow = null;
      _clonedRow = null;
    });
    return null;
  }

  void _handleCloneRow(SqlRow row) {
    if (_currentTable?.canEdit != true) return;
    setState(() {
      _editingRow = null;
      // A clone has no id: the modal inserts a row with a fresh primary key.
      _clonedRow = SqlRow('', Map<String, dynamic>.from(row.data));
      _isRowModalOpen = true;
    });
  }

  void _requestDeleteRow(String rowId, SqlRow? row) {
    if (_currentTable?.canEdit != true) return;
    final target = row ??
        databaseEngine
            .getTable(_selectedDbName, _selectedSchemaName, _selectedTableName)
            ?.rows
            .where((r) => r.id == rowId)
            .firstOrNull;
    setState(() {
      _deleteRowId = rowId;
      _deleteRowTarget = target;
      _isDeleteRowModalOpen = true;
    });
  }

  void _confirmDeleteRow() {
    if (_currentTable?.canEdit != true) return;
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    final id = _deleteRowId;
    _runAsync(
      () => databaseEngine
          .deleteRow(db, schema, table, id)
          .then((_) => _reloadRowsPage()),
      'Delete row',
    );
    setState(() {
      _isDeleteRowModalOpen = false;
      _deleteRowTarget = null;
      _deleteRowId = '';
    });
  }

  void _handleUpdateRow(String rowId, Map<String, dynamic> values) {
    if (_selectedDbName.isEmpty || _selectedTableName.isEmpty) return;
    if (_currentTable?.canEdit != true) return;
    _runAsync(
      () => databaseEngine
          .updateRow(
            _selectedDbName,
            _selectedSchemaName,
            _selectedTableName,
            rowId,
            values,
          )
          .then((_) => _reloadRowsPage()),
      'Update row',
    );
  }

  void _openImportExport(ImportExportMode mode) {
    setState(() {
      _importExportMode = mode;
      _exportedQueryRows = null;
      _exportedQueryTitle = null;
      _exportedRowsTableName = null;
      _isImportExportModalOpen = true;
    });
  }

  /// Asks whether to export the visible page or every row of the result.
  void _requestExportResult(SqlQueryResult result) {
    setState(() {
      _exportScopeFromRows = false;
      _exportScopePageRows = null;
      _exportScopeResult = result;
      _exportScopeError = null;
      _isExportingAll = false;
      _isExportScopeModalOpen = true;
    });
  }

  /// The Rows view's Export action: the same page-or-everything choice a Query
  /// tab result offers, scoped to the table the rows came from.
  void _requestRowsExport(SqlQueryResult result, List<SqlRow> pageRows) {
    setState(() {
      _exportScopeFromRows = true;
      _exportScopePageRows = pageRows;
      _exportScopeResult = result;
      _exportScopeError = null;
      _isExportingAll = false;
      _isExportScopeModalOpen = true;
    });
  }

  void _exportCurrentResultPage() {
    final result = _exportScopeResult;
    if (result == null) return;
    final fromRows = _exportScopeFromRows;
    final rows = fromRows ? (_exportScopePageRows ?? result.rows) : result.rows;
    setState(() => _isExportScopeModalOpen = false);
    _openExportRows(
      rows,
      title: fromRows
          ? 'Export Table "$_selectedTableName" (current page)'
          : 'Export Result',
      tableName: fromRows ? _selectedTableName : null,
    );
  }

  /// Re-runs the last statement without the per-page cap and exports it all.
  ///
  /// There is no row-count feedback while the server works, so the scope modal
  /// shows an indeterminate progress bar instead of a fake percentage.
  void _exportAllResultRows() {
    if (_exportScopeFromRows) {
      _exportAllRowsFromTable();
      return;
    }
    final tab = _activeCollectionTab;
    final sql = tab?.lastSql;
    if (sql == null || tab == null) {
      setState(() => _exportScopeError = 'Run the statement before exporting.');
      return;
    }
    setState(() {
      _isExportingAll = true;
      _exportScopeError = null;
    });
    unawaited(() async {
      try {
        final everything = await databaseEngine.executeSql(
          sql,
          db: tab.dbName,
          schema: tab.schemaName,
        );
        if (!mounted) return;
        if (everything.message != null && everything.rows.isEmpty) {
          setState(() {
            _isExportingAll = false;
            _exportScopeError = everything.message;
          });
          return;
        }
        setState(() {
          _isExportingAll = false;
          _isExportScopeModalOpen = false;
        });
        _openExportRows(everything.rows, title: 'Export Result (all rows)');
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _isExportingAll = false;
          _exportScopeError = error.toString();
        });
      }
    }());
  }

  /// Rows-view "everything": read every row that matches the query bar's filter
  /// and sort, without the page window, then export it.
  void _exportAllRowsFromTable() {
    final db = _selectedDbName;
    final schema = _selectedSchemaName;
    final table = _selectedTableName;
    if (table.isEmpty) {
      setState(() => _exportScopeError = 'Open a table before exporting.');
      return;
    }
    setState(() {
      _isExportingAll = true;
      _exportScopeError = null;
    });
    unawaited(() async {
      try {
        final everything = await databaseEngine.executeSql(
          buildSelectAllSql(
            dialect: _activeDialect,
            database: db,
            schema: schema,
            table: table,
            where: _queryOptions.where,
            orderBy: _queryOptions.orderBy,
          ),
          db: db,
          schema: schema,
        );
        if (!mounted) return;
        if (everything.message != null && everything.rows.isEmpty) {
          setState(() {
            _isExportingAll = false;
            _exportScopeError = everything.message;
          });
          return;
        }
        setState(() {
          _isExportingAll = false;
          _isExportScopeModalOpen = false;
        });
        _openExportRows(
          everything.rows,
          title: 'Export Table "$table" (all rows)',
          tableName: table,
        );
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _isExportingAll = false;
          _exportScopeError = error.toString();
        });
      }
    }());
  }

  void _openExportRows(
    List<SqlRow> rows, {
    required String title,
    String? tableName,
  }) {
    setState(() {
      _importExportMode = ImportExportMode.export;
      _exportedQueryRows = rows;
      _exportedQueryTitle = title;
      _exportedRowsTableName = tableName;
      _isImportExportModalOpen = true;
    });
  }

  void _openInQuery(String sql) {
    setState(() {
      _pendingSql = sql;
      _activeTab = 'sql';
    });
  }

  /// Opens a new tab on the Query section.
  ///
  /// The Query tab already provides the editor, Run, paged results and export,
  /// so the former docked SQL prompt (and its shell interpreter) is gone: this
  /// gives the same capability with the full result grid.
  void _openSqlTab() {
    // Default to the selected table's database; with nothing selected, fall
    // back to the first database in the sidebar. A table is optional: the
    // tab's picker can change the database and the editor accepts any SQL.
    var db = _selectedDbName;
    if (databaseEngine.getDatabase(db) == null) {
      db = databaseEngine.getDatabases().firstOrNull?.name ?? '';
    }
    if (db.isEmpty) return;
    final database = databaseEngine.getDatabase(db);
    var schema = db == _selectedDbName ? _selectedSchemaName : '';
    var table = db == _selectedDbName ? _selectedTableName : '';
    if (schema.isEmpty || database?.schema(schema) == null) {
      schema = database?.schemaList.firstOrNull?.name ?? '';
    }
    if (table.isEmpty || database?.schema(schema)?.tables[table] == null) {
      table = database?.schema(schema)?.tableList.firstOrNull?.name ?? '';
    }
    _saveActiveTabState();
    _openTabs.add(
      CollectionTab(
        dbName: db,
        schemaName: schema,
        tableName: table,
        activeSection: 'sql',
        isSqlTab: true,
      ),
    );
    setState(() {
      _pendingSql = null;
      _activateTabIndex(_openTabs.length - 1);
    });
    _loadTableData(db, schema, table);
  }

  /// Points the active SQL tab at another database.
  ///
  /// Keeps the current schema/table when they exist in that database, else
  /// falls back to its first schema/table. The typed SQL is untouched.
  void _selectSqlDatabase(String name) {
    final tab = _activeCollectionTab;
    final database = databaseEngine.getDatabase(name);
    if (database == null) return;
    var schema = tab?.schemaName ?? '';
    if (schema.isEmpty || database.schema(schema) == null) {
      schema = database.schemaList.firstOrNull?.name ?? '';
    }
    var table = tab?.tableName ?? '';
    if (table.isEmpty || database.schema(schema)?.tables[table] == null) {
      table = database.schema(schema)?.tableList.firstOrNull?.name ?? '';
    }
    setState(() {
      tab
        ?..dbName = name
        ..schemaName = schema
        ..tableName = table;
      _selectedDbName = name;
      _selectedSchemaName = schema;
      _selectedTableName = table;
    });
  }

  /// The active tab, when there is one.
  CollectionTab? get _activeCollectionTab =>
      (_activeTabIndex >= 0 && _activeTabIndex < _openTabs.length)
          ? _openTabs[_activeTabIndex]
          : null;

  /// True while a standalone SQL tab is active (no section tabs).
  bool get _isSqlTab => _activeCollectionTab?.isSqlTab ?? false;

  /// True while a stored-function tab is active (definition only).
  bool get _isFunctionTab => _activeCollectionTab?.isFunctionTab ?? false;

  CompassTheme get _theme => CompassTheme.palette(_themeVariant);

  SqlTable? get _currentTable => databaseEngine.getTable(
        _selectedDbName,
        _selectedSchemaName,
        _selectedTableName,
      );

  late final OverlayEntry _shellEntry = OverlayEntry(builder: _buildShell);

  Widget _buildShell(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isTouchPlatform = CompassDensity.isTouchPrimaryPlatform;
        final isDesktop = constraints.maxWidth >=
            CompassDensity.desktopBreakpointFor(isTouchPlatform);
        _isTouchLayout = !isDesktop;
        _windowWidth = constraints.maxWidth;

        final service = databaseEngine;
        final dbs = service.getDatabases();
        final activeDb = service.getDatabase(_selectedDbName);
        final activeSchema = activeDb?.schema(_selectedSchemaName);
        final activeTable = activeSchema?.tables[_selectedTableName];
        final rows = activeTable?.rows ?? const <SqlRow>[];
        final isTableLoading = activeTable != null &&
            activeTable.isLoading &&
            activeTable.rows.isEmpty;
        // A live service already returned exactly the requested page, so the
        // mirror must not be paged again (that applied the OFFSET twice and
        // made Next/Previous look broken). The sample engine keeps the whole
        // table in memory, so it is paged here.
        final queryResult = _liveService != null && activeTable != null
            ? SqlQueryResult(
                rows: rows,
                totalCount: activeTable.rowCount ?? rows.length,
                columns: activeTable.columns,
                // The mirror holds the last server page; report how long
                // fetching it took instead of re-timing a memory read.
                executionTimeMs: activeTable.lastQueryMs,
              )
            : service.findRows(
                _selectedDbName,
                _selectedSchemaName,
                _selectedTableName,
                _queryOptions,
              );
        final pageRows = _queryOptions.orderBy.trim().isEmpty
            ? (List<SqlRow>.from(queryResult.rows)
              ..sort(
                (a, b) => a.id.toLowerCase().compareTo(b.id.toLowerCase()),
              ))
            : queryResult.rows;

        final appShell = Container(
          color: _theme.bgApp,
          child: Stack(
            children: [
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CompassHeader(
                        connection: _connection,
                        showResetSample: _liveService == null,
                        onOpenConnectModal: () {
                          setState(() => _isConnectModalOpen = true);
                        },
                        onDisconnect: _handleDisconnect,
                        onResetData: _handleResetData,
                        onOpenSqlTab: _openSqlTab,
                        themeVariant: _themeVariant,
                        onSelectTheme: _selectTheme,
                        onToggleMobileSidebar: () {
                          setState(
                            () => _isMobileSidebarOpen = !_isMobileSidebarOpen,
                          );
                        },
                        isMobile: !isDesktop,
                        onOpenActions: () {
                          setState(() => _isHeaderActionsOpen = true);
                        },
                        onReportBug: () {
                          unawaited(_handleReportBug());
                        },
                        onShowEula: () {
                          setState(() => _isEulaModalOpen = true);
                        },
                        onShowPrivacyPolicy: () {
                          setState(() => _isPrivacyPolicyModalOpen = true);
                        },
                        onShowAbout: () {
                          setState(() => _isAboutModalOpen = true);
                        },
                        onShowWelcome: _showOnboarding,
                      ),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (isDesktop || _isMobileSidebarOpen)
                              CompassSidebar(
                                databases: dbs,
                                selectedDb: _selectedDbName,
                                selectedSchema: _selectedSchemaName,
                                selectedTable: _selectedTableName,
                                dialect: _activeDialect,
                                onOpenTable: (db, schema, table) {
                                  setState(() {
                                    _openTableTab(db, schema, table);
                                    _isMobileSidebarOpen = false;
                                  });
                                },
                                onOpenFunction: (db, schema, function) {
                                  setState(() {
                                    _openFunctionTab(db, schema, function);
                                    _isMobileSidebarOpen = false;
                                  });
                                },
                                onExpandDatabase: (db) async {
                                  await databaseEngine.loadDatabase(db);
                                  if (mounted) setState(() {});
                                },
                                onRefresh: () => setState(() {}),
                                onCreateDatabase: (_) => _openCreateDb(),
                                onCreateTable: (db, schema) =>
                                    _openCreateTable(db, schema),
                                onRenameDatabase: _openRenameDb,
                                onRenameTable: (db, schema, table, _) =>
                                    _openRenameTable(db, schema, table),
                                onDropDatabase: _openDropDb,
                                onDropTable: (db, schema, table) =>
                                    _openDropTable(db, schema, table),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_openTabs.isNotEmpty)
                                    CollectionTabBar(
                                      tabs: _openTabs,
                                      activeIndex: _activeTabIndex,
                                      onSelect: (index) {
                                        setState(
                                          () => _activateTabIndex(index),
                                        );
                                      },
                                      onClose: (index) {
                                        setState(() => _removeTabAt(index));
                                      },
                                    ),
                                  if (_activeTabIndex >= 0 &&
                                      !_isSqlTab &&
                                      !_isFunctionTab)
                                    _buildTableHeader(
                                      activeTable,
                                      queryResult,
                                      pageRows,
                                    ),
                                  if (_activeTabIndex >= 0 &&
                                      _activeTab == 'rows')
                                    CompassQueryBar(
                                      options: _queryOptions,
                                      onChangeOptions: (updated) {
                                        setState(
                                          () => _queryOptions = updated,
                                        );
                                      },
                                      onExecute: () {
                                        _loadTableData(
                                          _selectedDbName,
                                          _selectedSchemaName,
                                          _selectedTableName,
                                          force: true,
                                        );
                                        setState(() {});
                                      },
                                      onReset: () {
                                        setState(
                                          () => _queryOptions =
                                              const SqlQueryOptions(),
                                        );
                                      },
                                      isOptionsExpanded:
                                          _isQueryOptionsExpanded,
                                      onToggleOptions: (expanded) {
                                        setState(
                                          () => _isQueryOptionsExpanded =
                                              expanded,
                                        );
                                      },
                                      onOpenOverflow: () {
                                        setState(
                                          () => _isQueryActionsOpen = true,
                                        );
                                      },
                                      isTouch: _isTouchLayout,
                                      executionTimeMs:
                                          queryResult.executionTimeMs,
                                      totalResultsCount: queryResult.totalCount,
                                      isLoading: isTableLoading,
                                    ),
                                  if (_activeTabIndex >= 0 &&
                                      _activeTab == 'rows')
                                    _buildRowsPagination(
                                      queryResult,
                                      isLoading: isTableLoading || _rowsLoading,
                                    ),
                                  Expanded(
                                    child: Container(
                                      color: _theme.bgApp,
                                      child: _activeTab == 'rows'
                                          ? _buildActiveTabView(
                                              activeTable,
                                              pageRows,
                                            )
                                          : SingleChildScrollView(
                                              padding: const EdgeInsets.all(
                                                16.0,
                                              ),
                                              child: _buildActiveTabView(
                                                activeTable,
                                                pageRows,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ConnectionModal(
                isOpen: _isConnectModalOpen,
                onClose: () {
                  setState(() => _isConnectModalOpen = false);
                },
                savedConnections: _savedConnections,
                onConnect: _handleConnectProfile,
                onSaveConnection: _handleSaveConnection,
                onDeleteConnection: _handleDeleteConnection,
                onConnectSampleData: _handleConnectSampleData,
                onTestConnection: _handleTestConnection,
              ),
              CreateDatabaseModal(
                isOpen: _isCreateDbModalOpen,
                onClose: () => setState(() => _isCreateDbModalOpen = false),
                onCreated: _handleCreateDb,
              ),
              CreateCollectionModal(
                isOpen: _isCreateTableModalOpen,
                onClose: () => setState(() => _isCreateTableModalOpen = false),
                databases: dbs,
                targetDbName: _createTableDb,
                targetSchemaName: _createTableSchema,
                onCreated: _handleCreateTable,
              ),
              CreateIndexModal(
                isOpen: _isCreateIndexModalOpen,
                onClose: () => setState(() => _isCreateIndexModalOpen = false),
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                onCreated: () => setState(() {}),
              ),
              ColumnModal(
                isOpen: _isColumnModalOpen,
                onClose: () => setState(() => _isColumnModalOpen = false),
                onRequestConfirm: _requestColumnChange,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                dialect: _activeDialect,
                original: _editingColumn,
                existingNames: activeTable?.columns
                        .map((column) => column.name)
                        .toList() ??
                    const <String>[],
              ),
              ColumnSqlConfirmationModal(
                isOpen: _pendingColumnChange != null,
                change: _pendingColumnChange,
                dialect: _activeDialect,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                onConfirm: _confirmColumnChange,
                onCancel: _closeColumnConfirmation,
              ),
              RenameModal(
                isOpen: _isRenameModalOpen,
                onClose: () => setState(() => _isRenameModalOpen = false),
                type: _renameType,
                dbName: _renameDbName,
                schemaName: _renameSchemaName,
                objectName: _renameObjectName,
                onRename: _handleRename,
              ),
              DropDatabaseModal(
                isOpen: _isDropDbModalOpen,
                onClose: () => setState(() => _isDropDbModalOpen = false),
                onConfirm: _confirmDropDb,
                dbName: _dropDbName,
                tableCount:
                    databaseEngine.getDatabase(_dropDbName)?.allTables.length ??
                        0,
              ),
              DropCollectionModal(
                isOpen: _isDropTableModalOpen,
                onClose: () => setState(() => _isDropTableModalOpen = false),
                onConfirm: _confirmDropTable,
                dbName: _dropTableDb,
                schemaName: _dropTableSchema,
                tableName: _dropTableName,
                rowCount: _dropTableRowCount,
                indexesCount: _dropTableIndexesCount,
                isView: _dropTableIsView,
              ),
              DropIndexModal(
                isOpen: _isDropIndexModalOpen,
                onClose: () => setState(() => _isDropIndexModalOpen = false),
                onConfirm: _confirmDropIndex,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                indexName: _dropIndexName,
              ),
              PartitionModal(
                isOpen: _isPartitionModalOpen,
                onClose: () => setState(() => _isPartitionModalOpen = false),
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                dialect: _activeDialect,
                original: _editingPartition,
                onSaved: () => setState(() {}),
              ),
              DropPartitionModal(
                isOpen: _isDropPartitionModalOpen,
                onClose: () =>
                    setState(() => _isDropPartitionModalOpen = false),
                onConfirm: _confirmDropPartition,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                partitionName: _dropPartitionName,
              ),
              EulaModal(
                isOpen: _isEulaModalOpen,
                onClose: () => setState(() => _isEulaModalOpen = false),
              ),
              PrivacyPolicyModal(
                isOpen: _isPrivacyPolicyModalOpen,
                onClose: () =>
                    setState(() => _isPrivacyPolicyModalOpen = false),
              ),
              AboutModal(
                isOpen: _isAboutModalOpen,
                onClose: () => setState(() => _isAboutModalOpen = false),
              ),
              DeleteDocumentModal(
                isOpen: _isDeleteRowModalOpen,
                onClose: () => setState(() => _isDeleteRowModalOpen = false),
                onConfirm: _confirmDeleteRow,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _selectedTableName,
                rowId: _deleteRowId,
                primaryKey: activeTable?.primaryKey ?? 'id',
                row: _deleteRowTarget,
              ),
              InsertDocumentModal(
                isOpen: _isRowModalOpen,
                onClose: () => setState(() {
                  _isRowModalOpen = false;
                  _clonedRow = null;
                }),
                onInsert: _handleInsertRow,
                initialRow: _editingRow ?? _clonedRow,
                primaryKey: activeTable?.primaryKey ?? 'id',
                // Drives the form fields, so they mirror this table's columns.
                table: activeTable,
                isClone: _clonedRow != null,
              ),
              ExportScopeModal(
                isOpen: _isExportScopeModalOpen,
                onClose: () => setState(() => _isExportScopeModalOpen = false),
                rowsView: _exportScopeFromRows,
                pageRowCount: _exportScopeResult?.rows.length ?? 0,
                totalCount: _exportScopeResult?.totalCount ?? 0,
                totalIsExact: _exportScopeResult?.totalIsExact ?? true,
                canExportAll: _exportScopeFromRows
                    ? _selectedTableName.isNotEmpty
                    : _activeCollectionTab?.lastSql != null,
                isRunning: _isExportingAll,
                error: _exportScopeError,
                onExportPage: _exportCurrentResultPage,
                onExportAll: _exportAllResultRows,
              ),
              ImportExportModal(
                isOpen: _isImportExportModalOpen,
                onClose: () => setState(() => _isImportExportModalOpen = false),
                mode: _importExportMode,
                dbName: _selectedDbName,
                schemaName: _selectedSchemaName,
                tableName: _exportedQueryRows == null
                    ? _selectedTableName
                    : (_exportedRowsTableName ?? 'query_result'),
                rows: _exportedQueryRows ?? rows,
                dialect: _activeDialect,
                exportTitle: _exportedQueryTitle,
                onImportComplete: () {
                  _loadTableData(
                    _selectedDbName,
                    _selectedSchemaName,
                    _selectedTableName,
                    force: true,
                  );
                  setState(() {});
                },
              ),
              CompassActionSheet(
                isOpen: _isHeaderActionsOpen,
                title: 'Actions',
                onClose: () => setState(() => _isHeaderActionsOpen = false),
                items: [
                  CompassActionSheetItem(
                    label: 'Change connection',
                    svg: CompassSvgIcons.zap,
                    onTap: () {
                      setState(() => _isConnectModalOpen = true);
                    },
                  ),
                  if (_liveService == null)
                    CompassActionSheetItem(
                      label: 'Reset sample data',
                      svg: CompassSvgIcons.rotateCcw,
                      onTap: _handleResetData,
                    ),
                  CompassActionSheetItem(
                    label: 'Open SQL tab',
                    svg: CompassSvgIcons.code,
                    onTap: _openSqlTab,
                  ),
                  if (_connection != null)
                    CompassActionSheetItem(
                      label: 'Disconnect',
                      svg: CompassSvgIcons.close,
                      destructive: true,
                      onTap: _handleDisconnect,
                    ),
                  CompassActionSheetItem(
                    label: 'Dark themes',
                    svg: CompassSvgIcons.moon,
                    isSectionHeader: true,
                    onTap: () {},
                  ),
                  for (final variant in CompassThemeVariant.values.where(
                    (variant) => variant.isDark,
                  ))
                    CompassActionSheetItem(
                      label: variant.label,
                      svg: _themeVariant == variant
                          ? CompassSvgIcons.check
                          : CompassSvgIcons.moon,
                      color: _themeVariant == variant ? _theme.accent : null,
                      onTap: () => _selectTheme(variant),
                    ),
                  CompassActionSheetItem(
                    label: 'Light themes',
                    svg: CompassSvgIcons.sun,
                    isSectionHeader: true,
                    onTap: () {},
                  ),
                  for (final variant in CompassThemeVariant.values.where(
                    (variant) => !variant.isDark,
                  ))
                    CompassActionSheetItem(
                      label: variant.label,
                      svg: _themeVariant == variant
                          ? CompassSvgIcons.check
                          : CompassSvgIcons.sun,
                      color: _themeVariant == variant ? _theme.accent : null,
                      onTap: () => _selectTheme(variant),
                    ),
                  CompassActionSheetItem(
                    label: 'Report Bug',
                    svg: CompassSvgIcons.activity,
                    onTap: () {
                      setState(() => _isHeaderActionsOpen = false);
                      unawaited(_handleReportBug());
                    },
                  ),
                  CompassActionSheetItem(
                    label: 'EULA',
                    svg: CompassSvgIcons.file,
                    onTap: () {
                      setState(() {
                        _isHeaderActionsOpen = false;
                        _isEulaModalOpen = true;
                      });
                    },
                  ),
                  CompassActionSheetItem(
                    label: 'Privacy Policy',
                    svg: CompassSvgIcons.shieldCheck,
                    onTap: () {
                      setState(() {
                        _isHeaderActionsOpen = false;
                        _isPrivacyPolicyModalOpen = true;
                      });
                    },
                  ),
                  CompassActionSheetItem(
                    label: 'Show Welcome Screen',
                    svg: CompassSvgIcons.rusa,
                    onTap: () {
                      setState(() => _isHeaderActionsOpen = false);
                      _showOnboarding();
                    },
                  ),
                  CompassActionSheetItem(
                    label: 'About',
                    svg: CompassSvgIcons.key,
                    onTap: () {
                      setState(() {
                        _isHeaderActionsOpen = false;
                        _isAboutModalOpen = true;
                      });
                    },
                  ),
                ],
              ),
              CompassActionSheet(
                isOpen: _isQueryActionsOpen,
                title: 'Query actions',
                onClose: () => setState(() => _isQueryActionsOpen = false),
                items: [
                  CompassActionSheetItem(
                    label: _isQueryOptionsExpanded
                        ? 'Hide options'
                        : 'Options (columns, order, offset, limit)',
                    svg: CompassSvgIcons.sliders,
                    onTap: () {
                      setState(() {
                        _isQueryOptionsExpanded = !_isQueryOptionsExpanded;
                      });
                    },
                  ),
                  CompassActionSheetItem(
                    label: 'Reset query',
                    svg: CompassSvgIcons.rotateCcw,
                    onTap: () {
                      setState(() => _queryOptions = const SqlQueryOptions());
                      _reloadRowsPage();
                    },
                  ),
                ],
              ),
              if (_eulaAccepted == null)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                    child: ColoredBox(color: _theme.bgApp),
                  ),
                )
              else
                OnboardingModal(
                  isOpen: _isOnboardingOpen,
                  needsEulaConsent: _eulaAccepted != true,
                  initialDontShowAgain: _onboardingDone,
                  onSelectTheme: _selectTheme,
                  onFinish: _finishOnboarding,
                ),
            ],
          ),
        );

        return CompassDensity.forWidth(
          width: constraints.maxWidth,
          child: appShell,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget content = Directionality(
      textDirection: TextDirection.ltr,
      child: TapRegionSurface(
        child: Overlay(
          key: _overlayKey,
          clipBehavior: Clip.none,
          initialEntries: <OverlayEntry>[_shellEntry],
        ),
      ),
    );

    if (MediaQuery.maybeOf(context) == null) {
      final view = View.maybeOf(context);
      if (view != null) {
        content = MediaQuery.fromView(view: view, child: content);
      } else {
        content = MediaQuery(data: const MediaQueryData(), child: content);
      }
    }

    final unscaledContent = content;
    content = Builder(
      builder: (context) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 0.8,
              maxScaleFactor: 1.3,
            ),
          ),
          child: unscaledContent,
        );
      },
    );

    content = CompassTheme(variant: _themeVariant, child: content);

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness:
          _themeVariant.isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness:
          _themeVariant.isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: _theme.bgApp,
      systemNavigationBarIconBrightness:
          _themeVariant.isDark ? Brightness.light : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: content,
    );
  }

  Widget _buildTableHeader(
    SqlTable? activeTable,
    SqlQueryResult queryResult,
    List<SqlRow> pageRows,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        border: Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 12.0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      CompassSvg(
                        svgString: CompassSvgIcons.database,
                        size: 15.0,
                        color: _theme.accent,
                      ),
                      const SizedBox(width: 6.0),
                      Flexible(
                        child: Text(
                          _selectedDbName,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: CompassTypography.header(
                            color: _theme.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      Text(
                        '>',
                        style: CompassTypography.caption(
                          color: _theme.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      Flexible(
                        child: Text(
                          _selectedSchemaName,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: CompassTypography.caption(
                            color: _theme.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      Text(
                        '>',
                        style: CompassTypography.caption(
                          color: _theme.textMuted,
                        ),
                      ),
                      const SizedBox(width: 8.0),
                      CompassSvg(
                        svgString: CompassSvgIcons.table,
                        size: 15.0,
                        color: _theme.textSecondary,
                      ),
                      const SizedBox(width: 6.0),
                      Flexible(
                        child: Text(
                          _selectedTableName,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: CompassTypography.title(
                            color: _theme.textPrimary,
                          ),
                        ),
                      ),
                      if (!_isTouchLayout) ...[
                        const SizedBox(width: 8.0),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.0,
                            vertical: 2.0,
                          ),
                          decoration: BoxDecoration(
                            color: _theme.bgSubtle,
                            borderRadius: BorderRadius.circular(4.0),
                            border: Border.all(
                              color: _theme.border,
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            '${activeTable?.rows.length ?? 0} rows',
                            style: CompassTypography.caption(
                              color: _theme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8.0,
                  runSpacing: 6.0,
                  children: [
                    if (activeTable != null) ...[
                      _buildHeaderAction(
                        svg: CompassSvgIcons.plus,
                        label: 'New Table',
                        iconColor: _theme.accent,
                        onTap: () => _openCreateTable(
                          _selectedDbName,
                          _selectedSchemaName,
                        ),
                      ),
                      _buildHeaderAction(
                        svg: CompassSvgIcons.pencil,
                        label:
                            activeTable.isView ? 'Rename View' : 'Rename Table',
                        iconColor: _theme.accent,
                        onTap: () => _openRenameTable(
                          _selectedDbName,
                          _selectedSchemaName,
                          _selectedTableName,
                          isView: activeTable.isView,
                        ),
                      ),
                      _buildHeaderAction(
                        svg: CompassSvgIcons.trash,
                        label: activeTable.isView ? 'Drop View' : 'Drop Table',
                        iconColor: _theme.textMuted,
                        onTap: () => _openDropTable(
                          _selectedDbName,
                          _selectedSchemaName,
                          _selectedTableName,
                          isView: activeTable.isView,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(left: 16.0),
                  child: Row(
                    children: [
                      _buildTab('rows', 'Rows', CompassSvgIcons.table),
                      _buildTab('sql', 'Query', CompassSvgIcons.code),
                      _buildTab(
                        'structure',
                        'Structure',
                        CompassSvgIcons.layers,
                      ),
                      if (activeTable != null && !activeTable.isView) ...[
                        _buildTab(
                          'relations',
                          'Relations',
                          CompassSvgIcons.layers,
                        ),
                        _buildTab('indexes', 'Indexes', CompassSvgIcons.key),
                        _buildTab('triggers', 'Triggers', CompassSvgIcons.zap),
                        if (_activeDialect != SqlDialect.sqlServer)
                          _buildTab(
                            'partitions',
                            'Partitions',
                            CompassSvgIcons.layers,
                          ),
                      ] else
                        _buildTab('indexes', 'Indexes', CompassSvgIcons.key),
                      if (activeTable != null)
                        _buildTab('ddl', 'Show DDL', CompassSvgIcons.code),
                    ],
                  ),
                ),
              ),
              if (_activeTab == 'rows' && activeTable != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Row(
                    children: [
                      _buildRowsAction(activeTable),
                      const SizedBox(width: 8.0),
                      _buildHeaderAction(
                        svg: CompassSvgIcons.upload,
                        label: 'Import',
                        iconColor: _theme.textMuted,
                        onTap: () => _openImportExport(ImportExportMode.import),
                      ),
                      const SizedBox(width: 8.0),
                      _buildHeaderAction(
                        svg: CompassSvgIcons.download,
                        label: 'Export',
                        iconColor: _theme.textMuted,
                        // Same page-or-everything choice the Query tab offers;
                        // this used to dump the mirror (every table row,
                        // ignoring the filter) or only the loaded page.
                        onTap: () => _requestRowsExport(queryResult, pageRows),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRowsAction(SqlTable activeTable) {
    final action = _buildInsertAction(activeTable);
    if (activeTable.isView) {
      return _readOnlyBadge('Read-Only View');
    }
    if (activeTable.hasPrimaryKey) return action;
    // A table with no primary key can still take INSERTs; only row edit/delete
    // need a row identity. Offer the button and label the limitation.
    if (_isTouchLayout) return action;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        action,
        const SizedBox(width: 8.0),
        _readOnlyBadge('Rows Not Editable'),
      ],
    );
  }

  Widget _buildInsertAction(SqlTable activeTable) {
    if (activeTable.isView) {
      const label = 'Read-Only View';
      if (_isTouchLayout) {
        return CompassIconButton(
          svgString: CompassSvgIcons.eye,
          onTap: () {},
          size: 15.0,
          padding: 8.0,
          color: CompassColors.warningAmber,
          semanticLabel: label,
        );
      }
      return _readOnlyBadge(label);
    }
    if (_isTouchLayout) {
      return CompassIconButton(
        svgString: CompassSvgIcons.plus,
        onTap: _openInsertRow,
        size: 15.0,
        padding: 8.0,
        color: _theme.accent,
        semanticLabel: 'Insert row',
      );
    }
    return CompassPrimaryButton(
      label: 'Insert Row',
      iconSvg: CompassSvgIcons.plus,
      onTap: _openInsertRow,
    );
  }

  /// Quiet amber chip stating why row edit/delete is unavailable.
  Widget _readOnlyBadge(String label) {
    final badge = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CompassSvg(
          svgString: CompassSvgIcons.eye,
          size: 13.0,
          color: CompassColors.warningAmber,
        ),
        const SizedBox(width: 6.0),
        Text(
          label,
          style: CompassTypography.bodyMedium(
            color: CompassColors.warningAmber,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 5.0),
      decoration: BoxDecoration(
        color: CompassColors.warningAmberBg,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(
          color: CompassColors.warningAmberBorder,
          width: 1.0,
        ),
      ),
      child: badge,
    );
  }

  Widget _buildTab(String tabKey, String title, String svgString) {
    final isActive = _activeTab == tabKey;
    return GestureDetector(
      onTap: () => _selectTab(tabKey),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isActive ? _theme.accent : const Color(0x00000000),
              width: 2.0,
            ),
          ),
        ),
        child: Row(
          children: [
            CompassSvg(
              svgString: svgString,
              size: 14.0,
              color: isActive ? _theme.accent : _theme.textMuted,
            ),
            const SizedBox(width: 6.0),
            Text(
              title,
              style: isActive
                  ? CompassTypography.header(color: _theme.accent)
                  : CompassTypography.bodyRegular(color: _theme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderAction({
    required String svg,
    required String label,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    if (_isCompactLayout) {
      return CompassIconButton(
        svgString: svg,
        onTap: onTap,
        size: 15.0,
        padding: 8.0,
        color: iconColor,
        semanticLabel: label,
      );
    }
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: _theme.bgSubtle,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(color: _theme.border, width: 1.0),
        ),
        child: Row(
          children: [
            CompassSvg(svgString: svg, size: 13.0, color: iconColor),
            const SizedBox(width: 5.0),
            Text(
              label,
              style: CompassTypography.caption(color: _theme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewModeBtn(String mode, String svg, String tooltip) {
    final isActive = _docViewMode == mode;
    return GestureDetector(
      key: ValueKey<String>('view-mode-$mode'),
      onTap: () => setState(() => _docViewMode = mode),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        decoration: BoxDecoration(
          color: isActive ? _theme.bgPanel : const Color(0x00000000),
          borderRadius: BorderRadius.circular(4.0),
          border:
              isActive ? Border.all(color: _theme.border, width: 1.0) : null,
        ),
        child: Row(
          children: [
            CompassSvg(
              svgString: svg,
              size: 13.0,
              color: isActive ? _theme.accent : _theme.textMuted,
            ),
            const SizedBox(width: 4.0),
            Text(
              tooltip,
              style: CompassTypography.caption(
                color: isActive ? _theme.textPrimary : _theme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Re-fetches the page that [_queryOptions] now points at.
  ///
  /// The sample engine pages its in-memory table synchronously, so it only
  /// needs the rebuild; a live service must run the query again.
  void _reloadRowsPage() {
    if (_liveService == null) return;
    _loadTableData(
      _selectedDbName,
      _selectedSchemaName,
      _selectedTableName,
      force: true,
    );
  }

  Widget _buildRowsPagination(SqlQueryResult result, {bool isLoading = false}) {
    final total = result.totalCount;
    final pageCount = result.rows.length;
    // A cleared LIMIT means the whole result is one page, not one row per page.
    final pageSize = _queryOptions.limit > 0
        ? _queryOptions.limit
        : (pageCount < 1 ? 1 : pageCount);
    final offset = _queryOptions.offset < 0 ? 0 : _queryOptions.offset;

    String rangeLabel;
    if (isLoading) {
      rangeLabel = 'Loading rows…';
    } else if (pageCount == 0 || total == 0) {
      rangeLabel = '0 rows';
    } else {
      final start = offset + 1;
      final loadedEnd = offset + pageCount;
      final end = loadedEnd < total ? loadedEnd : total;
      rangeLabel = '$start – $end of $total';
    }

    final canGoPrev = !isLoading && offset > 0 && total > 0;
    final canGoNext =
        !isLoading && pageCount > 0 && (offset + pageSize) < total;

    final viewModeSwitcher = Container(
      padding: const EdgeInsets.all(2.0),
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(color: _theme.border, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildViewModeBtn('table', CompassSvgIcons.table, 'Table'),
          const SizedBox(width: 2.0),
          _buildViewModeBtn('json', CompassSvgIcons.code, 'JSON'),
          const SizedBox(width: 2.0),
          _buildViewModeBtn('tree', CompassSvgIcons.layers, 'Tree'),
        ],
      ),
    );

    final pager = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          rangeLabel,
          style: CompassTypography.monoSmall(color: _theme.textMuted),
        ),
        const SizedBox(width: 12.0),
        _buildPageButton(
          svg: CompassSvgIcons.chevronLeft,
          tooltip: 'Previous page',
          enabled: canGoPrev,
          onTap: () {
            setState(() {
              final next = offset - pageSize;
              _queryOptions = _queryOptions.copyWith(
                offset: next < 0 ? 0 : next,
              );
            });
            _reloadRowsPage();
          },
        ),
        const SizedBox(width: 4.0),
        _buildPageButton(
          svg: CompassSvgIcons.chevronRight,
          tooltip: 'Next page',
          enabled: canGoNext,
          onTap: () {
            setState(
              () => _queryOptions = _queryOptions.copyWith(
                offset: offset + pageSize,
              ),
            );
            _reloadRowsPage();
          },
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        border: Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: _isTouchLayout
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  viewModeSwitcher,
                  const SizedBox(width: 16.0),
                  pager,
                ],
              ),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [viewModeSwitcher, pager],
            ),
    );
  }

  Widget _buildPageButton({
    required String svg,
    required String tooltip,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return CompassIconButton(
      svgString: svg,
      onTap: enabled ? onTap : null,
      size: 16.0,
      padding: 4.0,
      color: enabled ? _theme.textSecondary : _theme.border,
      semanticLabel: tooltip,
    );
  }

  Widget _buildRowsEmptyState(SqlTable activeTable) {
    final hasWhere = _queryOptions.where.trim().isNotEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 64.0, horizontal: 24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48.0,
            height: 48.0,
            decoration: BoxDecoration(
              color: _theme.bgPanel,
              shape: BoxShape.circle,
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            alignment: Alignment.center,
            child: CompassSvg(
              svgString: CompassSvgIcons.code,
              size: 22.0,
              color: _theme.textMuted,
            ),
          ),
          const SizedBox(height: 12.0),
          Text(
            'No Rows Found',
            style: CompassTypography.header(color: _theme.textPrimary),
          ),
          const SizedBox(height: 6.0),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360.0),
            child: Text(
              hasWhere
                  ? 'No rows in this table matched your WHERE clause.'
                  : 'This table is empty. You can insert rows or import data.',
              textAlign: TextAlign.center,
              style: CompassTypography.bodyMedium(color: _theme.textMuted),
            ),
          ),
          if (!activeTable.isView) ...[
            const SizedBox(height: 16.0),
            CompassPrimaryButton(
              label: 'Insert First Row',
              iconSvg: CompassSvgIcons.plus,
              onTap: _openInsertRow,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTableLoadingState(SqlTable activeTable) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 64.0, horizontal: 24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CompassSpinner(size: 28.0, color: _theme.accent, strokeWidth: 2.4),
          const SizedBox(height: 16.0),
          Text(
            _rowsLoadLabel(),
            style: CompassTypography.header(color: _theme.textPrimary),
          ),
          const SizedBox(height: 6.0),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420.0),
            child: Text(
              'Fetching "${activeTable.qualifiedName}" from the server. '
              'Large tables can take a moment.',
              textAlign: TextAlign.center,
              style: CompassTypography.bodyMedium(color: _theme.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  /// The loading caption matches what is actually happening: a page change
  /// refetches rows, while opening the tab loads the first page.
  String _rowsLoadLabel() {
    final firstPage = _queryOptions.offset == 0;
    final filtered = _queryOptions.where.trim().isNotEmpty;
    if (!firstPage) return 'Loading rows…';
    return filtered ? 'Loading matching rows…' : 'Loading rows…';
  }

  Widget _buildTableErrorState(SqlTable activeTable) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 64.0, horizontal: 24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48.0,
            height: 48.0,
            decoration: BoxDecoration(
              color: _theme.bgPanel,
              shape: BoxShape.circle,
              border: Border.all(color: CompassColors.errorRed, width: 1.0),
            ),
            alignment: Alignment.center,
            child: const CompassSvg(
              svgString: CompassSvgIcons.activity,
              size: 22.0,
              color: CompassColors.errorRed,
            ),
          ),
          const SizedBox(height: 12.0),
          Text(
            'Could not load "${activeTable.name}"',
            style: CompassTypography.header(color: _theme.textPrimary),
          ),
          const SizedBox(height: 6.0),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420.0),
            child: Text(
              activeTable.loadError ?? 'The server did not return any rows.',
              textAlign: TextAlign.center,
              style: CompassTypography.bodyMedium(color: _theme.textMuted),
            ),
          ),
          const SizedBox(height: 16.0),
          CompassPrimaryButton(
            label: 'Retry',
            iconSvg: CompassSvgIcons.rotateCcw,
            onTap: () {
              activeTable.loadError = null;
              _loadTableData(
                _selectedDbName,
                _selectedSchemaName,
                _selectedTableName,
                force: true,
              );
              setState(() {});
            },
          ),
        ],
      ),
    );
  }

  /// Read-only definition of the active stored function.
  Widget _buildFunctionTabView() {
    final function = databaseEngine
        .getDatabase(_selectedDbName)
        ?.function(_selectedSchemaName, _selectedTableName);
    if (function == null) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(48.0),
        child: Text(
          'This function is no longer available',
          style: CompassTypography.bodyMedium(color: _theme.textMuted),
        ),
      );
    }
    return ShowDdlView(
      dbName: _selectedDbName,
      schemaName: _selectedSchemaName,
      objectName: function.signature,
      objectLabel: 'Function',
      iconSvg: CompassSvgIcons.code,
      ddl: function.definition.isEmpty
          ? '-- Definition unavailable for '
              '"${function.qualifiedName}".'
          : function.definition,
      isView: true,
      onOpenInQuery: _openInQuery,
    );
  }

  /// The Query editor + results.
  ///
  /// Used by a table tab's Query section and by a standalone SQL tab, which is
  /// why it takes no `SqlTable`: only a database is required.
  Widget _buildSqlTabView() {
    final tab = _activeCollectionTab;
    // No table open (e.g. a SQL tab opened from the header with nothing
    // selected) starts from an empty editor; the user picks a database and
    // writes the statement.
    final defaultSql = _selectedTableName.isEmpty
        ? ''
        : 'SELECT * FROM "$_selectedSchemaName"."$_selectedTableName"';
    // A SQL tab keeps its own buffer: `null` means never edited.
    final initialSql = _pendingSql ?? tab?.sqlText ?? defaultSql;
    return SqlQueryView(
      // Keyed per tab so switching away and back re-creates the editor from
      // the tab's stored buffer/results instead of sharing state.
      key: tab == null ? null : ObjectKey(tab),
      db: _selectedDbName,
      schema: _selectedSchemaName,
      table: _selectedTableName,
      initialSql: initialSql,
      initialResult: tab?.lastResult,
      initialLastSql: tab?.lastSql,
      initialResultPage: tab?.lastResultPage ?? 0,
      // Only a standalone SQL tab can retarget its database; a table tab's
      // Query section is already scoped by the sidebar.
      databases: tab?.isSqlTab == true
          ? <String>[
              for (final database in databaseEngine.getDatabases())
                database.name,
            ]
          : const <String>[],
      onSelectDatabase: tab?.isSqlTab == true ? _selectSqlDatabase : null,
      onSqlChanged: (text) {
        if (tab != null) tab.sqlText = text;
      },
      onResult: (result, sql, page) {
        if (tab != null) {
          tab
            ..lastSql = sql
            ..lastResult = result
            ..lastResultPage = page;
        }
        // The rows mirror only backs the row views, which a SQL tab does not
        // show.
        if (!(tab?.isSqlTab ?? false)) {
          _loadTableData(
            _selectedDbName,
            _selectedSchemaName,
            _selectedTableName,
            force: true,
          );
        }
        setState(() {});
      },
      onExportResult: _requestExportResult,
    );
  }

  /// True while the rows for [table] are being fetched.
  ///
  /// `SqlTable.isLoading` is the authority; `_rowsLoading` covers the gap
  /// between opening a tab and the service starting its request, so a page
  /// change never briefly renders "No Rows Found".
  bool _isRowsPending(SqlTable table) =>
      (table.isLoading || _rowsLoading) && table.rows.isEmpty;

  /// True while a live table's catalogue (columns, keys, indexes, relations,
  /// triggers, partitions) has not arrived yet.
  bool _isMetadataPending(SqlTable table) =>
      !table.metadataLoaded || table.isLoading;

  /// Shared loading placeholder for the metadata tabs.
  Widget _metadataLoading(SqlTable table, String what) =>
      TabLoadingState(what: what, objectName: table.qualifiedName);

  Widget _buildActiveTabView(SqlTable? activeTable, List<SqlRow> pageRows) {
    // Function and SQL tabs are scoped to a database/function rather than a
    // table, so they render even when no table is open in the sidebar.
    if (_isFunctionTab) return _buildFunctionTabView();
    if (_activeTab == 'sql') return _buildSqlTabView();
    if (activeTable == null) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(48.0),
        child: Text(
          'Select a table to view data',
          style: CompassTypography.bodyMedium(color: _theme.textMuted),
        ),
      );
    }
    if (activeTable.loadError != null && activeTable.rows.isEmpty) {
      return _buildTableErrorState(activeTable);
    }
    // Rows are in flight: `loadRows` sets isLoading for the duration of the
    // request. `_rowsLoading` covers the window before the service flips it,
    // so paging and refresh never look like an empty table either.
    if (_isRowsPending(activeTable)) {
      return _buildTableLoadingState(activeTable);
    }

    switch (_activeTab) {
      case 'rows':
        if (pageRows.isEmpty) return _buildRowsEmptyState(activeTable);
        final readOnly = !activeTable.canEdit;
        if (_docViewMode == 'tree') {
          return DocumentTreeView(
            table: activeTable,
            rows: pageRows,
            onEditRow: _openEditRow,
            onCloneRow: _handleCloneRow,
            onDeleteRow: _requestDeleteRow,
            readOnly: readOnly,
          );
        } else if (_docViewMode == 'json') {
          return DocumentJsonView(
            table: activeTable,
            rows: pageRows,
            onUpdateRow: _handleUpdateRow,
            onCloneRow: readOnly ? null : _handleCloneRow,
            onDeleteRow: readOnly ? null : _requestDeleteRow,
            readOnly: readOnly,
          );
        }
        return DocumentTableView(
          key: ValueKey(
            'table-view-$_selectedDbName-$_selectedSchemaName-$_selectedTableName',
          ),
          table: activeTable,
          rows: pageRows,
          onEditRow: _openEditRow,
          onDeleteRow: _requestDeleteRow,
          readOnly: readOnly,
        );
      case 'relations':
        if (_isMetadataPending(activeTable)) {
          return _metadataLoading(activeTable, 'foreign keys');
        }
        return RelationsView(table: activeTable);
      case 'triggers':
        if (_isMetadataPending(activeTable)) {
          return _metadataLoading(activeTable, 'triggers');
        }
        return TriggersView(table: activeTable);
      case 'structure':
        if (_isMetadataPending(activeTable)) {
          return _metadataLoading(activeTable, 'columns');
        }
        final manageable = !activeTable.isView;
        return StructureView(
          table: activeTable,
          onAddColumn: manageable ? _openAddColumn : null,
          onEditColumn: manageable ? _openEditColumn : null,
          onDeleteColumn: manageable
              ? (column) => _requestColumnChange(SqlColumnChange.delete(column))
              : null,
        );
      case 'indexes':
        if (_isMetadataPending(activeTable)) {
          return _metadataLoading(activeTable, 'indexes');
        }
        return IndexesView(
          table: activeTable,
          onCreateIndex: () => setState(() => _isCreateIndexModalOpen = true),
          onDropIndex: (name) => setState(() {
            _dropIndexName = name;
            _isDropIndexModalOpen = true;
          }),
        );
      case 'partitions':
        if (activeTable.isView) return const SizedBox.shrink();
        if (_isMetadataPending(activeTable)) {
          return _metadataLoading(activeTable, 'partitions');
        }
        return PartitionsView(
          table: activeTable,
          onCreatePartition: _openCreatePartition,
          onRenamePartition: _openRenamePartition,
          onDropPartition: (partition) => setState(() {
            _dropPartitionName = partition.name;
            _isDropPartitionModalOpen = true;
          }),
        );
      case 'ddl':
        // A live table's DDL is assembled from its columns and keys, so it is
        // incomplete until the catalogue lands. A view needs its definition.
        final ddlPending = _isMetadataPending(activeTable) ||
            (activeTable.isView && _loadingViewDefinition);
        if (ddlPending) {
          return _metadataLoading(
            activeTable,
            activeTable.isView ? 'definition' : 'DDL',
          );
        }
        return ShowDdlView(
          dbName: _selectedDbName,
          schemaName: _selectedSchemaName,
          objectName: _selectedTableName,
          ddl: activeTable.isView
              ? buildViewDdl(
                  dialect: _activeDialect,
                  database: _selectedDbName,
                  schema: _selectedSchemaName,
                  name: _selectedTableName,
                  definition: activeTable.viewDefinition ?? '',
                  definitionError: activeTable.viewDefinitionError,
                )
              : buildTableDdl(
                  dialect: _activeDialect,
                  database: _selectedDbName,
                  table: activeTable,
                ),
          isView: activeTable.isView,
          isLoading: activeTable.isView && _loadingViewDefinition,
          onOpenInQuery: _openInQuery,
          onReload: activeTable.isView
              ? () => _ensureViewDefinition(force: true)
              : null,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}
