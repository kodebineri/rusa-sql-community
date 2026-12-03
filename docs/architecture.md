# Architecture — App Shell & `lib/main.dart`

Companion to root `AGENTS.md`. Covers the Flutter app shell: bootstrap, state, navigation,
tabs, row CRUD, modal orchestration, and the `build()` layout tree.
For the data layer see `docs/engine.md`; for widgets see `docs/ui.md`.
For the target API shapes of the SQL rewrite see `docs/sql-api-contract.md`.

`lib/main.dart` is a single `StatefulWidget` file containing the entire app shell.
Line numbers drift as the file changes, so the sections below are by name, not line.

## Bootstrap

```dart
void main() => runApp(const DefaultTextEditingShortcuts(child: CompassApp()));
```

- **No `MaterialApp`/`WidgetsApp`**, so no default text-editing shortcuts would be installed.
  `DefaultTextEditingShortcuts` is load-bearing: inputs are bare `EditableText`
  (`CompassInput`), which accepts typed characters but ignores Backspace/arrows/Home/End/
  Ctrl+C/V without it.
- No `Navigator`, no routing. There is exactly **one** `GlobalKey`: `_overlayKey`
  (`GlobalKey<OverlayState>`), because `CompassApp` hosts its own `Overlay` (there is no
  `WidgetsApp` to provide one). `_showInfoDialog` inserts an `OverlayEntry` through it.
- Root build wrap order (outermost → innermost):
  `AnnotatedRegion<SystemUiOverlayStyle>` (transparent status bar, brightness from the variant)
  → `CompassTheme(variant: _themeVariant, …)` → manual `MediaQuery` fallback
  (`MediaQuery.fromView` if none) → `Directionality(ltr)` → `TapRegionSurface`
  → `Overlay(key: _overlayKey, clipBehavior: Clip.none, initialEntries: [_shellEntry])`.
  The shell itself (built by `_shellEntry` → `_buildShell(context)`) is
  `LayoutBuilder` → `Container(bgApp)` → **`Stack`** (content column + all modal/action-sheet
  overlays) → `CompassDensity.forWidth(width: …)` (innermost: touch vs desktop metrics).
- Why `TapRegionSurface` + `Overlay` + `clipBehavior: Clip.none`: they are what `WidgetsApp`
  would normally supply. The custom copy/paste menu (`compass_text_menu.dart`) lives in the
  overlay and must count as part of the field's tap region (dismissal) and be allowed to paint
  past the window edge (it is anchored to the field).
- Breakpoint: `isDesktop = constraints.maxWidth >= 768` (sidebar is off-canvas below it).
- **Density is width-driven, not platform-driven**: `flutter_test` forces
  `TargetPlatform.android`, so a platform check would put the 1920 px test viewport into
  the touch profile. `CompassDensity.touchBreakpoint` is also 768.

## State fields of `_CompassAppState`

> Naming trap: the section field is **`_activeTab`**, the tab index is **`_activeTabIndex`**.
> There is no `_activeSection`/`_activeTabId`.

**Theme / connection**

| Field | Type | Purpose |
|---|---|---|
| `_themeVariant` | `CompassThemeVariant = .defaultVariant` (Rain Forest Night) | selected theme; drives `_theme` + root `CompassTheme`; changed via header menu / action sheet |
| `_connection` | `SqlConnectionProfile?` | current profile; **null at boot** (the connect popup is open), set on connect / sample-data, cleared on disconnect |
| `_liveService` | `PostgresService?` / `MysqlService?` | non-null only while on a live server; also gates header "reset samples" |
| `_savedConnections` | `List<SqlConnectionProfile>` | default PostgreSQL/MySQL profiles on first run; replaced from the encrypted `AppPreferences.savedConnections` entry on later launches, where an empty stored list stays empty; legacy entries remain but are labelled unsupported |

**Panel flags:** `_isConnectModalOpen` (**defaults to `true`** — the app boots into the
connection popup unless the welcome tour is showing),
`_isMobileSidebarOpen` (off-canvas sidebar < 768px), `_isHeaderActionsOpen` (touch-only header
overflow sheet), `_isEulaModalOpen`, `_isAboutModalOpen`, `_isPrivacyPolicyModalOpen`,
`_isQueryActionsOpen` (touch-only query-bar overflow sheet), `_isQueryOptionsExpanded`
(query-bar options panel; owned here so the overflow sheet can toggle it), `_eulaAccepted`
(`bool?` — first-run consent flag: `null` = still loading), `_onboardingDone` (the tour's
"don't show this again" choice) and `_isOnboardingOpen` (the welcome tour is covering the app).

