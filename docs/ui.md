# Widgets & Theming — `lib/widgets/*`, `lib/theme/*`, `lib/icons/*`

Companion to root `AGENTS.md`. Covers the custom modal primitives, the SQL table views,
the chrome widgets (header/sidebar/query bar/tab bar/SQL tab), icons and themes.
Target callback shapes for the rewrite are in `docs/sql-api-contract.md`.

## Design rules

- No Material widgets: no `MaterialApp`, `Scaffold`, `Theme`, `Icon` or `TextField`. The app
  uses `CompassSvg` + `CompassSvgIcons.<name>`, `CompassInput` (bare `EditableText`), and
  `CompassTypography` factories.
- Every root-stack modal returns `SizedBox.shrink()` when closed (AGENTS.md invariant 5).
- Icon-only controls use `CompassIconButton` (guarantees the tap target without changing the
  glyph size); hover feedback uses `CompassHover`'s builder API. `color` defaults to
  `theme.textSecondary` — every `CompassSvgIcons` glyph is drawn with `currentColor`, so an
  unfiltered SVG renders black and disappears on dark palettes. Pass `color` only to
  override (disabled states use `theme.border`).
- Label truncation (`Flexible` + `TextOverflow.ellipsis`) and horizontally scrollable
  toolbars are preferred over letting a phone layout overflow.

## Modal primitives — `lib/widgets/modals/compass_modal.dart`

| Widget | Props / behavior |
|---|---|
| `CompassModalShell` | `isOpen`, `maxWidth = 448`, `children`, `onBackdropTap?` → `SizedBox.shrink()` when closed, else `Positioned.fill` → `CompassColors.modalOverlay` → centered card (`bgPanel`, radius 12, shadow, padding 20, `maxHeight = viewport - 64`) with a `SingleChildScrollView > Column`. Outer backdrop `GestureDetector` + inner tap absorber so only backdrop clicks close. Must be a direct child of the root `Stack`. |
| `CompassModalHeader` | icon chip + title/subtitle + close button; `showClose: false` for gated flows |
| `CompassFieldLabel` | label + optional trailing hint |
| `CompassInput` | `controller`, `placeholder`, `autofocus`, `maxLines`, `minLines`, `mono`, `obscureText`, `suffix`, `onChanged`, `onSubmitted`. Built on `CompassEditableText`, owns a `FocusNode`, wraps itself in a `CompositedTransformTarget` and wires the custom copy/paste menu through that widget. |
| `CompassPrimaryButton` / `CompassSecondaryButton` / `CompassDangerButton` | `label`, `iconSvg?`, `onTap?`; use density-aware minimum tap targets; disabled state mutes the fill. Both the primary and secondary buttons take `fullWidth`, which stretches them to the parent and centres the label — that is what makes the phone action grids line up |
| `CompassErrorBanner` | rose banner for validation/connection errors |
| `CompassModalFooter` | right-aligned actions; wraps on touch |

All modals reset their controllers in `didUpdateWidget` when `isOpen` flips false→true.

## Modals — `lib/widgets/modals/`

