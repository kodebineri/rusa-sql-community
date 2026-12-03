import 'dart:convert';

import '../models/sql_models.dart';
import 'sql_row_template.dart';

/// Result of turning one form field into a column value.
///
/// [include] is false when the column must be left out of the statement
/// entirely, so the server applies its own `DEFAULT` (on insert) or keeps the
/// stored value (on update). [error] is a user-facing message.
typedef ParsedField = ({bool include, Object? value, String? error});

const ParsedField _omitted = (include: false, value: null, error: null);

/// Renders a stored value as the text shown in the form field.
///
/// A `null` renders as empty text; callers pair this with [FieldDraft.isNull]
/// so NULL and `''` stay distinguishable in the UI.
///
/// [type] comes from [SqlColumn.type] so json/array values are shown as JSON
/// rather than Dart's `toString()` (`{display_name: Maya Lin}`), and timestamps
/// keep their ISO-8601 form instead of a locale-shaped rendering.
String formatFieldValue(Object? value, {String type = ''}) {
  if (value == null) return '';
  if (value is String) return value;
  if (value is bool) return value ? 'true' : 'false';
  if (value is num) return '$value';
  if (value is DateTime) return value.toUtc().toIso8601String();
  if (value is List || value is Map) {
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return value.toString();
    }
  }
  return value.toString();
}

/// What one form field currently holds.
///
/// This is the distinction the JSON editor could not express: an empty text
/// box and a `NULL` value are different states. [text] is the typed value,
/// [isNull] is an explicit NULL set by the user, and [forDefault] means "leave
/// this column out so the server's `DEFAULT` applies".
///
/// Precedence is `forDefault` → `isNull` → `text`.
class FieldDraft {
  const FieldDraft({
    this.text = '',
    this.isNull = false,
    this.forDefault = false,
  });

  /// A field holding [value], preserving NULL distinctly from `''`.
  factory FieldDraft.fromValue(
    Object? value, {
    required bool isDefault,
  }) {
    if (value == null) {
      return isDefault
          ? const FieldDraft(forDefault: true)
          : const FieldDraft(isNull: true);
    }
    return FieldDraft(text: formatFieldValue(value));
  }

  /// Text in the input box. Ignored while [isNull] or [forDefault] is set.
  final String text;

  /// The user set this column to `NULL`.
  final bool isNull;

  /// The user chose to let the column's `DEFAULT` apply (insert only).
  final bool forDefault;

  /// True when the field shows no typed text: NULL or default.
  bool get isBlank => isNull || forDefault;

  /// Returns a copy carrying the input box's current text.
  ///
  /// The NULL/DEFAULT flags are preserved: [parseDraft] gives them precedence
  /// over [text], so typed text never resurrects a value the user cleared.
  FieldDraft withText(String value) =>
      FieldDraft(text: value, isNull: isNull, forDefault: forDefault);

  FieldDraft setNull(bool value) =>
      FieldDraft(text: text, isNull: value, forDefault: forDefault);

  FieldDraft setDefault(bool value) =>
      FieldDraft(text: text, isNull: isNull, forDefault: value);

  /// Short label for the field's state chip.
  String get stateLabel {
    if (forDefault) return 'DEFAULT';
    if (isNull) return 'NULL';
    return '';
  }
}

/// The live validation state of one form field.
///
/// Drives the status icon in the row editor: a check when the typed value can
/// be stored in the column, an alert when it cannot, and nothing when the field
/// is deliberately blank (NULL / DEFAULT / an empty nullable value).
enum FieldStatus {
  /// A value was entered and it parses into the column's type.
  valid,

  /// The text cannot be stored in this column (wrong datatype, malformed JSON,
  /// NULL where the column forbids it, or a required field left empty).
  invalid,

  /// Intentionally empty, so there is nothing to validate.
  blank,
}

/// Result of validating one field: the [status] plus a human-readable
/// [message] (only set when the status is [FieldStatus.invalid]).
typedef FieldCheck = ({FieldStatus status, String? message});

const FieldCheck blankFieldCheck = (status: FieldStatus.blank, message: null);
const FieldCheck _validCheck = (status: FieldStatus.valid, message: null);

/// Validates a field without writing anything, for the live status icon.
///
/// Unlike [parseDraft] this is purely diagnostic: it reports *why* the text
/// would be rejected so the modal can show it beside the input.
FieldCheck checkDraft(FieldDraft draft, SqlColumn column) {
  if (draft.forDefault || draft.isNull) return blankFieldCheck;

  final text = draft.text;
  if (text.trim().isEmpty) {
    // An empty string is a real value for a text column, but an empty box in a
    // nullable column means NULL — neither is an error to flag.
    if (_isTextType(_normalizedBaseType(column.type))) return _validCheck;
    if (column.nullable) return blankFieldCheck;
    return (
      status: FieldStatus.invalid,
      message: '"${column.name}" is NOT NULL; enter a value.',
    );
  }

  final parsed = parseFieldValue(text, column);
  if (parsed.error != null) {
    return (status: FieldStatus.invalid, message: parsed.error);
  }
  return _validCheck;
}

/// True when every field satisfies [checkDraft]; used to gate submit.
bool allFieldsValid(
  Iterable<(FieldDraft, SqlColumn)> fields,
) =>
    fields.every((entry) =>
        checkDraft(entry.$1, entry.$2).status != FieldStatus.invalid);

/// True when the column should be edited as a checkbox rather than a text box.
bool isBooleanColumn(SqlColumn column) {
  final base = _normalizedBaseType(column.type);
  return base == 'bool' || base == 'boolean';
}

