import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';

/// Tree rendering of table rows.
///
/// Nested values start collapsed at every depth so a card shows a compact
/// summary until the user expands it. Row identity always comes from the
/// table's primary key.
class DocumentTreeView extends StatelessWidget {
  final SqlTable table;
  final List<SqlRow> rows;
  final void Function(SqlRow row) onEditRow;
  final void Function(SqlRow row) onCloneRow;
  final void Function(String rowId, SqlRow? row) onDeleteRow;

  /// Hides row mutation controls for views and tables without a primary key.
  final bool readOnly;

  const DocumentTreeView({
    super.key,
    required this.table,
    required this.rows,
    required this.onEditRow,
    required this.onCloneRow,
    required this.onDeleteRow,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final density = CompassDensity.of(context);
    if (rows.isEmpty) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 48.0),
        child: Text(
          'No rows match the current query',
          style: CompassTypography.caption(color: theme.textMuted),
        ),
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(density.isTouch ? 12.0 : 16.0),
      itemCount: rows.length,
      itemBuilder: (context, i) => _buildRowCard(context, rows[i], i, theme),
    );
  }

  Widget _buildRowCard(
      BuildContext context, SqlRow row, int index, CompassTheme theme) {
    final density = CompassDensity.of(context);
    return Container(
      margin: EdgeInsets.only(bottom: density.isTouch ? 10.0 : 12.0),
      decoration: BoxDecoration(
        color: theme.bgPanel,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: theme.border, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4.0,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: EdgeInsets.all(density.isTouch ? 10.0 : 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 8.0),
            margin: const EdgeInsets.only(bottom: 8.0),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.border, width: 1.0),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Text(
                        '#${index + 1}',
                        style:
                            CompassTypography.monoSmall(color: theme.textMuted),
                      ),
                      if (table.hasPrimaryKey) ...[
                        const SizedBox(width: 8.0),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6.0, vertical: 2.0),
                            decoration: BoxDecoration(
                              color: theme.greenBadgeBg,
                              borderRadius: BorderRadius.circular(4.0),
                              border: Border.all(
                                  color: theme.greenBadgeBorder, width: 1.0),
                            ),
                            child: Text(
                              '${table.primaryKey}: "${row.id}"',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: CompassTypography.monoBold(
                                  color: theme.accent, size: 11.0),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!readOnly && row.id.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CompassIconButton(
                        svgString: CompassSvgIcons.copy,
                        onTap: () => onCloneRow(row),
                        size: 13.0,
                        padding: 4.0,
                        color: theme.textMuted,
                        semanticLabel: 'Clone row',
                      ),
                      const SizedBox(width: 4.0),
                      CompassIconButton(
                        svgString: CompassSvgIcons.pencil,
                        onTap: () => onEditRow(row),
                        size: 13.0,
                        padding: 4.0,
                        color: CompassColors.warningAmber,
                        semanticLabel: 'Edit row',
                      ),
                      const SizedBox(width: 4.0),
                      CompassIconButton(
                        svgString: CompassSvgIcons.trash,
                        onTap: () => onDeleteRow(row.id, row),
                        size: 13.0,
                        padding: 4.0,
                        color: CompassColors.errorRed,
                        semanticLabel: 'Delete row',
                      ),
                    ],
                  ),
              ],
            ),
          ),
          for (final entry in row.data.entries)
            _TreeNodeWidget(propKey: entry.key, value: entry.value),
        ],
      ),
    );
  }
}

class _TreeNodeWidget extends StatefulWidget {
  final String propKey;
  final dynamic value;

  const _TreeNodeWidget({required this.propKey, required this.value});

  @override
  State<_TreeNodeWidget> createState() => _TreeNodeWidgetState();
}

class _TreeNodeWidgetState extends State<_TreeNodeWidget> {
  late bool _isExpanded;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void initState() {
    super.initState();
    _isExpanded = false;
  }

  String _detectType(dynamic value) {
    if (value == null) return 'NULL';
    if (value is bool) return 'BOOLEAN';
    if (value is int) return 'INTEGER';
    if (value is num) return 'NUMERIC';
    if (value is DateTime) return 'DATE';
    if (value is String) {
      if (RegExp(
              r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:?\d{2})?$')
          .hasMatch(value)) {
        return 'DATE';
      }
      return 'TEXT';
    }
    if (value is List) return 'ARRAY';
    if (value is Map) return 'JSON';
    return 'TEXT';
  }

