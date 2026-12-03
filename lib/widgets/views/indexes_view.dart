import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';
import 'tab_status_views.dart';

/// Index manager for a SQL table.
///
/// Primary-key indexes are reported as protected; every other index can be
/// dropped through [onDropIndex].
class IndexesView extends StatelessWidget {
  final SqlTable table;
  final VoidCallback onCreateIndex;
  final void Function(String indexName) onDropIndex;

  const IndexesView({
    super.key,
    required this.table,
    required this.onCreateIndex,
    required this.onDropIndex,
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
              final compact = constraints.maxWidth < 620.0;
              final heading = Row(
                children: [
                  CompassSvg(
                    svgString: CompassSvgIcons.key,
                    size: 16.0,
                    color: theme.accent,
                  ),
                  const SizedBox(width: 8.0),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Indexes',
                            style: CompassTypography.header(
                                color: theme.textPrimary)),
                        Text(
                          'Indexes keep lookups and joins on ${table.qualifiedName} fast.',
                          style:
                              CompassTypography.caption(color: theme.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final createButton = GestureDetector(
                onTap: onCreateIndex,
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
                        'Create Index',
                        maxLines: 1,
                        style: CompassTypography.header(color: theme.onAccent),
                      ),
                    ],
                  ),
                ),
              );
              if (compact) {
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
                    Expanded(
                      flex: 2,
                      child: Text('INDEX NAME',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompassTypography.monoBold(
                              color: theme.textMuted, size: 10.0)),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text('COLUMNS',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompassTypography.monoBold(
                              color: theme.textMuted, size: 10.0)),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text('UNIQUE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompassTypography.monoBold(
                              color: theme.textMuted, size: 10.0)),
                    ),
                    Expanded(
                      flex: 1,
                      child: Text('PRIMARY',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: CompassTypography.monoBold(
                              color: theme.textMuted, size: 10.0)),
                    ),
                    Container(
                      width: 70.0,
                      alignment: Alignment.centerRight,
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
                  what: 'indexes',
                  objectName: table.qualifiedName,
                  compact: true,
                )
              else if (table.indexes.isEmpty)
                const TabEmptyState(
                  message: 'No indexes on this table',
                  hint: 'Rows are read by scanning the table.',
                  compact: true,
                ),
              for (final index in table.indexes)
                Container(
                  height: 42.0,
                  padding: const EdgeInsets.symmetric(horizontal: 14.0),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: theme.border, width: 1.0),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Row(
                          children: [
                            if (index.primary) ...[
                              CompassSvg(
                                svgString: CompassSvgIcons.shieldCheck,
                                size: 13.0,
                                color: theme.accent,
                              ),
                              const SizedBox(width: 6.0),
                            ],
                            Flexible(
                              child: Text(
                                index.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompassTypography.monoMedium(
                                    color: theme.textPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          index.columns.join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              CompassTypography.monoMedium(color: theme.accent),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: _buildFlag(index.unique, theme),
                      ),
                      Expanded(
                        flex: 1,
                        child: _buildFlag(index.primary, theme),
                      ),
                      Container(
                        width: 70.0,
                        alignment: Alignment.centerRight,
                        child: index.primary
                            ? Text('Protected',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompassTypography.caption(
                                    color: theme.textMuted))
                            : CompassIconButton(
                                svgString: CompassSvgIcons.trash,
                                onTap: () => onDropIndex(index.name),
                                size: 13.0,
                                padding: 4.0,
                                color: CompassColors.errorRed,
                                semanticLabel: 'Drop index ${index.name}',
                              ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Small yes/no badge for the unique / primary columns.
  Widget _buildFlag(bool value, CompassTheme theme) {
    if (!value) {
      return Text('No',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CompassTypography.caption(color: theme.textMuted));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
      decoration: BoxDecoration(
        color: theme.greenBadgeBg,
        borderRadius: BorderRadius.circular(4.0),
        border: Border.all(color: theme.greenBadgeBorder, width: 1.0),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CompassSvg(
            svgString: CompassSvgIcons.check,
            size: 10.0,
            color: theme.accent,
          ),
          const SizedBox(width: 3.0),
          Flexible(
            child: Text('Yes',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CompassTypography.caption(color: theme.accent)),
          ),
        ],
      ),
    );
  }
}
