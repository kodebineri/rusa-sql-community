import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import '../../icons/compass_svg_icons.dart';
import '../../models/sql_models.dart';
import '../../services/export_share.dart';
import '../../services/row_exporter.dart';
import '../../services/sql_engine.dart';
import '../../theme/compass_colors.dart';
import '../../theme/compass_theme.dart';
import '../../theme/compass_typography.dart';
import '../../utils/sql_import_parser.dart';
import '../compass_progress_bar.dart';
import 'compass_modal.dart';

enum ImportExportMode { export, import }

/// Import and export table rows as JSON, CSV or SQL `INSERT` statements.
///
/// Export can copy the serialized rows to the clipboard or save them to disk.
/// Import accepts a file or pasted text and inserts each parsed row through the
/// active SQL engine before notifying the host.
class ImportExportModal extends StatefulWidget {
  final bool isOpen;
  final VoidCallback onClose;
  final ImportExportMode mode;
  final String dbName;
  final String schemaName;
  final String tableName;
  final List<SqlRow> rows;
  final VoidCallback onImportComplete;

  /// Controls identifier quoting and literals in exported SQL.
  final SqlDialect dialect;

  /// Optional title override, e.g. "Export Result" for a query result set.
  final String? exportTitle;

  const ImportExportModal({
    super.key,
    required this.isOpen,
    required this.onClose,
    required this.mode,
    required this.dbName,
    required this.schemaName,
    required this.tableName,
    required this.rows,
    required this.onImportComplete,
    this.dialect = SqlDialect.postgres,
    this.exportTitle,
  });

  @override
  State<ImportExportModal> createState() => _ImportExportModalState();
}

class _ImportExportModalState extends State<ImportExportModal> {
  String _format = 'json';
  late final TextEditingController _importController = TextEditingController();
  String? _statusText;
  bool _statusIsError = false;
  String _exportPreview = '';
  String? _fileName;
  int? _fileRowCount;
  bool _isPickingFile = false;
  bool _isImporting = false;
  bool _isExporting = false;

  /// 0.0–1.0 while work is measurable, null for an indeterminate bar.
  double? _progress;
  String? _progressLabel;

  /// The exporter currently writing, so the dialog can cancel it.
  RowExporter? _running;

  bool get _isBusy => _isImporting || _isExporting;

  /// Import behaviour: keep existing rows or clear them first.
  SqlImportMode _importMode = SqlImportMode.append;

  /// Which row survives a primary-key collision.
  SqlImportConflict _importConflict = SqlImportConflict.keepLast;

  CompassTheme get _theme => CompassTheme.of(context);

