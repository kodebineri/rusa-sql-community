import 'package:flutter/widgets.dart';

import '../icons/compass_svg_icons.dart';
import '../icons/sql_dialect_icon.dart';
import '../models/sql_models.dart';
import '../theme/compass_colors.dart';
import '../theme/compass_density.dart';
import '../theme/compass_theme.dart';
import '../theme/compass_typography.dart';
import 'compass_editable_text.dart';
import 'compass_hover.dart';
import 'compass_icon_button.dart';
import 'compass_spinner.dart';

/// Three-level database → schema → table navigator.
///
/// The sidebar reads the synchronous mirror exposed by the engine, so it can
/// rebuild during `build()` without any asynchronous work of its own. Every
/// mutation is delegated to the host through the callbacks below.
class CompassSidebar extends StatefulWidget {
  final List<SqlDatabase> databases;
  final String? selectedDb;
  final String? selectedSchema;
  final String? selectedTable;

  /// Dialect of the active session, used for the per-database engine mark.
  ///
  /// Null falls back to the generic database glyph, so the widget still works
  /// when rendered without a connection (tests, onboarding previews).
  final SqlDialect? dialect;

  final void Function(String db, String schema, String table) onOpenTable;
  final void Function(String db, String schema, String function)?
      onOpenFunction;

  /// Loads a database's catalogue when it is first expanded. Live services
  /// only fetch the connected database while connecting; the host resolves
  /// this through the engine's `loadDatabase`.
  final Future<void> Function(String db)? onExpandDatabase;

  final VoidCallback onRefresh;

  final ValueChanged<String>? onCreateDatabase;
  final void Function(String db, String schema)? onCreateTable;
  final ValueChanged<String>? onRenameDatabase;
  final void Function(String db, String schema, String oldName, String newName)?
      onRenameTable;
  final ValueChanged<String>? onDropDatabase;
  final void Function(String db, String schema, String table)? onDropTable;

  const CompassSidebar({
    super.key,
    required this.databases,
    required this.selectedDb,
    required this.selectedSchema,
    required this.selectedTable,
    required this.onOpenTable,
    this.dialect,
    this.onOpenFunction,
    this.onExpandDatabase,
    required this.onRefresh,
    this.onCreateDatabase,
    this.onCreateTable,
    this.onRenameDatabase,
    this.onRenameTable,
    this.onDropDatabase,
    this.onDropTable,
  });

  @override
  State<CompassSidebar> createState() => _CompassSidebarState();
}

class _CompassSidebarState extends State<CompassSidebar> {
  /// Only the bundled sample databases and their default schema start open;
  /// everything else is collapsed until the user touches it.
  final Set<String> _expandedDbs = <String>{'library', 'social_networks'};
  final Set<String> _expandedSchemas = <String>{
    'library.public',
    'social_networks.public',
  };