| Modal | Purpose |
|---|---|
| `ConnectionModal` | **Own `Positioned.fill` overlay** (fixed width 560, no `CompassModalShell`). PostgreSQL / MySQL-MariaDB / SQL Server dialect chips (selecting SQL Server shows a note that SQL Server authentication is required and Windows integrated auth is unsupported); connection-string field with copy button; advanced host / port / database / username / password / SSL mode. URI ↔ form sync uses `SqlConnectionProfile.composeUri` / `SqlConnectionProfile.parse` behind a `_syncingUri` guard. Defaults: `localhost`, 5432 / 3306 / 1433, `postgres` / `master` databases, `require` SSL; choosing `disable` or `prefer` shows a security warning (for SQL Server, `prefer` means mandatory encryption that accepts a self-signed certificate). **Phone layout** (viewport < 600 dp, `_compact`): the card becomes a full-width sheet with 12 dp margins, the logo leaves the header (it ellipsized the title), the dialect chips become three equal-height icon+label tiles on one row, the URI field takes the full row (the inline Connect is dropped because the footer owns the primary action), paired fields (host/port, username/password, SSH host/port) stack instead of splitting the row, chips are equal-width, the sample-data card puts Connect below the copy, a saved profile puts Connect / edit / delete on their own row, and the footer is a 2×2 grid of equally wide, equally tall buttons (Cancel · Test / Save & Connect · Connect) instead of a ragged right-aligned wrap. The sheet also lifts above the on-screen keyboard (`MediaQuery.viewInsetsOf(context).bottom` on its own `SafeArea` child) because the shell's inset padding wraps only the shell column; the signature moves above the action row at every width, since it used to squeeze the four desktop buttons into two uneven lines with Connect alone at the bottom. **SSH Tunnel** section (`ssh-tunnel-toggle`): off by default; when enabled it shows SSH host/port, username, an authentication chip pair (Password / Private Key — `ssh-auth-password` / `ssh-auth-key`) and either an obscured SSH password or a **Browse**d private-key file plus optional passphrase (the path is never typed: `ssh-key-picker` shows the chosen file name/full path and `ssh-key-browse` opens the OS picker with no extension filter, since OpenSSH keys are usually extension-less). The tunnel settings are validated before Test/Connect/Save & Connect (the reason is shown inline) and saved with the profile, outside the SQL URI. Actions: Test, Connect, Save & Connect, Update & Connect (when editing), Cancel; per-profile Connect / Edit / Delete; bundled sample-data section. The saved-profile Connect chip keeps its small look but the padded box is a `CompassDensity.minTapTarget` touch target. Legacy profiles from MongoDB-only builds are labelled `UNSUPPORTED — legacy profile` and cannot be connected. Saved profiles persist through `AppPreferences.savedConnections`; an empty stored list stays empty. |
| `CreateDatabaseModal`, `CreateTableModal`, `RenameModal`, `DropDatabaseModal`, `DropTableModal`, `DropIndexModal`, `CreateIndexModal` | DDL forms; index fields are column names with ascending/descending direction and a hand-rolled unique checkbox. Destructive forms require typing the target name. |
| `PartitionModal`, `DropPartitionModal` | Partition create/rename and drop confirmation. Create collects a name, strategy pills (RANGE/LIST/HASH for PostgreSQL; RANGE/LIST for MySQL) and the dialect-specific bounds clause. Rename shows the immutable bounds for context; drop lists the partition being removed and warns that its rows are dropped. The Partitions tab is hidden for SQL Server, whose partitioning is configured with partition functions and schemes rather than per-table DDL. |
| `ColumnModal`, `ColumnSqlConfirmationModal` | Add/edit column form (name, type, nullable, default, comment; primary key stays NOT NULL). Data type is a dialect-aware hand-rolled dropdown of common SQL types (SQL Server defaults to `NVARCHAR(255)`); an existing custom type stays selectable when editing. **Review SQL** does not execute anything: it opens a second modal showing the exact dialect-aware `ALTER TABLE` / `COMMENT ON COLUMN` (PostgreSQL), inline `COMMENT` (MySQL) or `sp_rename` / `sp_addextendedproperty` (SQL Server) statements before **Execute SQL**. Deleting a column skips the form and shows that confirmation directly. |
| `InsertRowModal` | Form-driven row editor (`lib/widgets/modals/insert_document_modal.dart`), used for insert, edit and clone. One labelled field per `SqlTable.columns` entry instead of a JSON blob: booleans render as a checkbox, JSON/array columns as a multi-line JSON box, everything else as a single-line input. Field hints show `type · NOT NULL/nullable/default`. **Live type validation:** each text field carries a status icon that follows the typing — a green check when the value parses into the column's type, the red `activity` glyph plus an inline message when it does not (`"published_year" expects a whole number.`), and nothing while the field is deliberately blank (NULL/DEFAULT/empty nullable). An invalid field also gets a red `CompassInput.hasError` border. Validation is `checkDraft` in `lib/utils/sql_row_form.dart`; it is diagnostic only, so the single source of truth for what gets written stays `parseDraft`. **NULL and an empty value are distinct states**: nullable columns carry a `NULL` chip and `DEFAULT` columns a `DEFAULT` chip (insert only), shown above the (disabled) input so a cleared field never silently becomes `''`; clearing the flag lets the user type again. A typed empty string is saved as `''`, never as `NULL`. The primary key is editable (with a regenerate action) on insert and read-only when editing, because it identifies the target row. `parseDraft` resolves each field as `DEFAULT` (omit the column) → `NULL` → typed text, and rejects NULL/DEFAULT where the column forbids it. `onInsert → String?`: `null` closes the modal; non-null shows a `CompassErrorBanner`. Clone always inserts a fresh row with a new primary key. |
| `DeleteRowModal` | Danger confirmation showing the row's primary key and optional JSON preview. |
| `ImportExportModal` | **JSON / CSV / SQL** format cards on both import and export, stacked horizontally at every width: compact icon-and-label cards below 520 px, full description cards above it. Each card uses its own SVG — braces for JSON, a grid for CSV, a database for SQL — instead of a generic code glyph (`.sql` files are detected by extension). Clipboard/file actions (`file_selector`), preview + status banner. **Download is platform-split:** desktop saves through `getSaveLocation`; Android/iOS have no save dialog in `file_selector` (`getSavePath` throws `UnimplementedError`), so `lib/services/export_share.dart` streams into `<cache>/rusa_export/<stamp>/` and shares it — Android hands the exact path to the `rusa/export_share` channel, which shares it in place through the app's `FileProvider` (`res/xml/export_file_paths.xml`), iOS uses `share_plus` — with "Exported N rows … Choose where to save it in the share sheet." as the status. Day-old export directories are swept on the next export. SQL export emits one `INSERT INTO … VALUES …;` per row via `sqlInsertStatement` (`lib/utils/sql_export.dart`), so its output can be pasted straight back into Import; query results use the placeholder table name `query_result` and the dialog says to rename it. **Exports stream** (see "Streamed exports" below) rather than building one giant String, so a large result never has to fit in RAM; a **Stop** button appears in the progress panel while a stream is running. Import also shows **Import Mode** (`import-mode-append` / `import-mode-replace`, with a destructive warning for replace and a `Replace & Import` button) and **On Duplicate Primary Key** (`import-conflict-first` / `import-conflict-last`), both applied by `databaseEngine.importRows` in one transaction. Long operations show a progress panel (`import-export-progress`) with a label, percentage and `CompassProgressBar`: determinate for row-by-row import/streaming, indeterminate while waiting for the save dialog or the clipboard. Buttons, Cancel, header close and backdrop are disabled while busy. The Query tab opens it with `exportTitle: 'Export Result'` and the last `SqlQueryResult.rows`. |

