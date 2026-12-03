import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';
import '../compass_selectable_text.dart';
import 'tab_status_views.dart';

/// Tabular rendering of table rows.
///
/// Column headers come from the table catalogue, with any extra keys present
/// in the fetched rows appended. When the table has a primary key, that column
/// comes first and is highlighted.
class DocumentTableView extends StatefulWidget {
  final SqlTable table;
  final List<SqlRow> rows;
  final void Function(SqlRow row) onEditRow;
  final void Function(String rowId, SqlRow? row) onDeleteRow;

  /// Hides row mutation controls for views and tables without a primary key.
  final bool readOnly;

  const DocumentTableView({
    super.key,
    required this.table,
    required this.rows,
    required this.onEditRow,
    required this.onDeleteRow,
    this.readOnly = false,
  });

  @override
  State<DocumentTableView> createState() => _DocumentTableViewState();
}

class _DocumentTableViewState extends State<DocumentTableView> {
  String? _sortCol;
  bool _sortAsc = true;

  /// User-adjusted widths, keyed by column name. Default widths stay derived
  /// from the catalogue so adding a new column needs no migration.
  final Map<String, double> _columnWidths = <String, double>{};
  String? _resizingKey;

  static const double _minColumnWidth = 72.0;
  static const double _maxColumnWidth = 600.0;

  @override
  void didUpdateWidget(covariant DocumentTableView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different table gets fresh widths; a catalogue refresh of the same
    // table keeps whatever the user already resized.
    if (oldWidget.table.name != widget.table.name ||
        oldWidget.table.schemaName != widget.table.schemaName ||
        oldWidget.table.isView != widget.table.isView) {
      _columnWidths.clear();
      _sortCol = null;
      _resizingKey = null;
    }
  }

  CompassTheme get _theme => CompassTheme.of(context);

  bool get _hasPrimaryKey => widget.table.hasPrimaryKey;

  bool _isPrimaryKey(String key) =>
      _hasPrimaryKey && key == widget.table.primaryKey;

