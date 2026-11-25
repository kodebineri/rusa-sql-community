import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import 'compass_modal.dart';

/// Add/edit form for one table column.
///
/// Saving the form does not touch the database. It builds a [SqlColumnChange]
/// and hands it to the host, which opens a confirmation modal containing the
/// exact ALTER statement before anything is executed.
class ColumnModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final void Function(SqlColumnChange change) onRequestConfirm;
  final String dbName;
  final String schemaName;
  final String tableName;
  final SqlDialect dialect;

  /// Null means "add"; a value means "edit this catalogue column".
  final SqlColumn? original;

  /// Used to reject duplicate column names before the SQL preview is shown.
  final List<String> existingNames;

  const ColumnModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onRequestConfirm,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.dialect,
    this.original,
    this.existingNames = const <String>[],
  });

  @override
  State<ColumnModal> createState() => _ColumnModalState();
}

class _ColumnModalState extends State<ColumnModal> {
  static const List<String> _postgresTypes = <String>[
    'TEXT',
    'VARCHAR(255)',
    'VARCHAR(50)',
    'CHAR(10)',
    'INTEGER',
    'BIGINT',
    'SMALLINT',
    'SERIAL',
    'BIGSERIAL',
    'NUMERIC(10,2)',
    'REAL',
    'DOUBLE PRECISION',
    'BOOLEAN',
    'DATE',
    'TIME',
    'TIMESTAMP',
    'TIMESTAMPTZ',
    'UUID',
    'JSON',
    'JSONB',
    'BYTEA',
    'TEXT[]',
  ];

  static const List<String> _mysqlTypes = <String>[
    'TEXT',
    'VARCHAR(255)',
    'VARCHAR(50)',
    'CHAR(10)',
    'TINYINT',
    'SMALLINT',
    'INT',
    'BIGINT',
    'DECIMAL(10,2)',
    'FLOAT',
    'DOUBLE',
    'BOOLEAN',
    'DATE',
    'TIME',
    'DATETIME',
    'TIMESTAMP',
    'YEAR',
    'JSON',
    'BLOB',
  ];

  static const List<String> _sqlServerTypes = <String>[
    'NVARCHAR(255)',
    'NVARCHAR(50)',
    'VARCHAR(255)',
    'VARCHAR(50)',
    'NCHAR(10)',
    'CHAR(10)',
    'TEXT',
    'INT',
    'BIGINT',
    'SMALLINT',
    'TINYINT',
    'DECIMAL(10,2)',
    'MONEY',
    'FLOAT',
    'REAL',
    'BIT',
    'DATE',
    'TIME',
    'DATETIME2',
    'DATETIMEOFFSET',
    'UNIQUEIDENTIFIER',
    'XML',
    'VARBINARY(MAX)',
  ];

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _defaultController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();
  String _type = 'TEXT';
  bool _typeOpen = false;
  bool _nullable = true;
  String? _errorMsg;

  CompassTheme get _theme => CompassTheme.of(context);

  String get _defaultType => widget.dialect == SqlDialect.sqlServer
      ? 'NVARCHAR(255)'
      : 'TEXT';

