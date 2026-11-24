/// A small, dependency-free SQL prettifier.
///
/// It only moves whitespace: keywords keep their original casing, string
/// literals/comments are passed through untouched, and nothing is added or
/// removed except line breaks and indentation. That makes it safe to run on a
/// statement the server will execute.
library;

/// One lexical token of a SQL statement.
enum _Kind { word, string, number, punctuation, comment }

class _Token {
  const _Token(this.text, this.kind);
  final String text;
  final _Kind kind;

  bool get isWord => kind == _Kind.word;
  String get upper => text.toUpperCase();
}

// Strings, quoted identifiers and comments are single tokens, so a comma or a
// keyword inside them can never be reformatted. Whitespace is consumed and
// dropped; anything unmatched is preserved as punctuation by [_tokenize].
final RegExp _tokenPattern = RegExp(
  r'''\s+|--[^\n]*|/\*[\s\S]*?\*/|'(?:[^']|'')*'|"(?:[^"]|"")*"|`(?:[^`]|``)*`|<=|>=|<>|!=|::|\|\||[-+*/%=<>]|[(),;.\[\]{}]|\b\d+(?:\.\d+)?\b|\b[A-Za-z_][A-Za-z0-9_$]*\b''',
  multiLine: true,
);

List<_Token> _tokenize(String source) {
  final tokens = <_Token>[];

  void addGap(int start, int end) {
    // Never drop characters: anything the pattern does not cover is kept as
    // punctuation (placeholders, unusual operators, …).
    for (var i = start; i < end; i++) {
      tokens.add(_Token(source[i], _Kind.punctuation));
    }
  }

  var lastEnd = 0;
  for (final match in _tokenPattern.allMatches(source)) {
    if (match.start > lastEnd) addGap(lastEnd, match.start);
    final text = match.group(0)!;
    lastEnd = match.end;
    if (text.trim().isEmpty) continue;
    final _Kind kind;
    if (text.startsWith('--') || text.startsWith('/*')) {
      kind = _Kind.comment;
    } else if (text.startsWith("'")) {
      kind = _Kind.string;
    } else if (text.startsWith('"') || text.startsWith('`')) {
      kind = _Kind.word;
    } else if (_isNumber(text)) {
      kind = _Kind.number;
    } else if (_punctuation.contains(text)) {
      kind = _Kind.punctuation;
    } else {
      kind = _Kind.word;
    }
    tokens.add(_Token(text, kind));
  }
  if (lastEnd < source.length) addGap(lastEnd, source.length);
  return tokens;
}

bool _isNumber(String token) {
  final first = token.codeUnitAt(0);
  return first >= 0x30 && first <= 0x39;
}

const Set<String> _punctuation = <String>{
  '(',
  ')',
  ',',
  ';',
  '.',
  '=',
  '<',
  '>',
  '<=',
  '>=',
  '<>',
  '!=',
  '::',
  '||',
  '+',
  '-',
  '*',
  '/',
  '%',
  '[',
  ']',
  '{',
  '}',
};

/// Phrases that start a new line as a unit (longest first).
const List<List<String>> _clausePhrases = <List<String>>[
  <String>['LEFT', 'OUTER', 'JOIN'],
  <String>['RIGHT', 'OUTER', 'JOIN'],
  <String>['FULL', 'OUTER', 'JOIN'],
  <String>['LEFT', 'JOIN'],
  <String>['RIGHT', 'JOIN'],
  <String>['FULL', 'JOIN'],
  <String>['INNER', 'JOIN'],
  <String>['CROSS', 'JOIN'],
  <String>['GROUP', 'BY'],
  <String>['ORDER', 'BY'],
  <String>['UNION', 'ALL'],
  <String>['INSERT', 'INTO'],
  <String>['DELETE', 'FROM'],
  <String>['ON', 'CONFLICT'],
];

const Set<String> _clauseWords = <String>{
  'SELECT',
  'FROM',
  'WHERE',
  'HAVING',
  'LIMIT',
  'OFFSET',
  'RETURNING',
  'VALUES',
  'SET',
  'UPDATE',
  'JOIN',
  'UNION',
  'WITH',
  'INSERT',
  'DELETE',
  'CREATE',
  'ALTER',
  'DROP',
  'TRUNCATE',
  'EXPLAIN',
  'ON',
};

/// Keywords whose comma-separated lists are split one item per line.
const Set<String> _listClauses = <String>{
  'SELECT',
  'SET',
  'VALUES',
  'RETURNING'
};

/// Keywords that keep a space before an opening parenthesis (`IN (`).
const Set<String> _spacedBeforeParen = <String>{
  'IN',
  'VALUES',
  'AND',
  'OR',
  'NOT',
  'ON',
  'WHERE',
  'HAVING',
  'SELECT',
  'FROM',
  'AS',
  'WHEN',
  'THEN',
  'ELSE',
  'BY',
  'USING',
  'EXISTS',
  'ANY',
  'ALL',
  'BETWEEN',
  'RETURNING',
  'SET',
  'UPDATE',
  'DELETE',
  'INSERT',
  'JOIN',
  'UNION',
  'WITH',
  'CREATE',
  'ALTER',
  'DROP',
  'LIMIT',
  'OFFSET',
  'OVER',
};