  @override
  Widget build(BuildContext context) {
    if (widget.rows.isEmpty) {
      // Reached only once the load has finished (the shell shows a loading
      // state first), so this really is an empty result.
      return const TabEmptyState(
        message: 'No rows match the current query',
        hint: 'The table is empty, or the WHERE clause filtered everything out.',
      );
    }

    final allKeys = <String>[];
    for (final column in widget.table.columns) {
      if (!allKeys.contains(column.name)) allKeys.add(column.name);
    }
    if (_hasPrimaryKey && !allKeys.contains(widget.table.primaryKey)) {
      allKeys.insert(0, widget.table.primaryKey);
    }
    for (final row in widget.rows) {
      for (final key in row.data.keys) {
        if (!allKeys.contains(key)) allKeys.add(key);
      }
    }

    final rows = List<SqlRow>.from(widget.rows);
    if (_sortCol != null) {
      rows.sort((a, b) {
        final v1 = a[_sortCol!];
        final v2 = b[_sortCol!];
        if (v1 == v2) return 0;
        if (v1 == null) return 1;
        if (v2 == null) return -1;
        final result = v1.toString().compareTo(v2.toString());
        return _sortAsc ? result : -result;
      });
    }

    final density = CompassDensity.of(context);
    // Two finger-sized action buttons need more room than mouse-sized ones.
    final actionsWidth = density.isTouch ? 132.0 : 100.0;

    return Container(
      margin: EdgeInsets.all(density.isTouch ? 12.0 : 16.0),
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4.0,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final header = Container(
            height: density.isTouch ? 44.0 : 38.0,
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              border: Border(
                bottom: BorderSide(color: _theme.border, width: 1.0),
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48.0,
                      alignment: Alignment.center,
                      child: Text(
                        '#',
                        style: CompassTypography.monoBold(
                            color: _theme.textMuted, size: 11.0),
                      ),
                    ),
                    for (final key in allKeys) _buildHeaderCell(key),
                    Container(
                      width: actionsWidth,
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      alignment: Alignment.centerRight,
                      child: Text(
                        'ACTIONS',
                        style: CompassTypography.monoBold(
                            color: _theme.textMuted, size: 10.0),
                      ),
                    ),
                  ],
                ),
                // Handles live in their own layer above the header cells so a
                // wide touch target is never covered by the next column.
                ..._buildResizeHandles(allKeys, density),
              ],
            ),
          );

          final body = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (int i = 0; i < rows.length; i++)
                _buildTableRow(rows[i], i, allKeys, actionsWidth),
            ],
          );

          // The header stays pinned while the body scrolls vertically; the
          // whole grid scrolls horizontally together. Without this a page of
          // rows taller than the viewport overflowed instead of scrolling.
          final bounded = constraints.hasBoundedHeight;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              children: [
                header,
                if (bounded)
                  Expanded(child: SingleChildScrollView(child: body))
                else
                  body,
              ],
            ),
          );
        },
      ),
    );
  }

  double _defaultWidthFor(String key) => _isPrimaryKey(key) ? 220.0 : 160.0;

  double _widthFor(String key) =>
      (_columnWidths[key] ?? _defaultWidthFor(key)).clamp(
        _minColumnWidth,
        _maxColumnWidth,
      );

  void _resizeColumn(String key, double delta) {
    setState(() {
      _columnWidths[key] = (_widthFor(key) + delta).clamp(
        _minColumnWidth,
        _maxColumnWidth,
      );
    });
  }

  Widget _buildHeaderCell(String key) {
    final resizing = _resizingKey == key;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        if (_sortCol == key) {
          _sortAsc = !_sortAsc;
        } else {
          _sortCol = key;
          _sortAsc = true;
        }
      }),
      child: Container(
        width: _widthFor(key),
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: resizing ? _theme.accent : _theme.border,
              width: resizing ? 2.0 : 1.0,
            ),
          ),
        ),
        child: Row(
          children: [
            Flexible(
              child: Text(
                key,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _isPrimaryKey(key)
                    ? CompassTypography.monoBold(
                        color: _theme.accent, size: 11.0)
                    : CompassTypography.monoBold(
                        color: _theme.textPrimary, size: 11.0),
              ),
            ),
            const SizedBox(width: 4.0),
            CompassSvg(
              svgString: CompassSvgIcons.arrowUpDown,
              size: 11.0,
              color: _theme.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  /// One handle per column, centred on its right edge. Keeping them in a layer
  /// above the header cells means a 44 px touch target is never covered by the
  /// next column.
  List<Widget> _buildResizeHandles(List<String> keys, CompassDensity density) {
    final handleWidth = density.isTouch ? density.minTapTarget : 12.0;
    var left = 48.0;
    final handles = <Widget>[];
    for (final key in keys) {
      left += _widthFor(key);
      handles.add(
        Positioned(
          left: left - handleWidth / 2,
          top: 0.0,
          bottom: 0.0,
          width: handleWidth,
          child: _buildResizeHandle(key),
        ),
      );
    }
    return handles;
  }

  Widget _buildResizeHandle(String key) {
    final resizing = _resizingKey == key;
    return Semantics(
      label: 'Resize $key column',
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          // Swallow taps so grabbing the divider never sorts the column.
          onTap: () {},
          onHorizontalDragStart: (_) => setState(() => _resizingKey = key),
          onHorizontalDragUpdate: (details) =>
              _resizeColumn(key, details.delta.dx),
          onHorizontalDragEnd: (_) => setState(() => _resizingKey = null),
          onHorizontalDragCancel: () => setState(() => _resizingKey = null),
          child: Container(
            color: const Color(0x00000000),
            alignment: Alignment.center,
            child: Container(
              width: 2.0,
              height: 16.0,
              color: resizing ? _theme.accent : _theme.border,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTableRow(
      SqlRow row, int index, List<String> allKeys, double actionsWidth) {
    final density = CompassDensity.of(context);
    return Container(
      height: density.rowHeight,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          Container(
            width: 48.0,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                right: BorderSide(color: _theme.border, width: 1.0),
              ),
            ),
            child: Text(
              '${index + 1}',
              style: CompassTypography.monoSmall(color: _theme.textMuted),
            ),
          ),
          for (final key in allKeys)
            Container(
              width: _widthFor(key),
              padding: const EdgeInsets.symmetric(horizontal: 12.0),
              alignment: Alignment.centerLeft,
              child: _renderCellValue(key, row[key]),
            ),
          Container(
            width: actionsWidth,
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            alignment: Alignment.centerRight,
            decoration: BoxDecoration(
              border:
                  Border(left: BorderSide(color: _theme.border, width: 1.0)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!widget.readOnly && row.id.isNotEmpty) ...[
                  CompassIconButton(
                    svgString: CompassSvgIcons.pencil,
                    onTap: () => widget.onEditRow(row),
                    size: 13.0,
                    padding: 4.0,
                    color: CompassColors.warningAmber,
                    semanticLabel: 'Edit row',
                  ),
                  const SizedBox(width: 4.0),
                  CompassIconButton(
                    svgString: CompassSvgIcons.trash,
                    onTap: () => widget.onDeleteRow(row.id, row),
                    size: 13.0,
                    padding: 4.0,
                    color: CompassColors.errorRed,
                    semanticLabel: 'Delete row',
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _renderCellValue(String key, dynamic value) {
    if (_isPrimaryKey(key)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
        decoration: BoxDecoration(
          color: _theme.greenBadgeBg,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(color: _theme.greenBadgeBorder, width: 1.0),
        ),
        child: CompassSelectableText(
          '$value',
          style: CompassTypography.monoBold(color: _theme.accent, size: 11.0),
        ),
      );
    }
    if (value == null) {
      return CompassSelectableText(
        'NULL',
        style: CompassTypography.monoSmall(color: _theme.bsonNull),
      );
    }
    if (value is bool) {
      return CompassSelectableText(
        value.toString().toUpperCase(),
        style: CompassTypography.monoMedium(
          color: value ? _theme.accent : CompassColors.errorRed,
          size: 11.0,
        ),
      );
    }
    if (value is num) {
      return CompassSelectableText(
        value.toString(),
        style:
            CompassTypography.monoMedium(color: _theme.bsonNumber, size: 11.0),
      );
    }
    if (value is DateTime) {
      return CompassSelectableText(
        value.toIso8601String(),
        style: CompassTypography.monoMedium(color: _theme.bsonDate, size: 11.0),
      );
    }
    if (value is List) {
      return CompassSelectableText(
        '[${value.length} items]',
        style: CompassTypography.monoSmall(color: _theme.textMuted),
      );
    }
    if (value is Map) {
      return CompassSelectableText(
        '{ ... }',
        style: CompassTypography.monoSmall(color: _theme.textMuted),
      );
    }
    if (value is String &&
        RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:?\d{2})?$')
            .hasMatch(value)) {
      return CompassSelectableText(
        value,
        style: CompassTypography.monoMedium(color: _theme.bsonDate, size: 11.0),
      );
    }
    return CompassSelectableText(
      '$value',
      style: CompassTypography.bodyRegular(color: _theme.textSecondary),
    );
  }
}
