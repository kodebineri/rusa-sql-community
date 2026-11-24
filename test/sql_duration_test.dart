// Unit tests for the execution-time formatter used by the rows view, the
// query bar and the Query/SQL tab results.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/utils/sql_duration.dart';

void main() {
  test('sub-millisecond timings are shown in microseconds', () {
    expect(formatExecutionTime(0.012), '12 µs');
    expect(formatExecutionTime(0.6), '600 µs');
  });

  test('millisecond timings keep useful precision', () {
    expect(formatExecutionTime(1.0), '1.0 ms');
    expect(formatExecutionTime(12.34), '12 ms');
    expect(formatExecutionTime(999.4), '999 ms');
  });

  test('slow queries switch to seconds', () {
    expect(formatExecutionTime(1500), '1.50 s');
  });

  test('a missing measurement never renders as a broken timer', () {
    expect(formatExecutionTime(0), '0 ms');
    expect(formatExecutionTime(-1), '0 ms');
    expect(formatExecutionTime(double.nan), '0 ms');
  });
}
