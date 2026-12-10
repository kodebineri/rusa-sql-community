// Generates the Android launcher-icon layers from `assets/icon/icon.png`.
//
// Why this exists
// ───────────────
// Android 8+ does not draw the launcher icon as-is: the launcher masks it into
// whatever shape the device uses and expects two layers (background + 108 dp
// foreground) instead of one square bitmap. Shipping only the square PNG makes
// Android treat it as a *legacy* icon: the launcher shrinks it and drops it on
// a white plate, which is why the mark ended up small in a big white circle.
//
// The source art is a square poster: the deer mark plus an "SQL" pill in the
// bottom-right corner. A pill in the corner cannot survive a circular mask, and
// padding the poster down to the safe zone is what made the logo look zoomed
// out, so the launcher layers are cut from the deer alone and scaled to fill
// the visible area:
//
//  * `assets/icon/android_foreground.png` — deer centred on the icon's own
//    navy, sized so the mark spans the adaptive icon's visible circle. The
//    layer is opaque, so the mask crops a solid navy canvas: no white plate,
//    no seam.
//  * `assets/icon/android_legacy.png` — square icon for API < 26 (and for any
//    launcher that ignores adaptive icons), same deer, comfortably inset.
//  * `assets/icon/android_monochrome.png` — Android 13 themed-icon silhouette
//    (white deer on transparency; the system supplies the tint).
//
// `flutter_launcher_icons` then turns these three files into the mipmap /
// drawable resources (see the `flutter_launcher_icons:` block in pubspec.yaml).
//
// How the deer is found
// ─────────────────────
// The deer is symmetric about the vertical centre; the SQL pill is not. So the
// crop is measured on the left half and mirrored, which keeps the pill out of
// the launcher icon no matter where it is redrawn. Nothing here is a magic
// crop constant: only the flat background colour, the safe-zone geometry and
// the legacy inset are fixed.
//
// Run: dart run tool/generate_android_icons.dart
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

const String sourcePath = 'assets/icon/icon.png';
const String foregroundPath = 'assets/icon/android_foreground.png';
const String legacyPath = 'assets/icon/android_legacy.png';
const String monochromePath = 'assets/icon/android_monochrome.png';

/// Square output size for every layer (Android scales it down per density).
const int canvas = 1024;

/// Adaptive-icon geometry, in dp: a 108 dp layer of which the launcher shows
/// the inner 72 dp and guarantees a 66 dp circle. The deer is fitted to a
/// 34 dp radius, just inside the visible edge, so no mask shape slices it.
const double adaptiveCanvasDp = 108.0;
const double safeRadiusDp = 34.0;

/// Share of the square legacy icon the deer's bounding box fills. The adaptive
/// layer has no say over this one, and the same rule of "fill the icon" keeps
/// the two consistent: only a small margin so the mark does not touch the edge.
const double legacyWidthFraction = 0.88;

/// Channel distance from the flat background that still counts as artwork
/// (low enough to keep the soft shadow, high enough to ignore image noise).
const int inkThreshold = 10;

