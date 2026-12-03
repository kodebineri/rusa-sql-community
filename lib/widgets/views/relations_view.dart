import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'tab_status_views.dart';

/// Foreign-key relations of a SQL table.
///
/// Read-only: the relation list mirrors the server's constraints (name, local
/// column, referenced schema/table/column, and the ON UPDATE / ON DELETE
/// actions).
class RelationsView extends StatelessWidget {
  final SqlTable table;

  const RelationsView({super.key, required this.table});

  static const List<double> _widths = <double>[
    230.0, // name
    150.0, // column
    150.0, // FK schema
    190.0, // FK table
    160.0, // FK column
    130.0, // on update
    130.0, // on delete
  ];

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
          child: Row(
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
                    Text('Relations',
                        style:
                            CompassTypography.header(color: theme.textPrimary)),
                    Text(
                      'Foreign keys that reference other tables from '
                      '${table.qualifiedName}.',
                      style: CompassTypography.caption(color: theme.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12.0),
        Container(
          decoration: BoxDecoration(
            color: theme.bgPanel,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: theme.border, width: 1.0),
          ),
          child: !table.metadataLoaded || table.isLoading
              ? TabLoadingState(
                  what: 'foreign keys',
                  objectName: table.qualifiedName,
                  compact: true,
                )
              : table.relations.isEmpty
                  ? TabEmptyState(
                      message:
                          'No relations on this ${table.isView ? 'view' : 'table'}',
                      hint: 'Nothing references another table from here.',
                      compact: true,
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(theme),
                          for (final relation in table.relations)
                            _buildRow(relation, theme),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildHeader(CompassTheme theme) {
    const labels = <String>[
      'NAME',
      'COLUMN',
      'FK SCHEMA',
      'FK TABLE',
      'FK COLUMN',
      'ON UPDATE',
      'ON DELETE',
    ];
    return Container(
      height: 38.0,
      decoration: BoxDecoration(
        color: theme.bgSubtle,
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            SizedBox(
              width: _widths[i],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    labels[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompassTypography.monoBold(
                        color: theme.textMuted, size: 10.0),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRow(SqlRelation relation, CompassTheme theme) {
    return Container(
      height: 42.0,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          _cell(
            relation.name,
            theme,
            width: _widths[0],
            style: CompassTypography.monoMedium(color: theme.textPrimary),
          ),
          _cell(
            relation.column,
            theme,
            width: _widths[1],
            style: CompassTypography.monoMedium(color: theme.accent),
          ),
          _cell(relation.foreignSchema, theme, width: _widths[2]),
          _cell(relation.foreignTable, theme, width: _widths[3]),
          _cell(
            relation.foreignColumn,
            theme,
            width: _widths[4],
            style: CompassTypography.monoMedium(color: theme.accent),
          ),
          _cell(relation.onUpdate, theme, width: _widths[5]),
          _cell(relation.onDelete, theme, width: _widths[6]),
        ],
      ),
    );
  }

  Widget _cell(
    String value,
    CompassTheme theme, {
    required double width,
    TextStyle? style,
  }) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style ??
                CompassTypography.monoSmall(color: theme.textSecondary),
          ),
        ),
      ),
    );
  }
}
