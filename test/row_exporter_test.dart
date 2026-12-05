// Tests for the streamed row exporter.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/services/row_exporter.dart';
import 'package:rusa_sql/utils/sql_export.dart';

List<SqlRow> _rows() => <SqlRow>[
      SqlRow('b1', <String, dynamic>{
        'id': 'b1',
        'title': "O'Brien",
        'year': 2020,
        'rating': 4.5,
        'active': true,
        'note': null,
        'meta': <String, dynamic>{'tag': 'x'},
      }),
      SqlRow('b2', <String, dynamic>{
        'id': 'b2',
        'title': 'Second',
        'year': 2021,
        'rating': 3,
        'active': false,
        'note': 'done',
        'meta': const <dynamic>[],
      }),
    ];

Future<String> _drain(RowExporter exporter) async {
  final buffer = StringBuffer();
  await for (final chunk in exporter.chunks()) {
    buffer.write(chunk);
  }
  return buffer.toString();
}

void main() {
  group('format parity with the in-memory serializer', () {
    test('JSON matches JsonEncoder.withIndent byte for byte', () async {
      final rows = _rows();
      final exporter = RowExporter(
        rows: rows,
        format: SqlExportFormat.json,
        tableName: 'books',
      );
      final streamed = await _drain(exporter);

      // Exactly what import_export_modal.dart used to build.
      final expected = const JsonEncoder.withIndent('  ')
          .convert(rows.map((row) => row.data).toList());

      expect(streamed, expected);
    });

    test('SQL matches buildSqlInsertStatements byte for byte', () async {
      final rows = _rows();
      final exporter = RowExporter(
        rows: rows,
        format: SqlExportFormat.sql,
        tableName: 'books',
      );
      final streamed = await _drain(exporter);

      final expected = buildSqlInsertStatements(
        'books',
        exporter.columnNames(),
        rows.map((row) => row.data),
      );

      expect(streamed, expected);
    });

    test('SQL Server dialect matches the in-memory serializer', () async {
      final rows = _rows();
      final exporter = RowExporter(
        rows: rows,
        format: SqlExportFormat.sql,
        tableName: 'books',
        dialect: SqlDialect.sqlServer,
      );
      final streamed = await _drain(exporter);

      final expected = buildSqlInsertStatements(
        'books',
        exporter.columnNames(),
        rows.map((row) => row.data),
        dialect: SqlDialect.sqlServer,
      );

      expect(streamed, expected);
      expect(streamed, contains("N'O''Brien'"));
      expect(streamed, contains('[books]'));
    });
  });

  group('CSV', () {
    test('writes a header then one quoted line per row', () async {
      final exporter = RowExporter(
        rows: _rows(),
        format: SqlExportFormat.csv,
        tableName: 'books',
      );
      final csv = await _drain(exporter);

      final lines = csv.split('\n');
      expect(lines.first, '"id","title","year","rating","active","note","meta"');
      expect(lines.length, 3); // header + 2 rows
      // Nested data is JSON-encoded, quotes doubled.
      expect(lines[1], contains('"{""tag"":""x""}"'));
      expect(lines[1], contains('"O\'Brien"'));
    });

    test('an empty export writes nothing at all, not a bare header', () async {
      final exporter = RowExporter(
        rows: const <SqlRow>[],
        format: SqlExportFormat.csv,
        tableName: 'books',
      );
      expect(await _drain(exporter), '');
    });
  });

  group('empty input', () {
    test('JSON is an empty array', () async {
      final exporter = RowExporter(
        rows: const <SqlRow>[],
        format: SqlExportFormat.json,
        tableName: 'books',
      );
      expect(await _drain(exporter), '[]');
    });

    test('SQL is empty', () async {
      final exporter = RowExporter(
        rows: const <SqlRow>[],
        format: SqlExportFormat.sql,
        tableName: 'books',
      );
      expect(await _drain(exporter), '');
    });
  });

  group('sinks and progress', () {
    test('FileSink writes the full export to disk', () async {
      final dir = await Directory.systemTemp.createTemp('rusa_export_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/out.json');

      final exporter = RowExporter(
        rows: _rows(),
        format: SqlExportFormat.json,
        tableName: 'books',
      );
      final summary =
          await runSqlExport(exporter, SqlFileSink(file), totalRows: 2);

      expect(summary.rows, 2);
      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), await _drain(RowExporter(
        rows: _rows(),
        format: SqlExportFormat.json,
        tableName: 'books',
      )));
      expect(summary.bytes, greaterThan(0));
    });

    test('progress reports a fraction that reaches 1.0', () async {
      final seen = <double?>[];
      final exporter = RowExporter(
        rows: _rows(),
        format: SqlExportFormat.json,
        tableName: 'books',
      );
      await runSqlExport(
        exporter,
        SqlMemorySink(),
        totalRows: 2,
        progressInterval: Duration.zero,
        onProgress: (p) => seen.add(p.fraction),
      );
      expect(seen.last, 1.0);
    });

    test('a cancelled export aborts and deletes the partial file', () async {
      final dir = await Directory.systemTemp.createTemp('rusa_export_cancel');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/out.csv');

      final exporter = RowExporter(
        rows: _rows(),
        format: SqlExportFormat.csv,
        tableName: 'books',
      )..cancel();

      await expectLater(
        runSqlExport(exporter, SqlFileSink(file), totalRows: 2),
        throwsA(isA<SqlExportCancelled>()),
      );
      expect(await file.exists(), isFalse);
    });

    test('MemorySink refuses to grow past its cap', () async {
      final sink = SqlMemorySink(maxBytes: 16);
      await expectLater(
        sink.write(Uint8List(32)),
        throwsA(isA<SqlExportTooLarge>()),
      );
    });
  });

  group('helpers', () {
    test('humanBytes renders readable sizes', () {
      expect(sqlHumanBytes(512), '512 B');
      expect(sqlHumanBytes(2048), '2.0 KB');
      expect(sqlHumanBytes(3 * 1024 * 1024), '3.0 MB');
    });

    test('columnNames keeps first-seen order across ragged rows', () {
      final exporter = RowExporter(
        rows: <SqlRow>[
          SqlRow('1', <String, dynamic>{'a': 1, 'b': 2}),
          SqlRow('2', <String, dynamic>{'b': 3, 'c': 4}),
        ],
        format: SqlExportFormat.csv,
        tableName: 't',
      );
      expect(exporter.columnNames(), <String>['a', 'b', 'c']);
    });
  });
}