  @override
  void didUpdateWidget(covariant ImportExportModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen && !oldWidget.isOpen) {
      _format = 'json';
      _importController.text = '';
      _statusText = null;
      _statusIsError = false;
      _exportPreview = '';
      _fileName = null;
      _fileRowCount = null;
      _isPickingFile = false;
      _isImporting = false;
      _isExporting = false;
      _progress = null;
      _progressLabel = null;
      _importMode = SqlImportMode.append;
      _importConflict = SqlImportConflict.keepLast;
    }
  }

  @override
  void dispose() {
    _importController.dispose();
    super.dispose();
  }

  /// Shows the progress panel before starting work, then yields once so the
  /// shell can paint it before the heavy synchronous part begins.
  Future<void> _beginWork(String label) async {
    setState(() {
      _isImporting = widget.mode == ImportExportMode.import;
      _isExporting = widget.mode == ImportExportMode.export;
      _progress = 0.0;
      _progressLabel = label;
      _statusText = null;
    });
    await Future<void>.delayed(Duration.zero);
  }

  void _setProgress(int done, int total, String label) {
    if (!mounted) return;
    setState(() {
      _progress = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
      _progressLabel = label;
    });
  }

  void _setIndeterminateProgress(String label) {
    if (!mounted) return;
    setState(() {
      _progress = null;
      _progressLabel = label;
    });
  }

  void _endWork() {
    if (!mounted) return;
    setState(() {
      _isImporting = false;
      _isExporting = false;
      _progress = null;
      _progressLabel = null;
    });
  }

  /// Lets Flutter paint a progress update between chunks of serialization.
  Future<void> _yieldFrame() => Future<void>.delayed(Duration.zero);

  /// The exporter for the current format and row set.
  RowExporter _buildExporter() => RowExporter(
        rows: widget.rows,
        format: switch (_format) {
          'csv' => SqlExportFormat.csv,
          'sql' => SqlExportFormat.sql,
          _ => SqlExportFormat.json,
        },
        tableName: widget.tableName,
        dialect: widget.dialect,
      );

  /// Asks the running export to stop at the next row boundary.
  void _cancelExport() => _running?.cancel();

  /// Pumps [exporter] into [sink], mirroring its progress into the panel.
  ///
  /// Returns `null` when the export was cancelled or the widget went away.
  Future<SqlExportSummary?> _pump(
    RowExporter exporter,
    SqlExportSink sink,
  ) async {
    _running = exporter;
    try {
      final summary = await runSqlExport(
        exporter,
        sink,
        totalRows: widget.rows.length,
        onProgress: (progress) {
          if (!mounted) return;
          final total = progress.total;
          setState(() {
            _progress = progress.fraction;
            _progressLabel = total == null
                ? 'Writing ${progress.rows} rows (${sqlHumanBytes(progress.bytes)})…'
                : 'Writing row ${progress.rows} of $total '
                    '(${sqlHumanBytes(progress.bytes)})…';
          });
        },
      );
      return summary;
    } on SqlExportCancelled {
      return null;
    } finally {
      _running = null;
    }
  }

  List<String> _splitCsvRow(String line) {
    final cells = <String>[];
    final buffer = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == ',' && !inQuotes) {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(char);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  /// Columns of the target table, used by SQL imports without a column list.
  List<String>? _tableColumns() {
    final table = databaseEngine.getTable(
      widget.dbName,
      widget.schemaName,
      widget.tableName,
    );
    final columns = table?.columns.map((column) => column.name).toList();
    return columns == null || columns.isEmpty ? null : columns;
  }

  bool get _canEditTable =>
      databaseEngine
          .getTable(widget.dbName, widget.schemaName, widget.tableName)
          ?.canEdit ??
      false;

  List<Map<String, dynamic>> _parseImport(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const <Map<String, dynamic>>[];

    if (_format == 'sql') {
      return parseSqlInsertRows(trimmed, tableColumns: _tableColumns());
    }

    if (_format == 'json') {
      final parsed = jsonDecode(trimmed);
      final values = parsed is List ? parsed : <dynamic>[parsed];
      return values
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .toList();
    }

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (lines.isEmpty) return const <Map<String, dynamic>>[];
    final header = _splitCsvRow(lines.first);
    return lines.skip(1).map((line) {
      final cells = _splitCsvRow(line);
      final values = <String, dynamic>{};
      for (var i = 0; i < header.length; i++) {
        if (header[i].isEmpty) continue;
        values[header[i]] = i < cells.length ? cells[i] : '';
      }
      return values;
    }).toList();
  }

  Future<void> _handleExport() async {
    if (_isBusy) return;
    await _beginWork('Preparing ${widget.rows.length} rows…');
    // The clipboard is inherently in memory, so this streams into a bounded
    // sink rather than building the whole export as one String.
    final sink = SqlMemorySink();
    try {
      final summary = await _pump(_buildExporter(), sink);
      if (!mounted) return;
      if (summary == null) {
        setState(() {
          _statusText = 'Copy cancelled.';
          _statusIsError = false;
        });
        return;
      }

      _setIndeterminateProgress('Copying to clipboard…');
      await _yieldFrame();
      final text = sink.asText();
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() {
        // Only preview a bounded slice: a huge preview would freeze the UI.
        _exportPreview = text.length > _kPreviewLimit
            ? '${text.substring(0, _kPreviewLimit)}\n…'
            : text;
        _statusText = 'Copied ${summary.rows} '
            'row${summary.rows == 1 ? '' : 's'} to clipboard '
            '(${summary.humanSize}).';
        _statusIsError = false;
      });
    } on SqlExportTooLarge catch (err) {
      if (!mounted) return;
      setState(() {
        _statusText = 'This export is ${err.humanLimit} or larger, too big to '
            'copy to the clipboard. Download it to a file instead.';
        _statusIsError = true;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _statusText = 'Could not copy to clipboard: $err';
        _statusIsError = true;
      });
    } finally {
      _endWork();
    }
  }

  static const int _kPreviewLimit = 20000;

  Future<void> _handleDownload() async {
    if (_isBusy) return;
    await _beginWork('Preparing ${widget.rows.length} rows…');
    try {
      final extension = _fileExtension(_format);
      final suggestedName = '${widget.tableName}.$extension';
      // Android and iOS have no save dialog, so they write a cache file and let
      // the user pick a destination in the share sheet (see export_share.dart).
      final shares = exportUsesShareSheet;

      final File target;
      if (shares) {
        _setIndeterminateProgress('Preparing the file to share…');
        await _yieldFrame();
        target = await createShareExportFile(suggestedName);
      } else {
        _setIndeterminateProgress('Waiting for save location…');
        await _yieldFrame();
        final location = await getSaveLocation(
          suggestedName: suggestedName,
          acceptedTypeGroups: [
            XTypeGroup(
              label: _fileTypeLabel(_format),
              extensions: [extension],
            ),
          ],
        );
        if (!mounted || location == null) return;
        target = File(location.path);
      }

      // Streams straight into the file: the bytes never pile up in RAM, which
      // is the whole point of exporting a large result.
      final summary = await _pump(_buildExporter(), SqlFileSink(target));
      if (!mounted) return;
      if (summary == null) {
        setState(() {
          _statusText = 'Export cancelled.';
          _statusIsError = false;
        });
        return;
      }

      if (shares) {
        await shareExportFile(
          target,
          subject: suggestedName,
          mimeType: _mimeType(_format),
          anchor: _shareAnchor(),
        );
        if (!mounted) return;
        setState(() {
          // The streamed content is not held anywhere, so there is nothing to
          // preview after a download.
          _exportPreview = '';
          _statusText = 'Exported ${summary.rows} '
              'row${summary.rows == 1 ? '' : 's'} (${summary.humanSize}). '
              'Choose where to save it in the share sheet.';
          _statusIsError = false;
        });
        return;
      }

      setState(() {
        // The streamed content is not held anywhere, so there is nothing to
        // preview after a download.
        _exportPreview = '';
        _statusText = 'Saved ${summary.rows} '
            'row${summary.rows == 1 ? '' : 's'} (${summary.humanSize}) '
            'to ${target.path}';
        _statusIsError = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _statusText = 'Could not save file: $err';
        _statusIsError = true;
      });
    } finally {
      _endWork();
    }
  }

  /// Rectangle the iPad share popover points at.
  Rect? _shareAnchor() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _pickFile() async {
    if (_isPickingFile) return;
    setState(() => _isPickingFile = true);
    try {
      const typeGroup = XTypeGroup(
        label: 'JSON, CSV and SQL files',
        extensions: ['json', 'csv', 'sql'],
      );
      final file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (!mounted) return;
      if (file == null) {
        setState(() => _isPickingFile = false);
        return;
      }

      final content = await file.readAsString();
      if (!mounted) return;
      final lowerName = file.name.toLowerCase();
      _format = lowerName.endsWith('.csv')
          ? 'csv'
          : (lowerName.endsWith('.sql') ? 'sql' : 'json');

      int? rowCount;
      String? parseError;
      try {
        rowCount = _parseImport(content).length;
      } catch (err) {
        parseError = err.toString();
      }

      setState(() {
        _isPickingFile = false;
        _fileName = file.name;
        _fileRowCount = rowCount;
        _importController.text = content;
        if (parseError != null) {
          _statusText = 'File loaded, but it could not be parsed: $parseError';
          _statusIsError = true;
        } else {
          _statusText =
              'Loaded "${file.name}" ($rowCount rows). Ready to import.';
          _statusIsError = false;
        }
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _isPickingFile = false;
        _statusText = 'Could not read file: $err';
        _statusIsError = true;
      });
    }
  }

  Future<void> _handleImport() async {
    if (_isImporting) return;
    if (_importController.text.trim().isEmpty) {
      setState(() {
        _statusText = 'Please paste row values as ${_formatLabel(_format)}';
        _statusIsError = true;
      });
      return;
    }

    final List<Map<String, dynamic>> values;
    try {
      values = _parseImport(_importController.text);
    } on SqlImportParseException catch (err) {
      setState(() {
        _statusText = err.message;
        _statusIsError = true;
      });
      return;
    } catch (err) {
      setState(() {
        _statusText = 'Could not parse the $_format input: $err';
        _statusIsError = true;
      });
      return;
    }
    if (values.isEmpty) {
      setState(() {
        _statusText = 'No rows were found in the input.';
        _statusIsError = true;
      });
      return;
    }

    await _beginWork('Importing 0 of ${values.length} rows…');
    try {
      final result = await databaseEngine.importRows(
        widget.dbName,
        widget.schemaName,
        widget.tableName,
        values,
        mode: _importMode,
        conflict: _importConflict,
        onProgress: (done, total) =>
            _setProgress(done, total, 'Importing row $done of $total…'),
      );
      if (!mounted) return;
      setState(() {
        _statusText = 'Import finished: ${result.summary}.';
        _statusIsError = false;
      });

      Future.delayed(const Duration(seconds: 1), () {
        if (!mounted) return;
        widget.onImportComplete();
        widget.onClose();
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _statusText = databaseEngine.lastError ?? 'Import error: $err';
        _statusIsError = true;
      });
    } finally {
      _endWork();
    }
  }

  String _formatLabel(String format) => switch (format) {
        'sql' => 'SQL INSERT statements',
        'csv' => 'CSV',
        _ => 'JSON',
      };

  String _fileExtension(String format) => switch (format) {
        'sql' => 'sql',
        'csv' => 'csv',
        _ => 'json',
      };

  String _fileTypeLabel(String format) => switch (format) {
        'sql' => 'SQL files',
        'csv' => 'CSV files',
        _ => 'JSON files',
      };

  /// MIME type the share sheet advertises, so receivers open the export with
  /// the right editor instead of a generic binary viewer.
  String _mimeType(String format) => switch (format) {
        'sql' => 'application/sql',
        'csv' => 'text/csv',
        _ => 'application/json',
      };

  @override
  Widget build(BuildContext context) {
    final isExport = widget.mode == ImportExportMode.export;
    return CompassModalShell(
      isOpen: widget.isOpen,
      maxWidth: 512.0,
      onBackdropTap: _isBusy ? null : widget.onClose,
      children: [
        CompassModalHeader(
          title: isExport
              ? (widget.exportTitle ?? 'Export Table "${widget.tableName}"')
              : 'Import into "${widget.tableName}"',
          subtitle: '${widget.dbName}.${widget.schemaName}',
          iconSvg: isExport ? CompassSvgIcons.download : CompassSvgIcons.upload,
          onClose: _isBusy ? null : widget.onClose,
        ),
        const SizedBox(height: 14.0),
        ...isExport ? _buildExportBody() : _buildImportBody(),
      ],
    );
  }

  List<Widget> _buildExportBody() {
    return [
      const CompassFieldLabel(label: 'Select Export Format'),
      _buildFormatCards(),
      const SizedBox(height: 12.0),
      Text(
        'Will export the ${widget.rows.length} currently matched rows.',
        style: CompassTypography.caption(color: _theme.textMuted),
      ),
      if (_format == 'sql' && widget.tableName == 'query_result') ...[
        const SizedBox(height: 6.0),
        Text(
          'Query results use "query_result" as the table name — rename it '
          'before running the script against your database.',
          style: CompassTypography.caption(color: _theme.textMuted),
        ),
      ],
      if (_exportPreview.isNotEmpty) ...[
        const SizedBox(height: 10.0),
        Container(
          constraints: const BoxConstraints(maxHeight: 140.0),
          padding: const EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            color: _theme.bgInput,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(color: _theme.border, width: 1.0),
          ),
          child: SingleChildScrollView(
            child: Text(
              _exportPreview,
              style: CompassTypography.monoSmall(color: _theme.textSecondary),
            ),
          ),
        ),
      ],
      if (_isBusy) ...[
        const SizedBox(height: 10.0),
        _buildProgressPanel(),
      ],
      if (_statusText != null) ...[
        const SizedBox(height: 10.0),
        _statusBanner(),
      ],
      LayoutBuilder(
        builder: (context, constraints) {
          // Three labelled buttons need ~500 px at normal metrics and more
          // with the OS text scale, so fall back to the wrapping layout early.
          if (constraints.maxWidth < 520.0) {
            return _buildCompactExportFooter();
          }
          return CompassModalFooter(
            children: [
              CompassSecondaryButton(
                label: 'Cancel',
                onTap: _isBusy ? null : widget.onClose,
              ),
              CompassSecondaryButton(
                label: 'Copy to Clipboard',
                iconSvg: CompassSvgIcons.copy,
                onTap: _isBusy ? null : _handleExport,
              ),
              CompassPrimaryButton(
                label: _isExporting ? 'Working…' : 'Download',
                iconSvg: CompassSvgIcons.download,
                onTap: _isBusy ? null : _handleDownload,
              ),
            ],
          );
        },
      ),
    ];
  }

  Widget _buildCompactExportFooter() {
    return Container(
      padding: const EdgeInsets.only(top: 12.0),
      margin: const EdgeInsets.only(top: 4.0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: _theme.border, width: 1.0)),
      ),
      child: Row(
        children: [
          Expanded(
            child: CompassSecondaryButton(
              label: 'Cancel',
              onTap: _isBusy ? null : widget.onClose,
            ),
          ),
          const SizedBox(width: 8.0),
          Expanded(
            child: CompassSecondaryButton(
              label: 'Copy',
              onTap: _isBusy ? null : _handleExport,
            ),
          ),
          const SizedBox(width: 8.0),
          Expanded(
            child: CompassPrimaryButton(
              label: _isExporting ? 'Working…' : 'Download',
              onTap: _isBusy ? null : _handleDownload,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildImportBody() {
    return [
      const CompassFieldLabel(label: 'Select Import Format'),
      _buildFormatCards(),
      const SizedBox(height: 12.0),
      _buildImportOptions(),
      const SizedBox(height: 14.0),
      const CompassFieldLabel(label: 'Upload File'),
      _buildFilePicker(),
      const SizedBox(height: 14.0),
      CompassFieldLabel(label: 'or Paste ${_format.toUpperCase()} Data'),
      CompassInput(
        controller: _importController,
        placeholder: switch (_format) {
          'sql' => "INSERT INTO ${widget.tableName} (id, title)\n"
              "VALUES ('1', 'Example');",
          'csv' => 'id,title\n1,Example',
          _ => '[ { "id": "1", "title": "Example" } ]',
        },
        maxLines: 8,
        autoIndent: _format == 'json',
        onChanged: (_) {
          if (_statusText != null) setState(() => _statusText = null);
        },
      ),
      if (_isBusy) ...[
        const SizedBox(height: 10.0),
        _buildProgressPanel(),
      ],
      if (_statusText != null) ...[
        const SizedBox(height: 10.0),
        _statusBanner(),
      ],
      CompassModalFooter(
        children: [
          CompassSecondaryButton(
            label: 'Cancel',
            onTap: _isBusy ? null : widget.onClose,
          ),
          CompassPrimaryButton(
            label: _isImporting
                ? 'Importing...'
                : (_importMode == SqlImportMode.replace
                    ? 'Replace & Import'
                    : 'Import Rows'),
            iconSvg: CompassSvgIcons.upload,
            onTap: _isBusy ? null : _handleImport,
          ),
        ],
      ),
    ];
  }

  /// Append/replace + duplicate handling. Both are applied by the engine in
  /// one transaction, so a failed import never leaves a half-cleared table.
  Widget _buildImportOptions() {
    final canEdit = _canEditTable;
    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CompassFieldLabel(label: 'Import Mode'),
          Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            children: [
              _optionChip(
                key: const Key('import-mode-append'),
                label: 'Append to existing rows',
                selected: _importMode == SqlImportMode.append,
                onTap: () => setState(() => _importMode = SqlImportMode.append),
              ),
              _optionChip(
                key: const Key('import-mode-replace'),
                label: 'Replace all rows',
                selected: _importMode == SqlImportMode.replace,
                onTap: () {
                  setState(() => _importMode = SqlImportMode.replace);
                },
              ),
            ],
          ),
          if (_importMode == SqlImportMode.replace) ...[
            const SizedBox(height: 8.0),
            CompassErrorBanner(
              message: 'Replace deletes every existing row in '
                  '"${widget.tableName}" before importing the new data.',
            ),
          ],
          if (!canEdit) ...[
            const SizedBox(height: 8.0),
            Text(
              'This table has no primary key, so rows can only be appended '
              'and duplicates cannot be resolved.',
              style: CompassTypography.caption(color: _theme.textMuted),
            ),
          ] else ...[
            const SizedBox(height: 12.0),
            const CompassFieldLabel(
              label: 'On Duplicate Primary Key',
              hint: 'Which row to keep',
            ),
            Wrap(
              spacing: 8.0,
              runSpacing: 8.0,
              children: [
                _optionChip(
                  key: const Key('import-conflict-first'),
                  label: 'Keep first (existing row)',
                  selected: _importConflict == SqlImportConflict.keepFirst,
                  onTap: () => setState(
                    () => _importConflict = SqlImportConflict.keepFirst,
                  ),
                ),
                _optionChip(
                  key: const Key('import-conflict-last'),
                  label: 'Keep last (imported row)',
                  selected: _importConflict == SqlImportConflict.keepLast,
                  onTap: () => setState(
                    () => _importConflict = SqlImportConflict.keepLast,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _optionChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 6.0),
        decoration: BoxDecoration(
          color: selected ? _theme.greenBadgeBg : _theme.bgPanel,
          borderRadius: BorderRadius.circular(4.0),
          border: Border.all(
            color: selected ? _theme.accent : _theme.border,
            width: 1.0,
          ),
        ),
        child: Text(
          label,
          style: CompassTypography.caption(
            color: selected ? _theme.accent : _theme.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildFormatCards() {
    return LayoutBuilder(
      builder: (context, constraints) {
        // The three formats stay side by side at every width. Narrow modals
        // use compact icon-and-label cards so they fit without wrapping.
        final compact = constraints.maxWidth < 520.0;
        final gap = compact ? 6.0 : 10.0;
        final cards = <Widget>[
          _formatCard(
            id: 'json',
            title: 'JSON',
            description: 'Full row values, including nested maps and lists',
            iconSvg: CompassSvgIcons.json,
            compact: compact,
          ),
          _formatCard(
            id: 'csv',
            title: 'CSV',
            description: 'Spreadsheet comma-separated columns',
            iconSvg: CompassSvgIcons.csv,
            compact: compact,
          ),
          _formatCard(
            id: 'sql',
            title: 'SQL',
            description: widget.mode == ImportExportMode.export
                ? 'INSERT statements you can run in any SQL client'
                : 'INSERT statements from a .sql dump or file',
            iconSvg: CompassSvgIcons.sql,
            compact: compact,
          ),
        ];
        return Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) SizedBox(width: gap),
              Expanded(child: cards[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _buildFilePicker() {
    final hasFile = _fileName != null;
    final subtitle = hasFile
        ? (_fileRowCount != null
            ? '$_fileRowCount rows ready'
            : 'Selected file')
        : 'Choose a .json, .csv or .sql file exported from Rusa SQL';

    return Container(
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: hasFile ? _theme.greenBadgeBg : _theme.bgInput,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(
          color: hasFile ? _theme.accent : _theme.border,
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          CompassSvg(
            svgString: hasFile ? CompassSvgIcons.file : CompassSvgIcons.upload,
            size: 18.0,
            color: hasFile ? _theme.accent : _theme.textMuted,
          ),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasFile ? _fileName! : 'No file selected',
                  style: CompassTypography.bodyMedium(
                    color: hasFile ? _theme.textPrimary : _theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2.0),
                Text(
                  subtitle,
                  style: CompassTypography.caption(color: _theme.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8.0),
          CompassSecondaryButton(
            label: _isPickingFile
                ? 'Opening…'
                : (hasFile ? 'Change File' : 'Choose File'),
            onTap: _isPickingFile ? null : _pickFile,
          ),
        ],
      ),
    );
  }

  Widget _formatCard({
    required String id,
    required String title,
    required String description,
    required String iconSvg,
    bool compact = false,
  }) {
    final selected = _format == id;
    final icon = CompassSvg(
      svgString: iconSvg,
      size: 15.0,
      color: _theme.accent,
    );
    return Semantics(
      label: compact ? '$title: $description' : null,
      child: GestureDetector(
        onTap: () => setState(() {
          _format = id;
          _exportPreview = '';
          _statusText = null;
        }),
        child: Container(
          padding: EdgeInsets.all(compact ? 8.0 : 12.0),
          decoration: BoxDecoration(
            color: selected ? _theme.greenBadgeBg : _theme.bgInput,
            borderRadius: BorderRadius.circular(8.0),
            border: Border.all(
              color: selected ? _theme.accent : _theme.border,
              width: 1.0,
            ),
          ),
          child: compact
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    icon,
                    const SizedBox(height: 6.0),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompassTypography.bodyMedium(
                        color: _theme.textPrimary,
                      ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    icon,
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: CompassTypography.header(
                              color: _theme.textPrimary,
                            ),
                          ),
                          Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: CompassTypography.caption(
                              color: _theme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildProgressPanel() {
    final value = _progress;
    return Container(
      key: const Key('import-export-progress'),
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: _theme.bgSubtle,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: _theme.border, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _progressLabel ?? 'Working…',
                  style: CompassTypography.caption(color: _theme.textSecondary),
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 8.0),
                Text(
                  '${(value * 100).round()}%',
                  style: CompassTypography.monoSmall(color: _theme.accent),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8.0),
          CompassProgressBar(
            value: value,
            color: _theme.accent,
            trackColor: _theme.bgInput,
          ),
          // Copying and exporting stream, so a large result can be abandoned
          // mid-flight instead of the dialog locking up until it finishes.
          if (_running != null) ...[
            const SizedBox(height: 8.0),
            Align(
              alignment: Alignment.centerRight,
              child: CompassSecondaryButton(
                label: 'Stop',
                onTap: _cancelExport,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusBanner() {
    final color = _statusIsError ? CompassColors.errorRed : _theme.accent;
    final bg = _statusIsError ? CompassColors.errorRedBg : _theme.greenBadgeBg;
    final border =
        _statusIsError ? CompassColors.errorRedBorder : _theme.greenBadgeBorder;
    return Container(
      padding: const EdgeInsets.all(10.0),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8.0),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Row(
        children: [
          CompassSvg(
            svgString: _statusIsError
                ? CompassSvgIcons.activity
                : CompassSvgIcons.check,
            size: 13.0,
            color: color,
          ),
          const SizedBox(width: 8.0),
          Expanded(
            child: Text(_statusText!,
                style: CompassTypography.caption(color: color)),
          ),
        ],
      ),
    );
  }
}
