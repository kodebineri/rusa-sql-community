import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_progress_bar.dart';
import 'compass_modal.dart';

/// Confirms what a query-result export should contain.
///
/// "Current page" exports the rows already in the grid; "Everything" runs the
/// statement again without the per-page cap, which can be slow for a complex
/// query — hence the progress bar while it runs. The Rows view uses the same
/// dialog, where "everything" means every row of the table that matches the
/// current filter.
class ExportScopeModal extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onClose;

  /// Rows currently displayed in the result grid.
  final int pageRowCount;

  /// Rows the last result reported (may be a lower bound for live queries).
  final int totalCount;
  final bool totalIsExact;

  /// False when no statement has been run yet.
  final bool canExportAll;

  /// True while the uncapped statement is running.
  final bool isRunning;
  final String? error;

  /// True when the choice was opened from the Rows view of a table, which
  /// changes the wording (a table and its filter, not a statement).
  final bool rowsView;

  final VoidCallback onExportPage;
  final VoidCallback onExportAll;

  const ExportScopeModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.pageRowCount,
    required this.totalCount,
    required this.canExportAll,
    required this.onExportPage,
    required this.onExportAll,
    this.totalIsExact = true,
    this.isRunning = false,
    this.error,
    this.rowsView = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final totalLabel = totalIsExact ? '$totalCount' : 'at least $totalCount';
    return CompassModalShell(
      isOpen: isOpen,
      maxWidth: 480.0,
      onBackdropTap: isRunning ? null : onClose,
      children: [
        CompassModalHeader(
          title: rowsView ? 'Export Rows' : 'Export Result',
          subtitle: '$pageRowCount rows in the current page',
          iconSvg: CompassSvgIcons.download,
          onClose: isRunning ? null : onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'What should be exported?'),
        const SizedBox(height: 8.0),
        _scopeCard(
          theme: theme,
          key: const Key('export-scope-page'),
          title: 'Current page',
          description: rowsView
              ? 'Only the $pageRowCount rows shown in the table. Fast and '
                  'bounded by the page size.'
              : 'Only the $pageRowCount rows shown in the result grid. Fast and '
                  'bounded by the page size.',
          iconSvg: CompassSvgIcons.table,
          onTap: isRunning ? null : onExportPage,
        ),
        const SizedBox(height: 8.0),
        _scopeCard(
          theme: theme,
          key: const Key('export-scope-all'),
          title: 'Everything',
          description: !canExportAll
              ? (rowsView
                  ? 'Open a table first to export every row.'
                  : 'Run the statement first to export every row.')
              : rowsView
                  ? 'Read every row that matches the current filter '
                      '($totalLabel rows). A large table can take a while.'
                  : 'Re-run the statement without the page cap ($totalLabel '
                      'rows). A complex query can take a while.',
          iconSvg: CompassSvgIcons.database,
          onTap: isRunning || !canExportAll ? null : onExportAll,
        ),
        if (isRunning) ...[
          const SizedBox(height: 14.0),
          CompassProgressBar(
            color: theme.accent,
            trackColor: theme.bgSubtle,
          ),
          const SizedBox(height: 8.0),
          Text(
            rowsView
                ? 'Reading every matching row…'
                : 'Running the statement without the page cap…',
            style: CompassTypography.caption(color: theme.textMuted),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 12.0),
          CompassErrorBanner(message: error!),
        ],
        const SizedBox(height: 16.0),
        CompassModalFooter(
          children: [
            CompassSecondaryButton(
              label: 'Cancel',
              onTap: isRunning ? null : onClose,
            ),
          ],
        ),
      ],
    );
  }

  Widget _scopeCard({
    required CompassTheme theme,
    required Key key,
    required String title,
    required String description,
    required String iconSvg,
    required VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12.0),
        decoration: BoxDecoration(
          color: theme.bgInput,
          borderRadius: BorderRadius.circular(8.0),
          border: Border.all(color: theme.border, width: 1.0),
        ),
        child: Row(
          children: [
            CompassSvg(
              svgString: iconSvg,
              size: 15.0,
              color: enabled ? theme.accent : theme.textMuted,
            ),
            const SizedBox(width: 10.0),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: CompassTypography.header(
                      color: enabled ? theme.textPrimary : theme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2.0),
                  Text(
                    description,
                    style: CompassTypography.caption(color: theme.textMuted),
                  ),
                ],
              ),
            ),
            if (enabled)
              CompassSvg(
                svgString: CompassSvgIcons.chevronRight,
                size: 13.0,
                color: theme.textMuted,
              ),
          ],
        ),
      ),
    );
  }
}
