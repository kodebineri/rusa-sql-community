import 'database_engine.dart';
import 'sample_sql_engine.dart';

/// The engine the UI reads from.
///
/// Defaults to the bundled sample engine and is swapped to a live PostgreSQL
/// or MySQL service when the user connects. Widgets must call `setState`
/// after an async load/mutation so the tree rebuilds against the new mirror.
SqlEngine databaseEngine = SampleSqlEngine.instance;