### Streamed exports

`lib/services/row_exporter.dart` (ported from the `rusa-community` reference app) replaces
the old "serialise everything into one `String`, then `writeAsString`" path. Layers:

- **`RowExporter`** — `chunks()` is an `async*` generator yielding one encoded row at a time
  (`_jsonChunks` / `_csvChunks` / `_sqlChunks`), and `bytes()` utf8-encodes each chunk.
  `cancel()` stops at the next row boundary. Progress counters (`rowsWritten`,
  `bytesWritten`) are updated as it yields.
- **Sinks** — `SqlFileSink` wraps an `IOSink` and `flush()`es every 64 chunks so the queue
  stays bounded; `SqlMemorySink` is capped (`8 MB`) because clipboard content is inherently
  in memory, and throws `SqlExportTooLarge` past the cap.
- **`runSqlExport()`** pumps exporter → sink, reports progress at most every 120 ms, yields
  to the event loop every 64 rows, and calls `sink.abort()` on cancel/error (which deletes
  the partial file).

The JSON output is **byte-for-byte identical** to what
`JsonEncoder.withIndent('  ').convert(rows)` produced — `test/row_exporter_test.dart` asserts
that parity, plus parity for SQL and the SQL Server dialect. Keep those tests: the streaming
format is easy to drift (trailing newline, comma placement) and the parity tests are the only
thing pinning it.