/// Formats [source] into a multi-line, indented statement.
///
/// Column lists with more than one item are split one per line, `AND`/`OR`
/// conditions get their own line, subqueries are indented one level, and
/// comments stay on their own line. Whitespace is the only thing changed.
String formatSql(String source, {String indentUnit = '  '}) {
  final tokens = _tokenize(source);
  if (tokens.isEmpty) return source.trim();

  final out = StringBuffer();
  var lineStart = true;
  var indent = 0;
  // true = subquery paren (adds indentation), false = ordinary group
  // (`(…)`, `[…]`, `{…}`).
  final groups = <bool>[];
  var listDepth = -1;
  String? previous;

  int subqueryDepth() => groups.where((isSubquery) => isSubquery).length;

  void emit(String text, {bool spaceBefore = true}) {
    if (lineStart) {
      out.write(indentUnit * indent);
      lineStart = false;
    } else if (spaceBefore) {
      out.write(' ');
    }
    out.write(text);
    previous = text;
  }

  void newLine([int? newIndent]) {
    if (!lineStart) out.write('\n');
    lineStart = true;
    indent = newIndent ?? subqueryDepth();
    if (indent < 0) indent = 0;
  }

  bool needsSpaceBefore(String text) {
    if (previous == null) return false;
    if (text == ')' ||
        text == ']' ||
        text == '}' ||
        text == ',' ||
        text == ';' ||
        text == '.' ||
        text == '::') {
      return false;
    }
    if (previous == '(' ||
        previous == '[' ||
        previous == '{' ||
        previous == '.' ||
        previous == '::') {
      return false;
    }
    if (text == '(') {
      final upper = previous!.toUpperCase();
      return _spacedBeforeParen.contains(upper) || _clauseWords.contains(upper);
    }
    if (text == '[') {
      // Array literals/subscripts attach to their name: `ARRAY['a']`.
      return false;
    }
    return true;
  }

  /// Number of comma-separated items in the list starting at [start].
  int listItemCount(int start) {
    var commas = 0;
    var depth = 0;
    for (var i = start; i < tokens.length; i++) {
      final token = tokens[i];
      final text = token.text;
      if (text == '(' || text == '[') {
        depth++;
      } else if (text == ')' || text == ']') {
        if (depth == 0) break;
        depth--;
      } else if (depth == 0 && text == ',') {
        commas++;
      } else if (depth == 0 && text == ';') {
        break;
      } else if (depth == 0 && token.isWord) {
        final upper = token.upper;
        if (upper == 'SELECT') continue;
        if (_clauseWords.contains(upper) || _matchPhrase(tokens, i) != null) {
          break;
        }
      }
    }
    return commas + 1;
  }

  for (var i = 0; i < tokens.length; i++) {
    final token = tokens[i];
    final text = token.text;

    if (token.kind == _Kind.comment) {
      newLine();
      emit(text);
      newLine();
      continue;
    }

    if (text == '(') {
      emit('(', spaceBefore: needsSpaceBefore('('));
      final next = i + 1 < tokens.length ? tokens[i + 1] : null;
      final isSubquery = next != null &&
          next.isWord &&
          const <String>{'SELECT', 'WITH', 'VALUES', 'TABLE'}
              .contains(next.upper);
      groups.add(isSubquery);
      if (isSubquery) newLine();
      continue;
    }

    if (text == ')') {
      final closed = groups.isNotEmpty && groups.removeLast();
      if (closed) newLine();
      emit(')', spaceBefore: false);
      continue;
    }

    if (text == '[' || text == '{') {
      emit(text, spaceBefore: needsSpaceBefore(text));
      groups.add(false);
      continue;
    }

    if (text == ']' || text == '}') {
      if (groups.isNotEmpty && !groups.last) groups.removeLast();
      emit(text, spaceBefore: false);
      continue;
    }

    if (text == ',') {
      emit(',', spaceBefore: false);
      if (listDepth == groups.length) newLine(subqueryDepth() + 1);
      continue;
    }

    if (text == ';') {
      emit(';', spaceBefore: false);
      newLine();
      listDepth = -1;
      continue;
    }

    if (text == '.' || text == '::') {
      emit(text, spaceBefore: false);
      continue;
    }

    // Multi-word clauses (LEFT JOIN, GROUP BY, …) are emitted as one unit.
    final phrase = token.isWord ? _matchPhrase(tokens, i) : null;
    if (phrase != null) {
      newLine();
      emit(phrase);
      i += phrase.split(' ').length - 1;
      listDepth = -1;
      continue;
    }

    if (token.isWord) {
      final upper = token.upper;
      if (upper == 'AND' || upper == 'OR') {
        // Break at statement level and inside subqueries; keep parenthesised
        // predicates and array literals on one line.
        if (groups.isEmpty || groups.last) {
          newLine(subqueryDepth() + 1);
          emit(text);
          continue;
        }
      }
      if (_clauseWords.contains(upper)) {
        newLine();
        emit(text);
        if (_listClauses.contains(upper) && listItemCount(i + 1) > 1) {
          listDepth = groups.length;
          newLine(subqueryDepth() + 1);
        } else {
          listDepth = -1;
        }
        continue;
      }
    }

    emit(text, spaceBefore: needsSpaceBefore(text));
  }

  return out.toString().trimRight();
}

/// Returns the clause phrase starting at [index] (e.g. `LEFT JOIN`), if any.
String? _matchPhrase(List<_Token> tokens, int index) {
  for (final phrase in _clausePhrases) {
    if (index + phrase.length > tokens.length) continue;
    var matches = true;
    for (var offset = 0; offset < phrase.length; offset++) {
      final token = tokens[index + offset];
      if (!token.isWord || token.upper != phrase[offset]) {
        matches = false;
        break;
      }
    }
    if (matches) return phrase.join(' ');
  }
  return null;
}
