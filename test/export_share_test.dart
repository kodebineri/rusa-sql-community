// Tests for the share-sheet export path used on Android and iOS, where
// `file_selector` has no save dialog.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/services/export_share.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugForceShareSheet = false;
    debugUseAndroidShareChannel = false;
    debugShareFileOverride = null;
  });

  test('desktop hosts pick a save location instead of sharing', () {
    // The test host is a desktop platform, so the save dialog is available.
    expect(exportUsesShareSheet, isFalse);
    debugForceShareSheet = true;
    expect(exportUsesShareSheet, isTrue);
  });

  test('a shared export lands in its own cache directory', () async {
    final first = await createShareExportFile('books.csv');
    addTearDown(() {
      if (first.parent.existsSync()) first.parent.deleteSync(recursive: true);
    });
    expect(first.path, endsWith('books.csv'));
    expect(first.path, contains('rusa_export'));
    expect(first.existsSync(), isFalse);

    // Two downloads never overwrite each other while a share target may still
    // be reading the first one.
    final second = await createShareExportFile('books.csv');
    addTearDown(() {
      if (second.parent.existsSync()) {
        second.parent.deleteSync(recursive: true);
      }
    });
    expect(second.parent.path, isNot(first.parent.path));
  });

  test('old export directories are swept, the new one is kept', () async {
    final older = await createShareExportFile('older.csv');
    addTearDown(() {
      if (older.parent.existsSync()) older.parent.deleteSync(recursive: true);
    });
    final stale = Directory('${older.parent.parent.path}/stale');
    await stale.create(recursive: true);
    addTearDown(() {
      if (stale.existsSync()) stale.deleteSync(recursive: true);
    });

    // Sweep everything older than "now": the directory being created is the
    // only survivor, because the sweep skips the one it is writing into.
    debugExportSweepAge = Duration.zero;
    addTearDown(() => debugExportSweepAge = const Duration(days: 1));
    final fresh = await createShareExportFile('fresh.csv');
    addTearDown(() {
      if (fresh.parent.existsSync()) fresh.parent.deleteSync(recursive: true);
    });

    expect(stale.existsSync(), isFalse);
    expect(older.parent.existsSync(), isFalse);
    expect(fresh.parent.existsSync(), isTrue);
  });

  test('sharing hands the written file to the share sheet', () async {
    final file = await createShareExportFile('books.csv');
    addTearDown(() {
      if (file.parent.existsSync()) file.parent.deleteSync(recursive: true);
    });
    await file.writeAsString('id\n1\n');

    File? shared;
    String? sharedSubject;
    debugShareFileOverride = (File file, {String? subject}) async {
      shared = file;
      sharedSubject = subject;
    };

    await shareExportFile(file, subject: 'books');

    expect(shared, isNotNull);
    // The sheet receives the path, so the bytes have to be on disk already.
    expect(shared!.path, file.path);
    expect(shared!.readAsStringSync(), 'id\n1\n');
    expect(sharedSubject, 'books');
  });

  test('Android shares the cache file in place through the app channel',
      () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    MethodCall? received;
    messenger.setMockMethodCallHandler(androidExportChannel, (call) async {
      received = call;
      return true;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(androidExportChannel, null),
    );
    debugUseAndroidShareChannel = true;

    final file = await createShareExportFile('books.csv');
    addTearDown(() => file.parent.delete(recursive: true));
    await file.writeAsString('id\n1\n');

    await shareExportFile(
      file,
      subject: 'books.csv',
      mimeType: 'text/csv',
    );

    // No copy: the channel gets the very path the export was streamed into,
    // and the Kotlin side turns it into a FileProvider content URI.
    expect(received?.method, 'shareExportFile');
    final args = received!.arguments as Map<Object?, Object?>;
    expect(args['path'], file.path);
    expect(args['mimeType'], 'text/csv');
    expect(args['title'], 'books.csv');
  });
}