Two things are deliberately not streamed: the CSV/SQL column list must be known before the
first row (computed once from the rows already in hand), and JSON needs its `[`/`]` wrapper.

**Testing note:** `runSqlExport` yields with `await Future.delayed(Duration.zero)`, which does
*not* advance under the widget-test fake clock — a `testWidgets` that awaits it directly
hangs until the 10-minute timeout. Drive it with an explicit
`await tester.pump(const Duration(milliseconds: 1))` loop (see
`export dialog streams a large clipboard copy to completion`), or assert on
`RowExporter.chunks()` in a plain `test()`.
| `EulaModal`, `PrivacyPolicyModal` | Render the bundled `EULA.md` / `PRIVACY.md` via `CompassMarkdownView`; edit the Markdown, not the widget. |
| `AboutModal` | `maxWidth 320`; deer brand mark, `r u s a` wordmark, tagline **a SQL database client**, `Version <pubspec>` chip (`AboutModal.appVersion`, mirrored from `pubspec.yaml` through `lib/app_info.dart`), and a non-affiliation disclaimer naming PostgreSQL, MySQL/MariaDB and Microsoft SQL Server as descriptive trademarks. |
| `OnboardingModal` | First-run welcome tour, a full-window cover (not a `CompassModalShell`). Four slides: welcome → sample data → theme → terms. Sample-data slide names the `library` and `social_networks` SQL tables and explains that the connection dialog opens when the tour finishes (and can be reopened from the header). The terms slide renders the full `EULA.md` in its own scrolling box with the acceptance controls pinned below. No close button, no backdrop dismissal; **Skip** jumps to the terms slide. Primary action stays disabled until the EULA box is ticked (first run); replays show **Done**. `onFinish` persists `eula_accepted` / `onboarding_done`. Design: 56 px header with `n / N` counter + Skip, one centered 448 px column, 12 px cards with accent ring, quiet bottom bar. |
| SQL command confirmation modal | Own `Positioned.fill` overlay (width 512) for risky SQL statements. |
| `ExportScopeModal` | Confirmation shown before the export modal, from two places: **Export Result** in the Query/SQL tab, and **Export** in the Rows view of a table (which previously dumped the whole catalogue mirror — every table row, ignoring the query bar filter — or only the loaded page on a live connection). Two choices: **Current page** (the rows in the grid / the sorted page on screen) and **Everything** (Query tab: re-runs the last statement without the page cap; Rows view: `buildSelectAllSql` reads every row matching the current WHERE/ORDER BY from the table). `rowsView: true` switches the title to **Export Rows** and the copy to the table/filter wording. While the uncapped read is in flight it shows an indeterminate `CompassProgressBar` and disables both choices/Cancel/backdrop, surfacing failures in a `CompassErrorBanner`. Keys: `export-scope-page`, `export-scope-all`. |
| `CompassActionSheet` | Touch overflow sheet; a root-`Stack` child like the modals. Header sheet carries Connect / Reset Samples / Open SQL tab / Disconnect / theme picker / Report Bug / EULA / Privacy / Show Welcome Screen / About; query sheet carries query-option actions. |
| `CompassProgressBar` | Dependency-free bar in `lib/widgets/compass_progress_bar.dart`. `value: null` slides an indeterminate segment (uncapped query runs, save/copy); `value: 0.0–1.0` fills left-to-right (import rows, export serialization). |

## Table views — `lib/widgets/views/`