void main() {
  final source = img.decodePng(File(sourcePath).readAsBytesSync());
  if (source == null) {
    stderr.writeln('Could not decode $sourcePath');
    exit(1);
  }
  if (source.width != source.height) {
    stderr.writeln('$sourcePath must be square, got '
        '${source.width}x${source.height}');
    exit(1);
  }

  final bg = source.getPixel(0, 0);
  final bgR = bg.r.toInt(), bgG = bg.g.toInt(), bgB = bg.b.toInt();
  stdout.writeln('background #${_hex(bgR, bgG, bgB)}');

  bool isInk(img.Pixel p) =>
      (p.r.toInt() - bgR).abs() > inkThreshold ||
      (p.g.toInt() - bgG).abs() > inkThreshold ||
      (p.b.toInt() - bgB).abs() > inkThreshold;

  // The left half holds the deer and nothing else (the pill sits bottom-right).
  var minX = source.width, minY = source.height, maxX = -1, maxY = -1;
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width ~/ 2; x++) {
      if (!isInk(source.getPixel(x, y))) continue;
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
    }
  }
  if (maxX < 0) {
    stderr.writeln('No artwork found in the left half of $sourcePath');
    exit(1);
  }

  // Mirror the deer about the vertical centre. The right half then describes
  // the deer exactly, and the pill (which extends past the deer's bottom) is
  // excluded by construction.
  final deerLeft = minX;
  final deerRight = source.width - 1 - minX;
  final deerTop = minY;
  final deerBottom = maxY;
  final deerWidth = deerRight - deerLeft + 1;
  final deerHeight = deerBottom - deerTop + 1;
  final centreX = (deerLeft + deerRight) / 2.0;
  final centreY = (deerTop + deerBottom) / 2.0;
  stdout.writeln('deer bbox x $deerLeft..$deerRight y $deerTop..$deerBottom '
      '(${deerWidth}x$deerHeight), centre '
      '(${centreX.toStringAsFixed(1)}, ${centreY.toStringAsFixed(1)})');

  // Nothing may be measured across the centre line by accident.
  assert(deerRight > source.width ~/ 2);

  // Careful check: the pill is the light art below the deer's bottom on the
  // right. If it is missing the mirroring trick no longer applies.
  var pillPixels = 0;
  for (var y = deerBottom + 2; y < source.height; y++) {
    for (var x = source.width ~/ 2; x < source.width; x++) {
      if (isInk(source.getPixel(x, y))) pillPixels++;
    }
  }
  stdout.writeln('artwork below the deer on the right (the SQL pill): '
      '$pillPixels px');

  // Outer radius of the artwork around its own centre: the tightest circle
  // that still contains every ink pixel. Scaling that circle to the safe
  // radius is what makes the mark as large as possible without clipping.
  var inkRadius = 1.0;
  // Brightest ink measured against the background, used as the alpha reference
  // for the monochrome silhouette.
  var artDelta = 1;
  for (var y = deerTop; y <= deerBottom; y++) {
    for (var x = deerLeft; x <= deerRight; x++) {
      final p = source.getPixel(x, y);
      if (!isInk(p)) continue;
      final dx = x - centreX;
      final dy = y - centreY;
      inkRadius = math.max(inkRadius, math.sqrt(dx * dx + dy * dy));
      artDelta = math.max(
        artDelta,
        math.max(
          p.r.toInt() - bgR,
          math.max(p.g.toInt() - bgG, p.b.toInt() - bgB),
        ),
      );
    }
  }
  stdout.writeln('artwork radius ${inkRadius.toStringAsFixed(1)} px, '
      'brightest ink +$artDelta');

  // ── Foreground: the source over its own navy, with the pill erased ─────────
  bool keepPixel(int x, int y, img.Pixel p) {
    // The left half only holds the deer.
    if (x < source.width ~/ 2) return true;
    // On the right, the mirrored deer's rows are safe.
    if (y <= deerBottom) return true;
    // Below the deer the right half holds the SQL pill (much lighter than the
    // background) and the deer's own drop shadow (darker). Keep the shadow.
    return p.r.toInt() <= bgR && p.g.toInt() <= bgG && p.b.toInt() <= bgB;
  }

  final deerOnly = img.Image(width: canvas, height: canvas, numChannels: 3);
  img.fill(deerOnly, color: img.ColorRgb8(bgR, bgG, bgB));
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final p = source.getPixel(x, y);
      if (!keepPixel(x, y, p)) continue;
      deerOnly.setPixelRgb(x, y, p.r, p.g, p.b);
    }
  }

  final adaptiveScale =
      (safeRadiusDp * canvas) / (adaptiveCanvasDp * inkRadius);
  // The tight circle around the mark, plus a couple of pixels of bleed.
  final contentSize = inkRadius * 2 + 4;
  final foreground = img.Image(width: canvas, height: canvas, numChannels: 3);
  img.fill(foreground, color: img.ColorRgb8(bgR, bgG, bgB));
  _pasteScaled(
    foreground,
    deerOnly,
    adaptiveScale,
    centreX,
    centreY,
    contentSize,
  );
  _write(foregroundPath, foreground);
  stdout.writeln('foreground: mark ${(deerWidth * adaptiveScale).round()} px '
      'wide (${(deerWidth * adaptiveScale / canvas * adaptiveCanvasDp).toStringAsFixed(1)} dp of ${adaptiveCanvasDp.round()} dp)');

  // ── Legacy square icon ────────────────────────────────────────────────────
  final legacyScale = (legacyWidthFraction * canvas) / deerWidth;
  final legacy = img.Image(width: canvas, height: canvas, numChannels: 3);
  img.fill(legacy, color: img.ColorRgb8(bgR, bgG, bgB));
  _pasteScaled(legacy, deerOnly, legacyScale, centreX, centreY, contentSize);
  _write(legacyPath, legacy);
  stdout.writeln('legacy: mark ${(deerWidth * legacyScale).round()} px wide '
      '(${(deerWidth * legacyScale / canvas * 100).round()}% of the canvas)');

  // ── Monochrome (Android 13 themed icons) ──────────────────────────────────
  // White everywhere, including fully transparent pixels, so resampling can
  // never bleed a dark fringe into the silhouette.
  final monochrome = img.Image(width: canvas, height: canvas, numChannels: 4);
  img.fill(monochrome, color: img.ColorRgba8(255, 255, 255, 0));
  for (var y = 0; y < source.height; y++) {
    for (var x = 0; x < source.width; x++) {
      final p = source.getPixel(x, y);
      if (!keepPixel(x, y, p)) continue;
      final alpha = _lightAlpha(p, bgR, bgG, bgB, artDelta);
      if (alpha <= 0) continue;
      monochrome.setPixelRgba(x, y, 255, 255, 255, alpha);
    }
  }
  final monochromeOut =
      img.Image(width: canvas, height: canvas, numChannels: 4);
  img.fill(monochromeOut, color: img.ColorRgba8(255, 255, 255, 0));
  _pasteScaled(
    monochromeOut,
    monochrome,
    adaptiveScale,
    centreX,
    centreY,
    contentSize,
  );
  _write(monochromePath, monochromeOut);
  stdout.writeln('monochrome: silhouette at the foreground size');
}

