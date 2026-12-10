/// Saving an export on platforms that have no "save as" dialog.
///
/// `file_selector` implements `getSaveLocation` on desktop only. On Android and
/// iOS the platform interface falls through to `getSavePath`, which throws
/// `UnimplementedError: getSavePath() has not been implemented` — that is the
/// error the export dialog used to show when you tapped Download on a phone.
///
/// Those platforms stream the export into a cache file and hand it to the
/// system share sheet instead, which is where a phone or tablet picks the final
/// destination (Files, Drive, a chat app, …).
///
/// Android shares the file **in place**: `android/app/src/main/res/xml/
/// export_file_paths.xml` exposes `<cache>/rusa_export/` through the app's own
/// `FileProvider`, and `rusa/export_share` starts the chooser with that content
/// URI. `share_plus` cannot be used for that file: it copies anything outside
/// its own `cache/share_plus/` folder (a second write of the whole export) and
/// throws `IOException` for files that are already inside it. iOS has no copy
/// in `share_plus`, so it keeps using it.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Channel handled by `MainActivity.kt` (see the Android project).
const MethodChannel androidExportChannel = MethodChannel('rusa/export_share');

/// Test seam: forces the share-sheet path on a desktop test host.
@visibleForTesting
bool debugForceShareSheet = false;

/// Test seam: routes to the Android channel on a desktop test host.
@visibleForTesting
bool debugUseAndroidShareChannel = false;

/// Test seam: replaces the share sheet itself, which needs a platform channel.
@visibleForTesting
Future<void> Function(File file, {String? subject})? debugShareFileOverride;

/// Test seam: age after which an earlier export directory may be swept.
@visibleForTesting
Duration debugExportSweepAge = const Duration(days: 1);

/// Whether an export has to go through the share sheet.
///
/// `file_selector` only ships a save dialog for Windows, Linux and macOS.
bool get exportUsesShareSheet =>
    debugForceShareSheet || (!kIsWeb && (Platform.isAndroid || Platform.isIOS));

/// Whether the export file is shared straight from its cache directory.
bool get _sharesInPlace =>
    debugUseAndroidShareChannel || (!kIsWeb && Platform.isAndroid);

/// Creates the file the export will be streamed into.
///
/// Every export gets its own directory under `<cache>/rusa_export/`, which is
/// the root the Android `FileProvider` publishes, so two downloads never
/// overwrite each other while a share target still reads the previous one.
Future<File> createShareExportFile(String suggestedName) async {
  final root = Directory('${Directory.systemTemp.path}/rusa_export');
  final target = Directory(
    '${root.path}/${DateTime.now().microsecondsSinceEpoch}',
  );
  await target.create(recursive: true);
  _sweepOldExports(keep: target);
  return File('${target.path}/$suggestedName');
}

/// Opens the system share sheet for [file].
///
/// [anchor] is the rectangle the sheet points at; iPad presents the share sheet
/// as a popover and throws without one.
Future<void> shareExportFile(
  File file, {
  String? subject,
  String? mimeType,
  Rect? anchor,
}) async {
  final override = debugShareFileOverride;
  if (override != null) {
    await override(file, subject: subject);
    return;
  }
  if (_sharesInPlace) {
    await androidExportChannel.invokeMethod<void>('shareExportFile', {
      'path': file.path,
      'mimeType': mimeType ?? 'application/octet-stream',
      'title': subject,
    });
    return;
  }
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path)],
      subject: subject,
      sharePositionOrigin: anchor,
    ),
  );
}

/// Removes leftovers from earlier exports.
///
/// Only directories older than a day go, because a share target may still be
/// reading the file the user just sent. This is best effort: anything in use
/// stays behind and the OS clears the cache eventually.
void _sweepOldExports({required Directory keep}) {
  final root = keep.parent;
  try {
    if (!root.existsSync()) return;
    final now = DateTime.now();
    for (final entry in root.listSync()) {
      if (entry is! Directory) continue;
      // `listSync` reports native separators while the path above may use `/`.
      if (_samePath(entry.path, keep.path)) continue;
      try {
        final age = now.difference(entry.statSync().modified);
        if (age < debugExportSweepAge) continue;
        entry.deleteSync(recursive: true);
      } catch (_) {
        // In use, or already gone: the cache is not the user's data.
      }
    }
  } catch (_) {
    // Listing the cache directory is best effort too.
  }
}

bool _samePath(String a, String b) =>
    a.replaceAll(r'\', '/') == b.replaceAll(r'\', '/');
