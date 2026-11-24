import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Saves the current SELECT statement as a reusable SQL view.
///
/// The engine mutation lives here; [onSaved] lets the host refresh its tree and
/// open the new view once `createView` has accepted the definition.
class SaveViewModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final String dbName;
  final String schemaName;
  final String sourceTable;
  final String sql;
  final ValueChanged<String> onSaved;

  const SaveViewModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.dbName,
    required this.schemaName,
    required this.sourceTable,
    required this.sql,
    required this.onSaved,
  });

  @override
  State<SaveViewModal> createState() => _SaveViewModalState();
}

class _SaveViewModalState extends State<SaveViewModal> {
  final TextEditingController _nameController = TextEditingController();
  bool _isSubmitting = false;
  String? _errorMsg;

  static final RegExp _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void didUpdateWidget(covariant SaveViewModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _nameController.clear();
      _isSubmitting = false;
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    if (!_identifier.hasMatch(name)) {
      setState(() => _errorMsg =
          'View names must start with a letter or underscore and contain only letters, digits and underscores.');
      return;
    }
    if (widget.sql.trim().isEmpty) {
      setState(() => _errorMsg = 'There is no SQL statement to save.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });
    try {
      await databaseEngine.createView(
        widget.dbName,
        widget.schemaName,
        name,
        widget.sql.trim(),
      );
      if (!mounted) return;
      widget.onSaved(name);
      widget.onClose();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMsg = databaseEngine.lastError ?? err.toString();
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 512.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: 'Save as View',
          subtitle:
              '${widget.dbName}.${widget.schemaName}.${widget.sourceTable}',
          iconSvg: CompassSvgIcons.eye,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'View Name'),
        CompassInput(
          controller: _nameController,
          placeholder: 'e.g. active_users_view',
          autofocus: true,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'SQL Statement'),
        Container(
          constraints: const BoxConstraints(maxHeight: 180.0),
          padding: const EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            color: _theme.bgInput,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: _theme.border, width: 1.0),
          ),
          child: SingleChildScrollView(
            child: Text(
              widget.sql,
              style: CompassTypography.monoSmall(color: _theme.textSecondary),
            ),
          ),
        ),
        const SizedBox(height: 8.0),
        Text(
          'The view stores this SELECT statement. Rows are read from the source table each time the view is queried.',
          style: CompassTypography.caption(color: _theme.textMuted),
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 12.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(
              label: _isSubmitting ? 'Saving...' : 'Save View',
              onTap: _isSubmitting ? null : _submit,
            ),
          ],
        ),
      ],
    );
  }
}