/// Cuts a square of [contentSize] source pixels around [centreX]/[centreY],
/// scales it by [scale] and draws it centred on [target].
///
/// The crop keeps the paste inside the canvas: `compositeImage` stretches the
/// source when the destination rectangle is clipped, which silently shrank the
/// mark when the scaled square was larger than the canvas.
void _pasteScaled(
  img.Image target,
  img.Image source,
  double scale,
  double centreX,
  double centreY,
  double contentSize,
) {
  final half = contentSize / 2;
  final crop = img.copyCrop(
    source,
    x: (centreX - half).round(),
    y: (centreY - half).round(),
    width: contentSize.round(),
    height: contentSize.round(),
  );
  final size = (contentSize * scale).round();
  final resized = img.copyResize(
    crop,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
  img.compositeImage(
    target,
    resized,
    dstX: ((canvas - size) / 2).round(),
    dstY: ((canvas - size) / 2).round(),
  );
}

/// Alpha of the light artwork against the flat background, with [artDelta] the
/// brightest ink measured against that background. Shading inside the mark is
/// folded into the alpha, so the silhouette keeps its shape.
int _lightAlpha(img.Pixel p, int bgR, int bgG, int bgB, int artDelta) {
  final dr = p.r.toInt() - bgR;
  final dg = p.g.toInt() - bgG;
  final db = p.b.toInt() - bgB;
  // Only lighter-than-background pixels are the mark; darker ones are shadow.
  final delta = math.max(dr, math.max(dg, db));
  if (delta <= 0) return 0;
  return (delta * 255 / artDelta).clamp(0, 255).round();
}

void _write(String path, img.Image image) {
  File(path).writeAsBytesSync(img.encodePng(image));
  stdout.writeln('wrote $path');
}

String _hex(int r, int g, int b) => '${r.toRadixString(16).padLeft(2, '0')}'
    '${g.toRadixString(16).padLeft(2, '0')}'
    '${b.toRadixString(16).padLeft(2, '0')}';