**Layout flags (refreshed by the root `LayoutBuilder` on every layout pass):**

| Field | Type | Purpose |
|---|---|---|
| `_isTouchLayout` | `bool` | `!isDesktop` — below the 768 px breakpoint |
| `_windowWidth` | `double` | viewport width in logical pixels |
| `_isCompactLayout` | `bool` (getter) | `_windowWidth < 900` — the labelled chrome collapses into icon buttons |

**Modal state — flag + payload pairs:**

| Modal group | Fields |
|---|---|
| Create database | `_isCreateDbModalOpen` |
| Create table | `_isCreateTableModalOpen`, `_createTableTargetDb` |
| Create index | `_isCreateIndexModalOpen` |
| Create/rename partition | `_isPartitionModalOpen`, `_editingPartition` (`null` = create) |
| Add/edit column | `_isColumnModalOpen`, `_editingColumn` (`null` = add) |
| Structure SQL confirm | `_pendingColumnChange` (derived `isOpen`); same payload used for delete |
| Rename | `_isRenameModalOpen`, `_renameType`, `_renameDbName`, `_renameTableName?`, `_renameIsView` |
| Drop database | `_isDropDbModalOpen`, `_dropDbName` |
| Drop table | `_isDropTableModalOpen`, `_dropTableDbName`, `_dropTableName`, `_dropTableIsView`, `_dropTableRowCount`, `_dropTableIndexesCount` |
| Drop index | `_isDropIndexModalOpen`, `_dropIndexName` |
| Drop partition | `_isDropPartitionModalOpen`, `_dropPartitionName` |
| Delete row | `_isDeleteRowModalOpen`, `_deleteRowId`, `_deleteRowTarget` |
| Insert/edit/clone row | `_isInsertRowModalOpen`, `_editingRow`, `_clonedRow` (clone set only by duplicate action) |
| Import/export | `_isImportExportModalOpen`, `_importExportMode`, `_exportedQueryRows?` (query-result override) |

**Selection / section / view:** `_selectedDbName`, `_selectedSchemaName`, `_selectedTableName`,
`_activeTab` (`rows|sql|structure|relations|indexes|triggers|partitions|ddl`; old saved `schema` maps to `structure`; `relations`, `triggers` and `partitions` are tables only), `_docViewMode = 'table'` (`tree|json|table`),
`_queryOptions: SqlQueryOptions` (mutable; `where/columns/orderBy/offset=0/limit=20`).

**Tabs:** `_openTabs: List<CollectionTab>` seeded with one sample table, `_activeTabIndex = 0`
(`-1` = none/sentinel). `CollectionTab` stores the per-tab database, schema, table, active
section, view mode and query options.

**Not a state field:** `databaseEngine` is a mutable *top-level global* in
`lib/services/sql_engine.dart`. Assigned during connect/disconnect inside `setState`.

State initializes via field initializers; the only `initState` reads the stored flags
(`_loadPreferences` → `appPreferences.load()`: consent, tour, theme, saved connections).
The shell lays out the bundled `library.books` table immediately, but on first launch it is
covered by the **welcome tour** (`OnboardingModal`, whose last slide is the EULA acceptance).
While the flags load, `_eulaAccepted` is `null` and a blank cover hides everything.
`_loadPreferences` then decides what covers the app: the tour (`_isOnboardingOpen = true`,
with the **connection popup held back** while it is showing) or, for a returning user, the
**connection popup** (`_isConnectModalOpen = true`). Finishing the tour opens the connection
dialog too (`_isConnectModalOpen = _connection == null`), so nobody lands on the bundled
sample database by default; **Disconnect** re-opens the same dialog after falling back to the
sample engine.

## Layout tree — `build()` hosts `_buildShell()` in an `OverlayEntry`

`build()` only stacks the root wrappers (see "Bootstrap"); the shell is `_shellEntry`
(`OverlayEntry(builder: _buildShell)`), installed as the root `Overlay`'s first entry.