Most class names stay stable across the SQL rewrite (the former `SchemaView` is now
`StructureView`), and their data types changed:

| Widget | Target props / behavior |
|---|---|
| `DocumentTreeView` | `table: SqlTable`, `rows: List<SqlRow>`, `onEditRow`, `onCloneRow`, `onDeleteRow`. One card per row with a primary-key badge and copy/pencil/trash actions; recursive value tree, collapsed by default, SQL-type-coloured labels (reusing the `theme.bson*` tokens). The badge and leaf values are `CompassSelectableText` (highlight/copy via the custom menu); keys, type labels and collapsed summaries stay plain `Text`. |
| `DocumentJsonView` | `table`, `rows`, `onUpdateRow`. Pretty JSON per row; the read-only body is `CompassSelectableText` so it can be highlighted and copied. Inline editing swaps the body for a multi-line `CompassInput` with Save/Cancel; invalid JSON keeps the editor open with a `CompassErrorBanner`. |
| `DocumentTableView` | `table`, `rows`, `onEditRow`, `onDeleteRow`. Grid with columns from `SqlColumn`, primary-key column first; no clone action in table mode. Every cell value is `CompassSelectableText` (highlight/copy), while sortable header keys and row numbers stay plain `Text`. Column dividers are draggable: widths are remembered per table, clamped to 72–600 px, and the touch profile gives the handle the full finger-sized target. The header stays pinned and the body scrolls vertically, while the whole grid scrolls horizontally together, so a page taller than the viewport scrolls instead of overflowing. |
| No-primary-key rows | When `SqlTable.hasPrimaryKey` is false, the table view does not add a synthetic empty key column (and its `NULL` cells), and tree/JSON views omit the `key: ""` badge. JSON saves never write an empty key. |
| `StructureView` | `table`, `onAddColumn`, `onEditColumn`, `onDeleteColumn`; the renamed **Structure** tab. Table grid mirroring `IndexesView` with column name, type, nullable, default, comment, primary-key flag and row actions; narrow widths scroll horizontally. Views are read-only. |
| `RelationsView` | `table`; the **Relations** tab (tables only). Read-only horizontal-scroll grid of foreign keys: constraint name, local column, FK schema, FK table, FK column, ON UPDATE, ON DELETE. |
| `IndexesView` | `table`, `onCreateIndex`, `onDropIndex`; index name, columns, **UNIQUE** and **PRIMARY** yes/no flags and the drop action. The old PROPERTIES and SIZE columns are gone. |
| `TriggersView` | `table`; the **Triggers** tab (tables only). Read-only horizontal-scroll grid with trigger name, timing (BEFORE/AFTER/INSTEAD OF), events and the executed statement. |
| `PartitionsView` | `table`, `onCreatePartition`, `onRenamePartition`, `onDropPartition`; the **Partitions** tab for tables only. Horizontal-scroll grid with partition name, strategy, bounds, row count, size and rename/drop actions. |
| `SqlQueryView` | Replaces `AggregationsView`: `db, schema, table, initialSql`, `onResult(result, sql, page)`, `onSqlChanged`, `onExportResult`, plus `initialResult` / `initialLastSql` / `initialResultPage` for restoring a tab and `databases` / `onSelectDatabase` for the **Database** picker (`sql-database-dropdown`, options `sql-database-option-<name>`). The picker renders only when a database list is supplied, and `main.dart` supplies it for SQL tabs only — a table tab's Query section stays scoped to the sidebar selection. SQL-coloured raw SQL editor with **Auto Format** (`formatSql`, whitespace-only re-indent), Copy SQL, Run and **Export Result** actions, result grid, error banner and row count. The action bar is responsive: below 640 px it is a 2×2 grid of equal-width, equal-height cells (Auto Format · Copy SQL / Export · Run) with centred labels, so the buttons no longer wrap into ragged left-aligned runs; the icons are dropped there (a 44 dp cell has no room for a glyph plus a label) and "Export Result" shortens to "Export" so the label survives the 1.3× OS text scale. The **Database** picker follows the same breakpoint — a full-width selector under its label instead of the inline pill. SELECTs are fetched 200 rows at a time; Previous/Next re-run the last statement with a new OFFSET, so the whole result is navigable without materialising it. A full page of an inexact result keeps Next enabled even when the driver omits the look-ahead row, and an empty page shows "No rows on this page" with Previous still available. A leading `-- …` comment above the SELECT does not disable paging. The former Save as View action is gone. |
| `ShowDdlView` | Read-only DDL for both tables and views. A view shows `CREATE OR REPLACE VIEW … AS SELECT …;` from `buildViewDdl`; a table shows a `CREATE TABLE` script from `buildTableDdl`. There is no Update View action — copy the script or **Open in Query** to change the object. **Reload** re-fetches a view definition with `refreshViewDefinition`; the tab also loads it on open when missing, showing the real catalog error in the script when it cannot. The script is SQL-coloured through `SqlSyntaxTextController`, like the Query tab. |

