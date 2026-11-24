import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

enum RenameTarget { database, schema, table, view }

/// Renames a database, schema, table or view.
///
/// The host owns the engine mutation: [onRename] returns `null` on success, or a
/// human-readable error message that is shown in this modal's error banner.
class RenameModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final RenameTarget type;
  final String dbName;
  final String? schemaName;
  final String? objectName;

  /// Applies the new name. Returns `null` on success or an error message.
  final String? Function(String newName) onRename;

  const RenameModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.type,
    required this.dbName,
    this.schemaName,
    this.objectName,
    required this.onRename,
  });

  @override
  State<RenameModal> createState() => _RenameModalState();
}

class _RenameModalState extends State<RenameModal> {
  final TextEditingController _nameController = TextEditingController();
  String? _errorMsg;

  CompassTheme get _theme => CompassTheme.of(context);

  String get _label {
    switch (widget.type) {
      case RenameTarget.database:
        return 'Database';
      case RenameTarget.schema:
        return 'Schema';
      case RenameTarget.table:
        return 'Table';
      case RenameTarget.view:
        return 'View';
    }
  }

  String get _currentName {
    switch (widget.type) {
      case RenameTarget.database:
      case RenameTarget.schema:
        return widget.dbName;
      case RenameTarget.table:
      case RenameTarget.view:
        return widget.objectName ?? '';
    }
  }

  @override
  void initState() {
    super.initState();
    _nameController.text = _currentName;
  }

  @override
  void didUpdateWidget(covariant RenameModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _nameController.text = _currentName;
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final newName = _nameController.text.trim();
    if (newName.isEmpty) {
      setState(() => _errorMsg = '$_label name is required');
      return;
    }
    if (newName == _currentName) {
      widget.onClose();
      return;
    }

    final error = widget.onRename(newName);
    if (error != null) {
      setState(() => _errorMsg = error);
      return;
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = <String>[
      widget.dbName,
      if (widget.schemaName != null && widget.type != RenameTarget.database)
        widget.schemaName!,
    ].join('.');

    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 448.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: 'Rename $_label',
          subtitle: scope + (_currentName.isNotEmpty ? ' · $_currentName' : ''),
          iconSvg: CompassSvgIcons.pencil,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'New Name'),
        CompassInput(
          controller: _nameController,
          placeholder: 'Enter a new $_label name',
          autofocus: true,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        const SizedBox(height: 8.0),
        Text(
          'Names must be unique within their $_label scope.',
          style: CompassTypography.caption(color: _theme.textMuted),
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 12.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(label: 'Rename', onTap: _submit),
          ],
        ),
      ],
    );
  }
}
