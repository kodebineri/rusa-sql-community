import '../models/sql_models.dart';

/// Builds the JSON object prefilled by the Insert Row dialog.
///
/// The keys are always the *selected table's* catalogue columns, so inserting
/// into `publishers` offers `name` / `city` / `country` / `founded_year`
/// instead of a fixed `title` / `created_at` / `status` template. That matters
/// beyond cosmetics: the sample engine mirrors unknown keys into new columns
/// (`SampleSqlEngine._syncColumns`), so a mismatched template silently grows
/// the table it was never meant for.
///
/// [primaryKey] is `SqlTable.primaryKey`, which is authoritative even when the
/// catalogue row does not carry [SqlColumn.isPrimaryKey]. A primary key the
/// server fills itself (sequence, identity or `DEFAULT`) is omitted so the
/// INSERT never overrides it.
///
/// [rows] is only consulted for foreign-key style `*_id` columns: reusing a
/// value that already exists in the table keeps the reference valid instead of
/// inventing an id that points at nothing.
///
/// [now] pins the clock for timestamps so tests are deterministic.
Map<String, dynamic> buildRowTemplate({
  required List<SqlColumn> columns,
  required String primaryKey,
  List<SqlRow> rows = const <SqlRow>[],
  DateTime? now,
}) {
  final keyName = primaryKey.trim();
  final values = <String, dynamic>{};
  if (columns.isEmpty) {
    // The catalogue has not been mirrored yet, so the primary key is all we
    // know about the table. Never invent unrelated columns.
    if (keyName.isNotEmpty) values[keyName] = generateRowId(null, now: now);
    return values;
  }

  final clock = now ?? DateTime.now();
  for (final column in columns) {
    final name = column.name.trim();
    if (name.isEmpty) continue;
    if (isPrimaryKeyColumn(column, keyName)) {
      if (_hasServerDefault(column)) continue;
      values[name] = generateRowId(column, now: clock);
      continue;
    }
    values[name] = sampleValueFor(
      column,
      now: clock,
      existingValue: _existingValue(rows, name),
    );
  }
  return values;
}

/// True when [column] is the row identity named by `SqlTable.primaryKey`.
///
/// Live services set `table.primaryKey` from the server catalogue but do not
/// always mark the matching [SqlColumn.isPrimaryKey], so the name is the
/// reliable signal; the flag covers the sample engine's seeded columns.
bool isPrimaryKeyColumn(SqlColumn column, String primaryKey) {
  final name = column.name.trim().toLowerCase();
  final key = primaryKey.trim().toLowerCase();
  if (key.isNotEmpty && name == key) return true;
  return column.isPrimaryKey;
}

/// A fresh primary-key value shaped like [primaryKeyColumn]'s type.
///
/// Integer keys get a numeric string so a `BIGINT`/`INTEGER` primary key is not
/// handed a hex id; everything else keeps the compact hex style the sample
/// tables use.
String generateRowId(SqlColumn? primaryKeyColumn, {DateTime? now}) {
  final clock = now ?? DateTime.now();
  if (primaryKeyColumn != null && isIntegerType(primaryKeyColumn.type)) {
    return clock.microsecondsSinceEpoch.toString();
  }
  final millis = clock.millisecondsSinceEpoch.toRadixString(16);
  final random = clock.microsecondsSinceEpoch.remainder(0xfffff);
  return '${millis.padLeft(8, '0')}${random.toRadixString(16).padLeft(5, '0')}';
}

/// True for the integer family (so generated keys and samples stay numeric).
bool isIntegerType(String type) {
  final base = _baseType(type);
  if (_integerTypes.contains(base)) return true;
  // `INT UNSIGNED` and friends normalize to `int` via _baseType already, but a
  // vendor type such as `MEDIUMINT(8)` keeps its name; both land here.
  return base.startsWith('int') && !base.startsWith('interval');
}