```
Shell Stack
├─ Column
│  1. CompassHeader                  (56px; connection, reset samples, SQL tab, theme menu)
│  2. Expanded > Row
│     ├ CompassSidebar               (if isDesktop || _isMobileSidebarOpen)
│     └ Expanded > Column
│        ├ CollectionTabBar           (if _openTabs.isNotEmpty)
│        ├ _buildTableHeader          (breadcrumbs + section tabs + Insert/Import/Export)
│        ├ CompassQueryBar            (if tab open && _activeTab == 'rows')
│        ├ _buildRowsPagination       (Table/JSON/Tree switcher + Prev/Next)
│        └ Expanded > SingleChildScrollView(16) > _buildActiveTabView(...)
└─ All modal overlays + TWO CompassActionSheet overlays (header actions, query actions)
   (always-installed children; each closed one renders SizedBox.shrink)
   + the first-run welcome tour as the LAST child, so it paints above everything until finished
```

Data derived at the top of `_buildShell()`, all synchronous:

```dart
final table = databaseEngine.getTable(db, schema, table);
final queryResult = databaseEngine.findRows(db, schema, table, _queryOptions);
final rows = queryResult.rows;                 // fed to the row views
```

**There is no explicit refresh call for local data.** Every `setState` re-runs `build()`,
which re-queries the engine mirror. Refresh triggers: query-bar `onExecute`, sidebar
`onRefresh`, import completion, index create/drop, partition create/rename/drop,
structure changes, and live-service `onDataChanged`. The Structure view reads
`SqlTable.columns` directly.

### `_buildActiveTabView`

**Loading vs empty.** Every tab distinguishes "the server has not answered yet" from
"there is genuinely nothing", because a live table enters the mirror as soon as its *name*
is known with `metadataLoaded: false` and empty lists. Two predicates gate the tabs:

- `_isRowsPending(table)` — `(table.isLoading || _rowsLoading) && table.rows.isEmpty`;
  `_rowsLoading` covers the window before the service flips `isLoading`, so paging and
  refresh never flash "No Rows Found".
- `_isMetadataPending(table)` — `!table.metadataLoaded || table.isLoading`; gates Structure,
  Indexes, Relations, Triggers, Partitions and Show DDL.

Both render `TabLoadingState` (`lib/widgets/views/tab_status_views.dart`), which names what
is being fetched (`Loading columns…`, `Loading foreign keys…`, `Loading indexes…`,
`Loading triggers…`, `Loading partitions…`, `Loading definition…`, `Loading DDL…`). The
enclosing views render `TabEmptyState` only once the load has finished. `metadataLoaded` is
set by all three live services after their per-table metadata pass; it is always true for
the sample engine and for locally created tables.

- No table selected → centered "Select a table to view data".
- `rows`: pending → `_buildTableLoadingState`; empty → empty state (Insert First Row button,
  hidden for views); else `_docViewMode`
  picks `DocumentTreeView` / `DocumentJsonView` / `DocumentTableView`, now fed `SqlTable` +
  `List<SqlRow>` with `onEditRow` / `onDeleteRow` / `onCloneRow` / `onUpdateRow` callbacks.
- `sql` → `SqlQueryView(db, schema, table, initialSql, onResult, onExportResult)` — a
  SQL-coloured raw SQL editor; the old visual aggregation builder and Save as View action
  are gone. `SqlQueryView` keeps `_lastSql`, `_resultPage` and the current page's
  `SqlQueryResult`; Previous/Next re-run `_lastSql` with `offset = page × 200`. Next is
  enabled while the engine reports `hasMore`, **or** while the page is full and the total is
  inexact (`totalIsExact == false`) — some drivers return exactly the cap instead of the
  look-ahead row, and a full inexact page is then treated as "probe the next page". An empty
  probe keeps the pager visible (Previous still works) and disables Next. Export Result opens
  `ImportExportModal` with the current page's rows. While a statement runs the results area
  shows `TabLoadingState('results')`; `No rows returned.` appears only after a real answer.
- `relations` → `RelationsView(table: …)` — read-only grid of foreign keys (name, local column,
  FK schema/table/column, ON UPDATE, ON DELETE). Tables only.