## Chrome widgets — `lib/widgets/`

| Widget | Notes |
|---|---|
| `CompassHeader` | 56 px bar: Rusa mark + wordmark → connect modal, connection pill, Reset Samples (local engine only), **SQL** (opens a new SQL tab via `onOpenSqlTab`; works without a table, defaulting to the selected — else first — database), Disconnect/Connect. Below 1100 px the labelled actions move into a `CompassActionSheet` and a `⋮` button opens the theme picker / Report Bug / EULA / Privacy / Welcome / About menu. The selected `CompassThemeVariant` is passed in explicitly. |
| `CompassSidebar` | 256 px docked tree (touch starts at 85% of the viewport, capped at 320 px); the right edge is draggable to resize it, clamped to 180–520 px. The search box filters the tree rather than just selecting containers — a table/function is shown only when its own name matches, and databases/schemas survive only as ancestors of a match (or when they match themselves, which keeps their whole subtree browsable). Non-matching siblings are hidden and every match is auto-expanded. expandable databases, trailing create/rename/drop controls, refresh + Create Database footer. The selected database/schema opens automatically on connect; expanding any other database calls `onExpandDatabase(db)` so the host can load its catalogue on all three live services (a `Loading schemas…` / `Loading tables…` placeholder shows until it arrives). Tables and views list first, then a `FUNCTIONS` group per schema (`signature` + return type) that calls `onOpenFunction(db, schema, name)`; table selection uses `onOpenTable(db, schema, table)`. Table rows are 44 dp tall on touch because their icon buttons force the minimum; function rows hold no icon, so the touch profile gives them an explicit `minHeight: minTapTarget`, a 4 dp gap, and moves the return type underneath the signature (`returns SETOF books`). The signature takes the full row width and may wrap to two lines (at the 272 dp drawer of a 320 dp phone it used to read `search_books(ne…SETOF books`); on desktop the row stays a single line with the type on the right. |
| `CompassQueryBar` | SQL-coloured WHERE field plus ORDER BY / OFFSET / LIMIT options; the old COLUMNS projection input is gone and the engine always selects `*`. **Nothing executes on type**: options commit only on **Find** (`onExecute`). Typed option values must therefore survive until Find — do **not** re-add a blur handler that snaps OFFSET/LIMIT back to `widget.options`, because tapping Find (or another field) moves focus and would silently discard `LIMIT 5` back to `20`; `didUpdateWidget` only re-syncs while the field is unfocused. Options toggle is owned by `main.dart` so the touch overflow sheet can drive it. On narrow windows the WHERE field takes full width and the buttons wrap. Its `Time:` readout uses `formatExecutionTime` (`utils/sql_duration.dart`), so sub-millisecond work reads in µs instead of `0.0ms`. |
| `CollectionTabBar` | Browser-like tabs; each `CollectionTab` stores its own database/schema/table, section, view mode and query options. A SQL tab (`isSqlTab`) gets a `code` icon and the title **SQL** with its `db.schema` subtitle, so it is distinguishable from the table tab it mirrors. |
There is no document-shell command interpreter any more; completion suggests SQL keywords,
database/schema/table names and column names.

