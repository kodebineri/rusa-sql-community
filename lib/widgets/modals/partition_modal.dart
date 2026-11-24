import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Creates a partition or renames an existing one.
///
/// Most servers cannot change a partition's bounds in place, so editing a
/// partition only changes its name; the current bounds are shown for context.
class PartitionModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final String dbName;
  final String schemaName;
  final String tableName;
  final SqlDialect dialect;

  /// Null creates a partition; non-null renames this one.
  final SqlPartition? original;

  /// Called after the engine accepted the change.
  final VoidCallback onSaved;

  const PartitionModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.dialect,
    this.original,
    required this.onSaved,
  });

  @override
  State<PartitionModal> createState() => _PartitionModalState();
}

class _PartitionModalState extends State<PartitionModal> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _boundsController = TextEditingController();
  String _strategy = 'RANGE';
  bool _isSubmitting = false;
  String? _errorMsg;

  CompassTheme get _theme => CompassTheme.of(context);

  bool get _isEditing => widget.original != null;

  List<String> get _strategies {
    final base = widget.dialect == SqlDialect.mysql
        ? const <String>['RANGE', 'LIST']
        : const <String>['RANGE', 'LIST', 'HASH'];
    final current = widget.original?.strategy;
    if (current != null && !base.contains(current)) {
      return <String>[current, ...base];
    }
    return base;
  }

  @override
  void didUpdateWidget(covariant PartitionModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      final original = widget.original;
      _nameController.text = original?.name ?? '';
      _boundsController.text = original?.bounds ?? '';
      _strategy = original?.strategy ?? 'RANGE';
      _isSubmitting = false;
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _boundsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorMsg = 'Partition name is required');
      return;
    }
    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });
    try {
      if (_isEditing) {
        await databaseEngine.renamePartition(
          widget.dbName,
          widget.schemaName,
          widget.tableName,
          widget.original!.name,
          name,
        );
      } else {
        final bounds = _boundsController.text.trim();
        if (bounds.isEmpty) {
          setState(() {
            _errorMsg = 'Partition bounds are required';
            _isSubmitting = false;
          });
          return;
        }
        await databaseEngine.createPartition(
          widget.dbName,
          widget.schemaName,
          widget.tableName,
          name,
          strategy: _strategy,
          bounds: bounds,
        );
      }
      if (!mounted) return;
      widget.onSaved();
      widget.onClose();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMsg = databaseEngine.lastError ?? err.toString();
        _isSubmitting = false;
      });
    }
  }

  Widget _buildStrategyPill(String value) {
    final selected = _strategy == value;
    return GestureDetector(
      onTap: () => setState(() => _strategy = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgInput,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: selected ? _theme.greenBadgeBorder : _theme.border,
            width: 1.0,
          ),
        ),
        child: Text(
          value,
          style: CompassTypography.monoSmall(
            color: selected ? _theme.accent : _theme.textSecondary,
          ),
        ),
      ),
    );
  }

  void _clearError(String _) {
    if (_errorMsg != null) setState(() => _errorMsg = null);
  }

  @override
  Widget build(BuildContext context) {
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 448.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: _isEditing ? 'Rename Partition' : 'Create Partition',
          subtitle: '${widget.dbName}.${widget.schemaName}.${widget.tableName}',
          iconSvg: CompassSvgIcons.layers,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        CompassFieldLabel(
          label: 'Partition Name',
          hint: _isEditing ? null : 'required',
        ),
        CompassInput(
          controller: _nameController,
          placeholder: 'e.g. books_2024',
          onSubmitted: (_) => _submit(),
          onChanged: _clearError,
        ),
        if (_isEditing) ...[
          const SizedBox(height: 12.0),
          Container(
            padding: const EdgeInsets.all(10.0),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.original!.strategy}  ·  '
                  '${widget.original!.bounds.isEmpty ? '—' : widget.original!.bounds}',
                  style: CompassTypography.monoSmall(color: _theme.textSecondary),
                ),
                const SizedBox(height: 6.0),
                Text(
                  'Bounds cannot be changed in place. Drop and recreate the '
                  'partition to use different values.',
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: 14.0),
          const CompassFieldLabel(label: 'Strategy'),
          Wrap(
            spacing: 6.0,
            runSpacing: 6.0,
            children: [for (final strategy in _strategies) _buildStrategyPill(strategy)],
          ),
          const SizedBox(height: 12.0),
          CompassFieldLabel(
            label: 'Bounds',
            hint: widget.dialect == SqlDialect.postgres
                ? 'FOR VALUES FROM (...) TO (...)'
                : 'VALUES LESS THAN (...)',
          ),
          CompassInput(
            controller: _boundsController,
            placeholder: widget.dialect == SqlDialect.postgres
                ? "FOR VALUES FROM ('2024-01-01') TO ('2025-01-01')"
                : 'VALUES LESS THAN (2025)',
            maxLines: 3,
            minLinesAuto: false,
            onChanged: _clearError,
          ),
        ],
        if (_errorMsg != null) ...[
          const SizedBox(height: 12.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(
              label: _isSubmitting
                  ? (_isEditing ? 'Renaming...' : 'Creating...')
                  : (_isEditing ? 'Rename' : 'Create'),
              onTap: _isSubmitting ? null : _submit,
            ),
          ],
        ),
      ],
    );
  }
}
