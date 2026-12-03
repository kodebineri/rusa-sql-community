import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_density.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../compass_icon_button.dart';
import '../compass_selectable_text.dart';
import '../modals/compass_modal.dart';
import 'tab_status_views.dart';

/// JSON rendering of table rows with inline editing.
///
/// The pencil swaps the code body for a multi-line editor; saving parses the
/// text as a JSON object and calls [onUpdateRow] with the column values. The
/// primary key is forced back to its original value, so editing cannot change
/// a row's identity.
class DocumentJsonView extends StatefulWidget {
  final SqlTable table;
  final List<SqlRow> rows;

  final void Function(String rowId, Map<String, dynamic> updatedValues)
      onUpdateRow;
  final void Function(SqlRow row)? onCloneRow;
  final void Function(String rowId, SqlRow? row)? onDeleteRow;

  /// Hides row mutation controls for views and tables without a primary key.
  final bool readOnly;

  const DocumentJsonView({
    super.key,
    required this.table,
    required this.rows,
    required this.onUpdateRow,
    this.onCloneRow,
    this.onDeleteRow,
    this.readOnly = false,
  });

  @override
  State<DocumentJsonView> createState() => _DocumentJsonViewState();
}

class _DocumentJsonViewState extends State<DocumentJsonView> {
  String? _editingId;

  /// Reused across edits so it is never disposed while an [EditableText] still
  /// references it (only disposed in [dispose]).
  late final TextEditingController _editController = TextEditingController();

  String? _editError;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void didUpdateWidget(covariant DocumentJsonView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_editingId != null && !widget.rows.any((r) => r.id == _editingId)) {
      _editingId = null;
      _editError = null;
    }
  }

  @override
  void dispose() {
    _editController.dispose();
    super.dispose();
  }

  void _startEditing(SqlRow row) {
    if (widget.readOnly) return;
    _editController.text = _encode(row.data);
    setState(() {
      _editingId = row.id;
      _editError = null;
    });
  }

  void _stopEditing() {
    setState(() {
      _editingId = null;
      _editError = null;
    });
  }

  String _encode(Map<String, dynamic> values) {
    try {
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(values);
    } catch (_) {
      return values.toString();
    }
  }

  void _saveEditing(SqlRow row) {
    if (widget.readOnly) return;
    Object? decoded;
    try {
      decoded = jsonDecode(_editController.text);
    } catch (_) {
      decoded = null;
    }
    if (decoded is! Map) {
      setState(() =>
          _editError = 'Invalid JSON. The value must be a single JSON object.');
      return;
    }

    final updated = Map<String, dynamic>.from(decoded);
    if (widget.table.hasPrimaryKey) {
      updated[widget.table.primaryKey] = row.id;
    }
    widget.onUpdateRow(row.id, updated);
    _stopEditing();
  }

  @override
  Widget build(BuildContext context) {
    final density = CompassDensity.of(context);
    if (widget.rows.isEmpty) {
      // The shell renders the loading state before this view is built, so an
      // empty list here means the query really returned nothing.
      return const TabEmptyState(
        message: 'No rows match the current query',
        hint: 'The table is empty, or the WHERE clause filtered everything out.',
      );
    }

    return ListView.builder(
      padding: EdgeInsets.all(density.isTouch ? 12.0 : 16.0),
      itemCount: widget.rows.length,
      itemBuilder: (context, i) => _buildJsonCard(widget.rows[i], i),
    );
  }

  Widget _buildJsonCard(SqlRow row, int index) {
    final density = CompassDensity.of(context);
    final isEditing = _editingId == row.id;

    return Container(
      margin: EdgeInsets.only(bottom: density.isTouch ? 10.0 : 12.0),
      decoration: BoxDecoration(
        color: _theme.bgPanel,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 4.0,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
            decoration: BoxDecoration(
              color: _theme.bgSubtle,
              border:
                  Border(bottom: BorderSide(color: _theme.border, width: 1.0)),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8.0),
                topRight: Radius.circular(8.0),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '#${index + 1}',
                      style:
                          CompassTypography.monoSmall(color: _theme.textMuted),
                    ),
                    if (widget.table.hasPrimaryKey) ...[
                      const SizedBox(width: 8.0),
                      Text(
                        '${widget.table.primaryKey}: "${row.id}"',
                        style: CompassTypography.monoBold(
                            color: _theme.accent, size: 11.0),
                      ),
                    ],
                  ],
                ),
                if (!widget.readOnly && row.id.isNotEmpty)
                  Row(
                    children: [
                      if (widget.onCloneRow != null) ...[
                        CompassIconButton(
                          svgString: CompassSvgIcons.copy,
                          onTap: () => widget.onCloneRow!(row),
                          size: 13.0,
                          padding: 4.0,
                          color: _theme.textMuted,
                          semanticLabel: 'Clone row',
                        ),
                        const SizedBox(width: 6.0),
                      ],
                      if (isEditing) ...[
                        CompassIconButton(
                          svgString: CompassSvgIcons.check,
                          onTap: () => _saveEditing(row),
                          size: 13.0,
                          padding: 4.0,
                          color: _theme.accent,
                          semanticLabel: 'Save changes',
                        ),
                        const SizedBox(width: 6.0),
                        CompassIconButton(
                          svgString: CompassSvgIcons.close,
                          onTap: _stopEditing,
                          size: 13.0,
                          padding: 4.0,
                          color: _theme.textMuted,
                          semanticLabel: 'Cancel editing',
                        ),
                      ] else
                        CompassIconButton(
                          svgString: CompassSvgIcons.pencil,
                          onTap: () => _startEditing(row),
                          size: 13.0,
                          padding: 4.0,
                          color: CompassColors.warningAmber,
                          semanticLabel: 'Edit row',
                        ),
                      if (widget.onDeleteRow != null) ...[
                        const SizedBox(width: 6.0),
                        CompassIconButton(
                          svgString: CompassSvgIcons.trash,
                          onTap: () => widget.onDeleteRow!(row.id, row),
                          size: 13.0,
                          padding: 4.0,
                          color: CompassColors.errorRed,
                          semanticLabel: 'Delete row',
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(12.0),
            color: _theme.bgInput,
            child: isEditing
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CompassInput(
                        controller: _editController,
                        maxLines: 24,
                        minLines: 8,
                        autofocus: true,
                        autoIndent: true,
                      ),
                      if (_editError != null) ...[
                        const SizedBox(height: 8.0),
                        CompassErrorBanner(message: _editError!),
                      ],
                    ],
                  )
                : CompassSelectableText(
                    _encode(row.data),
                    style: CompassTypography.monoRegular(
                      color: _theme.textSecondary,
                      size: 12.0,
                    ),
                    maxLines: null,
                  ),
          ),
        ],
      ),
    );
  }
}
