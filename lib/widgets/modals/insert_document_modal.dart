import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_row_form.dart';
import '../../utils/sql_row_template.dart';
import '../compass_icon_button.dart';
import 'compass_modal.dart';

/// Insert, edit or clone a row in a SQL table.
///
/// The row is edited as a **form**: one labelled field per column of the
/// selected table, so the dialog mirrors the table instead of asking the user
/// to hand-write JSON. Values are converted back to their column types on
/// submit (`parseFieldValue`), and the engine surfaces any real driver error.
///
/// Used for a brand-new row, editing an existing one (when [initialRow] is
/// supplied) and reviewing a copy before inserting it ([isClone]). The host
/// decides insert-vs-update through the payload returned to [onInsert].
class InsertDocumentModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  /// Saves the edited values. Returns `null` on success or a human-readable
  /// error message, which this dialog shows in its error banner.
  final String? Function(Map<String, dynamic> row) onInsert;

  /// Values the dialog opens pre-filled with: the row being edited, or the
  /// copied row when [isClone] is set.
  final SqlRow? initialRow;

  /// Name of the primary-key column, used for the generated key action.
  final String primaryKey;

  /// The table the row belongs to.
  ///
  /// Its `columns` become the form fields. When null the form falls back to the
  /// keys present in [initialRow] (or just the primary key) rather than
  /// inventing columns the table may not have.
  final SqlTable? table;

  /// Set by the duplicate action: [initialRow] is a copy of an existing row
  /// with a fresh primary key, which must be inserted as a new row.
  final bool isClone;

  const InsertDocumentModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.onInsert,
    this.initialRow,
    this.primaryKey = 'id',
    this.table,
    this.isClone = false,
  });

  @override
  State<InsertDocumentModal> createState() => _InsertDocumentModalState();
}

/// One rendered field: the column, its input controller and its NULL state.
class _RowField {
  _RowField(this.column, {required this.isPrimaryKey, this.controller});

  final SqlColumn column;
  final bool isPrimaryKey;

  /// Null for boolean columns, which render as a checkbox.
  final TextEditingController? controller;

  /// The field's NULL / DEFAULT / text state. Kept separate from the
  /// controller so an empty string and NULL stay distinguishable.
  FieldDraft draft = const FieldDraft();

  String get name => column.name;

  /// The user can clear this column to NULL.
  bool get canBeNull => column.nullable && !isPrimaryKey;

  /// The user can leave this column to the server's DEFAULT (insert only).
  bool get canUseDefault => column.hasDefault && !isPrimaryKey;
}

class _InsertDocumentModalState extends State<InsertDocumentModal> {
  final List<_RowField> _fields = <_RowField>[];
  String? _errorMsg;

  String get _primaryKey => widget.primaryKey.trim();

  SqlColumn? get _primaryKeyColumn {
    final table = widget.table;
    if (table == null) return null;
    for (final column in table.columns) {
      if (isPrimaryKeyColumn(column, _primaryKey)) return column;
    }
    return null;
  }

  /// Editing an existing row: the primary key identifies the target, so it is
  /// shown read-only instead of being re-typed (and mis-targeted).
  bool get _isEdit => widget.initialRow != null && !widget.isClone;

  /// Columns to render: the table's catalogue, plus any extra keys carried by
  /// [initialRow] so a value the form cannot see is never silently dropped.
  List<SqlColumn> _resolveColumns() {
    final table = widget.table;
    final columns = <SqlColumn>[...?table?.columns];
    if (columns.isEmpty) {
      final row = widget.initialRow;
      if (row != null) {
        for (final key in row.data.keys) {
          columns.add(SqlColumn(name: key, type: 'TEXT'));
        }
      }
      if (columns.isEmpty && _primaryKey.isNotEmpty) {
        columns.add(SqlColumn(name: _primaryKey, type: 'TEXT'));
      }
      return columns;
    }
    final row = widget.initialRow;
    if (row != null) {
      for (final key in row.data.keys) {
        if (!columns.any(
          (column) => column.name.toLowerCase() == key.toLowerCase(),
        )) {
          columns.add(SqlColumn(name: key, type: 'TEXT'));
        }
      }
    }
    return columns;
  }