- `triggers` → `TriggersView(table: …)` — read-only grid of triggers (name, timing, events,
  statement). Tables only.
- `structure` → `StructureView(table: …)` — column grid with add/edit/delete actions.
  `ColumnModal` collects the column, `ColumnSqlConfirmationModal` previews the generated
  `buildColumnAlterStatements(...)`, and `_confirmColumnChange` calls
  `databaseEngine.applyColumnChange(...)` with the same `SqlColumnChange`.
- `indexes` → `IndexesView(table: …, onCreateIndex: …, onDropIndex: …)`; the engine
  mutations are async, so handlers `await` them and then `setState`.
- `partitions` → `PartitionsView(table: …, onCreatePartition: …, onRenamePartition: …,
  onDropPartition: …)`, shown only for tables. `PartitionModal` creates or renames
  (bounds are fixed server-side); `DropPartitionModal` confirms the destructive drop.
- `ddl` → `ShowDdlView` — read-only for both object kinds. Views show a
  `CREATE OR REPLACE VIEW … AS <SELECT>;` script from `buildViewDdl` (loaded on demand
  with `refreshViewDefinition`); tables show a `CREATE TABLE` script from
  `buildTableDdl`. Both live in `utils/sql_ddl.dart` and offer Copy DDL / Open in Query.
  There is no in-place view editor: `databaseEngine.updateView` is only reached from the
  Query tab / engine API, so `ShowDdlView` has no Update View action.

### Table header (`_buildTableHeader`)

- Breadcrumb row: database icon + database name + `>` + schema (PostgreSQL) or database
  (MySQL) + `>` + table name + "N rows" chip; right side actions: New Table, Rename, Drop.
- Section tabs Row: `rows`/`sql`/`structure`/`indexes`/`partitions`/`ddl` →
  `setState(() => _activeTab = tabKey)`. Show DDL appears whenever a table or view is
  selected; Partitions appears only for tables.
- Right actions gated on the rows tab: amber **Read-Only View** badge for views (no
  insert); for ordinary tables always **Insert Row** — inserting a new row never needs
  a row identity, so a table whose `primaryKey` is empty keeps the button and shows a
  **Rows Not Editable** badge beside it (`SqlTable.canInsert` vs `canEdit`); then
  Import / Export.
- Narrow windows collapse labelled chips into `CompassIconButton`s.

### Pagination (`_buildRowsPagination`)

Left = segmented Table/JSON/Tree switcher. Right = `"start – end of total"` label + Prev/Next
buttons that do `_queryOptions = _queryOptions.copyWith(offset: …)` — **`limit` doubles as
page size** (default 20; a cleared limit means one page holding the whole result). On touch
the whole bar becomes a horizontal `SingleChildScrollView`.

Paging is a real query, not a slice of the mirror: `_loadTableData` passes `_queryOptions`
to `loadRows`, so a live server returns exactly the page (`SELECT … LIMIT/OFFSET`, with the
same WHERE/ORDER BY) and `build()` reports `activeTable.rowCount` as the total instead of
re-running `findRows` over the one-page mirror — that re-application of `offset` was why
Next/Previous appeared to do nothing. `_rowsLoading` disables both buttons while a page is
in flight, and `_rowsLoadToken` discards out-of-order responses. The sample engine keeps the
whole table in memory, so it still pages through `findRows` synchronously. Mutations and
**Reset query** call `_reloadRowsPage()` so the visible page survives an insert/update/delete.

## Tab management

`CollectionTab` stores per-tab UI state: database, schema, table, active section, view mode,
query options, plus `isSqlTab` and the SQL-tab buffer/result (`sqlText`, `lastSql`,
`lastResult`, `lastResultPage`) and `isFunctionTab`. A SQL tab points at the same target as
its table tab, so `_openTableTab` ignores SQL and function tabs when looking for an existing
tab to focus.

Function tabs (`_openFunctionTab`) store the function name in `tableName`, pin `_activeTab`
to `'ddl'`, skip `_buildTableHeader` and render `_buildFunctionTabView()` — a read-only
`ShowDdlView` (`objectLabel: 'Function'`) of the stored `CREATE FUNCTION` text. Dropping a
table only closes table tabs, and renaming one only renames table tabs, so a function with
the same name is unaffected.