/// A type- and name-appropriate placeholder for one non-key column.
///
/// [existingValue] is the first non-null value already stored for this column
/// in the table, used for foreign-key style `*_id` columns so the placeholder
/// points at a row that exists.
Object? sampleValueFor(
  SqlColumn column, {
  DateTime? now,
  Object? existingValue,
}) {
  final type = column.type.trim().toLowerCase();
  final name = column.name.trim().toLowerCase();
  final clock = now ?? DateTime.now();

  if (_isArrayType(type)) return <Object?>[];

  // Foreign keys: reuse a reference that is already valid for this table.
  if (_looksLikeReference(name) && existingValue != null) return existingValue;

  final base = _baseType(type);
  if (base.contains('bool')) return false;
  if (isIntegerType(type)) return 0;
  if (_decimalTypes.contains(base) || base.contains('decimal')) return 0;
  if (base.contains('money')) return 0;
  if (base.contains('json')) return <String, Object?>{};
  if (base.contains('uuid') || base.contains('uniqueidentifier')) {
    return '00000000-0000-4000-8000-000000000000';
  }
  if (base == 'time' || base == 'timetz' || base == 'time without time zone') {
    return '00:00:00';
  }
  if (base.contains('time')) {
    return clock.toUtc().toIso8601String();
  }
  if (base.contains('date')) {
    return clock.toUtc().toIso8601String().substring(0, 10);
  }
  if (base.contains('bytea') ||
      base.contains('blob') ||
      base.contains('binary')) {
    return '';
  }

  final named = _namedTextSample(name);
  if (named != null) return named;

  // A reference whose existing value we could not read still needs the id
  // shape rather than prose.
  if (_looksLikeReference(name)) return generateRowId(null, now: clock);
  return 'sample';
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Column-name aware text samples, checked exactly first and then as a suffix
/// (`user_email` matches `email`).
///
/// Order matters: entry names that would also match a later suffix (such as
/// `user_name` and `name`) are listed before the generic one.
const Map<String, String> _textSamples = <String, String>{
  'email': 'user@example.com',
  'username': 'new_user',
  'user_name': 'new_user',
  'login': 'new_user',
  'slug': 'new-entry',
  'title': 'New Title',
  'name': 'New Name',
  'full_name': 'New Name',
  'display_name': 'New Name',
  'first_name': 'New',
  'last_name': 'Entry',
  'author': 'Sample Author',
  'isbn': '978-0-00-000000-0',
  'url': 'https://example.com',
  'website': 'https://example.com',
  'homepage': 'https://example.com',
  'link': 'https://example.com',
  'phone': '+1-555-0100',
  'city': 'Sample City',
  'country': 'Sample Country',
  'state': 'Sample State',
  'address': '1 Example Street',
  'street': '1 Example Street',
  'zip': '00000',
  'postal_code': '00000',
  'description': 'Sample description',
  'bio': 'Sample bio',
  'about': 'Sample bio',
  'content': 'Sample text',
  'body': 'Sample text',
  'text': 'Sample text',
  'message': 'Sample message',
  'comment': 'Sample comment',
  'notes': 'Sample note',
  'status': 'active',
  'currency': 'USD',
  'language': 'en',
  'locale': 'en-US',
  'color': '#336699',
  'colour': '#336699',
};

String? _namedTextSample(String name) {
  if (name.isEmpty) return null;
  final exact = _textSamples[name];
  if (exact != null) return exact;
  for (final entry in _textSamples.entries) {
    if (name.endsWith('_${entry.key}')) return entry.value;
  }
  return null;
}

const Set<String> _integerTypes = <String>{
  'int',
  'int2',
  'int4',
  'int8',
  'integer',
  'smallint',
  'bigint',
  'tinyint',
  'mediumint',
  'serial',
  'bigserial',
  'smallserial',
  'serial2',
  'serial4',
  'serial8',
};

const Set<String> _decimalTypes = <String>{
  'numeric',
  'decimal',
  'dec',
  'real',
  'float',
  'float4',
  'float8',
  'double',
  'double precision',
};

/// Lowercases [type], drops any length/precision clause (`VARCHAR(255)` →
/// `varchar`, `NUMERIC(10,2)` → `numeric`) and trims vendor suffixes.
String _baseType(String type) {
  var value = type.trim().toLowerCase();
  final paren = value.indexOf('(');
  if (paren >= 0) value = value.substring(0, paren);
  value = value.trim();
  for (final suffix in const <String>[
    ' unsigned',
    ' zerofill',
    ' without time zone',
    ' with time zone',
  ]) {
    if (value.endsWith(suffix)) {
      value = value.substring(0, value.length - suffix.length).trim();
    }
  }
  return value;
}

bool _isArrayType(String type) {
  final value = type.trim().toLowerCase();
  return value.endsWith('[]') ||
      value.startsWith('array') ||
      value.endsWith(' array');
}

bool _looksLikeReference(String name) => name == 'id' || name.endsWith('_id');

bool _hasServerDefault(SqlColumn column) {
  final value = column.defaultValue?.trim();
  return value != null && value.isNotEmpty;
}

Object? _existingValue(List<SqlRow> rows, String column) {
  for (final row in rows) {
    final value = row.data[column];
    if (value != null) return value;
  }
  return null;
}
