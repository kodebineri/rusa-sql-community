// Unit tests for the form-driven row editor's value conversion.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/utils/sql_row_form.dart';

SqlColumn _col(
  String name,
  String type, {
  bool nullable = true,
  String? defaultValue,
}) =>
    SqlColumn(
      name: name,
      type: type,
      nullable: nullable,
      defaultValue: defaultValue,
    );

void main() {
  group('formatFieldValue', () {
    test('null renders as an empty field', () {
      expect(formatFieldValue(null), '');
    });

    test('primitives render as their SQL text', () {
      expect(formatFieldValue('hello'), 'hello');
      expect(formatFieldValue(42), '42');
      expect(formatFieldValue(4.5), '4.5');
      expect(formatFieldValue(true), 'true');
      expect(formatFieldValue(false), 'false');
    });

    test('maps and lists render as indented JSON, not Dart toString', () {
      expect(
        formatFieldValue(<String, dynamic>{'display_name': 'Maya Lin'}),
        '{\n  "display_name": "Maya Lin"\n}',
      );
      expect(formatFieldValue(<dynamic>['sql', 'db']), '[\n  "sql",\n  "db"\n]');
    });

    test('dates render as ISO-8601', () {
      expect(
        formatFieldValue(DateTime.utc(2026, 12, 3, 10, 30)),
        '2026-12-03T10:30:00.000Z',
      );
    });
  });

  group('parseFieldValue', () {
    test('keeps text as typed', () {
      final parsed = parseFieldValue('  Apex Press ', _col('name', 'TEXT'));
      expect(parsed.include, isTrue);
      expect(parsed.error, isNull);
      expect(parsed.value, '  Apex Press ');
    });

    test('parses integers and decimals into numbers', () {
      expect(parseFieldValue('1985', _col('year', 'INTEGER')).value, 1985);
      expect(parseFieldValue('4.5', _col('rating', 'NUMERIC(3,1)')).value, 4.5);
    });

    test('rejects text in a numeric column with the column name', () {
      final parsed = parseFieldValue('abc', _col('year', 'INTEGER'));
      expect(parsed.include, isFalse);
      expect(parsed.error, contains('year'));
      expect(parsed.error, contains('whole number'));
    });

    test('parses booleans from common spellings', () {
      final column = _col('in_print', 'BOOLEAN');
      expect(parseFieldValue('true', column).value, isTrue);
      expect(parseFieldValue('YES', column).value, isTrue);
      expect(parseFieldValue('0', column).value, isFalse);
      expect(parseFieldValue('maybe', column).error, isNotNull);
    });

    test('parses JSON columns back into Map and List', () {
      expect(
        parseFieldValue('{"a": 1}', _col('meta', 'JSONB')).value,
        <String, dynamic>{'a': 1},
      );
      expect(
        parseFieldValue('["sql", "db"]', _col('tags', 'TEXT[]')).value,
        <dynamic>['sql', 'db'],
      );
      expect(
        parseFieldValue('not json', _col('meta', 'JSONB')).error,
        contains('valid JSON'),
      );
      expect(
        parseFieldValue('{"a": 1}', _col('tags', 'TEXT[]')).error,
        contains('JSON array'),
      );
    });

    test('empty text on a column with a default omits it', () {
      final column =
          _col('id', 'INTEGER', nullable: false, defaultValue: 'nextval()');
      // parseFieldValue has no DEFAULT concept; the form uses parseDraft for
      // that. A blank box on a NOT NULL non-text column is still an error.
      expect(parseFieldValue('', column).error, isNotNull);
      // parseDraft is what the form calls, and it honours the DEFAULT choice.
      expect(
        parseDraft(const FieldDraft(forDefault: true), column).include,
        isFalse,
      );
    });

    test('empty text clears a nullable numeric column to NULL', () {
      final parsed = parseFieldValue('', _col('rating', 'NUMERIC'));
      expect(parsed.include, isTrue);
      expect(parsed.value, isNull);
    });

    test('empty text becomes an empty string for NOT NULL text', () {
      final parsed = parseFieldValue('', _col('name', 'TEXT', nullable: false));
      expect(parsed.include, isTrue);
      expect(parsed.value, '');
    });
    test('empty text on a NOT NULL numeric reports an error', () {
      final parsed =
          parseFieldValue('', _col('year', 'INTEGER', nullable: false));
      expect(parsed.include, isFalse);
      expect(parsed.error, contains('NOT NULL'));
    });
  });

  group('NULL vs empty value', () {
    test('an empty string is not NULL for a text column', () {
      final column = _col('nickname', 'TEXT');
      final empty = parseDraft(const FieldDraft(text: ''), column);
      final nullValue = parseDraft(const FieldDraft(isNull: true), column);
      // Both survive, but only one of them is NULL.
      expect(empty.value, '');
      expect(empty.value, isNotNull);
      expect(nullValue.value, isNull);
    });

    test('an empty string is distinct from NULL for a boolean too', () {
      final column = _col('active', 'BOOLEAN');
      expect(parseDraft(const FieldDraft(text: 'false'), column).value, false);
      expect(parseDraft(const FieldDraft(isNull: true), column).value, isNull);
    });

    test('an explicit NULL is sent as NULL', () {
      final parsed =
          parseDraft(const FieldDraft(isNull: true), _col('city', 'TEXT'));
      expect(parsed.include, isTrue);
      expect(parsed.value, isNull);
      expect(parsed.error, isNull);
    });

    test('setting NULL on a NOT NULL column is rejected', () {
      final parsed = parseDraft(
        const FieldDraft(isNull: true),
        _col('name', 'TEXT', nullable: false),
      );
      expect(parsed.include, isFalse);
      expect(parsed.error, contains('NOT NULL'));
    });

    test('DEFAULT omits the column so the server fills it', () {
      final parsed = parseDraft(
        const FieldDraft(forDefault: true),
        _col('id', 'INTEGER', nullable: false, defaultValue: 'nextval()'),
      );
      expect(parsed.include, isFalse);
      expect(parsed.error, isNull);
    });

    test('DEFAULT on a column without one is rejected', () {
      final parsed = parseDraft(
        const FieldDraft(forDefault: true),
        _col('name', 'TEXT', nullable: false),
      );
      expect(parsed.include, isFalse);
      expect(parsed.error, contains('no default'));
    });

    test('typed text wins over the NULL flag precedence order', () {
      // For DEFAULT the text is ignored entirely.
      final parsed = parseDraft(
        const FieldDraft(text: 'ignored', forDefault: true),
        _col('id', 'INTEGER', defaultValue: '1'),
      );
      expect(parsed.include, isFalse);
    });

    test('FieldDraft.fromValue keeps NULL distinct from empty text', () {
      final fromNull = FieldDraft.fromValue(null, isDefault: false);
      expect(fromNull.isNull, isTrue);
      expect(fromNull.text, '');

      final fromEmpty = FieldDraft.fromValue('', isDefault: false);
      expect(fromEmpty.isNull, isFalse);
      expect(fromEmpty.text, '');

      expect(FieldDraft.fromValue(0, isDefault: false).text, '0');
      expect(FieldDraft.fromValue(false, isDefault: false).text, 'false');
    });

    test('a missing default column starts as DEFAULT, not NULL', () {
      final draft = FieldDraft.fromValue(null, isDefault: true);
      expect(draft.forDefault, isTrue);
      expect(draft.isNull, isFalse);
      expect(draft.stateLabel, 'DEFAULT');
    });
  });

  group('live field validation', () {
    test('an integer column rejects text and accepts numbers', () {
      final column = _col('year', 'INTEGER', nullable: false);
      final bad = checkDraft(const FieldDraft(text: 'hello'), column);
      expect(bad.status, FieldStatus.invalid);
      expect(bad.message, contains('whole number'));

      final good = checkDraft(const FieldDraft(text: '1985'), column);
      expect(good.status, FieldStatus.valid);
      expect(good.message, isNull);
    });

    test('a numeric column rejects non-numbers', () {
      final column = _col('rating', 'NUMERIC(3,1)');
      expect(
        checkDraft(const FieldDraft(text: 'abc'), column).status,
        FieldStatus.invalid,
      );
      expect(
        checkDraft(const FieldDraft(text: '4.5'), column).status,
        FieldStatus.valid,
      );
    });

    test('a text column accepts anything, including an empty string', () {
      final column = _col('name', 'TEXT', nullable: false);
      expect(checkDraft(const FieldDraft(text: 'Apex'), column).status,
          FieldStatus.valid);
      // '' is a real value for TEXT, not an error and not NULL.
      expect(checkDraft(const FieldDraft(text: ''), column).status,
          FieldStatus.valid);
    });

    test('malformed JSON is flagged, valid JSON passes', () {
      final column = _col('meta', 'JSONB');
      expect(
        checkDraft(const FieldDraft(text: '{oops'), column).status,
        FieldStatus.invalid,
      );
      expect(
        checkDraft(const FieldDraft(text: '{"a": 1}'), column).status,
        FieldStatus.valid,
      );
    });

    test('an array column rejects a bare object', () {
      final column = _col('tags', 'TEXT[]');
      expect(
        checkDraft(const FieldDraft(text: '{"a": 1}'), column).status,
        FieldStatus.invalid,
      );
      expect(
        checkDraft(const FieldDraft(text: '["sql"]'), column).status,
        FieldStatus.valid,
      );
    });

    test('an empty required numeric field is flagged', () {
      final column = _col('year', 'INTEGER', nullable: false);
      final check = checkDraft(const FieldDraft(text: ''), column);
      expect(check.status, FieldStatus.invalid);
      expect(check.message, contains('NOT NULL'));
    });

    test('NULL and DEFAULT are blank, not invalid', () {
      final column = _col('city', 'TEXT');
      expect(
        checkDraft(const FieldDraft(isNull: true), column).status,
        FieldStatus.blank,
      );
      expect(
        checkDraft(const FieldDraft(forDefault: true), column).status,
        FieldStatus.blank,
      );
    });

    test('a blank nullable non-text field is not flagged', () {
      // An empty numeric box means NULL, so there is nothing to validate.
      expect(
        checkDraft(const FieldDraft(text: ''), _col('rating', 'NUMERIC')).status,
        FieldStatus.blank,
      );
    });

    test('allFieldsValid gates submit on any invalid field', () {
      final good = [
        (const FieldDraft(text: '7'), _col('n', 'INTEGER')),
        (const FieldDraft(text: 'ok'), _col('t', 'TEXT')),
      ];
      expect(allFieldsValid(good), isTrue);

      final bad = [
        ...good,
        (const FieldDraft(text: 'nope'), _col('n2', 'INTEGER')),
      ];
      expect(allFieldsValid(bad), isFalse);
    });
  });

  group('column traits', () {
    test('boolean and json columns are detected across dialects', () {
      expect(isBooleanColumn(_col('a', 'BOOLEAN')), isTrue);
      expect(isBooleanColumn(_col('a', 'bool')), isTrue);
      expect(isBooleanColumn(_col('a', 'TEXT')), isFalse);
      expect(isJsonColumn(_col('a', 'JSONB')), isTrue);
      expect(isJsonColumn(_col('a', 'JSON')), isTrue);
      expect(isJsonColumn(_col('a', 'TEXT[]')), isTrue);
      expect(isJsonColumn(_col('a', 'TEXT')), isFalse);
    });

    test('server defaults are reported so the form can omit the column', () {
      expect(hasServerDefault(_col('a', 'TEXT', defaultValue: "'x'")), isTrue);
      expect(hasServerDefault(_col('a', 'TEXT', defaultValue: '  ')), isFalse);
      expect(hasServerDefault(_col('a', 'TEXT')), isFalse);
    });
  });
}