  /// Values the fields start with.
  Map<String, dynamic> _initialValues() {
    final initial = widget.initialRow;
    if (initial != null) {
      final values = Map<String, dynamic>.from(initial.data);
      // Invariant 7: a clone always inserts with a fresh primary key.
      if (widget.isClone && _primaryKey.isNotEmpty) {
        values[_primaryKey] = generateRowId(_primaryKeyColumn);
      }
      return values;
    }
    final table = widget.table;
    if (table != null) {
      return buildRowTemplate(
        columns: table.columns,
        primaryKey: _primaryKey,
        rows: table.rows,
      );
    }
    return _primaryKey.isEmpty ? <String, dynamic>{} : <String, dynamic>{
      _primaryKey: generateRowId(null),
    };
  }

  /// Rebuilds every field from the selected table, disposing the old inputs.
  ///
  /// A column that is absent from the row starts as `DEFAULT` when the server
  /// can fill it (insert) and as `NULL` when the column allows it, so the form
  /// reflects "no value here" instead of pretending it is an empty string.
  void _syncFields() {
    for (final field in _fields) {
      field.controller?.dispose();
    }
    _fields.clear();
    _errorMsg = null;

    final values = _initialValues();
    for (final column in _resolveColumns()) {
      final isPrimaryKey = isPrimaryKeyColumn(column, _primaryKey);
      final present = values.containsKey(column.name);
      final value = values[column.name];
      final draft = FieldDraft.fromValue(
        value,
        isDefault: !present && !isPrimaryKey && column.hasDefault,
      );
      if (isBooleanColumn(column)) {
        _fields.add(
          _RowField(column, isPrimaryKey: isPrimaryKey)..draft = draft,
        );
      } else {
        _fields.add(
          _RowField(
            column,
            isPrimaryKey: isPrimaryKey,
            controller: TextEditingController(
              text: draft.isBlank ? '' : formatFieldValue(value),
            ),
          )..draft = draft,
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _syncFields();
  }

  @override
  void didUpdateWidget(covariant InsertDocumentModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _syncFields();
    }
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.controller?.dispose();
    }
    super.dispose();
  }

  void _regeneratePrimaryKey() {
    final field = _fields.where((f) => f.isPrimaryKey).firstOrNull;
    if (field?.controller == null) return;
    field!.controller!.text = generateRowId(field.column);
    setState(() => _errorMsg = null);
  }

  void _submit() {
    final values = <String, dynamic>{};
    String? error;

    for (final field in _fields) {
      final column = field.column;
      final parsed = _readField(field);
      if (parsed.error != null && error == null) error = parsed.error;
      if (!parsed.include) continue;
      // The primary key targets the row on update; never send a replacement.
      if (field.isPrimaryKey && _isEdit) continue;
      values[column.name] = parsed.value;
    }

    if (error != null) {
      setState(() => _errorMsg = error);
      return;
    }

    final saveError = widget.onInsert(values);
    if (saveError != null) {
      setState(() => _errorMsg = saveError);
      return;
    }
    widget.onClose();
  }

  ParsedField _readField(_RowField field) {
    final draft = field.controller == null
        ? field.draft
        // The controller is the source of truth for typed text.
        : field.draft.withText(field.controller!.text);
    return parseDraft(draft, field.column);
  }

  /// Toggles the field's explicit NULL state, clearing any typed text so the
  /// box reflects what will actually be written.
  void _toggleNull(_RowField field) {
    final next = !field.draft.isNull;
    setState(() {
      _errorMsg = null;
      field.draft = field.draft.setNull(next);
      if (next) field.draft = field.draft.setDefault(false);
      field.controller?.text = next ? '' : field.controller!.text;
    });
  }

  /// Toggles "let the server fill this column" (insert only).
  void _toggleDefault(_RowField field) {
    final next = !field.draft.forDefault;
    setState(() {
      _errorMsg = null;
      field.draft = field.draft.setDefault(next);
      if (next) field.draft = field.draft.setNull(false);
      if (next) field.controller?.text = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final title = _isEdit
        ? 'Edit Row'
        : (widget.isClone ? 'Clone Row' : 'Insert Row');
    final actionLabel = _isEdit
        ? 'Save Changes'
        : (widget.isClone ? 'Insert Copy' : 'Insert Row');

    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 560.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: title,
          subtitle: _subtitle(),
          iconSvg: _isEdit ? CompassSvgIcons.pencil : CompassSvgIcons.plus,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 12.0),
        if (_fields.isEmpty)
          Text(
            'This table has no columns to fill in.',
            style: CompassTypography.bodyMedium(color: theme.textMuted),
          )
        else
          for (final field in _fields) ...[
            _buildField(field),
            const SizedBox(height: 10.0),
          ],
        if (_errorMsg != null) ...[
          const SizedBox(height: 4.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(label: actionLabel, onTap: _submit),
          ],
        ),
      ],
    );
  }

