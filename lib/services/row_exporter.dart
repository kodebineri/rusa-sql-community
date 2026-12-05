import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import '../models/sql_models.dart';
import '../utils/sql_export.dart';

/// The serialisation the exporter produces.
enum SqlExportFormat { json, csv, sql }

/// Progress of a running export, reported to the dialog.
class SqlExportProgress {
  /// Rows fully written so far.
  final int rows;

  /// Bytes fully written so far.
  final int bytes;

  /// Total rows the export is expected to write, when known.
  final int? total;

  const SqlExportProgress(this.rows, this.bytes, {this.total});

  /// `0..1`, or `null` while the total is unknown or already exceeded.
  double? get fraction {
    final total = this.total;
    if (total == null || total <= 0 || rows > total) return null;
    return (rows / total).clamp(0.0, 1.0);
  }
}

/// Thrown when the user cancels a running export.
class SqlExportCancelled implements Exception {
  const SqlExportCancelled();

  @override
  String toString() => 'Export cancelled.';
}

/// Result of a completed export.
class SqlExportSummary {
  final int rows;
  final int bytes;
  final Duration elapsed;

  const SqlExportSummary({
    required this.rows,
    required this.bytes,
    required this.elapsed,
  });

  String get humanSize => sqlHumanBytes(bytes);
}

/// `123 B` / `1.2 KB` / `3.4 MB`. Shared by the dialog's progress row.
String sqlHumanBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Streams rows out one at a time in whichever format the dialog selected.
///
/// The whole point is that an export never has to fit in memory. The previous
/// implementation built one giant `String`, copied it into a `Uint8List`, and
/// handed that to the platform save dialog, so a large result needed several
/// times its serialised size in RAM at once. Here each row is encoded, emitted
/// and dropped before the next is touched; the sink applies backpressure.
///
/// Two things are deliberately *not* streamed: the CSV/SQL column list has to be
/// known before the first row is written, so it is computed once from the rows
/// already in hand, and JSON needs a `[` / `]` wrapper around the streamed
/// elements.
class RowExporter {
  RowExporter({
    required this.rows,
    required this.format,
    required this.tableName,
    this.dialect = SqlDialect.postgres,
  });

  final List<SqlRow> rows;
  final SqlExportFormat format;
  final String tableName;
  final SqlDialect dialect;

  /// Rows written so far. Updated by [chunks] as it yields.
  int rowsWritten = 0;

  /// Bytes written so far. Updated by [bytes] as it yields.
  int bytesWritten = 0;

  bool _cancelRequested = false;

  /// Asks a running [chunks] / [bytes] stream to stop at the next row.
  void cancel() => _cancelRequested = true;

  bool get isCancelled => _cancelRequested;

  /// Column names in first-seen order, the union across every row.
  List<String> columnNames() {
    final keys = <String>[];
    final seen = <String>{};
    for (final row in rows) {
      for (final key in row.data.keys) {
        if (seen.add(key)) keys.add(key);
      }
    }
    return keys;
  }

  /// The serialised export as text chunks, one per row.
  ///
  /// The JSON output is byte-for-byte what
  /// `JsonEncoder.withIndent('  ').convert([...])` produces, just built
  /// incrementally.
  Stream<String> chunks() async* {
    switch (format) {
      case SqlExportFormat.json:
        yield* _jsonChunks();
      case SqlExportFormat.csv:
        yield* _csvChunks();
      case SqlExportFormat.sql:
        yield* _sqlChunks();
    }
  }

  Stream<String> _jsonChunks() async* {
    yield '[';
    var first = true;
    for (final row in rows) {
      _throwIfCancelled();
      final encoded = indentJson(const JsonEncoder.withIndent('  ').convert(
        row.data,
      ));
      yield first ? '\n$encoded' : ',\n$encoded';
      first = false;
      rowsWritten++;
    }
    yield first ? ']' : '\n]';
  }

  Stream<String> _csvChunks() async* {
    final keys = columnNames();
    // No rows: the previous implementation wrote an empty string, not a bare
    // header line.
    if (keys.isEmpty || rows.isEmpty) return;

    yield keys.map(_csvCell).join(',');
    for (final row in rows) {
      _throwIfCancelled();
      final cells = keys.map((key) {
        final value = row[key];
        if (value == null) return '';
        final text = value is Map || value is List ? jsonEncode(value) : '$value';
        return _csvCell(text);
      }).join(',');
      yield '\n$cells';
      rowsWritten++;
    }
  }

  Stream<String> _sqlChunks() async* {
    final columns = columnNames();
    if (columns.isEmpty || rows.isEmpty) return;

    var first = true;
    for (final row in rows) {
      _throwIfCancelled();
      final statement =
          sqlInsertStatement(tableName, columns, row.data, dialect: dialect);
      yield first ? statement : '\n$statement';
      first = false;
      rowsWritten++;
    }
  }

  /// The export as UTF-8 byte chunks, which is what the sinks consume.
  Stream<List<int>> bytes() async* {
    await for (final chunk in chunks()) {
      final encoded = utf8.encode(chunk);
      bytesWritten += encoded.length;
      yield encoded;
    }
  }