/// True when the column holds structured JSON, which is edited as text but
/// needs to be parsed back into a List/Map.
bool isJsonColumn(SqlColumn column) {
  final base = _normalizedBaseType(column.type);
  return base.contains('json') || _isArrayType(column.type);
}

/// True when a column is filled by the server, so the form can offer DEFAULT.
///
/// A `DEFAULT`/sequence/identity column is omitted rather than guessed at; a
/// blank field for such a column must not send `NULL` over the server default.
bool hasServerDefault(SqlColumn column) {
  final value = column.defaultValue?.trim();
  return value != null && value.isNotEmpty;
}

/// Turns one field's [draft] into the value the engine will write.
///
/// The three blank states stay distinct:
/// * [FieldDraft.forDefault] omits the column so the server applies its
///   `DEFAULT` (`include: false`), even when the column is NOT NULL;
/// * [FieldDraft.isNull] sends `NULL`, and is rejected for a NOT NULL column
///   because the server would reject it anyway;
/// * typed text is parsed into the column's type. An empty string is a real
///   value for a text column, not a NULL.
ParsedField parseDraft(FieldDraft draft, SqlColumn column) {
  if (draft.forDefault) {
    if (!hasServerDefault(column) && !column.nullable) {
      return (
        include: false,
        value: null,
        error: column.hasDefault
            ? '"${column.name}" has no default; enter a value.'
            : '"${column.name}" has no default and is NOT NULL.',
      );
    }
    return _omitted;
  }

  if (draft.isNull) {
    if (!column.nullable) {
      return (
        include: false,
        value: null,
        error: '"${column.name}" is NOT NULL and cannot be set to NULL.',
      );
    }
    return (include: true, value: null, error: null);
  }

  return parseFieldValue(draft.text, column);
}

/// Parses typed [text] into the column's type.
///
/// An empty string is a real value for a text column (`''` is not `NULL`); the
/// NULL toggle in the form is the only way to send `NULL`. For any other type
/// an empty box means "nothing" and becomes `NULL` when the column allows it,
/// and an error otherwise. Use [parseDraft] when the user's NULL/DEFAULT
/// choice matters.
ParsedField parseFieldValue(String text, SqlColumn column) {
  final trimmed = text.trim();
  final base = _normalizedBaseType(column.type);

  if (trimmed.isEmpty) {
    // Keep the user's spacing but never send NULL for a text box they cleared:
    // '' and NULL are different values and the form has an explicit NULL chip.
    if (_isTextType(base)) return (include: true, value: text, error: null);
    if (column.nullable) return (include: true, value: null, error: null);
    return (
      include: false,
      value: null,
      error: '"${column.name}" is NOT NULL and has no default; enter a value.',
    );
  }

  if (isJsonColumn(column)) {
    try {
      final decoded = jsonDecode(trimmed);
      if (_isArrayType(column.type) && decoded is! List) {
        return (
          include: false,
          value: null,
          error: '"${column.name}" expects a JSON array, e.g. ["a", "b"].',
        );
      }
      return (include: true, value: decoded, error: null);
    } catch (_) {
      return (
        include: false,
        value: null,
        error: '"${column.name}" is not valid JSON.',
      );
    }
  }

  if (isBooleanColumn(column)) {
    final parsed = _parseBool(trimmed);
    if (parsed == null) {
      return (
        include: false,
        value: null,
        error: '"${column.name}" is a boolean; use true or false.',
      );
    }
    return (include: true, value: parsed, error: null);
  }

  if (isIntegerType(base)) {
    final parsed = int.tryParse(trimmed);
    if (parsed == null) {
      return (
        include: false,
        value: null,
        error: '"${column.name}" expects a whole number.',
      );
    }
    return (include: true, value: parsed, error: null);
  }

  if (_isDecimalType(base)) {
    final parsed = num.tryParse(trimmed);
    if (parsed == null) {
      return (
        include: false,
        value: null,
        error: '"${column.name}" expects a number.',
      );
    }
    return (include: true, value: parsed, error: null);
  }

  // TEXT/VARCHAR/DATE/TIMESTAMP/UUID and anything unrecognised stay strings:
  // the server validates them and reports the real driver error.
  return (include: true, value: text, error: null);
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

bool? _parseBool(String text) {
  switch (text.toLowerCase()) {
    case 'true':
    case 't':
    case 'yes':
    case 'y':
    case '1':
      return true;
    case 'false':
    case 'f':
    case 'no':
    case 'n':
    case '0':
      return false;
  }
  return null;
}

const Set<String> _textTypes = <String>{
  'text',
  'varchar',
  'char',
  'character',
  'character varying',
  'nvarchar',
  'nchar',
  'string',
  'citext',
  'clob',
  'enum',
};

const Set<String> _decimalTypeNames = <String>{
  'numeric',
  'decimal',
  'dec',
  'real',
  'float',
  'float4',
  'float8',
  'double',
  'double precision',
  'money',
};

bool _isTextType(String base) => _textTypes.contains(base);

bool _isDecimalType(String base) =>
    _decimalTypeNames.contains(base) || base.contains('decimal');

bool _isArrayType(String type) {
  final value = type.trim().toLowerCase();
  return value.endsWith('[]') ||
      value.startsWith('array') ||
      value.endsWith(' array');
}

/// Lowercases [type] and drops any length/precision clause so
/// `VARCHAR(255)` and `NUMERIC(10,2)` compare against their base names.
String _normalizedBaseType(String type) {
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