  Color _getTypeColor(String type, CompassTheme theme) {
    switch (type) {
      case 'TEXT':
        return theme.bsonString;
      case 'INTEGER':
      case 'NUMERIC':
        return theme.bsonNumber;
      case 'BOOLEAN':
        return theme.bsonBoolean;
      case 'DATE':
        return theme.bsonDate;
      case 'NULL':
        return theme.bsonNull;
      case 'JSON':
      case 'ARRAY':
        return CompassColors.cyanBadge;
      default:
        return theme.textSecondary;
    }
  }

  /// The raw value as a leaf row shows it: text stays quoted, everything else
  /// keeps its plain representation. The type badge and colour carry the type.
  String _displayValue(String type) {
    final value = widget.value;
    if (type == 'TEXT' || type == 'DATE') return '"$value"';
    return '$value';
  }

  @override
  Widget build(BuildContext context) {
    final type = _detectType(widget.value);
    final isExpandable =
        (type == 'JSON' || type == 'ARRAY') && widget.value != null;
    final density = CompassDensity.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.0),
          child: Row(
            crossAxisAlignment: density.isTouch
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              if (isExpandable)
                CompassIconButton(
                  svgString: _isExpanded
                      ? CompassSvgIcons.chevronDown
                      : CompassSvgIcons.chevronRight,
                  onTap: () => setState(() => _isExpanded = !_isExpanded),
                  size: 11.0,
                  padding: 0.0,
                  color: _theme.textMuted,
                  semanticLabel:
                      _isExpanded ? 'Collapse value' : 'Expand value',
                )
              else
                SizedBox(width: density.minTapTarget),
              if (density.isTouch) ...[
                Flexible(
                  flex: 3,
                  child: Text(
                    '${widget.propKey}:',
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: CompassTypography.monoBold(
                        color: _theme.textPrimary, size: 12.0),
                  ),
                ),
                const SizedBox(width: 6.0),
                Flexible(
                  flex: 2,
                  child: Text(
                    type == 'ARRAY'
                        ? 'ARRAY (${(widget.value as List).length})'
                        : type,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    style: CompassTypography.caption(color: _theme.textMuted),
                  ),
                ),
                const SizedBox(width: 6.0),
                if (!isExpandable)
                  Expanded(
                    flex: 5,
                    child: Text(
                      _displayValue(type),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: CompassTypography.monoRegular(
                        color: _getTypeColor(type, _theme),
                        size: 12.0,
                      ),
                    ),
                  )
                else if (!_isExpanded)
                  Flexible(
                    child: Text(
                      type == 'ARRAY'
                          ? '[ ... ${(widget.value as List).length} items ]'
                          : '{ ... }',
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: CompassTypography.monoRegular(
                          color: _theme.textMuted, size: 12.0),
                    ),
                  ),
              ] else ...[
                Text(
                  '${widget.propKey}:',
                  style: CompassTypography.monoBold(
                      color: _theme.textPrimary, size: 12.0),
                ),
                const SizedBox(width: 6.0),
                Text(
                  type == 'ARRAY'
                      ? 'ARRAY (${(widget.value as List).length})'
                      : type,
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
                const SizedBox(width: 6.0),
                if (!isExpandable)
                  Expanded(
                    child: Text(
                      _displayValue(type),
                      style: CompassTypography.monoRegular(
                        color: _getTypeColor(type, _theme),
                        size: 12.0,
                      ),
                    ),
                  )
                else if (!_isExpanded)
                  Text(
                    type == 'ARRAY'
                        ? '[ ... ${(widget.value as List).length} items ]'
                        : '{ ... }',
                    style: CompassTypography.monoRegular(
                        color: _theme.textMuted, size: 12.0),
                  ),
              ],
            ],
          ),
        ),
        if (isExpandable && _isExpanded)
          Container(
            margin: const EdgeInsets.only(left: 14.0),
            padding: const EdgeInsets.only(left: 8.0),
            decoration: BoxDecoration(
              border:
                  Border(left: BorderSide(color: _theme.border, width: 1.0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (type == 'ARRAY')
                  for (int i = 0; i < (widget.value as List).length; i++)
                    _TreeNodeWidget(
                      propKey: '$i',
                      value: (widget.value as List)[i],
                    )
                else if (type == 'JSON')
                  for (final entry in (widget.value as Map).entries)
                    _TreeNodeWidget(
                      propKey: entry.key.toString(),
                      value: entry.value,
                    ),
              ],
            ),
          ),
      ],
    );
  }
}
