// Tests for the loading-vs-empty distinction across the table tabs.
//
// A live table enters the mirror as soon as its *name* is known, with
// `metadataLoaded: false` and empty lists; the catalogue follows. These tests
// pin that the UI shows a loading state for the first case and an empty state
// only for the second, so a slow server never looks like an empty table.

import 'package:flutter_test/flutter_test.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/widgets/views/indexes_view.dart';
import 'package:rusa_sql/widgets/views/partitions_view.dart';
import 'package:rusa_sql/widgets/views/relations_view.dart';
import 'package:rusa_sql/widgets/views/structure_view.dart';
import 'package:rusa_sql/widgets/views/tab_status_views.dart';
import 'package:rusa_sql/widgets/views/triggers_view.dart';

import 'support/tab_frame.dart';

SqlTable _table({required bool metadataLoaded, bool isLoading = false}) {
  return SqlTable(
    name: 'orders',
    schemaName: 'public',
    primaryKey: 'id',
    metadataLoaded: metadataLoaded,
    isLoading: isLoading,
    columns: const <SqlColumn>[
      SqlColumn(name: 'id', type: 'TEXT', isPrimaryKey: true),
    ],
  );
}

void main() {
  group('metadata still loading', () {
    testWidgets('structure shows a loading state, not "No columns"', (
      tester,
    ) async {
      await pumpTab(
        tester,
        StructureView(table: _table(metadataLoaded: false)),
      );
      expect(find.byType(TabLoadingState), findsOneWidget);
      expect(find.text('Loading columns…'), findsOneWidget);
      expect(find.textContaining('No columns reported'), findsNothing);
    });

    testWidgets('indexes shows a loading state, not "No indexes"', (
      tester,
    ) async {
      await pumpTab(tester, IndexesView(table: _table(metadataLoaded: false), onCreateIndex: () {}, onDropIndex: (_) {}));
      expect(find.byType(TabLoadingState), findsOneWidget);
      expect(find.text('Loading indexes…'), findsOneWidget);
      expect(find.textContaining('No indexes'), findsNothing);
    });

    testWidgets('relations shows a loading state, not "No relations"', (
      tester,
    ) async {
      await pumpTab(
        tester,
        RelationsView(table: _table(metadataLoaded: false)),
      );
      expect(find.byType(TabLoadingState), findsOneWidget);
      expect(find.text('Loading foreign keys…'), findsOneWidget);
      expect(find.textContaining('No relations'), findsNothing);
    });

    testWidgets('triggers shows a loading state, not "No triggers"', (
      tester,
    ) async {
      await pumpTab(
        tester,
        TriggersView(table: _table(metadataLoaded: false)),
      );
      expect(find.byType(TabLoadingState), findsOneWidget);
      expect(find.text('Loading triggers…'), findsOneWidget);
      expect(find.textContaining('No triggers'), findsNothing);
    });

    testWidgets('partitions shows a loading state, not "No partitions"', (
      tester,
    ) async {
      await pumpTab(
        tester,
        PartitionsView(table: _table(metadataLoaded: false), onCreatePartition: () {}, onRenamePartition: (_) {}, onDropPartition: (_) {}),
      );
      expect(find.byType(TabLoadingState), findsOneWidget);
      expect(find.text('Loading partitions…'), findsOneWidget);
      expect(find.textContaining('No partitions'), findsNothing);
    });
  });

  group('metadata loaded and genuinely empty', () {
    testWidgets('structure says there are no columns', (tester) async {
      final table = SqlTable(
        name: 'orders',
        schemaName: 'public',
        metadataLoaded: true,
        columns: const <SqlColumn>[],
      );
      await pumpTab(tester, StructureView(table: table));
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.byType(TabEmptyState), findsOneWidget);
      expect(find.textContaining('No columns reported'), findsOneWidget);
    });

    testWidgets('indexes says there are no indexes', (tester) async {
      await pumpTab(tester, IndexesView(table: _table(metadataLoaded: true), onCreateIndex: () {}, onDropIndex: (_) {}));
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.byType(TabEmptyState), findsOneWidget);
      expect(find.textContaining('No indexes'), findsOneWidget);
    });

    testWidgets('relations says there are no foreign keys', (tester) async {
      await pumpTab(tester, RelationsView(table: _table(metadataLoaded: true)));
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.textContaining('No relations'), findsOneWidget);
    });

    testWidgets('triggers says there are none', (tester) async {
      await pumpTab(tester, TriggersView(table: _table(metadataLoaded: true)));
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.textContaining('No triggers'), findsOneWidget);
    });

    testWidgets('partitions says the table is not partitioned', (tester) async {
      await pumpTab(
        tester,
        PartitionsView(table: _table(metadataLoaded: true), onCreatePartition: () {}, onRenamePartition: (_) {}, onDropPartition: (_) {}),
      );
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.textContaining('No partitions'), findsOneWidget);
    });
  });

  group('loaded data wins over both states', () {
    testWidgets('an index row renders and neither placeholder shows', (
      tester,
    ) async {
      final table = SqlTable(
        name: 'orders',
        schemaName: 'public',
        metadataLoaded: true,
        indexes: const <SqlIndex>[
          SqlIndex(name: 'orders_pkey', columns: ['id'], primary: true),
        ],
      );
      await pumpTab(tester, IndexesView(table: table, onCreateIndex: () {}, onDropIndex: (_) {}));
      expect(find.text('orders_pkey'), findsOneWidget);
      expect(find.byType(TabLoadingState), findsNothing);
      expect(find.byType(TabEmptyState), findsNothing);
    });
  });
}
