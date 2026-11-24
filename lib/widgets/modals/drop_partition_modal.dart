import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Confirmation for dropping a table partition.
class DropPartitionModal extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final VoidCallback onConfirm;
  final String dbName;
  final String schemaName;
  final String tableName;
  final String partitionName;

  const DropPartitionModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onConfirm,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.partitionName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    return CompassModalShell(
      isOpen: isOpen,
      maxWidth: 448.0,
      onBackdropTap: onClose,
      children: [
        CompassModalHeader(
          title: 'Drop Partition',
          subtitle: 'From $dbName.$schemaName.$tableName',
          iconSvg: CompassSvgIcons.trash,
          iconColor: CompassColors.errorRed,
          iconBg: CompassColors.errorRedBg,
          iconBorder: CompassColors.errorRedBorder,
          onClose: onClose,
        ),
        const SizedBox(height: 14.0),
        Container(
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: CompassColors.errorRedBg,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: CompassColors.errorRedBorder, width: 1.0),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CompassSvg(
                svgString: CompassSvgIcons.activity,
                size: 15.0,
                color: CompassColors.errorRed,
              ),
              const SizedBox(width: 10.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Are you sure you want to drop this partition?',
                      style: CompassTypography.bodyMedium(
                          color: CompassColors.errorRed),
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      'Rows stored in the partition are dropped with it. '
                      'This action cannot be undone.',
                      style: CompassTypography.caption(
                          color: CompassColors.errorRed),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12.0),
        Text(
          'PARTITION NAME',
          style: CompassTypography.badge(color: theme.textSecondary),
        ),
        const SizedBox(height: 6.0),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
          decoration: BoxDecoration(
            color: theme.bgSubtle,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: theme.border, width: 1.0),
          ),
          child: Text(
            partitionName,
            overflow: TextOverflow.ellipsis,
            style: CompassTypography.monoSmall(color: theme.accent),
          ),
        ),
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: onClose),
            CompassDangerButton(
              label: 'Drop Partition',
              iconSvg: CompassSvgIcons.trash,
              onTap: () {
                onConfirm();
                onClose();
              },
            ),
          ],
        ),
      ],
    );
  }
}
