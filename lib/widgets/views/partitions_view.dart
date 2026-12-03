import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';
import 'tab_status_views.dart';

/// Partition manager for a SQL table.
///
/// Bounds cannot be changed in place on most servers, so the update action
/// renames a partition; dropping one is a destructive, confirmed action.
class PartitionsView extends StatelessWidget {
  final SqlTable table;
  final VoidCallback onCreatePartition;
  final ValueChanged<SqlPartition> onRenamePartition;
  final ValueChanged<SqlPartition> onDropPartition;

  const PartitionsView({
    super.key,
    required this.table,
    required this.onCreatePartition,
    required this.onRenamePartition,
    required this.onDropPartition,
  });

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
                        Text('Partitions',
                            style: CompassTypography.header(
                                color: theme.textPrimary)),
                        Text(
                          'Partitions split ${table.qualifiedName} into smaller, '
                          'independently managed pieces.',
                          style:
                              CompassTypography.caption(color: theme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final createButton = GestureDetector(
                onTap: onCreatePartition,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14.0, vertical: 7.0),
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
                        'Create Partition',
                        maxLines: 1,
                        style: CompassTypography.header(color: theme.onAccent),
                      ),
                    ],
                  ),
                ),
              );
              if (constraints.maxWidth < 620.0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 10.0),
                    Align(
                      alignment: Alignment.centerRight,
                      child: createButton,
                    ),
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: heading),
                  const SizedBox(width: 12.0),
                  createButton,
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
              width: 820.0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 38.0,
                    padding: const EdgeInsets.symmetric(horizontal: 14.0),
                    decoration: BoxDecoration(
                      color: theme.bgSubtle,
                      border: Border(
                        bottom: BorderSide(color: theme.border, width: 1.0),
                      ),
                    ),
                    child: Row(
                      children: [
                        _header('PARTITION', 3, theme),
                        _header('STRATEGY', 2, theme),
                        _header('BOUNDS', 6, theme),
                        _header('ROWS', 2, theme),
                        _header('SIZE', 2, theme),
                        SizedBox(
                          width: 96.0,
                          child: Text('ACTIONS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompassTypography.monoBold(
                                  color: theme.textMuted, size: 10.0)),
                        ),
                      ],
                    ),
                  ),
                  if (!table.metadataLoaded || table.isLoading)
                    TabLoadingState(
                      what: 'partitions',
                      objectName: table.qualifiedName,
                      compact: true,
                    )
                  else if (table.partitions.isEmpty)
                    const TabEmptyState(
                      message: 'No partitions on this table',
                      hint: 'This table is not partitioned.',
                      compact: true,
                    ),
                  for (final partition in table.partitions)
                    Container(
                      height: 44.0,
                      padding: const EdgeInsets.symmetric(horizontal: 14.0),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: theme.border, width: 1.0),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              partition.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompassTypography.monoMedium(
                                  color: theme.textPrimary),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4.0, vertical: 2.0),
                              decoration: BoxDecoration(
                                color: theme.greenBadgeBg,
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(
                                    color: theme.greenBadgeBorder, width: 1.0),
                              ),
                              child: Text(
                                partition.strategy,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompassTypography.caption(
                                    color: theme.accent),
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 6,
                            child: Text(
                              partition.bounds.isEmpty ? '—' : partition.bounds,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompassTypography.monoSmall(
                                  color: theme.textMuted),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              partition.rowCount == null
                                  ? '—'
                                  : '${partition.rowCount}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompassTypography.monoSmall(
                                  color: theme.textMuted),
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: Text(
                              partition.sizeKb == null
                                  ? '—'
                                  : '${partition.sizeKb} KB',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: CompassTypography.monoSmall(
                                  color: theme.textMuted),
                            ),
                          ),
                          SizedBox(
                            width: 96.0,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                CompassIconButton(
                                  svgString: CompassSvgIcons.pencil,
                                  onTap: () => onRenamePartition(partition),
                                  size: 13.0,
                                  padding: 4.0,
                                  color: theme.accent,
                                  semanticLabel:
                                      'Rename partition ${partition.name}',
                                ),
                                CompassIconButton(
                                  svgString: CompassSvgIcons.trash,
                                  onTap: () => onDropPartition(partition),
                                  size: 13.0,
                                  padding: 4.0,
                                  color: CompassColors.errorRed,
                                  semanticLabel:
                                      'Drop partition ${partition.name}',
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
        ),
      ],
    );
  }

  Widget _header(String label, int flex, CompassTheme theme) => Expanded(
        flex: flex,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style:
              CompassTypography.monoBold(color: theme.textMuted, size: 10.0),
        ),
      );
}
