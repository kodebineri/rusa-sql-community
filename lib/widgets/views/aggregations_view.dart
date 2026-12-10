import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_duration.dart';
import '../../utils/sql_formatter.dart';
import '../../utils/sql_syntax_text_controller.dart';
import '../compass_icon_button.dart';
import '../modals/compass_modal.dart';
import 'tab_status_views.dart';

/// Raw SQL editor for the Query tab.
///
/// The query is scoped to a database/schema/table so the sample engine and the
/// live drivers can both resolve unqualified table names. Running the editor
/// calls [databaseEngine.executeSql], reports the [SqlQueryResult] through
/// [onResult], and keeps a small preview in this widget.
class SqlQueryView extends StatefulWidget {
  final String db;
  final String schema;
  final String table;
  final String initialSql;

  /// Called after a statement finishes with the rows now displayed.
  final void Function(SqlQueryResult result, String sql, int page)? onResult;

  /// Called on every editor edit so a tab can remember what was typed.
  final ValueChanged<String>? onSqlChanged;

  /// A previously run statement/result, restored when a tab is re-activated.
  final SqlQueryResult? initialResult;
  final String? initialLastSql;
  final int initialResultPage;

  /// Databases offered by the picker. Empty hides it.
  final List<String> databases;

  /// Called when the user picks another database to query.
  final ValueChanged<String>? onSelectDatabase;

  /// Exports the most recently returned result set.
  final ValueChanged<SqlQueryResult>? onExportResult;

  const SqlQueryView({
    super.key,
    required this.db,
    required this.schema,
    required this.table,
    required this.initialSql,
    this.onResult,
    this.onSqlChanged,
    this.initialResult,
    this.initialLastSql,
    this.initialResultPage = 0,
    this.databases = const <String>[],
    this.onSelectDatabase,
    this.onExportResult,
  });

  @override
  State<SqlQueryView> createState() => _SqlQueryViewState();
}

class _SqlQueryViewState extends State<SqlQueryView> {
  /// One page is one bounded server read, so memory never grows with the full
  /// result set. Navigation re-runs the last statement with a larger OFFSET.
  static const int _maxResultRows = 200;

  late final SqlSyntaxTextController _controller = SqlSyntaxTextController(
    text: widget.initialSql,
    // Replaced with the active palette in build(); reading it here would touch
    // an InheritedWidget before initState.
    theme: const CompassTheme(child: SizedBox.shrink()),
  );

  SqlQueryResult? _result;
  int _resultPage = 0;
  String? _lastSql;
  String? _error;
  bool _isRunning = false;
  bool _copied = false;
  bool _databaseOpen = false;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void initState() {
    super.initState();
    // Restore the previous run when a tab is re-activated (the widget is keyed
    // per tab, so this state does not survive a tab switch on its own).
    _result = widget.initialResult;
    _lastSql = widget.initialLastSql;
    _resultPage = widget.initialResultPage;
  }

