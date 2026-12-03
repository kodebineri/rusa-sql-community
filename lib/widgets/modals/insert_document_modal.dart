import 'dart:convert';

import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_row_template.dart';
import 'compass_modal.dart';

/// Insert, edit or clone a row in a SQL table.
///
/// Used for a brand-new row, editing an existing one (when [initialRow] is
/// supplied) and reviewing a copy before inserting it ([isClone]). The host
/// decides insert-vs-update through the payload returned to [onInsert].
class InsertDocumentModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;

  /// Inserts the edited values. Returns `null` on success or a human-readable
  /// error message, which this dialog shows in its error banner.
  final String? Function(Map<String, dynamic> row) onInsert;

  /// Values the dialog opens pre-filled with: the row being edited, or the
  /// copied row when [isClone] is set.
  final SqlRow? initialRow;

  /// Name of the primary-key column, used for the generated key action.
  final String primaryKey;

  /// The table the row belongs to.
  ///
  /// Its `columns` decide which keys the prefilled JSON contains, so the
  /// template always matches the selected table (a `publishers` row offers
  /// `name`/`city`/`country`, never `title`/`status`). Its `rows` supply valid
  /// foreign-key references. When null the template falls back to the primary
  /// key alone rather than inventing columns.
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

class _InsertDocumentModalState extends State<InsertDocumentModal> {
  late final TextEditingController _controller;
  String? _errorMsg;

  static const JsonEncoder _encoder = JsonEncoder.withIndent('  ');

  String get _primaryKey =>
      widget.primaryKey.trim().isEmpty ? 'id' : widget.primaryKey.trim();

  String _newId() => generateRowId(_primaryKeyColumn, now: DateTime.now());

  SqlColumn? get _primaryKeyColumn {
    final table = widget.table;
    if (table == null) return null;
    for (final column in table.columns) {
      if (column.name.toLowerCase() == _primaryKey.toLowerCase()) return column;
    }
    return null;
  }

  String _defaultText() {
    final initial = widget.initialRow;
    if (initial != null) {
      try {
        return _encoder.convert(initial.data);
      } catch (_) {
        return initial.data.toString();
      }
    }
    final table = widget.table;
    Map<String, dynamic> template;
    if (table == null) {
      // Without catalogue columns the only honest key is the row identity;
      // never invent `title`/`status` columns a table may not have.
      template = <String, dynamic>{_primaryKey: _newId()};
    } else {
      template = buildRowTemplate(
        columns: table.columns,
        primaryKey: _primaryKey,
        rows: table.rows,
      );
    }
    return _encoder.convert(template);
  }

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _defaultText());
  }

  @override
  void didUpdateWidget(covariant InsertDocumentModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _controller.text = _defaultText();
      _errorMsg = null;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Renders the first few table columns as the empty-field hint, so the shape
  /// of the JSON matches the selected table.
  String _placeholder() {
    final table = widget.table;
    if (table == null || table.columns.isEmpty) {
      return '{ "$_primaryKey": "..." }';
    }
    const shown = 3;
    final keys = [
      for (final column in table.columns.take(shown))
        if (column.name.trim().isNotEmpty) '"${column.name}": "…"',
    ];
    final more = table.columns.length > shown ? ', …' : '';
    if (keys.isEmpty) return '{ "$_primaryKey": "..." }';
    return '{ ${keys.join(', ')}$more }';
  }

  void _submit() {
    Object? decoded;
    try {
      decoded = jsonDecode(_controller.text);
    } catch (err) {
      setState(() => _errorMsg = 'JSON Parse Error: $err');
      return;
    }
    if (decoded is! Map) {
      setState(() => _errorMsg = 'Row values must be a JSON object.');
      return;
    }

    final error = widget.onInsert(Map<String, dynamic>.from(decoded));
    if (error != null) {
      setState(() => _errorMsg = error);
      return;
    }
    widget.onClose();
  }

  void _generateNewPrimaryKey() {
    Object? decoded;
    try {
      decoded = jsonDecode(_controller.text);
    } catch (_) {
      decoded = null;
    }
    if (decoded is! Map) {
      setState(() => _errorMsg = 'Fix the JSON before generating a new key.');
      return;
    }
    final updated = Map<String, dynamic>.from(decoded);
    updated[_primaryKey] = _newId();
    _controller.text = _encoder.convert(updated);
    setState(() => _errorMsg = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = CompassTheme.of(context);
    final isEdit = widget.initialRow != null && !widget.isClone;
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 576.0,
      onBackdropTap: widget.onClose,
      children: [
        CompassModalHeader(
          title: isEdit ? 'Edit Row' : 'Insert Row',
          subtitle: 'Primary key: $_primaryKey',
          iconSvg: CompassSvgIcons.code,
          onClose: widget.onClose,
        ),
        const SizedBox(height: 14.0),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'ROW VALUES (JSON)',
              style: CompassTypography.monoSmall(color: theme.textMuted),
            ),
            GestureDetector(
              onTap: _generateNewPrimaryKey,
              child: Text(
                'Generate New Primary Key',
                style: CompassTypography.badge(color: theme.accent),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6.0),
        CompassInput(
          controller: _controller,
          maxLines: 12,
          minLines: 12,
          minLinesAuto: false,
          autofocus: true,
          autoIndent: true,
          placeholder: _placeholder(),
          onChanged: (_) {
            if (_errorMsg != null) setState(() => _errorMsg = null);
          },
        ),
        if (_errorMsg != null) ...[
          const SizedBox(height: 10.0),
          CompassErrorBanner(message: _errorMsg!),
        ],
        CompassModalFooter(
          children: [
            CompassSecondaryButton(label: 'Cancel', onTap: widget.onClose),
            CompassPrimaryButton(
              label: isEdit
                  ? 'Save Changes'
                  : (widget.isClone ? 'Insert Row' : 'Insert'),
              onTap: _submit,
            ),
          ],
        ),
      ],
    );
  }
}
