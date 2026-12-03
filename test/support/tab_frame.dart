// Shared harness for rendering a single tab view in isolation.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/theme/compass_density.dart';
import 'package:rusa_sql/theme/compass_theme.dart';
import 'package:rusa_sql/theme/compass_theme_presets.dart';

/// Pumps [child] inside the minimum providers a view needs (Directionality,
/// MediaQuery, density and theme), sized like a desktop window.
Future<void> pumpTab(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1000.0, 800.0),
}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Overlay(
        initialEntries: [
          OverlayEntry(
            builder: (context) => CompassDensity.forWidth(
              width: size.width,
              touchDevice: false,
              child: MediaQuery(
                data: MediaQueryData(size: size),
                child: CompassTheme(
                  variant: CompassThemeVariant.defaultVariant,
                  child: SizedBox.expand(
                    child: SingleChildScrollView(child: child),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  await tester.pump();
}
