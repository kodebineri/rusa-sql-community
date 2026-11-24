import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Creates a SQL index on a table.
///
/// The form collects an index name, one or more columns, a sort direction and
/// the UNIQUE flag. The engine mutation lives here; [onCreated] lets the host
/// refresh its table view after the index is accepted.
class CreateIndexModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final String dbName;
  final String schemaName;
  final String tableName;

  /// Called after the engine accepted the new index.
  final VoidCallback onCreated;

  const CreateIndexModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.onCreated,
  });

  @override
  State<CreateIndexModal> createState() => _CreateIndexModalState();
}

class _CreateIndexModalState extends State<CreateIndexModal> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _columnsController = TextEditingController();

  /// SQL indexes sort either ascending or descending; there is no text index
  /// variant, so two pills cover every supported direction.
  String _direction = 'ASC';
  bool _isUnique = false;
  bool _isSubmitting = false;
  String? _errorMsg;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void didUpdateWidget(covariant CreateIndexModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _nameController.clear();
      _columnsController.clear();
      _direction = 'ASC';
      _isUnique = false;
      _isSubmitting = false;
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _columnsController.dispose();
    super.dispose();
  }

  List<String> _parsedColumns() => _columnsController.text
      .split(',')
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty)
      .toList();

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final columns = _parsedColumns();
    if (columns.isEmpty) {
      setState(() => _errorMsg = 'Column name is required');
      return;
    }

    final typedName = _nameController.text.trim();
    final name = typedName.isEmpty
        ? '${columns.first}_${_direction.toLowerCase()}'
        : typedName;

    setState(() {
      _isSubmitting = true;
      _errorMsg = null;
    });
    try {
      await databaseEngine.createIndex(
        widget.dbName,
        widget.schemaName,
        widget.tableName,
        name,
        columns,
        unique: _isUnique,
      );
      if (!mounted) return;
      widget.onCreated();
      widget.onClose();
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMsg = databaseEngine.lastError ?? err.toString();
        _isSubmitting = false;
      });
    }
  }

  Widget _buildDirectionPill(String value) {
    final selected = _direction == value;
    return GestureDetector(
      onTap: () => setState(() => _direction = value),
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

  Widget _buildUniqueRow() {
    return GestureDetector(
      onTap: () => setState(() => _isUnique = !_isUnique),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 15.0,
            height: 15.0,
            margin: const EdgeInsets.only(top: 1.0),
            decoration: BoxDecoration(
              color: _isUnique ? _theme.accent : _theme.bgInput,
              borderRadius: BorderRadius.circular(3.0),
              border:
                  Border.all(color: _isUnique ? _theme.accent : _theme.border),
            ),
            alignment: Alignment.center,
            child: _isUnique
                ? CompassSvg(
                    svgString: CompassSvgIcons.check,
                    size: 11.0,
                    color: _theme.onAccent,
                  )
                : null,
          ),
          const SizedBox(width: 8.0),
          Expanded(
            child: Text(
              'UNIQUE index (reject duplicate values)',
              style: CompassTypography.bodyMedium(color: _theme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 448.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: 'Create Index',
          subtitle: '${widget.dbName}.${widget.schemaName}.${widget.tableName}',
          iconSvg: CompassSvgIcons.key,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'Index Name', hint: 'optional'),
        CompassInput(
          controller: _nameController,
          placeholder: 'e.g. idx_email_asc',
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Columns', hint: 'comma separated'),
        CompassInput(
          controller: _columnsController,
          placeholder: 'e.g. email, created_at',
          onSubmitted: (_) => _submit(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'Sort Direction'),
        Wrap(
          spacing: 6.0,
          runSpacing: 6.0,
          children: [
            _buildDirectionPill('ASC'),
            _buildDirectionPill('DESC'),
          ],
        ),
        const SizedBox(height: 14.0),
        _buildUniqueRow(),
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
