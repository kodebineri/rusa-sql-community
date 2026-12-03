import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'tab_status_views.dart';

/// Triggers defined on a SQL table.
///
/// Read-only: shows the trigger name, when it fires, its events and the
/// statement/function the server executes.
class TriggersView extends StatelessWidget {
  final SqlTable table;

  const TriggersView({super.key, required this.table});

  static const List<double> _widths = <double>[
    220.0, // name
    120.0, // timing
    190.0, // events
    340.0, // statement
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
                svgString: CompassSvgIcons.zap,
                size: 16.0,
                color: theme.accent,
              ),
              const SizedBox(width: 8.0),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Triggers',
                        style:
                            CompassTypography.header(color: theme.textPrimary)),
                    Text(
                      'Triggers run automatically around changes to '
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
                  what: 'triggers',
                  objectName: table.qualifiedName,
                  compact: true,
                )
              : table.triggers.isEmpty
                  ? TabEmptyState(
                      message:
                          'No triggers on this ${table.isView ? 'view' : 'table'}',
                      hint: 'No trigger functions are attached here.',
                      compact: true,
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHeader(theme),
                          for (final trigger in table.triggers)
                            _buildRow(trigger, theme),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildHeader(CompassTheme theme) {
    const labels = <String>['NAME', 'TIMING', 'EVENTS', 'STATEMENT'];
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

  Widget _buildRow(SqlTrigger trigger, CompassTheme theme) {
    return Container(
      height: 42.0,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          _cell(
            trigger.name,
            theme,
            width: _widths[0],
            style: CompassTypography.monoMedium(color: theme.textPrimary),
          ),
          _cell(
            trigger.timing,
            theme,
            width: _widths[1],
            style: CompassTypography.monoMedium(color: theme.accent),
          ),
          _cell(trigger.eventLabel, theme, width: _widths[2]),
          _cell(trigger.statement, theme, width: _widths[3]),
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
