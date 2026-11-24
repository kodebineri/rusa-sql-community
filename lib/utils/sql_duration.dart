/// Formatting for query execution times.
library;

/// Formats a duration in milliseconds for the compact status readouts.
///
/// Sub-millisecond work (sample data, tiny result sets) used to print as
/// `0.0 ms`, which looks like the timer was broken. Microseconds are shown
/// instead so every measurement is meaningful.
String formatExecutionTime(double milliseconds) {
  if (milliseconds.isNaN || milliseconds <= 0) return '0 ms';
  if (milliseconds >= 1000) {
    return '${(milliseconds / 1000).toStringAsFixed(2)} s';
  }
  if (milliseconds >= 10) return '${milliseconds.round()} ms';
  if (milliseconds >= 1) return '${milliseconds.toStringAsFixed(1)} ms';
  return '${(milliseconds * 1000).round()} µs';
}