  void _throwIfCancelled() {
    if (_cancelRequested) throw const SqlExportCancelled();
  }

  static String _csvCell(String value) => '"${value.replaceAll('"', '""')}"';

  /// Prefixes every line of [text] with two spaces, matching how
  /// `JsonEncoder.withIndent('  ')` nests one object inside an array.
  static String indentJson(String text, [String pad = '  ']) {
    if (text.isEmpty) return pad;
    final out = StringBuffer();
    var start = 0;
    while (true) {
      final newline = text.indexOf('\n', start);
      out.write(pad);
      if (newline < 0) {
        out.write(text.substring(start));
        break;
      }
      out.write(text.substring(start, newline));
      out.write('\n');
      start = newline + 1;
    }
    return out.toString();
  }
}

/// Where an export is written.
abstract class SqlExportSink {
  Future<void> write(List<int> bytes);
  Future<void> close();

  /// Discards whatever was written (used when an export is cancelled).
  Future<void> abort() async {}
}

/// Writes export chunks into a file, one write per chunk.
///
/// Backed by an [IOSink] so the bytes leave Dart's heap as they are produced.
/// An explicit `flush()` every [flushEveryChunks] writes keeps the stream's
/// internal queue bounded instead of letting a fast exporter queue a huge
/// export in memory.
class SqlFileSink implements SqlExportSink {
  final File file;
  final int flushEveryChunks;

  IOSink? _out;
  int _sinceFlush = 0;

  SqlFileSink(this.file, {this.flushEveryChunks = 64});

  @override
  Future<void> write(List<int> bytes) async {
    final out = _out ??= file.openWrite();
    out.add(bytes);
    _sinceFlush++;
    if (_sinceFlush >= flushEveryChunks) {
      _sinceFlush = 0;
      await out.flush();
    }
  }

  @override
  Future<void> close() async {
    final out = _out ??= file.openWrite();
    await out.flush();
    await out.close();
  }

  @override
  Future<void> abort() async {
    try {
      await _out?.close();
    } catch (_) {
      // The partial file is deleted below regardless.
    }
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort: a locked temp file is cleaned up by the OS later.
    }
  }
}

/// Bounded in-memory sink used by "Copy to Clipboard".
///
/// Clipboard content is inherently in memory, so this refuses to grow past
/// [maxBytes] instead of letting a large result exhaust RAM.
class SqlMemorySink implements SqlExportSink {
  final int maxBytes;
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  SqlMemorySink({this.maxBytes = 8 * 1024 * 1024});

  int get length => _buffer.length;

  @override
  Future<void> write(List<int> bytes) async {
    if (_buffer.length + bytes.length > maxBytes) {
      throw SqlExportTooLarge(maxBytes);
    }
    _buffer.add(bytes);
  }

  @override
  Future<void> close() async {}

  @override
  Future<void> abort() async => _buffer.clear();

  String asText() => utf8.decode(_buffer.takeBytes());
}

/// Raised when a clipboard export exceeds [SqlMemorySink.maxBytes].
class SqlExportTooLarge implements Exception {
  final int limit;
  const SqlExportTooLarge(this.limit);

  String get humanLimit => sqlHumanBytes(limit);

  @override
  String toString() => 'The export is larger than $humanLimit.';
}

/// Pumps [exporter] into [sink] with bounded buffering and UI-friendly pacing.
///
/// * Progress is reported at most every [progressInterval], so a fast export
///   does not spend its time rebuilding the dialog.
/// * The loop yields to the event loop every [yieldEvery] rows, keeping the UI
///   responsive while the export is encoded.
/// * [exporter.cancel] stops at the next row boundary; [sink.abort] then
///   discards the partial output.
Future<SqlExportSummary> runSqlExport(
  RowExporter exporter,
  SqlExportSink sink, {
  void Function(SqlExportProgress progress)? onProgress,
  int? totalRows,
  Duration progressInterval = const Duration(milliseconds: 120),
  int yieldEvery = 64,
}) async {
  final watch = Stopwatch()..start();
  var sinceReport = Duration.zero;
  var sinceYield = 0;

  void report() {
    onProgress?.call(SqlExportProgress(
      exporter.rowsWritten,
      exporter.bytesWritten,
      total: totalRows,
    ));
  }

  report();
  try {
    await for (final bytes in exporter.bytes()) {
      if (exporter.isCancelled) throw const SqlExportCancelled();
      await sink.write(bytes);

      sinceYield++;
      if (sinceYield >= yieldEvery) {
        sinceYield = 0;
        await Future<void>.delayed(Duration.zero);
      }
      if (watch.elapsed - sinceReport >= progressInterval) {
        sinceReport = watch.elapsed;
        report();
      }
    }
    await sink.close();
    report();
  } catch (_) {
    await sink.abort();
    rethrow;
  }

  return SqlExportSummary(
    rows: exporter.rowsWritten,
    bytes: exporter.bytesWritten,
    elapsed: watch.elapsed,
  );
}