  String _subtitle() {
    final scope = widget.table?.qualifiedName;
    final key = _primaryKey.isEmpty ? 'no primary key' : _primaryKey;
    return scope == null ? 'Primary key: $key' : '$scope · primary key: $key';
  }

  Widget _buildField(_RowField field) {
    final column = field.column;
    final theme = CompassTheme.of(context);
    final readOnly = field.isPrimaryKey && _isEdit;
    final traits = <String>[
      column.type,
      if (column.hasDefault)
        'default ${column.defaultValue}'
      else if (!column.nullable)
        'NOT NULL'
      else
        'nullable',
    ];
    // Inserting may let the server fill a DEFAULT column; updating cannot,
    // because an omitted column simply keeps its stored value.
    final showDefault = field.canUseDefault && !_isEdit;
    final showNull = field.canBeNull && !readOnly;
    final blank = field.draft.isBlank;
    final check = readOnly ? blankFieldCheck : checkDraft(_currentDraft(field), column);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompassFieldLabel(
          label: column.name,
          hint: traits.join(' · '),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!blank) _FieldStatusIcon(status: check.status),
              if (field.isPrimaryKey && !readOnly)
                Padding(
                  padding: const EdgeInsets.only(left: 6.0),
                  child: CompassIconButton(
                    svgString: CompassSvgIcons.rotateCcw,
                    onTap: _regeneratePrimaryKey,
                    size: 12.0,
                    padding: 2.0,
                    color: theme.accent,
                    semanticLabel: 'Generate new primary key',
                  ),
                ),
            ],
          ),
        ),
        if (showNull || showDefault)
          Padding(
            padding: const EdgeInsets.only(bottom: 6.0),
            child: Wrap(
              spacing: 6.0,
              runSpacing: 6.0,
              children: [
                if (showNull)
                  _ValueToggle(
                    label: 'NULL',
                    active: field.draft.isNull,
                    semanticLabel: 'Set ${column.name} to NULL',
                    onTap: () => _toggleNull(field),
                  ),
                if (showDefault)
                  _ValueToggle(
                    label: 'DEFAULT',
                    active: field.draft.forDefault,
                    semanticLabel:
                        'Let the server fill ${column.name} from its default',
                    onTap: () => _toggleDefault(field),
                  ),
              ],
            ),
          ),
        if (blank)
          // Nothing is typed while the field is NULL/DEFAULT, so the control
          // says which of the two applies rather than looking like a typo.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 10.0),
            decoration: BoxDecoration(
              color: theme.bgSubtle,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(color: theme.border, width: 1.0),
            ),
            child: Row(
              children: [
                Text(
                  field.draft.forDefault
                      ? 'Value from the column default (${column.defaultValue})'
                      : 'NULL — no value',
                  style: CompassTypography.monoRegular(
                    color: theme.textMuted,
                    size: 12.0,
                  ),
                ),
              ],
            ),
          )
        else if (isBooleanColumn(column))
          _buildBooleanField(field, readOnly: readOnly)
        else
          CompassInput(
            controller: field.controller!,
            readOnly: readOnly,
            mono: isJsonColumn(column) || column.type.toLowerCase() != 'text',
            placeholder: isJsonColumn(column)
                ? (column.type.toLowerCase().endsWith('[]') ? '[]' : '{}')
                : 'Enter ${column.name}',
            maxLines: isJsonColumn(column) ? 5 : 1,
            minLinesAuto: !isJsonColumn(column),
            minLines: isJsonColumn(column) ? 5 : null,
            autoIndent: isJsonColumn(column),
            hasError: check.status == FieldStatus.invalid,
            suffix: readOnly
                ? null
                : _FieldStatusIcon(status: check.status, size: 14.0),
            onChanged: (_) => setState(() {
              // Rebuild so the status icon follows the text as it is typed.
              _errorMsg = null;
            }),
            onSubmitted: (_) => _submit(),
          ),
        if (check.status == FieldStatus.invalid && check.message != null)
          Padding(
            padding: const EdgeInsets.only(top: 4.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CompassSvg(
                  svgString: CompassSvgIcons.activity,
                  size: 11.0,
                  color: CompassColors.errorRed,
                ),
                const SizedBox(width: 5.0),
                Expanded(
                  child: Text(
                    check.message!,
                    style: CompassTypography.caption(
                      color: CompassColors.errorRed,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// The draft the input currently represents, including typed text.
  FieldDraft _currentDraft(_RowField field) => field.controller == null
      ? field.draft
      : field.draft.withText(field.controller!.text);

  /// Tri-state boolean: NULL (when allowed) → false → true → NULL.
  Widget _buildBooleanField(_RowField field, {required bool readOnly}) {
    final theme = CompassTheme.of(context);
    final density = CompassDensity.of(context);
    final value = _boolValue(field);
    final label = value == null ? 'false' : (value ? 'true' : 'false');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: readOnly
          ? null
          : () => setState(() {
                final next = value == null ? false : (value ? null : true);
                field.draft = next == null
                    ? field.draft.setNull(true)
                    : FieldDraft(text: '$next');
                _errorMsg = null;
              }),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: density.minTapTarget),
        child: Row(
          children: [
            Container(
              width: 16.0,
              height: 16.0,
              decoration: BoxDecoration(
                color: value == true ? theme.accent : theme.bgInput,
                borderRadius: BorderRadius.circular(3.0),
                border: Border.all(
                  color: value == true ? theme.accent : theme.border,
                ),
              ),
              alignment: Alignment.center,
              child: value == true
                  ? CompassSvg(
                      svgString: CompassSvgIcons.check,
                      size: 11.0,
                      color: theme.onAccent,
                    )
                  : null,
            ),
            const SizedBox(width: 8.0),
            Text(
              label,
              style: CompassTypography.monoRegular(color: theme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  bool? _boolValue(_RowField field) {
    if (field.draft.isBlank) return null;
    switch (field.draft.text.trim().toLowerCase()) {
      case 'true':
        return true;
      case 'false':
        return false;
    }
    return null;
  }
}

/// Status icon beside an input: a check when the value is storable, an alert
/// when the datatype is wrong. Renders nothing for an intentionally blank field.
class _FieldStatusIcon extends StatelessWidget {
  const _FieldStatusIcon({required this.status, this.size = 12.0});

  final FieldStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final (svg, color, label) = switch (status) {
      FieldStatus.valid => (
          CompassSvgIcons.check,
          theme.accent,
          'Value is valid for this column',
        ),
      FieldStatus.invalid => (
          CompassSvgIcons.activity,
          CompassColors.errorRed,
          'Value does not match this column type',
        ),
      FieldStatus.blank => (CompassSvgIcons.check, theme.textMuted, ''),
    };
    if (status == FieldStatus.blank) return const SizedBox.shrink();

    return Semantics(
      label: label,
      image: true,
      child: CompassSvg(svgString: svg, size: size, color: color),
    );
  }
}

/// Compact pill that flips a field between a real value and NULL/DEFAULT.
class _ValueToggle extends StatelessWidget {
  const _ValueToggle({
    required this.label,
    required this.active,
    required this.semanticLabel,
    required this.onTap,
  });

  final String label;
  final bool active;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final density = CompassDensity.of(context);
    return Semantics(
      label: semanticLabel,
      button: true,
      selected: active,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: density.minTapTarget),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 4.0),
            decoration: BoxDecoration(
              color: active ? theme.greenBadgeBg : const Color(0x00000000),
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: active ? theme.accent : theme.border,
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (active) ...[
                  CompassSvg(
                    svgString: CompassSvgIcons.check,
                    size: 11.0,
                    color: theme.accent,
                  ),
                  const SizedBox(width: 4.0),
                ],
                Text(
                  label,
                  style: CompassTypography.badge(
                    color: active ? theme.accent : theme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