## Touch layer and system insets

- `CompassDensity.of(context)` supplies `minTapTarget` (20 dp desktop / **44 dp** touch).
  Touch profile when viewport < 768 dp or the platform is Android/iOS/Fuchsia; the docked
  desktop layout switches at 1024 dp on touch platforms (`desktopBreakpointFor`).
- OS text scale is clamped to 0.8–1.3; the shell `Column` is wrapped in
  `SafeArea(top: false)` so the keyboard/nav-bar inset does not break the dense layout.
- Horizontally scrollable toolbars keep the Table/JSON/Tree switcher, row count and pager
  usable at 320 px.

## Text selection context menu — `lib/widgets/compass_text_menu.dart`

Material's `AdaptiveTextSelectionToolbar` needs `MaterialLocalizations`, so bare
`EditableText`s get `contextMenuBuilder: compassTextContextMenuBuilderFor(link, density: …)`
and `onTapOutside: compassHandleTapOutside`, and must be wrapped in a
`CompositedTransformTarget(link: …)` with a matching `LayerLink` (otherwise the menu opens in
the window corner). Copy/paste do nothing without this wiring. The menu is a
`CompositedTransformFollower` whose offset comes from `EditableTextState.contextMenuAnchors` —
beside the selected text, below when it fits and above the secondary anchor otherwise, clamped
to the viewport. That matters for the tall multi-line JSON body, whose bottom-left can be
off-screen. It is content-sized (`IntrinsicWidth` inside `minWidth 168 / maxWidth 208`, plus
`UnconstrainedBox`) because the root overlay hands entries viewport-sized constraints.

`CompassEditableText` (`lib/widgets/compass_editable_text.dart`) is the wrapper every **editable**
field uses. Flutter 3.50 does not put tap/drag/long-press/right-click handlers on a bare
`EditableText`; they come from `TextSelectionGestureDetectorBuilder`. Without it the field shows
an I-beam cursor but right-clicking or long-pressing does nothing, even though
`contextMenuBuilder` is set. The wrapper implements `TextSelectionGestureDetectorBuilderDelegate`,
owns a `GlobalKey<EditableTextState>`, tracks `showSelectionHandles`, sets
`rendererIgnoresPointer: true`, and wires the menu builder and tap-outside handler. It also
defaults `selectionColor` to `theme.accent.withValues(alpha: 0.35)` so inputs visibly highlight
selected text. `CompassInput`, the query bar fields, the sidebar search field and every other
editable field use it; `CompassSelectableText` uses the same gesture builder for read-only values.

### Read-only copyable values — `lib/widgets/compass_selectable_text.dart`

`CompassSelectableText` (and `.rich`) makes document values highlightable/copyable without
Material's `SelectableText`. It is a read-only `EditableText` with the custom menu and tap-outside
handler above, wrapped in `TextSelectionGestureDetectorBuilder` — a bare `EditableText` only
paints the I-beam cursor; the builder is what turns tap/drag/long-press into a selection.
`rendererIgnoresPointer: true` stops the editable's own recognizers competing for the pointer.
Single-line values use `maxLines: 1`; the JSON body passes `maxLines: null`. `.rich` keeps a
prebuilt `TextSpan` via `_SpanTextController`, so syntax colours survive while the controller's
plain value stays in sync for selection and copying. The tree's primary-key badge and leaf
values, the read-only JSON body and all table cell values use it; property keys, type labels,
collapsed summaries, column headers and row numbers stay plain `Text`.

## Icons — `lib/icons/compass_svg_icons.dart`

