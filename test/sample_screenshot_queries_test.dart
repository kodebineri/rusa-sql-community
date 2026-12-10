// Guards the SQL used by the Play Store screenshots (docs/play-store-listing.md).
//
// The sample engine is a mirror, not a real SQL server: `executeSql` parses only
// single-table SELECT ... [WHERE] [ORDER BY] [LIMIT] [OFFSET] plus SHOW. A JOIN
// returns an error message, which would ship as an error banner in a screenshot.
// These tests pin both halves of that: the screenshot queries must return rows,
// and a join must still be rejected (so nobody "fixes" the doc onto a join).

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/services/sample_sql_engine.dart';

void main() {
  final engine = SampleSqlEngine.instance;

  /// The exact statements the store screenshots are captured with.
  const queries = <String, String>{
    'SELECT title, author, published_year, rating FROM books '
        'WHERE rating >= 4.5 ORDER BY rating DESC': 'library',
    'SELECT title, author, published_year FROM books '
        'ORDER BY published_year DESC': 'library',
    'SELECT username, followers_count, created_at FROM users '
        'ORDER BY followers_count DESC': 'social_networks',
    'SELECT content, likes_count FROM posts ORDER BY likes_count DESC':
        'social_networks',
  };

  test('screenshot queries return rows, not errors', () async {
    for (final entry in queries.entries) {
      final result = await engine.executeSql(entry.key, db: entry.value);
      expect(result.message, isNull, reason: entry.key);
      expect(result.rows, isNotEmpty, reason: entry.key);
    }
  });

  test('SHOW tables works, for a schema-style screenshot', () async {
    final result = await engine.executeSql('SHOW tables', db: 'library');
    expect(result.message, isNull);
    expect(result.rows, isNotEmpty);
  });

  test('a JOIN is unavailable, so it must not appear in a screenshot', () async {
    final result = await engine.executeSql(
      'SELECT b.title, p.name FROM books b JOIN publishers p '
      'ON p.id = b.publisher_id',
      db: 'library',
    );
    expect(result.message, isNotNull);
    expect(result.rows, isEmpty);
  });
}
