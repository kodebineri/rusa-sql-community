/// A deliberately small SQL expression evaluator used by the bundled sample
/// engine and by tests. It covers the predicates people actually type in the
/// query bar: comparisons, `LIKE`, `IS [NOT] NULL`, `AND`/`OR`/`NOT` and
/// parentheses. Live connections send the same fragments to the real server.
library;

import '../models/sql_models.dart';

enum _TokenKind { identifier, number, string, operator, lparen, rparen, comma }

class _Token {
  const _Token(this.kind, this.text, [this.value]);

  final _TokenKind kind;
  final String text;
  final dynamic value;

  bool get isAnd =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'AND';
  bool get isOr => kind == _TokenKind.identifier && text.toUpperCase() == 'OR';
  bool get isNot =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'NOT';
  bool get isLike =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'LIKE';
  bool get isIs => kind == _TokenKind.identifier && text.toUpperCase() == 'IS';
  bool get isNull =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'NULL';
  bool get isTrue =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'TRUE';
  bool get isFalse =>
      kind == _TokenKind.identifier && text.toUpperCase() == 'FALSE';
}

List<_Token> _tokenize(String input) {
  final tokens = <_Token>[];
  var i = 0;
  while (i < input.length) {
    final c = input[i];
    if (c.trim().isEmpty) {
      i++;
      continue;
    }
    if (c == '(') {
      tokens.add(const _Token(_TokenKind.lparen, '('));
      i++;
      continue;
    }
    if (c == ')') {
      tokens.add(const _Token(_TokenKind.rparen, ')'));
      i++;
      continue;
    }
    if (c == ',') {
      tokens.add(const _Token(_TokenKind.comma, ','));
      i++;
      continue;
    }
    if (c == "'" || c == '"') {
      final quote = c;
      final buffer = StringBuffer();
      i++;
      while (i < input.length) {
        if (input[i] == quote) {
          if (i + 1 < input.length && input[i + 1] == quote) {
            buffer.write(quote);
            i += 2;
            continue;
          }
          i++;
          break;
        }
        if (input[i] == r'\' && i + 1 < input.length) {
          buffer.write(input[i + 1]);
          i += 2;
          continue;
        }
        buffer.write(input[i]);
        i++;
      }
      tokens
          .add(_Token(_TokenKind.string, buffer.toString(), buffer.toString()));
      continue;
    }
    final two = i + 1 < input.length ? input.substring(i, i + 2) : '';
    if (two == '>=' || two == '<=' || two == '<>' || two == '!=') {
      tokens.add(_Token(_TokenKind.operator, two));
      i += 2;
      continue;
    }
    if ('=<>'.contains(c)) {
      tokens.add(_Token(_TokenKind.operator, c));
      i++;
      continue;
    }
    if (_isDigit(c) ||
        (c == '-' && i + 1 < input.length && _isDigit(input[i + 1]))) {
      final start = i;
      if (c == '-') i++;
      while (i < input.length && (_isDigit(input[i]) || input[i] == '.')) {
        i++;
      }
      final text = input.substring(start, i);
      tokens.add(_Token(_TokenKind.number, text, num.tryParse(text) ?? 0));
      continue;
    }
    if (_isIdentStart(c)) {
      final start = i;
      while (i < input.length && _isIdentPart(input[i])) {
        i++;
      }
      final text = input.substring(start, i);
      tokens.add(_Token(_TokenKind.identifier, text));
      continue;
    }
    // Unknown punctuation: skip it rather than throwing out of a build.
    i++;
  }
  return tokens;
}

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