  List<String> get _typeOptions {
    final options = switch (widget.dialect) {
      SqlDialect.postgres => _postgresTypes,
      SqlDialect.sqlServer => _sqlServerTypes,
      SqlDialect.mysql => _mysqlTypes,
    };
    final original = widget.original?.type.trim().toUpperCase();
    if (original != null &&
        original.isNotEmpty &&
        !options.contains(original)) {
      return <String>[original, ...options];
    }
    return options;
  }

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(covariant ColumnModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen != oldWidget.isOpen ||
        widget.original != oldWidget.original) {
      _reset();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _defaultController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  void _reset() {
    final column = widget.original;
    _nameController.text = column?.name ?? '';
    final type = column?.type.trim().toUpperCase();
    _type = type == null || type.isEmpty ? _defaultType : type;
    _typeOpen = false;
    _defaultController.text = column?.defaultValue ?? '';
    _commentController.text = column?.comment ?? '';
    _nullable = column?.nullable ?? true;
    _errorMsg = null;
  }

  SqlColumn _desiredColumn() {
    final original = widget.original;
    return SqlColumn(
      name: _nameController.text.trim(),
      type: _type,
      nullable: (original?.isPrimaryKey ?? false) ? false : _nullable,
      isPrimaryKey: original?.isPrimaryKey ?? false,
      defaultValue: _defaultController.text.trim().isEmpty
          ? null
          : _defaultController.text.trim(),
      comment: _commentController.text.trim().isEmpty
          ? null
          : _commentController.text.trim(),
    );
  }

  bool _unchanged(SqlColumn desired, SqlColumn original) =>
      desired.name == original.name &&
      desired.type == original.type &&
      desired.nullable == original.nullable &&
      desired.defaultValue == original.defaultValue &&
      desired.comment == original.comment;

  void _clearError(String _) {
    if (_errorMsg != null) setState(() => _errorMsg = null);
  }

  void _submit() {
    final desired = _desiredColumn();
    if (desired.name.isEmpty) {
      setState(() => _errorMsg = 'Column name is required');
      return;
    }
    if (desired.type.isEmpty) {
      setState(() => _errorMsg = 'Data type is required');
      return;
    }
    if (widget.existingNames.any(
      (name) => name != widget.original?.name && name == desired.name,
    )) {
      setState(
        () => _errorMsg = 'A column named ${desired.name} already exists',
      );
      return;
    }

    final original = widget.original;
    if (original != null && _unchanged(desired, original)) {
      setState(() => _errorMsg = 'No changes to save');
      return;
    }

    final change = original == null
        ? SqlColumnChange.add(desired)
        : SqlColumnChange.edit(original, desired);
    widget.onRequestConfirm(change);
  }

  Widget _buildTypeDropdown() {
    final density = CompassDensity.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          key: const Key('column-type-dropdown'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _clearError('');
            setState(() => _typeOpen = !_typeOpen);
          },
          child: Container(
            constraints: BoxConstraints(minHeight: density.minTapTarget),
            padding: const EdgeInsets.symmetric(
              horizontal: 10.0,
              vertical: 8.0,
            ),
            decoration: BoxDecoration(
              color: _theme.bgInput,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: _typeOpen ? _theme.accent : _theme.border,
                width: 1.0,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _type,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: CompassTypography.monoRegular(
                      color: _theme.textPrimary,
                      size: 12.0,
                    ),
                  ),
                ),
                CompassSvg(
                  svgString: _typeOpen
                      ? CompassSvgIcons.chevronUp
                      : CompassSvgIcons.chevronDown,
                  size: 13.0,
                  color: _theme.textMuted,
                ),
              ],
            ),
          ),
        ),
        if (_typeOpen) ...[
          const SizedBox(height: 6.0),
          Container(
            constraints: BoxConstraints(maxHeight: density.minTapTarget * 4.5),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(color: _theme.border, width: 1.0),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final option in _typeOptions)
                    _buildTypeOption(option, density),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTypeOption(String option, CompassDensity density) {
    final selected = option == _type;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _clearError('');
        setState(() {
          _type = option;
          _typeOpen = false;
        });
      },
      child: Container(
        constraints: BoxConstraints(minHeight: density.minTapTarget),
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : const Color(0x00000000),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                option,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CompassTypography.monoRegular(
                  color: selected ? _theme.accent : _theme.textPrimary,
                  size: 12.0,
                ),
              ),
            ),
            if (selected)
              CompassSvg(
                svgString: CompassSvgIcons.check,
                size: 12.0,
                color: _theme.accent,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckbox({
    required String label,
    required bool value,
    required VoidCallback? onTap,
    required String svg,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 16.0,
            height: 16.0,
            margin: const EdgeInsets.only(top: 1.0),
            decoration: BoxDecoration(
              color: value ? _theme.accent : _theme.bgInput,
              borderRadius: BorderRadius.circular(3.0),
              border: Border.all(color: value ? _theme.accent : _theme.border),
            ),
            alignment: Alignment.center,
            child: value
                ? CompassSvg(svgString: svg, size: 11.0, color: _theme.onAccent)
                : null,
          ),
          const SizedBox(width: 8.0),
          Expanded(
            child: Text(
              label,
              style: CompassTypography.bodyMedium(color: _theme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final original = widget.original;
    final isAdd = original == null;
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 520.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: isAdd ? 'Add Column' : 'Edit Column',
          subtitle: '${widget.dbName}.${widget.schemaName}.${widget.tableName}',
          iconSvg: isAdd ? CompassSvgIcons.plus : CompassSvgIcons.pencil,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        const CompassFieldLabel(label: 'Column Name'),
        CompassInput(
          controller: _nameController,
          placeholder: 'e.g. email',
          onChanged: _clearError,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Data Type'),
        _buildTypeDropdown(),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Default Value', hint: 'optional'),
        CompassInput(
          controller: _defaultController,
          placeholder: "e.g. 0, 'draft', CURRENT_TIMESTAMP",
          onChanged: _clearError,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 12.0),
        const CompassFieldLabel(label: 'Comment', hint: 'optional'),
        CompassInput(
          controller: _commentController,
          placeholder: 'Describe what this column stores',
          onChanged: _clearError,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 14.0),
        _buildCheckbox(
          label: 'Nullable (allow NULL values)',
          value: _nullable && !(original?.isPrimaryKey ?? false),
          onTap: original?.isPrimaryKey == true
              ? null
              : () => setState(() => _nullable = !_nullable),
          svg: CompassSvgIcons.check,
        ),
        if (original?.isPrimaryKey == true) ...[
          const SizedBox(height: 10.0),
          Row(
            children: [
              CompassSvg(
                svgString: CompassSvgIcons.shieldCheck,
                size: 13.0,
                color: _theme.accent,
              ),
              const SizedBox(width: 6.0),
              Flexible(
                child: Text(
                  'Primary key columns must stay NOT NULL',
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
              ),
            ],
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
              label: 'Review SQL',
              iconSvg: CompassSvgIcons.code,
              onTap: _submit,
            ),
          ],
        ),
      ],
    );
  }
}
