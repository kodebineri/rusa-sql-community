// Unit tests for SQL syntax colouring shared by the WHERE filter, Query tab
// and DDL tab.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/theme/compass_theme.dart';
import 'package:rusa_sql/theme/compass_theme_presets.dart';
import 'package:rusa_sql/utils/sql_syntax_text_controller.dart';

void main() {
  test('buildSqlSyntaxSpan keeps the original text and colours SQL tokens', () {
    const source = "SELECT title FROM books WHERE id = 'b1' AND copies > 0";
    const theme = CompassTheme.palette(CompassThemeVariant.defaultVariant);
    final span = buildSqlSyntaxSpan(source, theme: theme);

    final children = span.children!.cast<TextSpan>();
    expect(children.map((child) => child.text ?? '').join(), source);

    TextSpan token(String text) => children.firstWhere(
          (child) => child.text == text,
        );

    expect(token('SELECT').style?.color, theme.bsonObjectId);
    expect(token("'b1'").style?.color, theme.bsonDate);
    expect(token('0').style?.color, theme.bsonNumber);
  });

  test('view DDL colours its keywords, identifiers and comments', () {
    const source = 'CREATE OR REPLACE VIEW "public"."v" AS\n'
        '  SELECT id FROM t; -- loaded';
    const theme = CompassTheme.palette(CompassThemeVariant.defaultVariant);
    final span = buildSqlSyntaxSpan(source, theme: theme);

    final children = span.children!.cast<TextSpan>();
    expect(children.map((child) => child.text ?? '').join(), source);

    TextSpan token(String text) => children.firstWhere(
          (child) => child.text == text,
        );

    expect(token('CREATE').style?.color, theme.bsonObjectId);
    expect(token('REPLACE').style?.color, theme.bsonObjectId);
    expect(token('VIEW').style?.color, theme.bsonObjectId);
    expect(token('"public"').style?.color, theme.accent);
    expect(token('-- loaded').style?.color, theme.textMuted);
  });
}