  @override
  void didUpdateWidget(covariant SqlQueryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final targetChanged = oldWidget.db != widget.db ||
        oldWidget.schema != widget.schema ||
        oldWidget.table != widget.table;
    // Only push text the editor does not already show: the parent echoes the
    // live buffer back as `initialSql`, and assigning it again would move the
    // cursor to the end mid-edit.
    if (widget.initialSql != oldWidget.initialSql &&
        widget.initialSql != _controller.text) {
      _controller.text = widget.initialSql;
    }
    if (targetChanged) {
      _result = null;
      _resultPage = 0;
      _lastSql = null;
      _error = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _run({String? sql, int page = 0}) async {
    if (_isRunning) return;
    final statement = (sql ?? _controller.text).trim();
    if (statement.isEmpty) {
      setState(() => _error = 'Enter a SQL statement to run.');
      return;
    }

    setState(() {
      _isRunning = true;
      _error = null;
    });
    try {
      final result = await databaseEngine.executeSql(
        statement,
        db: widget.db,
        schema: widget.schema,
        maxRows: _maxResultRows,
        offset: page * _maxResultRows,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _resultPage = page;
        _lastSql = statement;
        _isRunning = false;
        if (result.message != null &&
            result.message!.trim().isNotEmpty &&
            result.message != 'Statement executed.') {
          _error = result.message;
        }
      });
      widget.onResult?.call(result, statement, page);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _error = databaseEngine.lastError ?? err.toString();
        _isRunning = false;
      });
    }
  }

  /// Whether another page may exist.
  ///
  /// A capped live query normally proves it by returning one row past the cap
  /// ([SqlQueryResult.hasMore]). Some drivers return exactly the cap instead,
  /// which would strand the user on page 1, so a full page of an inexact
  /// result is treated as "maybe more" and the next request probes it. An
  /// empty probe then disables the button again.
  bool _canPageForward(SqlQueryResult result) =>
      result.hasMore ||
      (!result.totalIsExact && result.rows.length >= _maxResultRows);

  void _changePage(int delta) {
    final next = _resultPage + delta;
    if (next < 0 || _isRunning || _lastSql == null) return;
    final result = _result;
    if (delta > 0 && (result == null || !_canPageForward(result))) return;
    _run(sql: _lastSql, page: next);
  }

  /// Re-indents the editor's SQL without touching its text content.
  void _formatSql() {
    final formatted = formatSql(_controller.text);
    if (formatted == _controller.text) return;
    _controller.text = formatted;
    widget.onSqlChanged?.call(formatted);
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _copySql() async {
    await Clipboard.setData(ClipboardData(text: _controller.text));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    _controller.theme = _theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildEditorCard(),
        const SizedBox(height: 12.0),
        _buildResultsCard(),
      ],
    );
  }

  Widget _buildEditorCard() {
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final target = <String>[
                widget.db,
                widget.schema,
                widget.table,
              ].where((part) => part.isNotEmpty).join('.');
              final title = Row(
                children: [
                  CompassSvg(
                    svgString: CompassSvgIcons.code,
                    size: 14.0,
                    color: _theme.accent,
                  ),
                  const SizedBox(width: 8.0),
                  Expanded(
                    child: Text(
                      target.isEmpty ? 'SQL Query' : 'SQL Query — $target',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompassTypography.header(
                        color: _theme.textPrimary,
                      ),
                    ),
                  ),
                ],
              );
              final compact = constraints.maxWidth < 640.0;
              // Actions. On a phone the row of natural-width buttons wrapped
              // into two ragged, left-aligned runs with Run stranded mid-line,
              // so the compact layout is a 2×2 grid of equal widths: labels are
              // centred, both rows share the same edges, and Run sits in the
              // primary (bottom-right) cell. Icons are dropped there — a
              // 44 dp-tall cell leaves no room for a glyph plus a label — and
              // "Export Result" shortens to "Export" so the label is not
              // ellipsized at the largest OS text scale.
              Widget secondary(
                      String label, String icon, VoidCallback? onTap) =>
                  CompassSecondaryButton(
                    label: label,
                    iconSvg: compact ? null : icon,
                    onTap: onTap,
                    fullWidth: compact,
                  );

              final autoFormat = secondary(
                'Auto Format',
                CompassSvgIcons.sliders,
                _isRunning || _controller.text.trim().isEmpty
                    ? null
                    : _formatSql,
              );
              final copySql = secondary(
                _copied ? 'Copied' : 'Copy SQL',
                _copied ? CompassSvgIcons.check : CompassSvgIcons.copy,
                _copySql,
              );
              final export = widget.onExportResult == null
                  ? null
                  : secondary(
                      compact ? 'Export' : 'Export Result',
                      CompassSvgIcons.download,
                      _result == null
                          ? null
                          : () => widget.onExportResult!(_result!),
                    );
              final run = CompassPrimaryButton(
                label: _isRunning ? 'Running…' : 'Run',
                iconSvg: CompassSvgIcons.play,
                onTap: _isRunning ? null : _run,
                fullWidth: compact,
              );

              if (compact) {
                final buttons = <Widget>[
                  autoFormat,
                  copySql,
                  if (export != null) export,
                  run,
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    title,
                    const SizedBox(height: 10.0),
                    for (var i = 0; i < buttons.length; i += 2) ...[
                      if (i > 0) const SizedBox(height: 8.0),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: buttons[i]),
                            if (i + 1 < buttons.length) ...[
                              const SizedBox(width: 8.0),
                              Expanded(child: buttons[i + 1]),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 12.0),
                  Wrap(
                    spacing: 8.0,
                    runSpacing: 8.0,
                    children: [
                      autoFormat,
                      copySql,
                      if (export != null) export,
                      run,
                    ],
                  ),
                ],
              );
            },
          ),
          if (widget.databases.isNotEmpty &&
              widget.onSelectDatabase != null) ...[
            const SizedBox(height: 10.0),
            _buildDatabasePicker(),
          ],
          const SizedBox(height: 10.0),
          CompassInput(
            controller: _controller,
            maxLines: 14,
            minLines: 10,
            minLinesAuto: false,
            autofocus: true,
            placeholder:
                'SELECT id, title\nFROM ${widget.table}\nWHERE id IS NOT NULL;',
            onChanged: (value) {
              widget.onSqlChanged?.call(value);
              if (_error != null) setState(() => _error = null);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 10.0),
            CompassErrorBanner(message: _error!),
          ],
        ],
      ),
    );
  }

  /// Compact database selector, so a SQL tab can query another database
  /// without a table being open.
  Widget _buildDatabasePicker() {
    final density = CompassDensity.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // On a phone the selector spans the card under its label, so it lines up
        // with the action grid above; on a wider card it stays an inline pill.
        final compact = constraints.maxWidth < 640.0;
        final label = Text(
          'Database',
          style: CompassTypography.monoSmall(color: _theme.textMuted),
        );
        final name = Text(
          widget.db.isEmpty ? 'Select database' : widget.db,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.monoMedium(
            color: _theme.textPrimary,
            size: 11.0,
          ),
        );
        final selector = GestureDetector(
          key: const Key('sql-database-dropdown'),
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _databaseOpen = !_databaseOpen),
          child: Container(
            constraints: BoxConstraints(minHeight: density.minTapTarget),
            padding:
                const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
            decoration: BoxDecoration(
              color: _theme.bgInput,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: _databaseOpen ? _theme.accent : _theme.border,
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
              children: [
                CompassSvg(
                  svgString: CompassSvgIcons.database,
                  size: 12.0,
                  color: _theme.accent,
                ),
                const SizedBox(width: 6.0),
                if (compact)
                  Expanded(child: name)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220.0),
                    child: name,
                  ),
                const SizedBox(width: 6.0),
                CompassSvg(
                  svgString: _databaseOpen
                      ? CompassSvgIcons.chevronUp
                      : CompassSvgIcons.chevronDown,
                  size: 11.0,
                  color: _theme.textMuted,
                ),
              ],
            ),
          ),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (compact) ...[
              label,
              const SizedBox(height: 4.0),
              selector,
            ] else
              Row(
                children: [label, const SizedBox(width: 8.0), selector],
              ),
            if (_databaseOpen) ...[
              const SizedBox(height: 6.0),
              Container(
                constraints:
                    BoxConstraints(maxHeight: density.minTapTarget * 5.0),
                decoration: BoxDecoration(
                  color: _theme.bgSubtle,
                  borderRadius: BorderRadius.circular(6.0),
                  border: Border.all(color: _theme.border, width: 1.0),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final name in widget.databases)
                        _buildDatabaseOption(name, density),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildDatabaseOption(String name, CompassDensity density) {
    final selected = name == widget.db;
    return GestureDetector(
      key: ValueKey<String>('sql-database-option-$name'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _databaseOpen = false);
        if (!selected) widget.onSelectDatabase?.call(name);
      },
      child: Container(
        constraints: BoxConstraints(minHeight: density.minTapTarget),
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : const Color(0x00000000),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CompassTypography.monoRegular(
                  color: selected ? _theme.accent : _theme.textPrimary,
                  size: 12.0,
                ),
              ),
            ),
            if (selected)
              CompassSvg(
                svgString: CompassSvgIcons.check,
                size: 12.0,
                color: _theme.accent,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsCard() {
    final result = _result;
    return Container(
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12.0,
              vertical: 9.0,
            ),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              border: Border(
                bottom: BorderSide(color: _theme.border, width: 1.0),
              ),
            ),
            child: Row(
              children: [
                CompassSvg(
                  svgString: CompassSvgIcons.barChart,
                  size: 14.0,
                  color: _theme.accent,
                ),
                const SizedBox(width: 8.0),
                Expanded(
                  child: Text(
                    'Results',
                    style: CompassTypography.header(color: _theme.textPrimary),
                  ),
                ),
                if (result != null)
                  Text(
                    '${result.totalCount} row'
                    '${result.totalCount == 1 ? '' : 's'}'
                    '${result.hasMore ? '+' : ''} · '
                    '${formatExecutionTime(result.executionTimeMs)}',
                    style: CompassTypography.caption(color: _theme.textMuted),
                  ),
              ],
            ),
          ),
          if (result != null && (result.rows.isNotEmpty || _resultPage > 0))
            _buildResultPagination(result),
          if (result == null && _isRunning)
            const TabLoadingState(
              what: 'results',
              detail: 'Running the statement on the server.',
              compact: true,
            )
          else if (result == null)
            const TabEmptyState(
              message: 'No results yet',
              hint: 'Run a statement to see its results here.',
              compact: true,
            )
          else if (result.rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Text(
                _resultPage > 0
                    ? 'No rows on this page. Use the arrows to go back.'
                    : result.message ?? 'No rows returned.',
                style: CompassTypography.bodyRegular(
                  color: _theme.textSecondary,
                ),
              ),
            )
          else
            _buildResultTable(result),
        ],
      ),
    );
  }

  Widget _buildResultPagination(SqlQueryResult result) {
    final first = _resultPage * _maxResultRows + 1;
    final last = first + result.rows.length - 1;
    final totalLabel =
        result.totalIsExact ? '${result.totalCount}' : '${result.totalCount}+';
    final rangeLabel = result.rows.isEmpty
        ? 'Page ${_resultPage + 1} · no rows'
        : 'Rows $first–$last of $totalLabel · page ${_resultPage + 1}';
    final canGoNext = _canPageForward(result);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        border: Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              rangeLabel,
              style: CompassTypography.caption(color: _theme.textMuted),
            ),
          ),
          CompassIconButton(
            svgString: CompassSvgIcons.chevronLeft,
            onTap:
                _isRunning || _resultPage == 0 ? null : () => _changePage(-1),
            size: 12.0,
            padding: 4.0,
            color: _isRunning || _resultPage == 0
                ? _theme.border
                : _theme.textSecondary,
            semanticLabel: 'Previous result page',
          ),
          const SizedBox(width: 4.0),
          CompassIconButton(
            svgString: CompassSvgIcons.chevronRight,
            onTap: _isRunning || !canGoNext ? null : () => _changePage(1),
            size: 12.0,
            padding: 4.0,
            color:
                _isRunning || !canGoNext ? _theme.border : _theme.textSecondary,
            semanticLabel: 'Next result page',
          ),
        ],
      ),
    );
  }

  Widget _buildResultTable(SqlQueryResult result) {
    final headers = result.columns.isNotEmpty
        ? result.columns.map((c) => c.name).toList()
        : result.rows.first.data.keys.toList();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 34.0,
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              border: Border(
                bottom: BorderSide(color: _theme.border, width: 1.0),
              ),
            ),
            child: Row(
              children: [
                for (final header in headers)
                  Container(
                    width: 160.0,
                    padding: const EdgeInsets.symmetric(horizontal: 12.0),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      header,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompassTypography.monoBold(
                        color: _theme.textSecondary,
                        size: 11.0,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final row in result.rows)
            Container(
              height: 34.0,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: _theme.border, width: 1.0),
                ),
              ),
              child: Row(
                children: [
                  for (final header in headers)
                    Container(
                      width: 160.0,
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        row[header] == null ? 'NULL' : '${row[header]}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CompassTypography.monoRegular(
                          color: row[header] == null
                              ? _theme.bsonNull
                              : _theme.textPrimary,
                          size: 11.0,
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
}
