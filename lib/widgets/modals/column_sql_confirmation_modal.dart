import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_alter.dart';
import 'compass_modal.dart';

/// Final gate before a Structure change reaches the engine.
///
/// The SQL preview is generated from the same [SqlColumnChange] that will be
/// executed, so the statement on screen is the statement that runs.
class ColumnSqlConfirmationModal extends StatelessWidget {
  final bool isOpen;
  final SqlColumnChange? change;
  final SqlDialect dialect;
  final String dbName;
  final String schemaName;
  final String tableName;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const ColumnSqlConfirmationModal({
    super.key,
    required this.isOpen,
    required this.change,
    required this.dialect,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final pending = change;
    if (!isOpen || pending == null) return const SizedBox.shrink();

    final theme = CompassTheme.of(context);
    final statements = buildColumnAlterStatements(
      dialect: dialect,
      db: dbName,
      schema: schemaName,
      table: tableName,
      change: pending,
    );
    final isDelete = pending.kind == SqlColumnChangeKind.delete;
    final title = switch (pending.kind) {
      SqlColumnChangeKind.add => 'Add Column',
      SqlColumnChangeKind.edit => 'Edit Column',
      SqlColumnChangeKind.delete => 'Delete Column',
    };
    final icon = switch (pending.kind) {
      SqlColumnChangeKind.add => CompassSvgIcons.plus,
      SqlColumnChangeKind.edit => CompassSvgIcons.pencil,
      SqlColumnChangeKind.delete => CompassSvgIcons.trash,
    };
    final warning = switch (pending.kind) {
      SqlColumnChangeKind.add => 'This changes the table structure. Existing rows will gain the new column.',
      SqlColumnChangeKind.edit => 'This changes column metadata and may rewrite existing values. Check the type and default carefully.',
      SqlColumnChangeKind.delete => 'This permanently removes the column and all values stored in it. This action cannot be undone.',
    };

    return CompassModalShell(
      isOpen: isOpen,
      maxWidth: 560.0,
      onBackdropTap: onCancel,
      children: [
        CompassModalHeader(
          title: 'Confirm Structure Change',
          subtitle: '$title · $dbName.$schemaName.$tableName',
          iconSvg: icon,
          iconColor: isDelete ? CompassColors.errorRed : theme.accent,
          iconBg: isDelete ? CompassColors.errorRedBg : theme.greenBadgeBg,
          iconBorder: isDelete
              ? CompassColors.errorRedBorder
              : theme.greenBadgeBorder,
          onClose: onCancel,
        ),
        const SizedBox(height: 14.0),
        Container(
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: isDelete
                ? CompassColors.errorRedBg
                : CompassColors.warningAmberBg,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(
              color: isDelete
                  ? CompassColors.errorRedBorder
                  : CompassColors.warningAmberBorder,
              width: 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CompassSvg(
                svgString: CompassSvgIcons.activity,
                size: 15.0,
                color: isDelete
                    ? CompassColors.errorRed
                    : CompassColors.warningAmber,
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Text(
                  warning,
                  style: CompassTypography.caption(
                    color: isDelete
                        ? CompassColors.errorRed
                        : CompassColors.warningAmber,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14.0),
        Text(
          'SQL TO EXECUTE',
          style: CompassTypography.badge(color: theme.textSecondary),
        ),
        const SizedBox(height: 6.0),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: theme.border, width: 1.0),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final statement in statements) ...[
                Text(
                  statement,
                  style: CompassTypography.monoSmall(
                    color: const Color(0xFFFCD34D),
                  ),
                ),
                if (statement != statements.last) const SizedBox(height: 8.0),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10.0),
        Text(
          'Dialect: ${dialect.label}',
          style: CompassTypography.caption(color: theme.textMuted),
        ),
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: onCancel),
            isDelete
                ? CompassDangerButton(
                    label: 'Execute SQL',
                    iconSvg: CompassSvgIcons.trash,
                    onTap: onConfirm,
                  )
                : CompassPrimaryButton(
                    label: 'Execute SQL',
                    iconSvg: CompassSvgIcons.check,
                    onTap: onConfirm,
                  ),
          ],
        ),
      ],
    );
  }
}
