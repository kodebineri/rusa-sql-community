// Unit tests for the "Auto Format" SQL prettifier.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/utils/sql_formatter.dart';

void main() {
  test('single-item select keeps the column on the SELECT line', () {
    expect(
      formatSql('select * from books where rating > 4'),
      'select *\nfrom books\nwhere rating > 4',
    );
  });

  test('multi-column select is split one column per line', () {
    expect(
      formatSql('SELECT id, name, email FROM users WHERE active = true'),
      'SELECT\n'
      '  id,\n'
      '  name,\n'
      '  email\n'
      'FROM users\n'
      'WHERE active = true',
    );
  });

  test('AND/OR conditions get their own indented line', () {
    expect(
      formatSql(
        "SELECT * FROM books WHERE author = 'Elena' AND rating > 4 OR copies > 1",
      ),
      "SELECT *\n"
      'FROM books\n'
      "WHERE author = 'Elena'\n"
      '  AND rating > 4\n'
      '  OR copies > 1',
    );
  });

  test('joins and ON clauses start new lines', () {
    expect(
      formatSql(
        'SELECT s.id, o.name FROM segment s LEFT JOIN organization o '
        'ON o.id = s.organization_id WHERE s.id IS NOT NULL',
      ),
      'SELECT\n'
      '  s.id,\n'
      '  o.name\n'
      'FROM segment s\n'
      'LEFT JOIN organization o\n'
      'ON o.id = s.organization_id\n'
      'WHERE s.id IS NOT NULL',
    );
  });

  test('commas and keywords inside strings are preserved verbatim', () {
    const source =
        "SELECT id FROM t WHERE note = 'a, b FROM c' AND label = 'x AND y'";
    expect(
      formatSql(source),
      "SELECT id\n"
      'FROM t\n'
      "WHERE note = 'a, b FROM c'\n"
      "  AND label = 'x AND y'",
    );
  });

  test('comments stay on their own line and are not reformatted', () {
    expect(
      formatSql('-- pick titles\nSELECT id, title FROM books /* wide */'),
      '-- pick titles\n'
      'SELECT\n'
      '  id,\n'
      '  title\n'
      'FROM books\n'
      '/* wide */',
    );
  });

  test('subqueries are indented one level', () {
    expect(
      formatSql('SELECT * FROM (SELECT id, name FROM users) AS u'),
      'SELECT *\n'
      'FROM (\n'
      '  SELECT\n'
      '    id,\n'
      '    name\n'
      '  FROM users\n'
      ') AS u',
    );
  });

  test('UPDATE assignments are split and SET stays aligned', () {
    expect(
      formatSql("UPDATE books SET title = 'x', rating = 5 WHERE id = 'b1'"),
      "UPDATE books\n"
      'SET\n'
      "  title = 'x',\n"
      '  rating = 5\n'
      "WHERE id = 'b1'",
    );
  });

  test('function calls keep their parentheses attached', () {
    expect(
      formatSql('SELECT count(*), coalesce(name, email) FROM users'),
      'SELECT\n'
      '  count(*),\n'
      '  coalesce(name, email)\n'
      'FROM users',
    );
  });

  test('formatting is idempotent and keeps the original casing', () {
    const source = 'SeLeCt id,name FrOm users WhErE id = 1;';
    final once = formatSql(source);
    expect(once, 'SeLeCt\n  id,\n  name\nFrOm users\nWhErE id = 1;');
    expect(formatSql(once), once);
  });

  test('empty input stays empty', () {
    expect(formatSql('   '), '');
  });

  test('unusual characters are never dropped', () {
    expect(
      formatSql("SELECT ARRAY['a','b'] FROM t"),
      "SELECT ARRAY['a', 'b']\nFROM t",
    );
    expect(
      formatSql('SELECT * FROM t WHERE id = ?'),
      'SELECT *\nFROM t\nWHERE id = ?',
    );
    expect(formatSql('SELECT 1'), 'SELECT 1');
  });
}
