import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import 'compass_modal.dart';

/// Creates a new database on the connected server.
///
/// Most servers create a default schema alongside the database; the form lets
/// the user confirm its name so the sidebar can address tables unambiguously.
class CreateDatabaseModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  /// Called with the requested database name and its initial schema.
  final void Function(String dbName, String schemaName) onCreated;

  const CreateDatabaseModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onCreated,
  });

  @override
  State<CreateDatabaseModal> createState() => _CreateDatabaseModalState();
}

class _CreateDatabaseModalState extends State<CreateDatabaseModal> {
  late final TextEditingController _dbController = TextEditingController();
  late final TextEditingController _schemaController =
      TextEditingController(text: 'public');
  String? _errorMsg;

  @override
  void didUpdateWidget(covariant CreateDatabaseModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _dbController.clear();
      _schemaController.text = 'public';
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _dbController.dispose();
    _schemaController.dispose();
    super.dispose();
  }

  void _submit() {
    final dbName = _dbController.text.trim();
    final schemaName = _schemaController.text.trim();
    if (dbName.isEmpty) {
      setState(() => _errorMsg = 'Database name is required');
      return;
    }
    if (schemaName.isEmpty) {
      setState(() => _errorMsg = 'Schema name is required');
      return;
    }
    widget.onCreated(dbName, schemaName);
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 448.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: 'Create Database',
          subtitle: 'Add a new database to the connected server',
          iconSvg: CompassSvgIcons.database,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Database Name'),
        CompassInput(
          controller: _dbController,
          placeholder: 'e.g. inventory, blog_production',
          autofocus: true,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(
          label: 'Initial Schema',
          hint: 'Namespace for tables',
        ),
        CompassInput(
          controller: _schemaController,
          placeholder: 'public',
          onSubmitted: (_) => _submit(),
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 12.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(
              label: 'Create Database',
              iconSvg: CompassSvgIcons.database,
              onTap: _submit,
            ),
          ],
        ),
      ],
    );
  }
}
