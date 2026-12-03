// Tests for the database dialect marks.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/icons/compass_svg_icons.dart';
import 'package:rusa_sql/icons/sql_dialect_icon.dart';
import 'package:rusa_sql/models/sql_models.dart';

void main() {
  test('every dialect maps to a distinct, non-empty SVG mark', () {
    final svgs = <String, String>{
      for (final dialect in SqlDialect.values) dialect.name: dialect.iconSvg,
    };

    expect(svgs.values.every((svg) => svg.trim().isNotEmpty), isTrue);
    // Three engines, three different marks.
    expect(svgs.values.toSet(), hasLength(SqlDialect.values.length));
  });

  test('the marks are well-formed standalone SVG documents', () {
    for (final dialect in SqlDialect.values) {
      final svg = dialect.iconSvg;
      expect(svg, contains('<svg'));
      expect(svg, contains('</svg>'));
      expect(svg, contains('viewBox='));
      // The app tints icons with a ColorFilter, so both the filled marks and
      // the stroke-based helix must derive from `currentColor`.
      expect(svg, contains('currentColor'), reason: dialect.name);
    }
  });

  test('each mark carries its own accessible label', () {
    expect(SqlDialect.postgres.iconSemanticLabel, 'PostgreSQL database');
    expect(SqlDialect.mysql.iconSemanticLabel, 'MySQL / MariaDB database');
    expect(SqlDialect.sqlServer.iconSemanticLabel, 'SQL Server database');
  });

  testWidgets('every dialect mark renders without throwing', (tester) async {
    for (final dialect in SqlDialect.values) {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CompassSvg(svgString: dialect.iconSvg, size: 24.0),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: dialect.name);
    }
  });
}
