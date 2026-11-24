import 'package:flutter/widgets.dart';

import 'package:rusa_sql/theme/compass_theme.dart';

/// Syntax-colours a SQL fragment for both editable prompts and read-only text.
///
/// The controller keeps the colour rules in one place so the WHERE filter, the
/// Query tab editor and the DDL tab render keywords, strings and literals
/// consistently in every theme variant.
const Set<String> _sqlKeywords = <String>{
  'ADD',
  'ALL',
  'ALTER',
  'ALWAYS',
  'AND',
  'ANY',
  'AS',
  'ASC',
  'BETWEEN',
  'BY',
  'CASCADE',
  'CASE',
  'CHANGE',
  'CHECK',
  'COLUMN',
  'COMMENT',
  'CONSTRAINT',
  'CREATE',
  'CROSS',
  'DEFAULT',
  'DELETE',
  'DESC',
  'DISTINCT',
  'DROP',
  'ELSE',
  'END',
  'EXCEPT',
  'EXISTS',
  'FALSE',
  'FOREIGN',
  'FROM',
  'FULL',
  'GENERATED',
  'GROUP',
  'HAVING',
  'IDENTITY',
  'IF',
  'IN',
  'INDEX',
  'INNER',
  'INSERT',
  'INTERSECT',
  'INTO',
  'IS',
  'JOIN',
  'KEY',
  'LATERAL',
  'LEFT',
  'LIKE',
  'LIMIT',
  'MATERIALIZED',
  'MODIFY',
  'NOT',
  'NULL',
  'OFFSET',
  'ON',
  'OR',
  'ORDER',
  'OUTER',
  'OVER',
  'PARTITION',
  'PRIMARY',
  'RECURSIVE',
  'REFERENCES',
  'RENAME',
  'REPLACE',
  'RESTART',
  'RESTRICT',
  'RETURNING',
  'RIGHT',
  'SELECT',
  'SET',
  'STORED',
  'TABLE',
  'TEMP',
  'TEMPORARY',
  'THEN',
  'TO',
  'TRUE',
  'TRUNCATE',
  'UNION',
  'UNIQUE',
  'UPDATE',
  'USING',
  'VALUES',
  'VIEW',
  'WHEN',
  'WHERE',
  'WINDOW',
  'WITH',
};

final RegExp _sqlTokenPattern = RegExp(
  r'''--[^\n]*|/\*[\s\S]*?\*/|'(?:[^']|'')*'|"(?:[^"]|"")*"|`(?:[^`]|``)*`|\$?\b[A-Za-z_][A-Za-z0-9_]*\b|\b\d+(?:\.\d+)?\b|[(),;=<>+\-*/|]+''',
  multiLine: true,
);

TextSpan buildSqlSyntaxSpan(
  String textValue, {
  TextStyle? style,
  required CompassTheme theme,
}) {
  final children = <TextSpan>[];
  final baseStyle = style ?? const TextStyle();
  final keywordStyle = baseStyle.copyWith(color: theme.bsonObjectId);
  final stringStyle = baseStyle.copyWith(color: theme.bsonDate);
  final numberStyle = baseStyle.copyWith(color: theme.bsonNumber);
  final literalStyle = baseStyle.copyWith(color: theme.bsonBoolean);
  final identifierStyle = baseStyle.copyWith(color: theme.accent);
  final commentStyle = baseStyle.copyWith(color: theme.textMuted);
  final functionStyle = baseStyle.copyWith(color: theme.bsonObjectId);

  var lastEnd = 0;
  for (final match in _sqlTokenPattern.allMatches(textValue)) {
    if (match.start > lastEnd) {
      children.add(TextSpan(text: textValue.substring(lastEnd, match.start)));
    }

    final token = match.group(0)!;
    final upper = token.toUpperCase();
    final nextIsParen =
        match.end < textValue.length && textValue[match.end] == '(';

    TextStyle? tokenStyle;
    if (token.startsWith('--') || token.startsWith('/*')) {
      tokenStyle = commentStyle;
    } else if (token.startsWith("'")) {
      tokenStyle = stringStyle;
    } else if (token.startsWith('"') || token.startsWith('`')) {
      tokenStyle = identifierStyle;
    } else if (_isNumber(token)) {
      tokenStyle = numberStyle;
    } else if (_sqlKeywords.contains(upper)) {
      tokenStyle = upper == 'TRUE' || upper == 'FALSE' || upper == 'NULL'
          ? literalStyle
          : keywordStyle;
    } else if (nextIsParen) {
      tokenStyle = functionStyle;
    }

    children.add(TextSpan(text: token, style: tokenStyle));
    lastEnd = match.end;
  }

  if (lastEnd < textValue.length) {
    children.add(TextSpan(text: textValue.substring(lastEnd)));
  }

  return TextSpan(style: style, children: children);
}

bool _isNumber(String token) {
  if (token.startsWith(r'$')) return true;
  final first = token.codeUnitAt(0);
  return first >= 48 && first <= 57;
}

/// [TextEditingController] that renders SQL colours while preserving the
/// exact text and selection, so editing behaviour is unchanged.
class SqlSyntaxTextController extends TextEditingController {
  CompassTheme theme;

  SqlSyntaxTextController({
    super.text,
    required this.theme,
  });

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return buildSqlSyntaxSpan(text, style: style, theme: theme);
  }
}