`CompassSvg({required String svgString, double size, Color color})` renders inline SVG
strings from `CompassSvgIcons` (no asset files, no Material `Icon`). The catalog includes
`rusa`, `database`, `table`, `search`, `terminal` (kept from the removed shell), `code`,
`check`, `copy`, `pencil`, `trash`, `chevronDown`/`chevronUp` and `close`. Add new icons as
new `static const String` SVG literals using `currentColor` for strokes.

### Database dialect marks

`CompassSvgIcons.postgresql` / `.mysql` / `.sqlServer` identify the engine. Never pick one
directly: use the `SqlDialectIcon` extension (`lib/icons/sql_dialect_icon.dart`), which also
supplies `iconSemanticLabel` for screen readers. Surfaces using it: the connection dialog's
dialect chips and saved-profile rows, the header connection pill (replacing the old
unlabelled status dot), and the sidebar's database rows (`CompassSidebar.dialect`, which
falls back to the generic `database` glyph when null).

- PostgreSQL and MySQL/MariaDB use those engines' published open-source marks
  (simple-icons, CC0). The MySQL glyph also contains the "MySQL" wordmark, so its `viewBox`
  is cropped to the dolphin alone — the wordmark is unreadable at chip size.
- **SQL Server uses a neutral DNA-helix glyph**, not Microsoft's mark. Microsoft's logo (the
  red/silver "dynamic grid") is trademarked and not redistributable, and Rusa is an
  unaffiliated client that references SQL Server descriptively; a helix reads as a data
  store without borrowing any vendor's logo. Do not replace it with the Microsoft SQL Server
  logo — that would also contradict the non-affiliation stance in About / EULA / Privacy.

All three were rasterised and checked at 11–48 px — update that check if you swap a glyph,
since a valid-looking path can still vanish at chip size. The helix is deliberately
stroke-based with a tight square `viewBox` (`2.5 2.5 19 19`) so it matches the visual weight
of the two filled marks beside it.

## Typography and themes

- `CompassTypography` factories: `title`, `header`, `bodyRegular`, `bodyMedium`, `caption`,
  `monoSmall`, `monoMedium`, `monoRegular`. Families ship with the app: `Inter` (UI),
  `JetBrains Mono` (code) and `Outfit` (display) — keep these in sync with `pubspec.yaml`.
  `google_fonts` is in pubspec but deliberately not imported.
- `CompassTheme` is an `InheritedWidget` carrying a `CompassThemeVariant`; colors come from
  `CompassTheme.of(context)` getters. In `main.dart` State use `CompassTheme.palette(_themeVariant)`
  because its context sits above the provider.
- Variants (`lib/theme/compass_theme_presets.dart`): dark `rainForestNight` (**default**),
  `dracula`, `tokyoNight`, `nightOwl`; light `sunnyRainForest`, `monokaiLight`,
  `tokyoNightLight`, `materialLight`. The header menu and touch sheet group them as
  `DARK THEMES` / `LIGHT THEMES`.
- `CompassColors` holds semantic tokens (error/warning/info, `modalOverlay`, scrollbars) and
  the legacy `bson*` syntax colors, reused for SQL type highlighting.
- `formatSql` (`lib/utils/sql_formatter.dart`) re-indents a statement: one column per line
  for multi-item `SELECT`/`SET`/`VALUES`/`RETURNING` lists, `AND`/`OR` conditions on their
  own indented line, joins/`ON`/`GROUP BY`/`ORDER BY` on new lines and subqueries indented one
  level. It only moves whitespace — casing, strings and comments are untouched, and unknown
  characters are preserved — so **Auto Format** is always safe to press.
- `SqlSyntaxTextController` (`lib/utils/sql_syntax_text_controller.dart`) colours keywords,
  strings, numbers, comments, quoted identifiers and functions in every `CompassThemeVariant`.
  It is used by the query bar WHERE field, the Query tab editor and the DDL tab; the older
  `JsonSyntaxTextController` remains for JSON-only surfaces.
