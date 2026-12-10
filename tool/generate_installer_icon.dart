// Converts `assets/icon/icon.png` into the multi-resolution `.ico` files used by
// the Windows launcher and the NSIS installer.
//
// This exists because a single 256x256 frame is not enough: Explorer, the Start
// menu and the NSIS installer pages request 16/20/24/32/40/48/64/128/256 px, and
// letting Windows downscale one large bitmap turned the deer silhouette and the
// "SQL" badge into mush (which is what made the installer icon look ugly).
//
// It is pure Dart (`package:image`) rather than a Python script so CI can run it
// on a stock Windows runner with no extra toolchain — see
// `.github/workflows/build-windows.yml` → "Generate Installer Icons".
//
// Usage:
//   dart run tool/generate_installer_icon.dart
//
// Run it after replacing assets/icon/icon.png.

import 'dart:io';

import 'package:image/image.dart' as img;

/// ICO supports up to 256x256. These are the sizes Explorer, the Start menu and
/// the installer pages actually request, so each is stored at native resolution
/// instead of letting Windows downscale one large bitmap.
const List<int> _sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256];

const String _sourcePath = 'assets/icon/icon.png';

/// Launcher icon (also embedded in `rusasql.exe`).
const String _launcherPath = 'windows/runner/resources/app_icon.ico';

/// NSIS installer/uninstaller chrome. Separate files so a designer can tweak the
/// installer art without touching the launcher icon.
const String _installerPath = 'windows/runner/resources/installer.ico';
const String _uninstallerPath = 'windows/runner/resources/uninstaller.ico';

/// Bounds of the deer mark inside the 1024x1024 master, measured from the art:
///   deer  : x 94..929, y 271..752   (836x482)
///   badge : x 658..1023, y 804..953  ("SQL" pill)
///
/// Below 48 px the badge is dropped: at that size it is unreadable and its
/// pixels are better spent on the mark itself.
const int _deerLeft = 94;
const int _deerTop = 271;
const int _deerRight = 930; // exclusive
const int _deerBottom = 753; // exclusive

/// Sizes at which the "SQL" badge is still legible enough to keep.
const int _badgeMinSize = 48;

/// Optional dedicated installer art (an "INSTALL" box + disc illustration on a
/// transparent background). When present it becomes the NSIS installer icon
/// instead of the launcher mark, which is the convention the reference app uses.
///
/// It is portrait (698x883), so it must be centred on a square canvas before it
/// can be an icon; the transparent margin keeps it from looking cramped.
const String _setupSourcePath = 'assets/icon/setup.png';

/// Transparent padding around the setup illustration, as a fraction of its
/// longest side, so the art does not touch the tile edges at small sizes.
const double _setupPadding = 0.06;

void main() {
  final source = File(_sourcePath);
  if (!source.existsSync()) {
    stderr.writeln('Missing $_sourcePath');
    exit(1);
  }

  final master = img.decodePng(source.readAsBytesSync());
  if (master == null) {
    stderr.writeln('Could not decode $_sourcePath');
    exit(1);
  }
  if (master.width != 1024 || master.height != 1024) {
    stderr.writeln(
      '$_sourcePath must be 1024x1024, got ${master.width}x${master.height}',
    );
    exit(1);
  }

  final frames = [
    for (final size in _sizes) _render(master, size),
  ];

  // Launcher icon: also embedded in rusasql.exe by windres, so it stays the
  // deer mark.
  _write(_launcherPath, frames);

  // Installer chrome. The dedicated setup illustration reads well at 48 px and
  // above but collapses into noise at 16-32 px (the "INSTALL" lettering and the
  // disc turn to mush), so small sizes keep the deer, which stays legible.
  final setupFrames = _renderSetupFrames();
  final installerFrames = setupFrames == null
      ? frames
      : [
          for (var i = 0; i < _sizes.length; i++)
            _sizes[i] >= _badgeMinSize ? setupFrames[i] : frames[i],
        ];
  _write(_installerPath, installerFrames);
  _write(_uninstallerPath, installerFrames);
}

void _write(String path, List<img.Image> frames) {
  File(path).writeAsBytesSync(img.IcoEncoder().encodeImages(frames));
  stdout.writeln('wrote $path (${frames.length} sizes)');
}

/// Frames from [setupSourcePath], centred on a square canvas; null when the file
/// is absent so the caller can fall back to the launcher mark.
List<img.Image>? _renderSetupFrames() {
  final file = File(_setupSourcePath);
  if (!file.existsSync()) {
    stdout.writeln('note: $_setupSourcePath not found, installer reuses the launcher icon');
    return null;
  }

  final art = img.decodePng(file.readAsBytesSync());
  if (art == null) {
    stderr.writeln('Could not decode $_setupSourcePath');
    return null;
  }

  // Square canvas sized to the longest side plus padding, transparent so the
  // illustration keeps its own anti-aliased edges.
  final longest = art.width > art.height ? art.width : art.height;
  final pad = (longest * _setupPadding).round();
  final side = longest + pad * 2;

  return [
    for (final size in _sizes)
      img.copyResize(
        _centreOnSquare(art, side, pad),
        width: size,
        height: size,
        interpolation: img.Interpolation.average,
      ),
  ];
}

img.Image _centreOnSquare(img.Image art, int side, int pad) {
  final square = img.Image(width: side, height: side, numChannels: 4);
  img.fill(square, color: img.ColorRgba8(0, 0, 0, 0));
  img.compositeImage(
    square,
    art,
    dstX: (side - art.width) ~/ 2,
    dstY: (side - art.height) ~/ 2,
  );
  return square;
}

/// One square frame at [size], with a size-appropriate amount of detail.
img.Image _render(img.Image master, int size) {
  if (size >= _badgeMinSize) {
    // Keep the whole tile: the badge is still legible at these sizes.
    return img.copyResize(
      master,
      width: size,
      height: size,
      interpolation: img.Interpolation.average,
    );
  }

  // Small frames: crop tight to the deer, then letterbox it onto a square of the
  // tile's background colour. A tight crop is what gives the mark enough pixels
  // to survive at 16 px.
  final deer = img.copyCrop(
    master,
    x: _deerLeft,
    y: _deerTop,
    width: _deerRight - _deerLeft,
    height: _deerBottom - _deerTop,
  );

  final side = deer.width > deer.height ? deer.width : deer.height;
  final background = master.getPixel(0, 0);
  final square = img.Image(width: side, height: side);
  img.fill(square, color: background);
  img.compositeImage(
    square,
    deer,
    dstX: (side - deer.width) ~/ 2,
    dstY: (side - deer.height) ~/ 2,
  );

  return img.copyResize(
    square,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
}