  /// Databases whose catalogue load is in flight, for the placeholder text.
  final Set<String> _loadingDbs = <String>{};

  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'sidebar-search');

  /// User-adjusted width. Until the first drag the host's default is used.
  double? _userWidth;
  bool _resizing = false;

  static const double _minWidth = 180.0;
  static const double _maxWidth = 520.0;

  /// Anchors the hand-rolled copy/paste menu to the search field.
  final LayerLink _searchMenuAnchor = LayerLink();

  CompassTheme get _theme => CompassTheme.of(context);

  double _defaultWidth(BuildContext context, CompassDensity density) {
    if (!density.isTouch) return 256.0;
    // Touch starts wide enough for the three-level tree, but never covers the
    // whole screen before the user chooses otherwise.
    final width = (MediaQuery.maybeOf(context)?.size.width ?? 360.0) * 0.85;
    return width.clamp(0.0, 320.0);
  }

  double _widthFor(BuildContext context, CompassDensity density) =>
      (_userWidth ?? _defaultWidth(context, density)).clamp(
        _minWidth,
        _maxWidth,
      );

  void _resizeSidebar(double delta) {
    setState(() {
      _userWidth = (_widthFor(context, CompassDensity.of(context)) + delta)
          .clamp(_minWidth, _maxWidth);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CompassSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final databasesChanged = !identical(widget.databases, oldWidget.databases);
    final selectionChanged = widget.selectedDb != oldWidget.selectedDb ||
        widget.selectedSchema != oldWidget.selectedSchema;
    if (!databasesChanged && !selectionChanged) return;

    // A new connection (or a newly selected table) should open the tree at the
    // selected database/schema instead of showing only collapsed database rows.
    final selectedDb = widget.selectedDb;
    if (selectedDb == null ||
        !widget.databases.any((db) => db.name == selectedDb)) {
      return;
    }
    _expandedDbs.add(selectedDb);
    final selectedSchema = widget.selectedSchema;
    if (selectedSchema != null) {
      _expandedSchemas.add('$selectedDb.$selectedSchema');
    }
  }

  Future<void> _toggleDb(String db) async {
    final expanding = !_expandedDbs.contains(db);
    setState(() {
      if (!_expandedDbs.remove(db)) _expandedDbs.add(db);
    });
    if (!expanding) return;

    final loader = widget.onExpandDatabase;
    if (loader == null) return;
    setState(() => _loadingDbs.add(db));
    try {
      await loader(db);
    } catch (_) {
      // The host reports catalogue failures through the engine's onError.
    } finally {
      if (mounted) setState(() => _loadingDbs.remove(db));
    }
  }

  void _toggleSchema(String db, String schema) {
    final key = '$db.$schema';
    setState(() {
      if (!_expandedSchemas.remove(key)) _expandedSchemas.add(key);
    });
  }

  String _defaultSchema(SqlDatabase db) {
    if (db.schemaList.isEmpty) return 'public';
    for (final schema in db.schemaList) {
      if (schema.name == 'public') return schema.name;
    }
    return db.schemaList.first.name;
  }

  /// Filters the tree to the search query.
  ///
  /// A node is kept when its own name matches (then its whole subtree is shown,
  /// so a matched database/schema stays browsable) or when one of its
  /// descendants matches. Non-matching siblings are hidden — searching
  /// "users" shows the `users` table only, not every table of its schema.
  List<_SidebarDatabase> _filteredTree() {
    final query = _searchQuery.trim().toLowerCase();
    bool matches(String name) =>
        query.isEmpty || name.toLowerCase().contains(query);

    final result = <_SidebarDatabase>[];
    for (final db in widget.databases) {
      final dbMatches = matches(db.name);
      final schemas = <_SidebarSchema>[];
      for (final schema in db.schemaList) {
        final schemaMatches = dbMatches || matches(schema.name);
        final tables = schema.tableList
            .where((table) => schemaMatches || matches(table.name))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        final functions = schema.functionList
            .where((function) => schemaMatches || matches(function.name))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
        if (schemaMatches || tables.isNotEmpty || functions.isNotEmpty) {
          schemas.add(_SidebarSchema(schema, tables, functions));
        }
      }
      if (dbMatches || schemas.isNotEmpty) {
        result.add(_SidebarDatabase(db, schemas));
      }
    }
    return result
      ..sort((a, b) => a.database.name.toLowerCase().compareTo(
            b.database.name.toLowerCase(),
          ));
  }

  @override
  Widget build(BuildContext context) {
    final density = CompassDensity.of(context);
    final filtered = _filteredTree();
    final searching = _searchQuery.trim().isNotEmpty;

    final width = _widthFor(context, density);
    final handleWidth = density.isTouch ? density.minTapTarget : 12.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: width,
          decoration: BoxDecoration(
            color: _theme.bgSidebar,
            border: Border(right: BorderSide(color: _theme.border, width: 1.0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header: title, actions, search input.
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  border: Border(
                      bottom: BorderSide(color: _theme.border, width: 1.0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            CompassSvg(
                              svgString: CompassSvgIcons.layers,
                              size: 14.0,
                              color: _theme.accent,
                            ),
                            const SizedBox(width: 6.0),
                            Text(
                              'DATABASES',
                              style: CompassTypography.badge(
                                  color: _theme.textSecondary),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            CompassIconButton(
                              svgString: CompassSvgIcons.rotateCcw,
                              onTap: widget.onRefresh,
                              size: 14.0,
                              padding: 4.0,
                              color: _theme.textMuted,
                              semanticLabel: 'Refresh databases',
                            ),
                            if (widget.onCreateDatabase != null) ...[
                              const SizedBox(width: 4.0),
                              CompassIconButton(
                                svgString: CompassSvgIcons.plus,
                                onTap: () => widget.onCreateDatabase
                                    ?.call(widget.selectedDb ?? ''),
                                size: 16.0,
                                padding: 4.0,
                                color: _theme.accent,
                                semanticLabel: 'Create database',
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8.0),
                    Container(
                      height: density.isTouch ? 44.0 : 32.0,
                      padding: const EdgeInsets.symmetric(horizontal: 8.0),
                      decoration: BoxDecoration(
                        color: _theme.bgInput,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: _theme.border, width: 1.0),
                      ),
                      child: Row(
                        children: [
                          CompassSvg(
                            svgString: CompassSvgIcons.search,
                            size: 13.0,
                            color: _theme.textMuted,
                          ),
                          const SizedBox(width: 8.0),
                          Expanded(
                            child: CompositedTransformTarget(
                              link: _searchMenuAnchor,
                              child: CompassEditableText(
                                controller: _searchController,
                                focusNode: _searchFocus,
                                anchorLink: _searchMenuAnchor,
                                style: CompassTypography.bodyRegular(
                                    color: _theme.textPrimary),
                                cursorColor: _theme.accent,
                                backgroundCursorColor: _theme.bgInput,
                                onChanged: (value) =>
                                    setState(() => _searchQuery = value),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Scrollable database / schema / table tree.
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 6.0, vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final db in filtered)
                        _buildDatabaseItem(db, searching),
                      if (filtered.isEmpty && searching)
                        Padding(
                          padding: const EdgeInsets.all(12.0),
                          child: Text(
                            'No databases, schemas or tables match the search',
                            style: CompassTypography.caption(
                                color: _theme.textMuted),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // Footer: create database action.
              if (widget.onCreateDatabase != null)
                Container(
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: _theme.bgPanel,
                    border: Border(
                        top: BorderSide(color: _theme.border, width: 1.0)),
                  ),
                  child: GestureDetector(
                    onTap: () =>
                        widget.onCreateDatabase?.call(widget.selectedDb ?? ''),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      decoration: BoxDecoration(
                        color: _theme.bgSubtle,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: _theme.border, width: 1.0),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CompassSvg(
                            svgString: CompassSvgIcons.plus,
                            size: 14.0,
                            color: _theme.accent,
                          ),
                          const SizedBox(width: 6.0),
                          Text(
                            'Create Database',
                            style: CompassTypography.header(
                                color: _theme.textPrimary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // The grip sits fully inside the sidebar so the main pane (a later
        // Row child) can never paint over its hit area.
        Positioned(
          right: 0.0,
          top: 0.0,
          bottom: 0.0,
          width: handleWidth,
          child: Semantics(
            label: 'Resize sidebar',
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {},
                onHorizontalDragStart: (_) => setState(() => _resizing = true),
                onHorizontalDragUpdate: (details) =>
                    _resizeSidebar(details.delta.dx),
                onHorizontalDragEnd: (_) => setState(() => _resizing = false),
                onHorizontalDragCancel: () => setState(() => _resizing = false),
                child: Container(
                  color: const Color(0x00000000),
                  alignment: Alignment.centerRight,
                  child: Container(
                    width: 2.0,
                    height: 16.0,
                    color: _resizing ? _theme.accent : _theme.border,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDatabaseItem(_SidebarDatabase entry, bool searching) {
    final db = entry.database;
    final expanded = searching || _expandedDbs.contains(db.name);
    final selected = widget.selectedDb == db.name &&
        widget.selectedSchema == null &&
        widget.selectedTable == null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CompassHover(
            onTap: () => _toggleDb(db.name),
            builder: (hovered) => Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
              decoration: BoxDecoration(
                color: selected
                    ? _theme.bgSubtle
                    : (hovered ? _theme.bgHover : const Color(0x00000000)),
                borderRadius: BorderRadius.circular(6.0),
              ),
              child: Row(
                children: [
                  CompassIconButton(
                    svgString: expanded
                        ? CompassSvgIcons.chevronDown
                        : CompassSvgIcons.chevronRight,
                    onTap: () => _toggleDb(db.name),
                    size: 13.0,
                    padding: 0.0,
                    color: _theme.textMuted,
                    semanticLabel:
                        expanded ? 'Collapse ${db.name}' : 'Expand ${db.name}',
                  ),
                  const SizedBox(width: 6.0),
                  Semantics(
                    label: widget.dialect == null
                        ? 'Database'
                        : widget.dialect!.iconSemanticLabel,
                    image: true,
                    child: CompassSvg(
                      svgString: widget.dialect?.iconSvg ??
                          CompassSvgIcons.database,
                      size: 14.0,
                      color: _theme.accent,
                    ),
                  ),
                  const SizedBox(width: 6.0),
                  Expanded(
                    child: Text(
                      db.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: selected
                          ? CompassTypography.header(color: _theme.textPrimary)
                          : CompassTypography.bodyMedium(
                              color: _theme.textSecondary),
                    ),
                  ),
                  if (widget.onRenameDatabase != null) ...[
                    CompassIconButton(
                      svgString: CompassSvgIcons.pencil,
                      onTap: () => widget.onRenameDatabase!(db.name),
                      size: 12.0,
                      padding: 0.0,
                      color: _theme.textMuted,
                      semanticLabel: 'Rename ${db.name}',
                    ),
                    const SizedBox(width: 6.0),
                  ],
                  if (widget.onDropDatabase != null)
                    CompassIconButton(
                      svgString: CompassSvgIcons.trash,
                      onTap: () => widget.onDropDatabase!(db.name),
                      size: 13.0,
                      padding: 0.0,
                      color: _theme.textMuted,
                      semanticLabel: 'Drop ${db.name}',
                    ),
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              margin: const EdgeInsets.only(left: 16.0),
              padding: const EdgeInsets.only(left: 8.0, top: 2.0),
              decoration: BoxDecoration(
                border:
                    Border(left: BorderSide(color: _theme.border, width: 1.0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (entry.schemas.isEmpty && !searching)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 4.0, horizontal: 8.0),
                      child: Text(
                        _loadingDbs.contains(db.name)
                            ? 'Loading schemas…'
                            : 'No schemas',
                        style:
                            CompassTypography.caption(color: _theme.textMuted),
                      ),
                    )
                  else
                    for (final schema in entry.schemas)
                      _buildSchemaItem(db, schema, searching),
                  if (widget.onCreateTable != null)
                    GestureDetector(
                      onTap: () =>
                          widget.onCreateTable!(db.name, _defaultSchema(db)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.0, vertical: 4.0),
                        child: Row(
                          children: [
                            CompassSvg(
                              svgString: CompassSvgIcons.plus,
                              size: 11.0,
                              color: _theme.textMuted,
                            ),
                            const SizedBox(width: 6.0),
                            Expanded(
                              child: Text(
                                'Create Table',
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                                style: CompassTypography.caption(
                                    color: _theme.textMuted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSchemaItem(
    SqlDatabase db,
    _SidebarSchema entry,
    bool searching,
  ) {
    final schema = entry.schema;
    final key = '${db.name}.${schema.name}';
    final expanded = searching || _expandedSchemas.contains(key);
    final selected = widget.selectedDb == db.name &&
        widget.selectedSchema == schema.name &&
        widget.selectedTable == null;
    final tables = entry.tables;
    final functions = entry.functions;
    final touch = CompassDensity.of(context).isTouch;

    return Padding(
      padding: const EdgeInsets.only(bottom: 2.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CompassHover(
            onTap: () => _toggleSchema(db.name, schema.name),
            builder: (hovered) => Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
              decoration: BoxDecoration(
                color: selected
                    ? _theme.bgSubtle
                    : (hovered ? _theme.bgHover : const Color(0x00000000)),
                borderRadius: BorderRadius.circular(6.0),
              ),
              child: Row(
                children: [
                  CompassIconButton(
                    svgString: expanded
                        ? CompassSvgIcons.chevronDown
                        : CompassSvgIcons.chevronRight,
                    onTap: () => _toggleSchema(db.name, schema.name),
                    size: 11.0,
                    padding: 0.0,
                    color: _theme.textMuted,
                    semanticLabel: expanded
                        ? 'Collapse schema ${schema.name}'
                        : 'Expand schema ${schema.name}',
                  ),
                  const SizedBox(width: 6.0),
                  CompassSvg(
                    svgString: CompassSvgIcons.layers,
                    size: 13.0,
                    color: _theme.textMuted,
                  ),
                  const SizedBox(width: 6.0),
                  Expanded(
                    child: Text(
                      schema.name,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: selected
                          ? CompassTypography.bodyMedium(color: _theme.accent)
                          : CompassTypography.bodyRegular(
                              color: _theme.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 4.0),
                  Text(
                    '${tables.length}',
                    style: CompassTypography.monoSmall(color: _theme.textMuted),
                  ),
                  if (widget.onCreateTable != null) ...[
                    const SizedBox(width: 6.0),
                    CompassIconButton(
                      svgString: CompassSvgIcons.plus,
                      onTap: () => widget.onCreateTable!(db.name, schema.name),
                      size: 12.0,
                      padding: 0.0,
                      color: _theme.textMuted,
                      semanticLabel: 'Create table in ${schema.name}',
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              margin: const EdgeInsets.only(left: 14.0),
              padding: const EdgeInsets.only(left: 8.0, top: 2.0),
              decoration: BoxDecoration(
                border:
                    Border(left: BorderSide(color: _theme.border, width: 1.0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (tables.isEmpty && !searching)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 4.0, horizontal: 8.0),
                      child: Text(
                        _loadingDbs.contains(db.name)
                            ? 'Loading tables…'
                            : 'No tables',
                        style:
                            CompassTypography.caption(color: _theme.textMuted),
                      ),
                    )
                  else
                    for (final table in tables)
                      _buildTableItem(db.name, schema.name, table),
                  if (functions.isNotEmpty &&
                      widget.onOpenFunction != null) ...[
                    SizedBox(height: touch ? 10.0 : 4.0),
                    Padding(
                      padding: EdgeInsets.only(
                        left: 8.0,
                        bottom: touch ? 4.0 : 2.0,
                      ),
                      child: Text(
                        'FUNCTIONS',
                        style: CompassTypography.monoBold(
                          color: _theme.textMuted,
                          size: touch ? 10.0 : 9.0,
                        ),
                      ),
                    ),
                    for (final function in functions)
                      _buildFunctionItem(db.name, schema.name, function),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTableItem(String db, String schema, SqlTable table) {
    final selected = widget.selectedDb == db &&
        widget.selectedSchema == schema &&
        widget.selectedTable == table.name;

    return CompassHover(
      onTap: () => widget.onOpenTable(db, schema, table.name),
      builder: (hovered) => Container(
        margin: const EdgeInsets.only(bottom: 2.0),
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: selected
              ? _theme.greenBadgeBg
              : (hovered ? _theme.bgHover : const Color(0x00000000)),
          borderRadius: BorderRadius.circular(6.0),
          border: selected
              ? Border.all(color: _theme.greenBadgeBorder, width: 1.0)
              : null,
        ),
        child: Row(
          children: [
            CompassSvg(
              svgString:
                  table.isView ? CompassSvgIcons.eye : CompassSvgIcons.table,
              size: 13.0,
              color: table.isView
                  ? CompassColors.warningAmber
                  : (selected ? _theme.accent : _theme.textMuted),
            ),
            const SizedBox(width: 6.0),
            Expanded(
              child: Text(
                table.name,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: selected
                    ? CompassTypography.bodyMedium(color: _theme.accent)
                    : CompassTypography.bodyRegular(
                        color: _theme.textSecondary),
              ),
            ),
            const SizedBox(width: 4.0),
            _buildTableCount(table),
            if (widget.onRenameTable != null) ...[
              const SizedBox(width: 6.0),
              CompassIconButton(
                svgString: CompassSvgIcons.pencil,
                onTap: () => _requestRename(db, schema, table),
                size: 11.0,
                padding: 0.0,
                color: _theme.textMuted,
                semanticLabel: 'Rename ${table.name}',
              ),
            ],
            if (widget.onDropTable != null) ...[
              const SizedBox(width: 4.0),
              CompassIconButton(
                svgString: CompassSvgIcons.trash,
                onTap: () => widget.onDropTable!(db, schema, table.name),
                size: 12.0,
                padding: 0.0,
                color: _theme.textMuted,
                semanticLabel: 'Drop ${table.name}',
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Rename needs a new name, which the sidebar does not collect. An empty
  /// [newName] asks the host to open its rename form for this table.
  Widget _buildFunctionItem(
    String db,
    String schema,
    SqlFunction function,
  ) {
    final selected = widget.selectedDb == db &&
        widget.selectedSchema == schema &&
        widget.selectedTable == function.name;
    final density = CompassDensity.of(context);
    // Every other tree row is 44 dp tall on touch because it holds icon
    // buttons; a function row holds none, so it used to collapse to ~23 dp and
    // its rows touched each other. It also has two pieces of text, which do not
    // fit side by side in a phone-width sidebar.
    final touch = density.isTouch;

    final signature = Text(
      function.signature,
      maxLines: touch ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: selected
          ? CompassTypography.monoMedium(color: _theme.accent)
          : CompassTypography.monoSmall(color: _theme.textSecondary),
    );

    Widget content;
    if (touch) {
      content = Row(
        children: [
          CompassSvg(
            svgString: CompassSvgIcons.code,
            size: 13.0,
            color: selected ? _theme.accent : _theme.textMuted,
          ),
          const SizedBox(width: 6.0),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: density.minTapTarget),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  signature,
                  if (function.returnType.isNotEmpty) ...[
                    const SizedBox(height: 2.0),
                    Text(
                      'returns ${function.returnType}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompassTypography.caption(color: _theme.textMuted),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      content = Row(
        children: [
          CompassSvg(
            svgString: CompassSvgIcons.code,
            size: 13.0,
            color: selected ? _theme.accent : _theme.textMuted,
          ),
          const SizedBox(width: 6.0),
          Expanded(child: signature),
          if (function.returnType.isNotEmpty)
            Text(
              function.returnType,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CompassTypography.caption(color: _theme.textMuted),
            ),
        ],
      );
    }

    return CompassHover(
      onTap: () => widget.onOpenFunction?.call(db, schema, function.name),
      builder: (hovered) => Container(
        margin: EdgeInsets.only(bottom: touch ? 4.0 : 2.0),
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 5.0),
        decoration: BoxDecoration(
          color: selected
              ? _theme.greenBadgeBg
              : (hovered ? _theme.bgHover : const Color(0x00000000)),
          borderRadius: BorderRadius.circular(6.0),
          border: selected
              ? Border.all(color: _theme.greenBadgeBorder, width: 1.0)
              : null,
        ),
        child: content,
      ),
    );
  }

  void _requestRename(String db, String schema, SqlTable table) {
    widget.onRenameTable?.call(db, schema, table.name, '');
  }

  Widget _buildTableCount(SqlTable table) {
    if (table.isLoading) {
      return CompassSpinner(size: 11.0, color: _theme.textMuted);
    }
    final int? count =
        table.rowCount ?? (table.rows.isNotEmpty ? table.rows.length : null);
    return Text(
      count?.toString() ?? '—',
      style: CompassTypography.monoSmall(color: _theme.textMuted),
    );
  }
}

/// A schema plus the children that survived the search filter.
class _SidebarSchema {
  const _SidebarSchema(this.schema, this.tables, this.functions);

  final SqlSchema schema;
  final List<SqlTable> tables;
  final List<SqlFunction> functions;
}

/// A database plus the schemas/children that survived the search filter.
class _SidebarDatabase {
  const _SidebarDatabase(this.database, this.schemas);

  final SqlDatabase database;
  final List<_SidebarSchema> schemas;
}
