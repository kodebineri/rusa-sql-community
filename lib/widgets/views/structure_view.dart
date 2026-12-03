import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';
import 'tab_status_views.dart';

/// Column catalogue for a table, styled like [IndexesView].
///
/// The table scrolls horizontally on narrow screens so every requested field
/// stays visible instead of being squeezed into an unreadable 320 px grid.
class StructureView extends StatelessWidget {
  final SqlTable table;
  final VoidCallback? onAddColumn;
  final void Function(SqlColumn column)? onEditColumn;
  final void Function(SqlColumn column)? onDeleteColumn;

  const StructureView({
    super.key,
    required this.table,
    this.onAddColumn,
    this.onEditColumn,
    this.onDeleteColumn,
  });

  static const double _nameWidth = 170.0;
  static const double _typeWidth = 150.0;
  static const double _nullableWidth = 92.0;
  static const double _defaultWidth = 160.0;
  static const double _commentWidth = 190.0;
  static const double _primaryWidth = 110.0;
  static const double _actionsWidth = 104.0;
  static const double _rowPadding = 24.0;
  static const double _tableWidth = _nameWidth +
      _typeWidth +
      _nullableWidth +
      _defaultWidth +
      _commentWidth +
      _primaryWidth +
      _actionsWidth +
      _rowPadding;

  bool get _canManage =>
      !table.isView &&
      onAddColumn != null &&
      onEditColumn != null &&
      onDeleteColumn != null;

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14.0),
          decoration: BoxDecoration(
            color: theme.bgPanel,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: theme.border, width: 1.0),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 620.0;
              final heading = Row(
                children: [
                  CompassSvg(
                    svgString: CompassSvgIcons.layers,
                    size: 16.0,
                    color: theme.accent,
                  ),
                  const SizedBox(width: 8.0),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Structure',
                          style: CompassTypography.header(
                            color: theme.textPrimary,
                          ),
                        ),
                        Text(
                          'Columns in ${table.qualifiedName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompassTypography.caption(
                            color: theme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final addButton = _canManage
                  ? GestureDetector(
                      onTap: onAddColumn,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14.0,
                          vertical: 7.0,
                        ),
                        decoration: BoxDecoration(
                          color: theme.accent,
                          borderRadius: BorderRadius.circular(6.0),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CompassSvg(
                              svgString: CompassSvgIcons.plus,
                              size: 13.0,
                              color: theme.onAccent,
                            ),
                            const SizedBox(width: 4.0),
                            Text(
                              'Add Column',
                              maxLines: 1,
                              style: CompassTypography.header(
                                color: theme.onAccent,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10.0,
                        vertical: 6.0,
                      ),
                      decoration: BoxDecoration(
                        color: theme.bgSubtle,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(color: theme.border, width: 1.0),
                      ),
                      child: Text(
                        'Read-only view',
                        style: CompassTypography.caption(
                          color: theme.textMuted,
                        ),
                      ),
                    );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 10.0),
                    Align(alignment: Alignment.centerRight, child: addButton),
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12.0),
                  addButton,
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12.0),
        Container(
          decoration: BoxDecoration(
            color: theme.bgPanel,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: theme.border, width: 1.0),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: _tableWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(theme),
                  if (!table.metadataLoaded || table.isLoading)
                    TabLoadingState(
                      what: 'columns',
                      objectName: table.qualifiedName,
                      compact: true,
                    )
                  else if (table.columns.isEmpty)
                    const TabEmptyState(
                      message: 'No columns reported for this table',
                      hint: 'The server returned no column metadata.',
                      compact: true,
                    ),
                  for (final column in table.columns) _buildRow(column, theme),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(CompassTheme theme) {
    return Container(
      height: 38.0,
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      decoration: BoxDecoration(
        color: theme.bgSubtle,
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          _headerCell('COLUMN NAME', _nameWidth, theme),
          _headerCell('TYPE', _typeWidth, theme),
          _headerCell('NULLABLE', _nullableWidth, theme),
          _headerCell('DEFAULT', _defaultWidth, theme),
          _headerCell('COMMENT', _commentWidth, theme),
          _headerCell('PRIMARY KEY', _primaryWidth, theme),
          _headerCell('ACTIONS', _actionsWidth, theme),
        ],
      ),
    );
  }

  Widget _headerCell(String label, double width, CompassTheme theme) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 8.0),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.monoBold(color: theme.textMuted, size: 10.0),
        ),
      ),
    );
  }

  Widget _buildRow(SqlColumn column, CompassTheme theme) {
    final isPrimaryKey = column.isPrimaryKey || column.name == table.primaryKey;
    return Container(
      height: 44.0,
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _nameWidth,
            child: Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Row(
                children: [
                  if (isPrimaryKey) ...[
                    CompassSvg(
                      svgString: CompassSvgIcons.shieldCheck,
                      size: 13.0,
                      color: theme.accent,
                    ),
                    const SizedBox(width: 6.0),
                  ],
                  Flexible(
                    child: Text(
                      column.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompassTypography.monoMedium(
                        color: isPrimaryKey ? theme.accent : theme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _valueCell(column.type, _typeWidth, theme, accent: true),
          SizedBox(
            width: _nullableWidth,
            child: _badge(
              column.nullable ? 'YES' : 'NO',
              column.nullable ? theme.textMuted : CompassColors.warningAmber,
              column.nullable ? theme.bgSubtle : CompassColors.warningAmberBg,
              column.nullable ? theme.border : CompassColors.warningAmberBorder,
            ),
          ),
          _valueCell(column.defaultValue ?? '—', _defaultWidth, theme),
          _valueCell(column.comment ?? '—', _commentWidth, theme),
          SizedBox(
            width: _primaryWidth,
            child: isPrimaryKey
                ? _badge(
                    'Primary',
                    theme.accent,
                    theme.greenBadgeBg,
                    theme.greenBadgeBorder,
                  )
                : _badge('—', theme.textMuted, theme.bgSubtle, theme.border),
          ),
          SizedBox(
            width: _actionsWidth,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                CompassIconButton(
                  svgString: CompassSvgIcons.pencil,
                  onTap: _canManage ? () => onEditColumn!(column) : null,
                  size: 13.0,
                  padding: 4.0,
                  color: _canManage ? theme.textSecondary : theme.textMuted,
                  semanticLabel: 'Edit column ${column.name}',
                ),
                CompassIconButton(
                  svgString: CompassSvgIcons.trash,
                  onTap: _canManage && !isPrimaryKey
                      ? () => onDeleteColumn!(column)
                      : null,
                  size: 13.0,
                  padding: 4.0,
                  color: CompassColors.errorRed,
                  semanticLabel: 'Delete column ${column.name}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _valueCell(
    String value,
    double width,
    CompassTheme theme, {
    bool accent = false,
  }) {
    final empty = value == '—';
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 8.0),
        child: Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.monoSmall(
            color: empty
                ? theme.textMuted
                : (accent ? theme.accent : theme.textSecondary),
          ),
        ),
      ),
    );
  }

  Widget _badge(String label, Color color, Color background, Color border) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(color: border, width: 1.0),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.caption(color: color),
        ),
      ),
    );
  }
}