bool _isIdentStart(String c) {
  final u = c.codeUnitAt(0);
  return (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || c == '_';
}

bool _isIdentPart(String c) =>
    _isIdentStart(c) || _isDigit(c) || c == '.' || c == '\$';

dynamic _resolve(Map<String, dynamic> row, String name) {
  final direct = row.entries
      .where((e) => e.key.toLowerCase() == name.toLowerCase())
      .map((e) => e.value);
  if (direct.isNotEmpty) return direct.first;
  dynamic current = row;
  for (final part in name.split('.')) {
    if (current is! Map) return null;
    dynamic found;
    for (final entry in current.entries) {
      if (entry.key.toString().toLowerCase() == part.toLowerCase()) {
        found = entry.value;
        break;
      }
    }
    if (found == null) return null;
    current = found;
  }
  return current;
}

int _compare(dynamic a, dynamic b) {
  if (a == null && b == null) return 0;
  if (a == null) return -1;
  if (b == null) return 1;
  if (a is num && b is num) return a.compareTo(b);
  if (a is bool && b is bool) return a == b ? 0 : (a ? 1 : -1);
  return a.toString().compareTo(b.toString());
}

bool _like(dynamic value, dynamic pattern) {
  if (value == null || pattern == null) return false;
  final escaped = pattern.toString().replaceAllMapped(
        RegExp(r'[.^$*+?()\[\]{}\\|]'),
        (match) => '\\${match.group(0)}',
      );
  final regex = RegExp(
    '^${escaped.replaceAll('%', '.*').replaceAll('_', '.')}\$',
    caseSensitive: false,
  );
  return regex.hasMatch(value.toString());
}

class _ExpressionParser {
  _ExpressionParser(this._tokens) : _pos = 0;

  final List<_Token> _tokens;
  int _pos;

  _Token? get _current => _pos < _tokens.length ? _tokens[_pos] : null;

  _Token? _take() {
    final token = _current;
    if (token != null) _pos++;
    return token;
  }

  bool _matchesWhere(Map<String, dynamic> row) {
    final result = _parseOr(row);
    return result is bool ? result : result == true;
  }

  dynamic _parseOr(Map<String, dynamic> row) {
    var left = _parseAnd(row);
    while (_current?.isOr == true) {
      _take();
      final right = _parseAnd(row);
      left = _truth(left) || _truth(right);
    }
    return left;
  }

  dynamic _parseAnd(Map<String, dynamic> row) {
    var left = _parseNot(row);
    while (_current?.isAnd == true) {
      _take();
      final right = _parseNot(row);
      left = _truth(left) && _truth(right);
    }
    return left;
  }

  dynamic _parseNot(Map<String, dynamic> row) {
    if (_current?.isNot == true) {
      _take();
      return !_truth(_parseNot(row));
    }
    return _parseComparison(row);
  }

  dynamic _parseComparison(Map<String, dynamic> row) {
    final left = _parsePrimary(row);
    final token = _current;
    if (token == null) return left;

    if (token.isIs) {
      _take();
      final negated = _current?.isNot == true;
      if (negated) _take();
      if (_current?.isNull != true) return false;
      _take();
      final isNull = left == null;
      return negated ? !isNull : isNull;
    }
    if (token.isLike) {
      _take();
      return _like(left, _parsePrimary(row));
    }
    if (token.kind == _TokenKind.operator) {
      _take();
      final right = _parsePrimary(row);
      switch (token.text) {
        case '=':
          return _compare(left, right) == 0;
        case '!=':
        case '<>':
          return _compare(left, right) != 0;
        case '>':
          return _compare(left, right) > 0;
        case '>=':
          return _compare(left, right) >= 0;
        case '<':
          return _compare(left, right) < 0;
        case '<=':
          return _compare(left, right) <= 0;
      }
    }
    return left;
  }

  dynamic _parsePrimary(Map<String, dynamic> row) {
    final token = _take();
    if (token == null) return null;
    if (token.kind == _TokenKind.lparen) {
      final value = _parseOr(row);
      if (_current?.kind == _TokenKind.rparen) _take();
      return value;
    }
    if (token.kind == _TokenKind.string || token.kind == _TokenKind.number) {
      return token.value;
    }
    if (token.isTrue) return true;
    if (token.isFalse) return false;
    if (token.isNull) return null;
    return _resolve(row, token.text);
  }
}

bool _truth(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.isNotEmpty;
  return value != null;
}

/// Applies a `WHERE` fragment to rows. Invalid fragments simply match nothing,
/// keeping the UI safe from exceptions during a rebuild.
List<SqlRow> applyWhere(List<SqlRow> rows, String where) {
  final text = where.trim();
  if (text.isEmpty) return List<SqlRow>.from(rows);
  try {
    final tokens = _tokenize(text);
    return rows.where((row) {
      final parser = _ExpressionParser(List<_Token>.from(tokens));
      return parser._matchesWhere(row.data);
    }).toList();
  } catch (_) {
    return <SqlRow>[];
  }
}

List<SqlRow> applyOrderBy(List<SqlRow> rows, String orderBy) {
  final text = orderBy.trim();
  if (text.isEmpty) return List<SqlRow>.from(rows);
  final specs = <(String, bool)>[];
  for (final part in text.split(',')) {
    final words = part.trim().split(RegExp(r'\s+'));
    if (words.isEmpty || words.first.isEmpty) continue;
    specs.add(
        (words.first, words.length > 1 && words[1].toUpperCase() == 'DESC'));
  }
  if (specs.isEmpty) return List<SqlRow>.from(rows);
  final sorted = List<SqlRow>.from(rows);
  sorted.sort((a, b) {
    for (final (column, descending) in specs) {
      final comparison =
          _compare(_resolve(a.data, column), _resolve(b.data, column));
      if (comparison != 0) return descending ? -comparison : comparison;
    }
    return 0;
  });
  return sorted;
}

List<SqlRow> applyColumns(List<SqlRow> rows, String columns) {
  final text = columns.trim();
  if (text.isEmpty || text == '*') return List<SqlRow>.from(rows);
  final names = text
      .split(',')
      .map((s) => s.trim().split(RegExp(r'\s+')).last)
      .where((s) => s.isNotEmpty && s != '*')
      .toList();
  if (names.isEmpty) return List<SqlRow>.from(rows);
  return rows.map((row) {
    final data = <String, dynamic>{};
    for (final name in names) {
      final value = _resolve(row.data, name);
      if (value != null) data[name] = value;
    }
    return SqlRow(row.id, data);
  }).toList();
}

/// Runs a query against an in-memory table.
SqlQueryResult queryTable(
  SqlTable table,
  SqlQueryOptions options, {
  bool timed = false,
}) {
  final stopwatch = Stopwatch()..start();
  var rows = applyWhere(table.rows, options.where);
  final total = rows.length;
  rows = applyOrderBy(rows, options.orderBy);
  final offset = options.offset < 0 ? 0 : options.offset;
  final hasLimit = options.limit > 0;
  final end = hasLimit ? offset + options.limit : rows.length;
  if (offset < rows.length) {
    rows = rows.sublist(offset, end < rows.length ? end : rows.length);
  } else {
    rows = <SqlRow>[];
  }
  rows = applyColumns(rows, options.columns);
  stopwatch.stop();
  return SqlQueryResult(
    rows: rows,
    totalCount: total,
    executionTimeMs: timed ? stopwatch.elapsedMicroseconds / 1000.0 : 0,
    columns: table.columns,
    hasMore: offset + rows.length < total,
  );
}