- `_saveActiveTabState()` — writes live section/view/query fields into the active tab.
- `_activateTabIndex(i)` — save current, set index, restore all live fields from the tab.
- `_openTableTab(db, schema, table)` — focuses an existing tab with the same target, else
  appends + activates.
- `_removeTabAt(i)` — sets `_activeTabIndex = -1` **first**, then activates a neighbor.
- `_closeTabsMatching(predicate)` — collects matching indices in reverse before removing.
- `_resetTabsTo(db, schema, table)` — clear + one fresh tab (used after connect/reset/disconnect).

## Row CRUD handlers

| Handler | Behavior |
|---|---|
| `_openInsertRow()` | clears `_editingRow` **and** `_clonedRow`, opens modal |
| `_openEditRow(row)` | clears `_clonedRow`, sets `_editingRow`, opens modal |
| `_handleInsertRow(values) → String?` | receives the form's typed values (not JSON text): update iff editing an existing non-clone row; clone always inserts with a fresh primary key. Insert only needs `canInsert` (views are rejected) while update needs `canEdit`. `catch (err) → return '$err'`; success returns `null` without closing the modal |
| `_handleCloneRow(row)` | `_editingRow = null`; `_clonedRow` holds a copy with a fresh `id`; opens modal |
| `_requestDeleteRow(id, row)` | resolves row if null, opens delete modal |
| `_confirmDeleteRow()` | `await databaseEngine.deleteRow(...)`, clears payload, `setState` |
| `_handleUpdateRow(id, values)` | direct `updateRow` in try/catch (used by the JSON view's inline editor) |

## Partition handlers

| Handler | Behavior |
|---|---|
| `_openCreatePartition()` / `_openRenamePartition(partition)` | set `_editingPartition` (`null` = create) and open `PartitionModal` |
| `_confirmDropPartition()` | `await databaseEngine.dropPartition(...)` with `_dropPartitionName`, then close the confirmation modal |

All mutation methods on the engine are async; the UI must await them or rely on
`onDataChanged` before rebuilding.

## Modal orchestration

All modals are permanently installed children of the root `Stack`, each with an `isOpen`
boolean; `CompassModalShell` returns `SizedBox.shrink()` when closed (invariant 5 in
AGENTS.md). They include Connection, CreateDb, CreateTable, CreateIndex, Rename,
DropDatabase, DropTable, DropIndex, Partition, DropPartition, Eula, Privacy Policy,
About, DeleteRow, InsertRow and ImportExport.

`ConnectionModal` hand-rolls its own `Positioned.fill` overlay (fixed width 560) instead of
`CompassModalShell`. It owns the dialect selector, URI/form sync, Test/Connect/Save & Connect /
Update & Connect actions, per-profile Connect/Edit/Delete, and the sample-data section.

**Two** `CompassActionSheet` overlays are installed after them:

- header actions (`_isHeaderActionsOpen`) — change connection / reset samples / **Open SQL tab** /
  disconnect / **theme picker** / Report Bug / EULA / About.
- query actions (`_isQueryActionsOpen`) — toggle the query options panel / reset query /
  show generated SQL.

Separately, the **first-run welcome tour** (`OnboardingModal`) is conditionally rendered as
the last `Stack` child while `_isOnboardingOpen`. Finishing it (`_finishOnboarding`) persists
consent + the "don't show this again" choice and reveals the shell on the sample data (no
connect popup).

## Connection flow

- Profiles with an `ssh` tunnel (`SshTunnelConfig`) make `connect()`/`test()` open the SSH
  session first; the drivers then dial the tunnel's loopback port, so the database host may be
  private to the SSH server. The tunnel is closed with the service.
- `_handleConnectProfile(profile)` → `PostgresService.connect(profile)`,
  `MysqlService.connect(profile)` or `SqlServerService.connect(profile)` (async),
  `databaseEngine = connected`, reset tabs to the first database/schema/table,
  `onDataChanged → setState`, `onError → debugPrint`. `connect()` only fetches catalogue
  names; the shell then starts `connected.reload()` unawaited to fill in columns/indexes/views
  while the modal is already closed. Expanding a database that was not loaded at connect time
  calls `CompassSidebar.onExpandDatabase` → `databaseEngine.loadDatabase(db)`. All three live
  services implement it: names load first, then columns/keys/indexes in the background, and the
  shell rebuilds when they arrive. The header close button is disabled while the modal is
  connecting.
- `_handleTestConnection(profile)` → dialect-specific `test(profile)`; the dialog shows
  "Connection successful" or the returned error without changing the active engine.
- `_handleConnectSampleData()` → `SampleSqlEngine.instance.resetToDefaults()`, swap the
  global back, reset tabs to `library/books`.
- `_handleDisconnect()` → dispose the live service, `databaseEngine = SampleSqlEngine.instance`,
  reset tabs.
- Header "reset samples" is hidden on live connections.

## SQL tab

The docked SQL prompt (`CompassTerminal`), its command interpreter/completer and the risky
statement confirmation modal were removed: the Query section already runs raw SQL with a
paged, exportable result grid. The header **SQL** button and the header action sheet call
`_openSqlTab`, which appends a `CollectionTab(isSqlTab: true, activeSection: 'sql')` for the
current target (falling back to the first table when nothing is selected) and activates it.

A SQL tab is **not** a table tab: `_activeTab` is pinned to `'sql'`, `_buildTableHeader` is
skipped (so there are no Rows/Query/Structure/Indexes/Partitions/DDL section tabs), and the
rows query bar/pagination never render. It is just the editor and its results.

`_openSqlTab` needs only a database: it uses the selected table's database, and with no tab
or table open (or when the selected database is gone) it falls back to the first database in
the sidebar, then that database's first schema/table so the editor starts from a runnable
`SELECT`. The fallback is best-effort: a database with no tables still opens the tab, because
`_buildActiveTabView` renders `_buildSqlTabView()` **before** the `activeTable == null`
placeholder check. A SQL tab is therefore never "Select a table to view data". Only this standalone tab
carries a **Database** picker (`_selectSqlDatabase`, wired through `databases` /
`onSelectDatabase`); a table tab's Query section deliberately does not. Switching
keeps the current schema/table when they exist there, otherwise it moves to the first one,
and the typed SQL is never overwritten.

Its state lives on the tab, not in the widget:

- `sqlText` (`String?`) — the editor buffer; `null` means "never edited" so the tab starts
  from the generated `SELECT`, while `''` is a deliberately cleared editor. Updated by
  `SqlQueryView.onSqlChanged` on every keystroke.
- `lastSql` / `lastResult` / `lastResultPage` — the last run, written by
  `SqlQueryView.onResult(result, sql, page)` and replayed through `initialResult` /
  `initialLastSql` / `initialResultPage` when the tab is re-activated.

`SqlQueryView` is keyed with `ObjectKey(tab)`, so leaving a tab destroys its widget state and
returning rebuilds it from the tab: the query, page and results all survive the switch.
`didUpdateWidget` only pushes `initialSql` into the editor when the buffer differs, so the
echoed value cannot move the cursor mid-edit.

### Exporting a result

**Export Result** calls `_requestExportResult(result)` → `ExportScopeModal`, which asks whether
to export the visible page or every row:

- **Current page** → `_exportCurrentResultPage` opens `ImportExportModal` with the grid's rows.
- **Everything** → `_exportAllResultRows` re-runs `_activeCollectionTab.lastSql` through
  `databaseEngine.executeSql(sql, db, schema)` **without `maxRows`**, so the driver applies no
  page cap (the statement's own `LIMIT` still counts). While that runs the modal shows
  `CompassProgressBar`; on success the export modal opens with `Export Result (all rows)`, and
  a message-only result surfaces as an error in the scope modal instead.

## Recipe: adding a new modal

1. Create `lib/widgets/modals/<name>_modal.dart` using `CompassModalShell` +
   `CompassModalHeader` + `CompassModalFooter` (see `docs/ui.md`); props always include
   `bool isOpen` + `VoidCallback onClose`; reset controllers in `didUpdateWidget` when
   `isOpen` flips false→true.
2. In `main.dart`: add an `_is<Name>ModalOpen` flag (+ payload fields).
3. Add an `_open…` setter and a `_confirm…`/`_handle…` callback near the related handlers.
4. Instantiate it once in the root `Stack` with `isOpen`/`onClose`.
5. Add a widget test if behavior matters — see `docs/testing.md`.
