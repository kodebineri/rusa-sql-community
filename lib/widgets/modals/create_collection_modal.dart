import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Creates a SQL table or view inside a selected database and schema.
///
/// The engine mutation lives here; [onCreated] lets the host open the new
/// object and refresh its tree once the DDL has been accepted.
class CreateCollectionModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final List<SqlDatabase> databases;
  final String targetDbName;
  final String? targetSchemaName;
  final void Function(String dbName, String schemaName, String objectName)
      onCreated;

  const CreateCollectionModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.databases,
    required this.targetDbName,
    this.targetSchemaName,
    required this.onCreated,
  });

  @override
  State<CreateCollectionModal> createState() => _CreateCollectionModalState();
}

class _CreateCollectionModalState extends State<CreateCollectionModal> {
  late String _dbName;
  late String _schemaName;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _definitionController = TextEditingController();
  bool _isView = false;
  bool _isSubmitting = false;
  String? _errorMsg;

  static final RegExp _identifier = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  CompassTheme get _theme => CompassTheme.of(context);

  SqlDatabase? get _database {
    for (final db in widget.databases) {
      if (db.name == _dbName) return db;
    }
    return null;
  }

  List<SqlSchema> get _schemas => _database?.schemaList ?? const <SqlSchema>[];

  @override
  void initState() {
    super.initState();
    _dbName = widget.targetDbName;
    final schemas = _schemas;
    _schemaName = widget.targetSchemaName != null &&
            schemas.any((schema) => schema.name == widget.targetSchemaName)
        ? widget.targetSchemaName!
        : (schemas.isEmpty ? 'public' : schemas.first.name);
  }

  @override
  void didUpdateWidget(covariant CreateCollectionModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isOpen || oldWidget.isOpen) return;

    _dbName = widget.targetDbName;
    final schemas = _schemas;
    _schemaName = widget.targetSchemaName != null &&
            schemas.any((schema) => schema.name == widget.targetSchemaName)
        ? widget.targetSchemaName!
        : (schemas.isEmpty ? 'public' : schemas.first.name);
    _nameController.clear();
    _definitionController.clear();
    _isView = false;
    _isSubmitting = false;
    _errorMsg = null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _definitionController.dispose();
    super.dispose();
  }

  void _selectDatabase(String name) {
    setState(() {
      _dbName = name;
      final schemas = _schemas;
      if (!schemas.any((schema) => schema.name == _schemaName)) {
        _schemaName = schemas.isEmpty ? 'public' : schemas.first.name;
      }
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final name = _nameController.text.trim();
    if (!_identifier.hasMatch(name)) {
      setState(() => _errorMsg =
          'Name must start with a letter or underscore and contain only letters, digits and underscores.');
      return;
    }
    if (_isView && _definitionController.text.trim().isEmpty) {
      setState(() => _errorMsg = 'A SELECT definition is required for a view.');
      return;
    }
    if (_database == null && widget.databases.isNotEmpty) {
      setState(() => _errorMsg = 'Choose a database.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });
    try {
      if (_isView) {
        await databaseEngine.createView(
          _dbName,
          _schemaName,
          name,
          _definitionController.text.trim(),
        );
      } else {
        await databaseEngine.createTable(_dbName, _schemaName, name);
      }
      if (!mounted) return;
      widget.onCreated(_dbName, _schemaName, name);
      widget.onClose();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMsg = databaseEngine.lastError ?? err.toString();
        _isSubmitting = false;
      });
    }
  }

  Widget _choicePill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgInput,
          borderRadius: BorderRadius.circular(6.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          style: CompassTypography.monoSmall(
            color: selected ? _theme.accent : _theme.textSecondary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 512.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: 'Create Table or View',
          subtitle: 'Add a new object to the database tree',
          iconSvg: CompassSvgIcons.table,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'Object Type'),
        Wrap(
          spacing: 6.0,
          children: [
            _choicePill(
              label: 'Table',
              selected: !_isView,
              onTap: () => setState(() => _isView = false),
            ),
            _choicePill(
              label: 'View',
              selected: _isView,
              onTap: () => setState(() => _isView = true),
            ),
          ],
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Database'),
        Wrap(
          spacing: 6.0,
          runSpacing: 6.0,
          children: [
            for (final db in widget.databases)
              _choicePill(
                label: db.name,
                selected: db.name == _dbName,
                onTap: () => _selectDatabase(db.name),
              ),
            if (widget.databases.isEmpty)
              Text(
                'No databases available',
                style: CompassTypography.caption(color: _theme.textMuted),
              ),
          ],
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Schema'),
        Wrap(
          spacing: 6.0,
          runSpacing: 6.0,
          children: [
            for (final schema in _schemas)
              _choicePill(
                label: schema.name,
                selected: schema.name == _schemaName,
                onTap: () => setState(() => _schemaName = schema.name),
              ),
          ],
        ),
        const SizedBox(height: 12.0),
        CompassFieldLabel(label: _isView ? 'View Name' : 'Table Name'),
        CompassInput(
          controller: _nameController,
          placeholder: _isView ? 'e.g. active_users' : 'e.g. users',
          autofocus: true,
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        if (_isView) ...[
          const SizedBox(height: 12.0),
          const CompassFieldLabel(label: 'View Definition'),
          CompassInput(
            controller: _definitionController,
            mono: true,
            maxLines: 8,
            minLines: 5,
            placeholder: 'SELECT id, title FROM users WHERE active = TRUE',
            onChanged: (_) {
              if (_errorMsg != null) setState(() => _errorMsg = null);
            },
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
              label: _isSubmitting ? 'Creating...' : 'Create',
              onTap: _isSubmitting ? null : _submit,
            ),
          ],
        ),
      ],
    );
  }
}
