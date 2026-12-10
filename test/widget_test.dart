// Widget tests for the SQL-era Rusa app shell and its supporting views.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride, TargetPlatform;
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rusa_sql/app_info.dart';
import 'package:rusa_sql/main.dart';
import 'package:rusa_sql/icons/compass_svg_icons.dart';
import 'package:rusa_sql/models/sql_models.dart';
import 'package:rusa_sql/services/app_preferences.dart';
import 'package:rusa_sql/services/database_engine.dart';
import 'package:rusa_sql/services/export_share.dart';
import 'package:rusa_sql/services/sql_engine.dart';
import 'package:rusa_sql/theme/compass_density.dart';
import 'package:rusa_sql/theme/compass_theme.dart';
import 'package:rusa_sql/theme/compass_theme_presets.dart';
import 'package:rusa_sql/services/row_exporter.dart';
import 'package:rusa_sql/services/sample_sql_engine.dart';
import 'package:rusa_sql/utils/sql_result_limit.dart';
import 'package:rusa_sql/utils/sql_syntax_text_controller.dart';
import 'package:rusa_sql/widgets/collection_tab_bar.dart';
import 'package:rusa_sql/widgets/compass_icon_button.dart';
import 'package:rusa_sql/widgets/compass_progress_bar.dart';
import 'package:rusa_sql/widgets/compass_query_bar.dart';
import 'package:rusa_sql/widgets/compass_selectable_text.dart';
import 'package:rusa_sql/widgets/compass_sidebar.dart';
import 'package:rusa_sql/widgets/compass_text_menu.dart';
import 'package:rusa_sql/widgets/compass_hover.dart';
import 'package:rusa_sql/widgets/modals/about_modal.dart';
import 'package:rusa_sql/widgets/modals/compass_action_sheet.dart';
import 'package:rusa_sql/widgets/modals/compass_modal.dart';
import 'package:rusa_sql/widgets/modals/column_modal.dart';
import 'package:rusa_sql/widgets/modals/column_sql_confirmation_modal.dart';
import 'package:rusa_sql/widgets/modals/connection_modal.dart';
import 'package:rusa_sql/widgets/modals/import_export_modal.dart';
import 'package:rusa_sql/widgets/modals/insert_document_modal.dart';
import 'package:rusa_sql/widgets/modals/drop_partition_modal.dart';
import 'package:rusa_sql/widgets/modals/onboarding_modal.dart';
import 'package:rusa_sql/widgets/modals/partition_modal.dart';
import 'package:rusa_sql/widgets/views/document_json_view.dart';
import 'package:rusa_sql/widgets/views/document_table_view.dart';
import 'package:rusa_sql/widgets/views/document_tree_view.dart';
import 'package:rusa_sql/widgets/views/indexes_view.dart';
import 'package:rusa_sql/widgets/views/partitions_view.dart';
import 'package:rusa_sql/widgets/views/relations_view.dart';
import 'package:rusa_sql/widgets/views/triggers_view.dart';
import 'package:rusa_sql/widgets/views/show_ddl_view.dart';
import 'package:rusa_sql/widgets/views/structure_view.dart';
import 'package:rusa_sql/widgets/views/aggregations_view.dart';

/// Taps the close icon of the returning-user connection popup. Safe to call
/// when the popup is already closed (e.g. on the first run).
Future<void> closeConnectionPopup(WidgetTester tester) async {
  // Let the stored EULA/onboarding flags load before looking at the overlays.
  await tester.pump();
  drainExceptions(tester);

  final closeIcon = find.descendant(
    of: find.byType(ConnectionModal),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is CompassSvg && widget.svgString == CompassSvgIcons.close,
    ),
  );
  if (closeIcon.evaluate().isEmpty) return;
  await tester.tap(closeIcon.first);
  await tester.pump();
  drainExceptions(tester);
}

void drainExceptions(WidgetTester tester) {
  for (var i = 0; i < 50 && tester.takeException() != null; i++) {}
}

Future<void> pumpFrame(WidgetTester tester, {Duration? duration}) async {
  await tester.pump(duration);
  drainExceptions(tester);
}

void desktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1920.0, 1080.0);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void phoneSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

Future<void> pumpApp(WidgetTester tester) async {
  // main() installs these shortcuts; include them so bare EditableText fields
  // behave exactly as they do in the running app.
  await tester.pumpWidget(
    const DefaultTextEditingShortcuts(child: CompassApp()),
  );
  await pumpFrame(tester);
}

/// A bounded frame for isolated widgets, with the touch density profile and an
/// Overlay for the hand-rolled text-selection menu / modal positioning.
Widget isolatedFrame(
  Widget child, {
  required Size size,
  bool scrollable = true,
  bool positioned = false,
  EdgeInsets viewInsets = EdgeInsets.zero,
  double textScale = 1.0,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (context) => CompassDensity.forWidth(
            width: size.width,
            touchDevice: true,
            child: MediaQuery(
              data: MediaQueryData(
                size: size,
                viewInsets: viewInsets,
                textScaler: TextScaler.linear(textScale),
              ),
              child: CompassTheme(
                variant: CompassThemeVariant.defaultVariant,
                child: Stack(
                  children: <Widget>[
                    if (scrollable)
                      SizedBox.expand(
                        child: SingleChildScrollView(child: child),
                      )
                    else if (positioned)
                      // ConnectionModal owns a Positioned.fill overlay, so it
                      // must be a direct Stack child.
                      child
                    else
                      SizedBox.expand(child: child),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Widget queryBarFrame({
  required SqlQueryOptions options,
  required ValueChanged<SqlQueryOptions> onChangeOptions,
  required VoidCallback onExecute,
  bool isOptionsExpanded = false,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (context) => CompassDensity.forWidth(
            width: 1200.0,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(1200.0, 700.0)),
              child: CompassTheme(
                variant: CompassThemeVariant.defaultVariant,
                child: CompassQueryBar(
                  options: options,
                  onChangeOptions: onChangeOptions,
                  onExecute: onExecute,
                  onReset: () {},
                  isOptionsExpanded: isOptionsExpanded,
                  onToggleOptions: (_) {},
                  onOpenOverflow: () {},
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Stand-in for a live server: `executeSql` pages a synthetic 450-row result
/// exactly like the PostgreSQL/MySQL/SQL Server services do.
class _PagingEngine extends SampleSqlEngine {
  _PagingEngine({this.withLookAhead = true}) {
    seedSampleData();
  }

  /// When false the engine returns exactly the cap and never the extra
  /// look-ahead row, like a driver that does not honour `LIMIT cap + 1`.
  final bool withLookAhead;
  final List<int> offsets = <int>[];

  @override
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  }) async {
    final start = offset ?? 0;
    offsets.add(start);
    final cap = maxRows ?? 450;
    final all = <SqlRow>[
      for (var i = 0; i < 450; i++)
        SqlRow('r$i', <String, dynamic>{'id': 'r$i'}),
    ];
    return pagedQueryResult(
      fetched: all.skip(start).take(withLookAhead ? cap + 1 : cap).toList(),
      columns: const <SqlColumn>[SqlColumn(name: 'id', type: 'TEXT')],
      capped: maxRows != null,
      rowCap: cap,
      offset: start,
    );
  }
}

/// Live-style engine whose uncapped (`maxRows == null`) execution blocks until
/// [releaseExport], so a test can observe the export progress bar.
class _SlowExportEngine extends SampleSqlEngine {
  _SlowExportEngine() {
    seedSampleData();
  }

  Completer<void>? _gate;

  void releaseExport() => _gate?.complete();

  @override
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  }) async {
    if (maxRows == null) {
      _gate ??= Completer<void>();
      await _gate!.future;
    }
    return super.executeSql(
      sql,
      db: db,
      schema: schema,
      maxRows: maxRows,
      offset: offset,
    );
  }
}

/// Import engine that pauses mid-batch so the dialog's progress bar can be
/// observed while the write is still in flight.
class _GatedImportEngine extends SampleSqlEngine {
  _GatedImportEngine() {
    seedSampleData();
  }

  final Completer<void> _gate = Completer<void>();

  void releaseImport() => _gate.complete();

  @override
  Future<SqlImportResult> importRows(
    String db,
    String schema,
    String table,
    List<Map<String, dynamic>> rows, {
    SqlImportMode mode = SqlImportMode.append,
    SqlImportConflict conflict = SqlImportConflict.keepLast,
    SqlImportProgressCallback? onProgress,
  }) async {
    onProgress?.call(1, rows.length);
    await _gate.future;
    onProgress?.call(rows.length, rows.length);
    return SqlImportResult(written: rows.length);
  }
}

/// Host that can change the sidebar's selected schema without replacing the
/// sidebar's Element, so `didUpdateWidget` (and its auto-expand) is exercised.
class _SidebarHost extends StatefulWidget {
  const _SidebarHost({
    super.key,
    required this.databases,
    this.onExpandDatabase,
  });

  final List<SqlDatabase> databases;
  final Future<void> Function(String db)? onExpandDatabase;

  @override
  State<_SidebarHost> createState() => _SidebarHostState();
}

class _SidebarHostState extends State<_SidebarHost> {
  String? _selectedSchema;

  void selectSchema(String? schema) => setState(() => _selectedSchema = schema);

  @override
  Widget build(BuildContext context) {
    return CompassSidebar(
      databases: widget.databases,
      selectedDb: 'staging',
      selectedSchema: _selectedSchema,
      selectedTable: null,
      onOpenTable: (_, __, ___) {},
      onExpandDatabase: widget.onExpandDatabase,
      onRefresh: () {},
    );
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AppPreferences.eulaAcceptedKey: true,
    });
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await databaseEngine.reload();
  });

  tearDown(() async {
    await databaseEngine.reload();
  });

  test('AboutModal.appVersion mirrors pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*(\S+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml must declare a version');

    final declared = match!.group(1)!;
    final parts = declared.split('+');
    expect(AppInfo.version, parts.first);
    expect(AppInfo.buildNumber, parts.length > 1 ? parts[1] : '');
    expect(AboutModal.appVersion, declared);
  });

  testWidgets(
    'returning user boots with the SQL connection popup over sample data',
    (tester) async {
      desktopSurface(tester);
      await pumpApp(tester);

      expect(find.byType(CompassApp), findsOneWidget);
      expect(find.byType(ConnectionModal), findsOneWidget);
      expect(find.text('Connect to SQL Server'), findsOneWidget);
      expect(
        find.textContaining('PostgreSQL, MySQL / MariaDB and SQL Server'),
        findsWidgets,
      );
      expect(find.textContaining('MongoDB'), findsNothing);

      await closeConnectionPopup(tester);
      expect(find.byType(CompassSidebar), findsOneWidget);
      expect(find.byType(CompassQueryBar), findsOneWidget);
      expect(find.text('library'), findsWidgets);
      expect(find.text('books'), findsWidgets);
    },
  );

  testWidgets('connection dialog offers SQL dialects and saved SQL profiles', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);

    expect(find.text('SAVED CONNECTIONS (2)'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Local PostgreSQL',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == 'Local MySQL',
      ),
      findsOneWidget,
    );
    expect(find.text('PostgreSQL'), findsOneWidget);
    expect(find.text('MySQL / MariaDB'), findsOneWidget);
    expect(find.text('SQL Server'), findsWidgets);

    await tester.tap(find.text('MySQL / MariaDB'));
    await pumpFrame(tester);

    var uris = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map((field) => field.controller.text)
        .toList();
    expect(uris.any((uri) => uri.startsWith('mysql://')), isTrue);
    expect(uris.any((uri) => uri.contains('3306')), isTrue);

    await tester.tap(find.text('SQL Server'));
    await pumpFrame(tester);

    uris = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map((field) => field.controller.text)
        .toList();
    expect(uris.any((uri) => uri.startsWith('sqlserver://')), isTrue);
    expect(uris.any((uri) => uri.contains('1433')), isTrue);
    expect(uris.any((uri) => uri.contains('master')), isTrue);
  });

  testWidgets('boot state exposes seed tables and the first open tab', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    final tabBar = tester.widget<CollectionTabBar>(
      find.byType(CollectionTabBar),
    );
    expect(tabBar.tabs, hasLength(1));
    expect(tabBar.activeIndex, 0);
    expect(tabBar.tabs.single.tableName, 'books');

    final queryBar = tester.widget<CompassQueryBar>(
      find.byType(CompassQueryBar),
    );
    expect(queryBar.options.where, isEmpty);
    expect(queryBar.options.columns, '*');
    expect(queryBar.options.limit, 20);

    expect(find.text('social_networks'), findsWidgets);
    expect(find.text('users'), findsWidgets);
  });

  testWidgets('sidebar opens a second table tab', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('users').first);
    await pumpFrame(tester);

    final tabBar = tester.widget<CollectionTabBar>(
      find.byType(CollectionTabBar),
    );
    expect(tabBar.tabs, hasLength(2));
    expect(tabBar.activeIndex, 1);
    expect(tabBar.tabs.last.dbName, 'social_networks');
    expect(tabBar.tabs.last.tableName, 'users');
    expect(find.byType(DocumentTableView), findsOneWidget);
  });

  testWidgets('sidebar can be resized by dragging its right edge', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    final handle = find.bySemanticsLabel('Resize sidebar');
    expect(handle, findsOneWidget);

    final before = tester.getRect(find.byType(CompassSidebar)).width;
    // The drag recognizer consumes the first ~18 px as gesture slop.
    await tester.drag(handle, const Offset(60.0, 0.0));
    await pumpFrame(tester);
    final after = tester.getRect(find.byType(CompassSidebar)).width;

    expect(after, greaterThan(before + 30.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sidebar search hides non-matching tables and functions', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    final search = find.descendant(
      of: find.byType(CompassSidebar),
      matching: find.byType(EditableText),
    );
    // `find.text` also matches the search field's own content, so only count
    // real Text labels.
    Finder label(String text) => find.descendant(
          of: find.byType(CompassSidebar),
          matching: find.byWidgetPredicate(
            (widget) => widget is Text && widget.data == text,
          ),
        );

    await tester.enterText(search, 'users');
    await pumpFrame(tester);

    // Only `users` survives; its database/schema remain as ancestors.
    expect(label('users'), findsOneWidget);
    expect(label('posts'), findsNothing);
    expect(label('comments'), findsNothing);
    expect(label('books'), findsNothing);
    expect(label('publishers'), findsNothing);
    expect(label('library'), findsNothing);
    expect(label('social_networks'), findsOneWidget);
    expect(label('public'), findsOneWidget);

    // A function-only match keeps the function and hides the tables.
    await tester.enterText(search, 'search_books');
    await pumpFrame(tester);
    expect(label('search_books(needle text)'), findsOneWidget);
    expect(label('books'), findsNothing);
    expect(label('library'), findsOneWidget);
    expect(label('genres'), findsNothing);

    // Clearing the query restores the whole tree.
    await tester.enterText(search, '');
    await pumpFrame(tester);
    expect(label('books'), findsOneWidget);
    expect(label('users'), findsOneWidget);
    expect(label('posts'), findsOneWidget);
  });

  testWidgets('table without a primary key still offers Insert Row', (
    tester,
  ) async {
    await databaseEngine.createTable('library', 'public', 'no_pk');
    final table = databaseEngine.getTable('library', 'public', 'no_pk')!;
    table.primaryKey = '';
    expect(table.canEdit, isFalse);
    expect(table.canInsert, isTrue);
    await databaseEngine.createView(
      'library',
      'public',
      'read_only_view',
      'SELECT title FROM books',
    );

    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('no_pk').first);
    await pumpFrame(tester);
    // Row edit/delete need a row identity, but inserting a new row does not.
    expect(find.text('Insert Row'), findsOneWidget);
    expect(find.text('Rows Not Editable'), findsOneWidget);
    expect(find.text('Read-Only View'), findsNothing);

    // The insert actually works on a keyless table.
    await tester.tap(find.text('Insert Row').first);
    await pumpFrame(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(InsertDocumentModal),
        matching: find.byType(CompassPrimaryButton),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(table.hasPrimaryKey, isFalse);
    expect(table.rows, hasLength(1));
    expect(table.rows.first.data, isNotEmpty);

    await tester.tap(find.text('read_only_view').first);
    await pumpFrame(tester);
    // Views stay read-only: no insert affordance at all.
    expect(find.text('Read-Only View'), findsOneWidget);
    expect(find.text('Insert Row'), findsNothing);
    expect(find.text('Rows Not Editable'), findsNothing);
  });

  testWidgets('row form fits a 320 px phone and stays scrollable', (
    tester,
  ) async {
    const size = Size(320.0, 800.0);
    phoneSurface(tester, size);
    final table = databaseEngine.getTable('library', 'public', 'books')!;
    await tester.pumpWidget(
      isolatedFrame(
        InsertDocumentModal(
          isOpen: true,
          onClose: () {},
          onInsert: (_) => null,
          primaryKey: 'id',
          table: table,
        ),
        size: size,
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(InsertDocumentModal), findsOneWidget);
    // One field per books column, all inside the modal's scroll view.
    final fields = tester.widgetList<EditableText>(
      find.descendant(
        of: find.byType(InsertDocumentModal),
        matching: find.byType(EditableText),
      ),
    );
    expect(fields.length, table.columns.length);
  });

  testWidgets('Insert Row renders a form field per table column',
      (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('publishers').first);
    await pumpFrame(tester);

    await tester.tap(find.text('Insert Row').first);
    await pumpFrame(tester);

    // A form, not a JSON blob: one labelled field per `publishers` column.
    final modal = find.byType(InsertDocumentModal);
    expect(modal, findsOneWidget);
    expect(
      find.descendant(of: modal, matching: find.text('ROW VALUES (JSON)')),
      findsNothing,
    );
    for (final column in const ['name', 'city', 'country', 'founded_year']) {
      expect(
        find.descendant(of: modal, matching: find.text(column)),
        findsWidgets,
        reason: column,
      );
    }
    // Column names the table does not have must not appear as fields.
    for (final foreign in const ['title', 'status', 'created_at']) {
      expect(
        find.descendant(of: modal, matching: find.text(foreign)),
        findsNothing,
        reason: foreign,
      );
    }

    // Typing into the form fields and submitting writes those columns.
    final inputs = tester
        .widgetList<EditableText>(
          find.descendant(of: modal, matching: find.byType(EditableText)),
        )
        .toList();
    expect(inputs, hasLength(5)); // id, name, city, country, founded_year
    await tester.enterText(
      find.descendant(of: modal, matching: find.byType(EditableText)).at(1),
      'Test Press',
    );
    await tester.enterText(
      find.descendant(of: modal, matching: find.byType(EditableText)).at(2),
      'Jakarta',
    );
    await pumpFrame(tester);

    // The footer action is labelled "Insert Row", so tap it inside the modal.
    await tester.tap(
      find.descendant(of: modal, matching: find.byType(CompassPrimaryButton)),
    );
    await tester.pump();
    await tester.pump();

    final table = databaseEngine.getTable('library', 'public', 'publishers')!;
    final inserted = table.rows.first;
    expect(inserted.data['name'], 'Test Press');
    expect(inserted.data['city'], 'Jakarta');
    // 50 seeded publishers plus the one this form inserted.
    expect(table.rows, hasLength(51));
    // The form never invents columns the table does not have.
    final names = table.columns.map((column) => column.name).toList();
    expect(names, containsAll(<String>['name', 'city', 'country']));
    expect(names, isNot(contains('title')));
    expect(names, isNot(contains('status')));
    expect(names, isNot(contains('created_at')));
  });

  testWidgets('Edit Row opens the same form prefilled and saves changes', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('publishers').first);
    await pumpFrame(tester);

    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is CompassIconButton &&
                widget.semanticLabel == 'Edit row',
          )
          .first,
    );
    await pumpFrame(tester);

    final modal = find.byType(InsertDocumentModal);
    expect(modal, findsOneWidget);
    // The edit dialog is the form, not a JSON editor.
    expect(
      find.descendant(of: modal, matching: find.text('ROW VALUES (JSON)')),
      findsNothing,
    );
    expect(
      find.descendant(of: modal, matching: find.text('Edit Row')),
      findsOneWidget,
    );

    // The existing row's values are prefilled into the fields.
    final fields = tester
        .widgetList<EditableText>(
          find.descendant(of: modal, matching: find.byType(EditableText)),
        )
        .toList();
    final texts = fields.map((field) => field.controller.text).toList();
    final table = databaseEngine.getTable('library', 'public', 'publishers')!;
    final target = table.rows.first;
    expect(texts, contains(target.data['name'] as String));
    expect(texts, contains(target.data['city'] as String));

    // The primary key identifies the row, so it is read-only while editing.
    final keyField = fields.firstWhere(
      (field) => field.controller.text == target.id,
    );
    expect(keyField.readOnly, isTrue);

    // Change the city and save; the row is updated in place.
    final cityIndex = table.columns.indexWhere((c) => c.name == 'city');
    await tester.enterText(
      find.descendant(of: modal, matching: find.byType(EditableText)).at(
            // Field order follows the column order, offset by the JSON-free form.
            cityIndex,
          ),
      'Rotterdam',
    );
    await pumpFrame(tester);
    await tester.tap(
      find.descendant(of: modal, matching: find.byType(CompassPrimaryButton)),
    );
    await tester.pump();
    await tester.pump();

    final updated = table.rows.firstWhere((row) => row.id == target.id);
    expect(updated.data['city'], 'Rotterdam');
    // An update must not change the row count.
    expect(table.rows, hasLength(50));
  });

  testWidgets('edit form distinguishes NULL from an empty value',
      (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // Give `publishers` a nullable column with a NULL first row.
    final table = databaseEngine.getTable('library', 'public', 'publishers')!;
    await databaseEngine.applyColumnChange(
      'library',
      'public',
      'publishers',
      SqlColumnChange.add(
        const SqlColumn(name: 'notes', type: 'TEXT', nullable: true),
      ),
    );
    const targetId = '60c72b2f9b1d8b0015f8a010';
    table.rows.firstWhere((row) => row.id == targetId).data['notes'] = null;

    await tester.tap(find.text('publishers').first);
    await pumpFrame(tester);
    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is CompassIconButton &&
                widget.semanticLabel == 'Edit row',
          )
          .first,
    );
    await pumpFrame(tester);

    final modal = find.byType(InsertDocumentModal);
    // The NULL column starts as an explicit NULL, not a blank text box.
    expect(
      find.descendant(of: modal, matching: find.text('NULL — no value')),
      findsOneWidget,
    );

    // Clearing the NULL flag lets the user type, and '' is then saved as ''
    // rather than as NULL.
    await tester.tap(
      find.descendant(of: modal, matching: find.text('NULL')),
    );
    await pumpFrame(tester);
    expect(
      find.descendant(of: modal, matching: find.text('NULL — no value')),
      findsNothing,
    );

    const notesIndex = 5; // id, name, city, country, founded_year, notes
    await tester.enterText(
      find.descendant(of: modal, matching: find.byType(EditableText)).at(
            notesIndex,
          ),
      '',
    );
    await pumpFrame(tester);
    await tester.tap(
      find.descendant(of: modal, matching: find.byType(CompassPrimaryButton)),
    );
    await tester.pump();
    await tester.pump();

    var saved = table.rows.firstWhere((row) => row.id == targetId);
    expect(saved.data['notes'], '');
    expect(saved.data['notes'], isNotNull);

    // Setting NULL explicitly writes NULL back.
    await tester.tap(
      find
          .byWidgetPredicate(
            (widget) =>
                widget is CompassIconButton &&
                widget.semanticLabel == 'Edit row',
          )
          .first,
    );
    await pumpFrame(tester);
    final nullToggle = find.descendant(of: modal, matching: find.text('NULL'));
    await tester.ensureVisible(nullToggle);
    await pumpFrame(tester);
    await tester.tap(nullToggle);
    await pumpFrame(tester);
    // The control now reads as NULL, so submitting sends NULL.
    expect(
      find.descendant(of: modal, matching: find.text('NULL — no value')),
      findsOneWidget,
    );
    final saveButton = find.descendant(
      of: modal,
      matching: find.byType(CompassPrimaryButton),
    );
    await tester.ensureVisible(saveButton);
    await pumpFrame(tester);
    await tester.tap(saveButton);
    await tester.pump();
    await tester.pump();

    saved = table.rows.firstWhere((row) => row.id == targetId);
    expect(saved.data['notes'], isNull);
  });

  testWidgets('rows tab shows a loading state instead of an empty table', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // A live table whose rows are still in flight: no rows yet, loading set.
    databaseEngine.getTable('library', 'public', 'books')!
      ..rows.clear()
      ..isLoading = true;
    await tester.pump();

    await tester.tap(find.text('books').first);
    await pumpFrame(tester);

    // Not "No Rows Found": the table is being read, not empty. The query bar
    // also reports the in-flight query, so more than one caption is expected.
    expect(find.text('No Rows Found'), findsNothing);
    expect(find.textContaining('Loading rows'), findsWidgets);
  });

  testWidgets('row form flags a wrong datatype as you type', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('books').first);
    await pumpFrame(tester);
    await tester.tap(find.text('Insert Row').first);
    await pumpFrame(tester);

    final modal = find.byType(InsertDocumentModal);
    expect(modal, findsOneWidget);

    // `published_year` is INTEGER; find its field by walking the columns.
    final table = databaseEngine.getTable('library', 'public', 'books')!;
    final index =
        table.columns.indexWhere((column) => column.name == 'published_year');
    expect(index, greaterThanOrEqualTo(0));

    Finder fieldAt(int i) =>
        find.descendant(of: modal, matching: find.byType(EditableText)).at(i);

    // A number is accepted: no error styling and no inline message.
    await tester.enterText(fieldAt(index), '2026');
    await pumpFrame(tester);
    expect(find.textContaining('expects a whole number'), findsNothing);

    // Typing text into the integer column marks it wrong.
    await tester.enterText(fieldAt(index), 'nineteen');
    await pumpFrame(tester);
    expect(
      find.descendant(
        of: modal,
        matching: find.textContaining('expects a whole number'),
      ),
      findsOneWidget,
    );
    // The field also shows the error status icon, and the input border turns
    // red, so the problem is visible without reading the message.
    final invalidField = tester.widget<CompassInput>(
      find
          .descendant(
            of: modal,
            matching: find.byType(CompassInput),
          )
          .at(index),
    );
    expect(invalidField.hasError, isTrue);
    expect(
      find.descendant(
        of: modal,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CompassSvg &&
              widget.svgString == CompassSvgIcons.activity,
        ),
      ),
      findsWidgets,
    );

    // Clearing back to a valid value removes the message again.
    await tester.enterText(fieldAt(index), '1999');
    await pumpFrame(tester);
    expect(
      find.descendant(
        of: modal,
        matching: find.textContaining('expects a whole number'),
      ),
      findsNothing,
    );
  });

  testWidgets('rows tab honours a LIMIT typed into the options panel', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('books').first);
    await pumpFrame(tester);

    // Open the options panel, type a LIMIT, then press Find.
    await tester.tap(find.text('Options'));
    await pumpFrame(tester);
    final fields = find.descendant(
      of: find.byType(CompassQueryBar),
      matching: find.byType(EditableText),
    );
    expect(fields.evaluate().length, greaterThanOrEqualTo(4));
    await tester.enterText(fields.at(2), '0'); // OFFSET
    await pumpFrame(tester);
    await tester.enterText(fields.at(3), '5'); // LIMIT
    await pumpFrame(tester);

    // A real click on Find moves focus away from the LIMIT input first. Do the
    // same explicitly: this is the step that used to wipe the typed value.
    FocusManager.instance.primaryFocus?.unfocus();
    await pumpFrame(tester);

    await tester.tap(find.text('Find'));
    await tester.pumpAndSettle();

    // The pager reports the capped page: 5 rows out of the 50 seeded books.
    expect(find.text('1 – 5 of 50'), findsOneWidget);
  });

  testWidgets(
    'section tabs switch between rows, query, structure and indexes',
    (tester) async {
      desktopSurface(tester);
      await pumpApp(tester);
      await closeConnectionPopup(tester);

      expect(find.byType(DocumentTableView), findsOneWidget);
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey<String>('view-mode-table')))
            .dx,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey<String>('view-mode-json')))
              .dx,
        ),
      );
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey<String>('view-mode-json')))
            .dx,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey<String>('view-mode-tree')))
              .dx,
        ),
      );

      await tester.tap(find.text('Query'));
      await pumpFrame(tester);
      expect(find.byType(SqlQueryView), findsOneWidget);
      expect(find.text('Export Result'), findsOneWidget);
      expect(find.text('Save as View'), findsNothing);

      await tester.tap(find.text('Structure'));
      await pumpFrame(tester);
      expect(find.byType(StructureView), findsOneWidget);

      await tester.tap(find.text('Indexes'));
      await pumpFrame(tester);
      expect(find.byType(IndexesView), findsOneWidget);

      await tester.tap(find.text('Rows'));
      await pumpFrame(tester);
      expect(find.byType(DocumentTableView), findsOneWidget);
    },
  );

  testWidgets('query tab exports the last result set', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final exportButton = find.widgetWithText(
      CompassSecondaryButton,
      'Export Result',
    );
    expect(tester.widget<CompassSecondaryButton>(exportButton).onTap, isNull);

    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CompassSecondaryButton>(exportButton).onTap,
      isNotNull,
    );

    await tester.tap(exportButton);
    await pumpFrame(tester);

    // A scope confirmation comes first: page vs everything.
    expect(find.text('Current page'), findsOneWidget);
    expect(find.text('Everything'), findsOneWidget);
    expect(find.text('Export Table "books"'), findsNothing);

    await tester.tap(find.byKey(const Key('export-scope-page')));
    await pumpFrame(tester);
    expect(find.text('Export Result'), findsWidgets);
    expect(find.text('Export Table "books"'), findsNothing);
    expect(
      find.text('Will export the 50 currently matched rows.'),
      findsOneWidget,
    );
  });

  testWidgets('export everything re-runs the query without the page cap', (
    tester,
  ) async {
    desktopSurface(tester);
    await databaseEngine.createTable('library', 'public', 'export_all');
    final table = databaseEngine.getTable('library', 'public', 'export_all')!;
    for (var i = 0; i < 250; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SELECT * FROM export_all');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rows 1–200 of 250'), findsOneWidget);

    await tester.tap(
      find.widgetWithText(CompassSecondaryButton, 'Export Result'),
    );
    await pumpFrame(tester);

    await tester.tap(find.byKey(const Key('export-scope-all')));
    await tester.pumpAndSettle();

    // The export now holds every row, not just the 200-row page.
    expect(
      find.text('Will export the 250 currently matched rows.'),
      findsOneWidget,
    );
  });

  testWidgets('export everything shows progress while the query runs', (
    tester,
  ) async {
    desktopSurface(tester);
    final engine = _SlowExportEngine();
    engine.createTable('library', 'public', 'slow_export');
    final table = engine.getTable('library', 'public', 'slow_export')!;
    for (var i = 0; i < 250; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }
    final previous = databaseEngine;
    databaseEngine = engine;
    addTearDown(() => databaseEngine = previous);

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SELECT * FROM slow_export');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithText(CompassSecondaryButton, 'Export Result'),
    );
    await pumpFrame(tester);
    await tester.tap(find.byKey(const Key('export-scope-all')));
    await tester.pump();

    // The uncapped run is still in flight: the modal keeps a progress bar up.
    expect(find.byType(CompassProgressBar), findsOneWidget);
    expect(
      find.textContaining('without the page cap'),
      findsWidgets,
    );

    engine.releaseExport();
    await tester.pumpAndSettle();
    expect(find.byType(CompassProgressBar), findsNothing);
    expect(
      find.text('Will export the 250 currently matched rows.'),
      findsOneWidget,
    );
  });

  testWidgets('Auto Format lays the SQL out over several lines',
      (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(editor).controller.text,
      'SELECT * FROM "public"."books"',
    );

    await tester.enterText(
      editor,
      'select id, title, author from books where rating > 4 and copies > 0',
    );
    await pumpFrame(tester);

    await tester.tap(
      find.widgetWithText(CompassSecondaryButton, 'Auto Format'),
    );
    await pumpFrame(tester);

    expect(
      tester.widget<EditableText>(editor).controller.text,
      'select\n'
      '  id,\n'
      '  title,\n'
      '  author\n'
      'from books\n'
      'where rating > 4\n'
      '  and copies > 0',
    );
  });

  testWidgets('phone-width SQL toolbar lays its actions out as a 2x2 grid', (
    tester,
  ) async {
    const size = Size(360.0, 800.0);
    phoneSurface(tester, size);

    await tester.pumpWidget(
      isolatedFrame(
        SqlQueryView(
          db: 'library',
          schema: 'public',
          table: 'books',
          initialSql: 'SELECT * FROM books;',
          databases: const <String>['library', 'social_networks'],
          onSelectDatabase: (_) {},
          onResult: (_, __, ___) {},
          onExportResult: (_) {},
        ),
        size: size,
      ),
    );
    await pumpFrame(tester);
    expect(tester.takeException(), isNull);

    final autoFormat = tester.getRect(
      find.widgetWithText(CompassSecondaryButton, 'Auto Format'),
    );
    final copySql = tester.getRect(
      find.widgetWithText(CompassSecondaryButton, 'Copy SQL'),
    );
    // The compact label is shortened so it can't be ellipsized at large OS text
    // scales; the desktop row keeps "Export Result".
    final export = tester.getRect(
      find.widgetWithText(CompassSecondaryButton, 'Export'),
    );
    final run = tester.getRect(
      find.widgetWithText(CompassPrimaryButton, 'Run'),
    );

    // Row 1: Auto Format | Copy SQL. Row 2: Export | Run.
    expect(copySql.top, closeTo(autoFormat.top, 0.5));
    expect(copySql.width, closeTo(autoFormat.width, 0.5));
    expect(export.top, greaterThanOrEqualTo(autoFormat.bottom));
    expect(run.top, closeTo(export.top, 0.5));
    expect(run.width, closeTo(export.width, 0.5));
    expect(run.height, closeTo(export.height, 0.5));

    // Both rows share the same edges instead of wrapping ragged, and stay
    // inside the card.
    expect(export.left, closeTo(autoFormat.left, 0.5));
    expect(run.right, closeTo(copySql.right, 0.5));
    expect(autoFormat.left, greaterThanOrEqualTo(12.0));
    expect(run.right, lessThanOrEqualTo(size.width - 12.0));

    // Primary action and finger-sized targets.
    expect(run.height, greaterThanOrEqualTo(44.0));
    expect(autoFormat.height, greaterThanOrEqualTo(44.0));
  });

  testWidgets('rows view export asks for the current page or every row', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // The boot tab opens library.public.books: 50 rows, 20 per page.
    expect(find.text('1 \u2013 20 of 50'), findsOneWidget);

    await tester.tap(find.text('Export'));
    await pumpFrame(tester);

    expect(find.text('Export Rows'), findsOneWidget);
    expect(find.byKey(const Key('export-scope-page')), findsOneWidget);
    expect(find.byKey(const Key('export-scope-all')), findsOneWidget);
    expect(find.textContaining('shown in the table'), findsOneWidget);

    // Current page exports the 20 rows in the grid, not the whole table.
    await tester.tap(find.byKey(const Key('export-scope-page')));
    await pumpFrame(tester);
    expect(
      find.text('Will export the 20 currently matched rows.'),
      findsOneWidget,
    );
    expect(
      find.text('Export Table "books" (current page)'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(CompassSecondaryButton, 'Cancel'));
    await pumpFrame(tester);

    // Everything reads the whole table (the scope dialog says how many).
    await tester.tap(find.text('Export'));
    await pumpFrame(tester);
    await tester.tap(find.byKey(const Key('export-scope-all')));
    await tester.pumpAndSettle();

    expect(
      find.text('Will export the 50 currently matched rows.'),
      findsOneWidget,
    );
    expect(find.text('Export Table "books" (all rows)'), findsOneWidget);

    // A table export keeps the real table name, so SQL inserts target it.
    expect(find.textContaining('query_result'), findsNothing);
  });

  testWidgets('query tab pages through rows without loading the whole result', (
    tester,
  ) async {
    desktopSurface(tester);
    await databaseEngine.createTable('library', 'public', 'large');
    final table = databaseEngine.getTable('library', 'public', 'large')!;
    for (var i = 0; i < 250; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SELECT * FROM large');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();

    expect(find.text('Rows 1–200 of 250 · page 1'), findsOneWidget);
    final nextPage = find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton &&
          widget.semanticLabel == 'Next result page',
    );
    expect(tester.widget<CompassIconButton>(nextPage).onTap, isNotNull);

    await tester.tap(nextPage);
    await tester.pumpAndSettle();
    expect(find.text('Rows 201–250 of 250 · page 2'), findsOneWidget);
    expect(tester.widget<CompassIconButton>(nextPage).onTap, isNull);
  });

  testWidgets(
    'query tab navigates pages reported by a paging (live-style) engine',
    (tester) async {
      final live = _PagingEngine();
      final previous = databaseEngine;
      databaseEngine = live;
      addTearDown(() => databaseEngine = previous);

      desktopSurface(tester);
      await pumpApp(tester);
      await closeConnectionPopup(tester);
      await tester.tap(find.text('Query'));
      await pumpFrame(tester);

      final editor = find.descendant(
        of: find.byType(SqlQueryView),
        matching: find.byType(EditableText),
      );
      await tester.enterText(editor, 'SELECT * FROM paginated_view');
      await pumpFrame(tester);
      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();

      expect(live.offsets, <int>[0]);
      expect(find.text('Rows 1–200 of 201+ · page 1'), findsOneWidget);

      final nextPage = find.byWidgetPredicate(
        (widget) =>
            widget is CompassIconButton &&
            widget.semanticLabel == 'Next result page',
      );
      expect(tester.widget<CompassIconButton>(nextPage).onTap, isNotNull);
      await tester.tap(nextPage);
      await tester.pumpAndSettle();

      expect(live.offsets, <int>[0, 200]);
      expect(find.text('Rows 201–400 of 401+ · page 2'), findsOneWidget);
    },
  );

  testWidgets(
    'query tab still pages when the engine omits the look-ahead row',
    (tester) async {
      final live = _PagingEngine(withLookAhead: false);
      final previous = databaseEngine;
      databaseEngine = live;
      addTearDown(() => databaseEngine = previous);

      desktopSurface(tester);
      await pumpApp(tester);
      await closeConnectionPopup(tester);
      await tester.tap(find.text('Query'));
      await pumpFrame(tester);

      final editor = find.descendant(
        of: find.byType(SqlQueryView),
        matching: find.byType(EditableText),
      );
      await tester.enterText(editor, 'SELECT * FROM paginated_view');
      await pumpFrame(tester);
      await tester.tap(find.text('Run'));
      await tester.pumpAndSettle();

      // A full page of an inexact result must still be navigable.
      expect(find.text('Rows 1–200 of 200+ · page 1'), findsOneWidget);
      final nextPage = find.byWidgetPredicate(
        (widget) =>
            widget is CompassIconButton &&
            widget.semanticLabel == 'Next result page',
      );
      expect(tester.widget<CompassIconButton>(nextPage).onTap, isNotNull);

      await tester.tap(nextPage);
      await tester.pumpAndSettle();
      expect(live.offsets, <int>[0, 200]);
      expect(find.text('Rows 201–400 of 400+ · page 2'), findsOneWidget);

      await tester.tap(nextPage);
      await tester.pumpAndSettle();
      expect(find.text('Rows 401–450 of 450+ · page 3'), findsOneWidget);
      expect(tester.widget<CompassIconButton>(nextPage).onTap, isNull);

      final prevPage = find.byWidgetPredicate(
        (widget) =>
            widget is CompassIconButton &&
            widget.semanticLabel == 'Previous result page',
      );
      await tester.tap(prevPage);
      await tester.pumpAndSettle();
      expect(find.text('Rows 201–400 of 400+ · page 2'), findsOneWidget);
    },
  );

  testWidgets('query tab pages a SELECT that starts with a comment', (
    tester,
  ) async {
    desktopSurface(tester);
    await databaseEngine.createTable('library', 'public', 'commented_rows');
    final table =
        databaseEngine.getTable('library', 'public', 'commented_rows')!;
    for (var i = 0; i < 250; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(
      editor,
      '-- paging check\nSELECT * FROM commented_rows',
    );
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();

    expect(find.text('Rows 1–200 of 250 · page 1'), findsOneWidget);
    final nextPage = find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton &&
          widget.semanticLabel == 'Next result page',
    );
    await tester.tap(nextPage);
    await tester.pumpAndSettle();
    expect(find.text('Rows 201–250 of 250 · page 2'), findsOneWidget);
  });

  testWidgets('rows view pages through a table', (tester) async {
    desktopSurface(tester);
    await databaseEngine.createTable('library', 'public', 'paged_rows');
    final table = databaseEngine.getTable('library', 'public', 'paged_rows')!;
    for (var i = 0; i < 45; i++) {
      table.rows.add(SqlRow('r$i', <String, dynamic>{'id': 'r$i'}));
    }

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('paged_rows').first);
    await pumpFrame(tester);

    Finder pageButton(String label) => find.byWidgetPredicate(
          (widget) =>
              widget is CompassIconButton && widget.semanticLabel == label,
        );
    CompassIconButton nextButton() =>
        tester.widget<CompassIconButton>(pageButton('Next page'));
    CompassIconButton prevButton() =>
        tester.widget<CompassIconButton>(pageButton('Previous page'));

    expect(find.text('1 – 20 of 45'), findsOneWidget);
    expect(prevButton().onTap, isNull);

    await tester.tap(pageButton('Next page'));
    await pumpFrame(tester);
    expect(find.text('21 – 40 of 45'), findsOneWidget);

    await tester.tap(pageButton('Next page'));
    await pumpFrame(tester);
    expect(find.text('41 – 45 of 45'), findsOneWidget);
    expect(nextButton().onTap, isNull);

    await tester.tap(pageButton('Previous page'));
    await pumpFrame(tester);
    expect(find.text('21 – 40 of 45'), findsOneWidget);
    expect(nextButton().onTap, isNotNull);
  });

  testWidgets('structure changes show the ALTER SQL before executing', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Structure'));
    await pumpFrame(tester);

    await tester.tap(find.text('Add Column').first);
    await pumpFrame(tester);
    expect(
      find.descendant(
        of: find.byType(ColumnModal),
        matching: find.text('Column Name'),
      ),
      findsOneWidget,
    );

    final inputs = find.descendant(
      of: find.byType(ColumnModal),
      matching: find.byType(EditableText),
    );
    await tester.enterText(inputs.at(0), 'shelf');
    await tester.tap(find.byKey(const Key('column-type-dropdown')));
    await pumpFrame(tester);
    await tester.tap(find.text('VARCHAR(255)'));
    await pumpFrame(tester);
    await tester.enterText(inputs.at(1), "'main'");
    await tester.tap(find.text('Review SQL'));
    await pumpFrame(tester);

    expect(find.byType(ColumnSqlConfirmationModal), findsOneWidget);
    expect(
      find.text(
        'ALTER TABLE "public"."books" ADD COLUMN "shelf" VARCHAR(255) DEFAULT \'main\';',
      ),
      findsOneWidget,
    );
    expect(
      databaseEngine.getTable('library', 'public', 'books')!.column('shelf'),
      isNull,
    );

    await tester.tap(find.text('Execute SQL'));
    await pumpFrame(tester);
    expect(
      databaseEngine.getTable('library', 'public', 'books')!.column('shelf'),
      isNotNull,
    );
  });

  testWidgets('query bar commits SQL fragments only when the query is run', (
    tester,
  ) async {
    SqlQueryOptions? committed;
    var executions = 0;
    await tester.pumpWidget(
      queryBarFrame(
        options: const SqlQueryOptions(),
        onChangeOptions: (options) => committed = options,
        onExecute: () => executions++,
      ),
    );
    await pumpFrame(tester);

    final whereField = find.byType(EditableText);
    expect(
      tester.widget<EditableText>(whereField).controller,
      isA<SqlSyntaxTextController>(),
    );
    await tester.enterText(whereField, "author = 'Elena'");
    await pumpFrame(tester);
    expect(committed, isNull);
    expect(executions, 0);

    await tester.tap(find.text('Find'));
    await pumpFrame(tester);

    expect(committed, isNotNull);
    expect(committed!.where, "author = 'Elena'");
    expect(committed!.limit, 20);
    expect(executions, 1);
  });

  testWidgets('option fields keep the typed LIMIT and OFFSET on Find', (
    tester,
  ) async {
    SqlQueryOptions committed = const SqlQueryOptions();
    var executions = 0;
    await tester.pumpWidget(
      queryBarFrame(
        options: const SqlQueryOptions(),
        onChangeOptions: (options) => committed = options,
        onExecute: () => executions++,
        isOptionsExpanded: true,
      ),
    );
    await pumpFrame(tester);

    // ORDER BY / OFFSET / LIMIT, in that order inside the options panel.
    final offsets = find.byType(EditableText);
    expect(offsets.evaluate().length, greaterThanOrEqualTo(4));
    await tester.enterText(offsets.at(2), '40'); // OFFSET
    await pumpFrame(tester);
    await tester.enterText(offsets.at(3), '5'); // LIMIT
    await pumpFrame(tester);

    await tester.tap(find.text('Find'));
    await pumpFrame(tester);

    expect(executions, 1);
    expect(committed.limit, 5);
    expect(committed.offset, 40);
  });
  testWidgets('typed options survive the parent echoing them back', (
    tester,
  ) async {
    // Mirrors main.dart: onChangeOptions → setState, so new options are pushed
    // straight back into the bar. A rebuild must not reset a field the user is
    // still editing — that is what `_syncIfUnfocused` guards in
    // didUpdateWidget, as opposed to the blur listener that was removed.
    var committed = const SqlQueryOptions();
    Widget frame() => queryBarFrame(
          options: committed,
          onChangeOptions: (options) => committed = options,
          onExecute: () {},
          isOptionsExpanded: true,
        );

    await tester.pumpWidget(frame());
    await pumpFrame(tester);

    await tester.enterText(find.byType(EditableText).at(3), '5');
    await pumpFrame(tester);

    // Parent echoes the committed options back (still focused: the user is
    // mid-edit).
    await tester.pumpWidget(frame());
    await pumpFrame(tester);

    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).at(3))
          .controller
          .text,
      '5',
    );

    // And Find still commits it once focus leaves the field.
    await tester.tap(find.text('Find'));
    await pumpFrame(tester);
    expect(committed.limit, 5);
  });

  testWidgets('query options panel omits the COLUMNS field', (tester) async {
    await tester.pumpWidget(
      queryBarFrame(
        options: const SqlQueryOptions(),
        onChangeOptions: (_) {},
        onExecute: () {},
        isOptionsExpanded: true,
      ),
    );
    await pumpFrame(tester);

    expect(find.text('COLUMNS'), findsNothing);
    expect(find.text('ORDER BY'), findsOneWidget);
    expect(find.text('OFFSET'), findsOneWidget);
    expect(find.text('LIMIT'), findsOneWidget);
  });

  testWidgets('header theme menu switches the active palette', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    expect(
      tester.widgetList<CompassTheme>(find.byType(CompassTheme)).first.variant,
      CompassThemeVariant.defaultVariant,
    );

    await tester.tap(find.bySemanticsLabel('More menu'));
    await pumpFrame(tester);
    expect(find.text('DARK THEMES'), findsOneWidget);
    expect(find.text('LIGHT THEMES'), findsOneWidget);

    await tester.tap(find.text('Dracula'));
    await pumpFrame(tester);
    expect(
      tester.widgetList<CompassTheme>(find.byType(CompassTheme)).first.variant,
      CompassThemeVariant.dracula,
    );
  });

  testWidgets('phone action sheet opens a SQL tab', (tester) async {
    phoneSurface(tester, const Size(390.0, 800.0));

    await pumpApp(tester);
    await closeConnectionPopup(tester);

    final tabsBefore = tester
        .widget<CollectionTabBar>(
          find.byType(CollectionTabBar),
        )
        .tabs
        .length;

    await tester.tap(find.bySemanticsLabel('More actions'));
    await pumpFrame(tester);
    expect(find.byType(CompassActionSheet).first, findsOneWidget);
    expect(find.text('Open SQL tab'), findsOneWidget);

    await tester.tap(find.text('Open SQL tab'));
    await pumpFrame(tester);

    expect(find.byType(SqlQueryView), findsOneWidget);
    final tabBar = tester.widget<CollectionTabBar>(
      find.byType(CollectionTabBar),
    );
    expect(tabBar.tabs, hasLength(tabsBefore + 1));
    expect(tabBar.tabs.last.activeSection, 'sql');
  });

  testWidgets('header SQL button opens a Query tab with results', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('SQL'));
    await pumpFrame(tester);

    expect(find.byType(SqlQueryView), findsOneWidget);
    expect(find.textContaining('SQL Query —'), findsOneWidget);
    expect(find.text('Run'), findsOneWidget);
    expect(find.text('Results'), findsOneWidget);

    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rows 1–50 of 50'), findsOneWidget);
  });

  testWidgets('SQL tab opens with no table and switches database', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // Close every tab: the SQL button must still open a usable SQL tab.
    while (find.bySemanticsLabel('Close tab').evaluate().isNotEmpty) {
      await tester.tap(find.bySemanticsLabel('Close tab').first);
      await pumpFrame(tester);
    }
    expect(find.byType(CollectionTabBar), findsNothing);

    await tester.tap(find.text('SQL'));
    await pumpFrame(tester);

    expect(find.byType(SqlQueryView), findsOneWidget);
    // The tab opens against the first database even though no table was open.
    expect(find.textContaining('SQL Query — library.'), findsOneWidget);

    // Defaults to the first sidebar database.
    expect(
      find.descendant(
        of: find.byKey(const Key('sql-database-dropdown')),
        matching: find.text('library'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('sql-database-dropdown')));
    await pumpFrame(tester);
    expect(
        find.byKey(const Key('sql-database-option-library')), findsOneWidget);

    await tester.tap(
      find.byKey(const Key('sql-database-option-social_networks')),
    );
    await pumpFrame(tester);

    expect(
      find.descendant(
        of: find.byKey(const Key('sql-database-dropdown')),
        matching: find.text('social_networks'),
      ),
      findsOneWidget,
    );

    // The query now runs against the chosen database.
    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SHOW TABLES');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
    expect(find.text('users'), findsWidgets);
  });

  testWidgets('SQL tab renders when the database has no tables',
      (tester) async {
    final engine = SampleSqlEngine.seeded();
    final previous = databaseEngine;
    databaseEngine = engine;
    addTearDown(() => databaseEngine = previous);

    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // Close every tab, then leave the first database with no tables at all.
    while (find.bySemanticsLabel('Close tab').evaluate().isNotEmpty) {
      await tester.tap(find.bySemanticsLabel('Close tab').first);
      await pumpFrame(tester);
    }
    for (final schema in engine.getDatabase('library')!.schemaList) {
      schema.tables.clear();
    }

    await tester.tap(find.text('SQL'));
    await pumpFrame(tester);

    // A SQL tab needs only a database: no table placeholder.
    expect(find.text('Select a table to view data'), findsNothing);
    expect(find.byType(SqlQueryView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('sql-database-dropdown')),
        matching: find.text('library'),
      ),
      findsOneWidget,
    );

    // The editor is usable without a table.
    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SHOW TABLES');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.text('Results'), findsOneWidget);
  });

  testWidgets('SQL tab has no section tabs and keeps its query and result', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('SQL'));
    await pumpFrame(tester);
    expect(find.byType(SqlQueryView), findsOneWidget);

    // A SQL tab is only the editor + results: no per-table section tabs and no
    // rows query bar.
    for (final label in <String>[
      'Rows',
      'Structure',
      'Indexes',
      'Partitions',
      'Show DDL',
    ]) {
      expect(find.text(label), findsNothing, reason: '$label must be hidden');
    }
    expect(find.byType(CompassQueryBar), findsNothing);
    expect(find.text('Find'), findsNothing);

    final editor = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    await tester.enterText(editor, 'SELECT title FROM books');
    await pumpFrame(tester);
    await tester.tap(find.text('Run'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rows 1–50 of 50'), findsOneWidget);
    expect(find.byKey(const Key('sql-database-dropdown')), findsOneWidget);

    // Switch to the table tab, then back: the buffer and result survive.
    await tester.tap(
      find.descendant(
        of: find.byType(CollectionTabBar),
        matching: find.text('books'),
      ),
    );
    await pumpFrame(tester);
    expect(find.byType(SqlQueryView), findsNothing);
    expect(find.text('Structure'), findsOneWidget);

    // The table tab's Query section has no database picker.
    await tester.tap(find.text('Query'));
    await pumpFrame(tester);
    expect(find.byType(SqlQueryView), findsOneWidget);
    expect(find.byKey(const Key('sql-database-dropdown')), findsNothing);
    expect(find.textContaining('SQL Query — library.public.books'),
        findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(CollectionTabBar),
        matching: find.text('SQL'),
      ),
    );
    await pumpFrame(tester);

    expect(find.byType(SqlQueryView), findsOneWidget);
    final restored = find.descendant(
      of: find.byType(SqlQueryView),
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(restored).controller.text,
      'SELECT title FROM books',
    );
    expect(find.textContaining('Rows 1–50 of 50'), findsOneWidget);
    expect(find.text('Structure'), findsNothing);
  });

  testWidgets(
    'phone-width table, structure, index and partition views stay within the frame',
    (tester) async {
      const size = Size(320.0, 800.0);
      phoneSurface(tester, size);
      final books = databaseEngine.getTable('library', 'public', 'books')!;
      await tester.pumpWidget(
        isolatedFrame(
          Column(
            children: <Widget>[
              SizedBox(
                height: 260.0,
                child: DocumentTableView(
                  table: books,
                  rows: books.rows,
                  onEditRow: (_) {},
                  onDeleteRow: (_, __) {},
                ),
              ),
              SizedBox(
                height: 560.0,
                child: StructureView(
                  table: books,
                  onAddColumn: () {},
                  onEditColumn: (_) {},
                  onDeleteColumn: (_) {},
                ),
              ),
              SizedBox(
                height: 320.0,
                child: IndexesView(
                  table: books,
                  onCreateIndex: () {},
                  onDropIndex: (_) {},
                ),
              ),
              SizedBox(
                height: 320.0,
                child: RelationsView(table: books),
              ),
              SizedBox(
                height: 320.0,
                child: TriggersView(table: books),
              ),
              SizedBox(
                height: 320.0,
                child: PartitionsView(
                  table: books,
                  onCreatePartition: () {},
                  onRenamePartition: (_) {},
                  onDropPartition: (_) {},
                ),
              ),
            ],
          ),
          size: size,
        ),
      );
      await pumpFrame(tester);

      expect(find.byType(DocumentTableView), findsOneWidget);
      expect(find.byType(StructureView), findsOneWidget);
      expect(find.byType(IndexesView), findsOneWidget);
      expect(find.byType(RelationsView), findsOneWidget);
      expect(find.byType(TriggersView), findsOneWidget);
      expect(find.byType(PartitionsView), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('table view columns can be resized by dragging a divider', (
    tester,
  ) async {
    const size = Size(900.0, 600.0);
    desktopSurface(tester);
    final books = databaseEngine.getTable('library', 'public', 'books')!;
    await tester.pumpWidget(
      isolatedFrame(
        SizedBox(
          height: 360.0,
          child: DocumentTableView(
            table: books,
            rows: books.rows,
            onEditRow: (_) {},
            onDeleteRow: (_, __) {},
          ),
        ),
        size: size,
      ),
    );
    await pumpFrame(tester);

    final keys = books.columns.map((column) => column.name).toList();
    for (var i = 0; i < keys.length; i++) {
      final current = keys[i];
      final next = i + 1 < keys.length ? keys[i + 1] : 'ACTIONS';
      final handle = find.bySemanticsLabel('Resize $current column');
      expect(handle, findsOneWidget, reason: 'missing handle for $current');

      await tester.ensureVisible(handle);
      await pumpFrame(tester);
      final before = tester.getRect(find.text(next)).left -
          tester.getRect(find.text(current)).left;

      // Flutter's drag recognizer consumes the first ~18 px as gesture slop.
      await tester.drag(handle, const Offset(60.0, 0.0));
      await pumpFrame(tester);
      final after = tester.getRect(find.text(next)).left -
          tester.getRect(find.text(current)).left;

      expect(
        after,
        greaterThan(before + 30.0),
        reason: 'dragging the $current divider did not widen the column',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('rows without a primary key hide the synthetic key',
      (tester) async {
    const size = Size(480.0, 900.0);
    phoneSurface(tester, size);
    final table = SqlTable(
      name: 'events',
      schemaName: 'public',
      primaryKey: '',
      columns: const <SqlColumn>[
        SqlColumn(name: 'message', type: 'TEXT'),
      ],
    );
    final rows = <SqlRow>[
      SqlRow('', <String, dynamic>{'message': 'hello'}),
    ];

    await tester.pumpWidget(
      isolatedFrame(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: 180.0,
              child: DocumentTableView(
                table: table,
                rows: rows,
                onEditRow: (_) {},
                onDeleteRow: (_, __) {},
                readOnly: true,
              ),
            ),
            SizedBox(
              height: 300.0,
              child: DocumentJsonView(
                table: table,
                rows: rows,
                onUpdateRow: (_, __) {},
                readOnly: true,
              ),
            ),
            SizedBox(
              height: 300.0,
              child: DocumentTreeView(
                table: table,
                rows: rows,
                onEditRow: (_) {},
                onCloneRow: (_) {},
                onDeleteRow: (_, __) {},
                readOnly: true,
              ),
            ),
          ],
        ),
        size: size,
      ),
    );
    await pumpFrame(tester);

    expect(find.byType(DocumentTableView), findsOneWidget);
    expect(find.byType(DocumentJsonView), findsOneWidget);
    expect(find.byType(DocumentTreeView), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && (widget.data ?? '').isEmpty,
      ),
      findsNothing,
      reason: 'the empty primary-key header must not be rendered',
    );
    expect(find.text('null'), findsNothing);
    expect(find.text(': ""'), findsNothing);
    expect(find.text('hello'), findsWidgets);
  });

  testWidgets('icon buttons fall back to the theme colour in dark mode', (
    tester,
  ) async {
    const size = Size(200.0, 120.0);
    phoneSurface(tester, size);
    await tester.pumpWidget(
      isolatedFrame(
        CompassIconButton(
          svgString: CompassSvgIcons.chevronRight,
          onTap: () {},
          semanticLabel: 'Next',
        ),
        size: size,
        scrollable: false,
      ),
    );
    await tester.pump();

    const theme = CompassTheme.palette(CompassThemeVariant.defaultVariant);
    final glyph = tester.widget<CompassSvg>(
      find.descendant(
        of: find.byType(CompassIconButton),
        matching: find.byType(CompassSvg),
      ),
    );
    expect(
      glyph.color,
      theme.textSecondary,
      reason: 'an uncoloured SVG stays currentColor (black) without a filter',
    );
  });

  testWidgets('table view scrolls to the last row inside a short viewport', (
    tester,
  ) async {
    const size = Size(900.0, 300.0);
    phoneSurface(tester, size);
    final table = SqlTable(
      name: 'many_rows',
      schemaName: 'public',
      columns: const <SqlColumn>[
        SqlColumn(name: 'id', type: 'TEXT', isPrimaryKey: true),
        SqlColumn(name: 'title', type: 'TEXT'),
      ],
    );
    final rows = <SqlRow>[
      for (var i = 0; i < 20; i++)
        SqlRow('r$i', <String, dynamic>{'id': 'r$i', 'title': 'row $i'}),
    ];

    await tester.pumpWidget(
      isolatedFrame(
        DocumentTableView(
          table: table,
          rows: rows,
          onEditRow: (_) {},
          onDeleteRow: (_, __) {},
        ),
        size: size,
        scrollable: false,
      ),
    );
    await tester.pump();

    // A page taller than the viewport must scroll, not overflow.
    expect(tester.takeException(), isNull);

    final lastRow = find.text('row 19');
    expect(lastRow, findsOneWidget);
    expect(
      tester.getRect(lastRow).bottom,
      greaterThan(size.height),
      reason: 'the last row starts below the fold',
    );

    await tester.drag(find.text('row 0'), const Offset(0, -900));
    await tester.pumpAndSettle();

    expect(tester.getRect(lastRow).bottom, lessThanOrEqualTo(size.height));
    expect(tester.takeException(), isNull);
  });

  testWidgets('connection dialog reveals SSH tunnel settings on demand', (
    tester,
  ) async {
    const size = Size(900.0, 900.0);
    phoneSurface(tester, size);
    SqlConnectionProfile? attempted;

    await tester.pumpWidget(
      isolatedFrame(
        ConnectionModal(
          isOpen: true,
          onClose: () {},
          savedConnections: const <SqlConnectionProfile>[],
          onConnect: (profile) async {
            attempted = profile;
            return null;
          },
          onSaveConnection: (_) {},
          onDeleteConnection: (_) {},
          onConnectSampleData: () {},
          onTestConnection: (_) async => null,
        ),
        size: size,
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    expect(find.text('SSH Tunnel'), findsOneWidget);
    expect(find.byKey(const Key('ssh-host-input')), findsNothing);

    await tester.tap(find.byKey(const Key('ssh-tunnel-toggle')));
    await pumpFrame(tester);
    expect(find.byKey(const Key('ssh-host-input')), findsOneWidget);
    expect(find.byKey(const Key('ssh-username-input')), findsOneWidget);
    expect(find.byKey(const Key('ssh-password-input')), findsOneWidget);

    // Key authentication swaps the secret fields for a Browse-only picker.
    await tester.tap(find.byKey(const ValueKey<String>('ssh-auth-key')));
    await pumpFrame(tester);
    expect(find.byKey(const Key('ssh-key-picker')), findsOneWidget);
    expect(find.byKey(const Key('ssh-key-browse')), findsOneWidget);
    expect(find.text('No key selected'), findsOneWidget);
    expect(find.byKey(const Key('ssh-passphrase-input')), findsOneWidget);
    expect(find.byKey(const Key('ssh-password-input')), findsNothing);

    // An incomplete tunnel blocks the attempt with the reason inline.
    await tester.tap(
      find.widgetWithText(CompassPrimaryButton, 'Connect').last,
    );
    await pumpFrame(tester);
    expect(attempted, isNull);
    expect(find.text('Enter the SSH host.'), findsOneWidget);

    // Password authentication reaches onConnect with the tunnel attached.
    await tester.tap(find.byKey(const ValueKey<String>('ssh-auth-password')));
    await pumpFrame(tester);
    await tester.enterText(
      find.byKey(const Key('ssh-host-input')),
      'bastion.example',
    );
    await tester.enterText(
      find.byKey(const Key('ssh-username-input')),
      'deploy',
    );
    await tester.enterText(
      find.byKey(const Key('ssh-password-input')),
      'hunter2',
    );
    await tester.tap(
      find.widgetWithText(CompassPrimaryButton, 'Connect').last,
    );
    await tester.pumpAndSettle();
    expect(attempted, isNotNull);
    expect(attempted!.ssh, isNotNull);
    expect(attempted!.ssh!.host, 'bastion.example');
    expect(attempted!.ssh!.usePrivateKey, isFalse);
    expect(attempted!.ssh!.password, 'hunter2');
  });

  testWidgets('import dialog offers SQL, append/replace and duplicate choice', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('Import'));
    await pumpFrame(tester);

    // SQL joins JSON/CSV, plus the append/replace and conflict options.
    final sqlCard = find.descendant(
      of: find.byType(ImportExportModal),
      matching: find.text('SQL'),
    );
    expect(sqlCard, findsOneWidget);
    expect(find.byKey(const Key('import-mode-append')), findsOneWidget);
    expect(find.byKey(const Key('import-mode-replace')), findsOneWidget);
    expect(find.byKey(const Key('import-conflict-first')), findsOneWidget);
    expect(find.byKey(const Key('import-conflict-last')), findsOneWidget);

    await tester.tap(sqlCard);
    await pumpFrame(tester);
    expect(find.textContaining('INSERT INTO books'), findsOneWidget);

    final editor = find.descendant(
      of: find.byType(ImportExportModal),
      matching: find.byType(EditableText),
    );
    await tester.enterText(
      editor,
      "INSERT INTO books (id, title) VALUES "
      "('60c72b2f9b1d8b0015f8a001', 'Replaced title');",
    );
    await pumpFrame(tester);

    // Replace clears the two sample rows, then writes the imported one.
    await tester.tap(find.byKey(const Key('import-mode-replace')));
    await pumpFrame(tester);
    expect(find.text('Replace & Import'), findsOneWidget);
    await tester.tap(find.text('Replace & Import'));
    await tester.pumpAndSettle();
    // The dialog closes itself after a one-second success message.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    final books = databaseEngine.getTable('library', 'public', 'books')!;
    expect(books.rows, hasLength(1));
    expect(books.rows.single.id, '60c72b2f9b1d8b0015f8a001');
    expect(books.rows.single.data['title'], 'Replaced title');
  });

  testWidgets('import dialog shows row progress while the write is in flight', (
    tester,
  ) async {
    desktopSurface(tester);
    final engine = _GatedImportEngine();
    final previous = databaseEngine;
    databaseEngine = engine;
    addTearDown(() => databaseEngine = previous);

    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Import'));
    await pumpFrame(tester);

    final editor = find.descendant(
      of: find.byType(ImportExportModal),
      matching: find.byType(EditableText),
    );
    await tester.enterText(
      editor,
      '[{"id":"x","title":"X"},{"id":"y","title":"Y"}]',
    );
    await pumpFrame(tester);
    await tester.tap(find.text('Import Rows'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('import-export-progress')), findsOneWidget);
    expect(find.textContaining('Importing row 1 of 2'), findsOneWidget);
    expect(
      tester
          .widget<CompassPrimaryButton>(
            find.widgetWithText(CompassPrimaryButton, 'Importing...'),
          )
          .onTap,
      isNull,
    );

    engine.releaseImport();
    await tester.pump();
    await pumpFrame(tester);
    expect(find.byKey(const Key('import-export-progress')), findsNothing);
    expect(find.textContaining('Import finished'), findsOneWidget);

    // Let the success message's close timer fire.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'phone-width connection modal keeps its footer and legacy profiles',
    (tester) async {
      phoneSurface(tester, const Size(320.0, 800.0));
      final legacy = SqlConnectionProfile.fromJson(<String, dynamic>{
        'id': 'legacy-1',
        'name': 'Legacy server',
        'uri': 'mongodb://old.example:27017',
      });
      await tester.pumpWidget(
        isolatedFrame(
          ConnectionModal(
            isOpen: true,
            onClose: () {},
            savedConnections: <SqlConnectionProfile>[legacy],
            onConnect: (_) async => null,
            onSaveConnection: (_) {},
            onDeleteConnection: (_) {},
            onConnectSampleData: () {},
          ),
          size: const Size(320.0, 800.0),
          scrollable: false,
          positioned: true,
        ),
      );
      await pumpFrame(tester);

      expect(find.text('Connect to SQL Server'), findsOneWidget);
      expect(find.text('UNSUPPORTED — legacy profile'), findsOneWidget);
      expect(find.text('Rusa SQL — a SQL database client'), findsOneWidget);
      expect(
        find.widgetWithText(CompassSecondaryButton, 'Cancel'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(CompassSecondaryButton, 'Test'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(CompassSecondaryButton, 'Save & Connect'),
        findsOneWidget,
      );

      final modalSize = tester.getSize(find.byType(ConnectionModal));
      expect(modalSize.width, lessThanOrEqualTo(320.0));
      expect(modalSize.height, lessThanOrEqualTo(800.0));
    },
  );

  testWidgets(
    'phone-width connection modal aligns the dialect tiles and action grid',
    (tester) async {
      const size = Size(320.0, 800.0);
      phoneSurface(tester, size);
      final saved = SqlConnectionProfile.parse(
        'postgresql://me@localhost:5432/app',
        id: 'p1',
        name: 'App DB',
      );
      await tester.pumpWidget(
        isolatedFrame(
          ConnectionModal(
            isOpen: true,
            onClose: () {},
            savedConnections: <SqlConnectionProfile>[saved],
            onConnect: (_) async => null,
            onSaveConnection: (_) {},
            onDeleteConnection: (_) {},
            onConnectSampleData: () {},
            onTestConnection: (_) async => null,
          ),
          size: size,
          scrollable: false,
          positioned: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      /// The nearest card around a label (the dialect tile).
      Rect tile(String label) => tester.getRect(
            find
                .ancestor(
                  of: find.text(label),
                  matching: find.byType(Container),
                )
                .first,
          );

      // Database types: three equal tiles on one row, so the list no longer
      // wraps into a ragged half-row on a 320 px phone.
      final postgres = tile('PostgreSQL');
      final mysql = tile('MySQL / MariaDB');
      final sqlServer = tile('SQL Server');
      for (final other in [mysql, sqlServer]) {
        expect(other.top, postgres.top);
        expect(other.width, closeTo(postgres.width, 0.5));
        expect(other.height, closeTo(postgres.height, 0.5));
      }
      expect(mysql.left, greaterThan(postgres.right));
      expect(sqlServer.left, greaterThan(mysql.right));

      // Footer: Cancel | Test above Save & Connect | Connect, two equal columns.
      final cancel = tester.getRect(
        find.widgetWithText(CompassSecondaryButton, 'Cancel'),
      );
      final test = tester.getRect(
        find.widgetWithText(CompassSecondaryButton, 'Test'),
      );
      final save = tester.getRect(
        find.widgetWithText(CompassSecondaryButton, 'Save & Connect'),
      );
      final connect = tester.getRect(
        find.widgetWithText(CompassPrimaryButton, 'Connect').last,
      );
      expect(test.top, closeTo(cancel.top, 0.5));
      expect(test.height, closeTo(cancel.height, 0.5));
      expect(test.left, greaterThan(cancel.right));
      expect(test.width, closeTo(cancel.width, 0.5));

      expect(connect.top, closeTo(save.top, 0.5));
      expect(connect.height, closeTo(save.height, 0.5));
      expect(connect.left, greaterThan(save.right));
      expect(connect.width, closeTo(save.width, 0.5));

      // Rows stack, and both rows share the same edges.
      expect(save.top, greaterThanOrEqualTo(cancel.bottom));
      expect(save.left, closeTo(cancel.left, 0.5));
      expect(connect.right, closeTo(test.right, 0.5));

      // The primary action is finger-sized.
      expect(connect.height, greaterThanOrEqualTo(44.0));

      // A saved profile puts its actions on their own row below the name.
      final name = tester.getRect(find.text('App DB'));
      final chipFinder = find.byWidgetPredicate(
        (widget) =>
            widget is CompassHover &&
            widget.semanticLabel == 'Connect to App DB',
      );
      final chip = tester.getRect(chipFinder);
      expect(chip.top, greaterThanOrEqualTo(name.bottom));
      expect(chip.height, greaterThanOrEqualTo(44.0));

      // Picking a dialect still works from the tile.
      await tester.tap(find.text('SQL Server'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('integrated authentication is not supported'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'phone-width connection modal clears the on-screen keyboard',
    (tester) async {
      const size = Size(320.0, 800.0);
      const keyboard = 300.0;
      phoneSurface(tester, size);
      await tester.pumpWidget(
        isolatedFrame(
          ConnectionModal(
            isOpen: true,
            onClose: () {},
            savedConnections: const <SqlConnectionProfile>[],
            onConnect: (_) async => null,
            onSaveConnection: (_) {},
            onDeleteConnection: (_) {},
            onConnectSampleData: () {},
          ),
          size: size,
          scrollable: false,
          positioned: true,
          viewInsets: const EdgeInsets.only(bottom: keyboard),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The sticky footer (and its Connect) stays above the keyboard instead of
      // being covered by it.
      final connect = tester.getRect(
        find.widgetWithText(CompassPrimaryButton, 'Connect').last,
      );
      expect(connect.bottom, lessThanOrEqualTo(size.height - keyboard));
      expect(connect.top, greaterThan(0.0));
    },
  );

  testWidgets(
    'phone-width connection modal survives the largest OS text scale',
    (tester) async {
      const size = Size(320.0, 800.0);
      phoneSurface(tester, size);
      await tester.pumpWidget(
        isolatedFrame(
          ConnectionModal(
            isOpen: true,
            onClose: () {},
            savedConnections: const <SqlConnectionProfile>[],
            onConnect: (_) async => null,
            onSaveConnection: (_) {},
            onDeleteConnection: (_) {},
            onConnectSampleData: () {},
          ),
          size: size,
          scrollable: false,
          positioned: true,
          textScale: 1.3,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Advanced Connection Options'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('ssh-tunnel-toggle')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('ssh-tunnel-toggle')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The action grid still fits the sheet.
      final connect = tester.getRect(
        find.widgetWithText(CompassPrimaryButton, 'Connect').last,
      );
      expect(connect.right, lessThanOrEqualTo(size.width));
      expect(connect.height, greaterThanOrEqualTo(44.0));
    },
  );

  testWidgets(
    'phone-width advanced options stack their paired fields',
    (tester) async {
      const size = Size(320.0, 800.0);
      phoneSurface(tester, size);
      await tester.pumpWidget(
        isolatedFrame(
          ConnectionModal(
            isOpen: true,
            onClose: () {},
            savedConnections: const <SqlConnectionProfile>[],
            onConnect: (_) async => null,
            onSaveConnection: (_) {},
            onDeleteConnection: (_) {},
            onConnectSampleData: () {},
          ),
          size: size,
          scrollable: false,
          positioned: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Advanced Connection Options'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Host / Port and Username / Password each get the full row instead of
      // half of a 320 px modal.
      final host = tester.getRect(
        find.widgetWithText(CompassFieldLabel, 'Host'),
      );
      final port = tester.getRect(
        find.widgetWithText(CompassFieldLabel, 'Port'),
      );
      expect(port.top, greaterThan(host.bottom));
      expect(port.left, closeTo(host.left, 0.5));

      final username = tester.getRect(
        find.widgetWithText(CompassFieldLabel, 'Username'),
      );
      final password = tester.getRect(
        find.widgetWithText(CompassFieldLabel, 'Password'),
      );
      expect(password.top, greaterThan(username.bottom));
      expect(password.left, closeTo(username.left, 0.5));
    },
  );

  testWidgets('connection modal cannot be dismissed mid-connect', (
    tester,
  ) async {
    final pending = Completer<String?>();
    await tester.pumpWidget(
      isolatedFrame(
        ConnectionModal(
          isOpen: true,
          onClose: () {},
          savedConnections: const <SqlConnectionProfile>[],
          onConnect: (_) => pending.future,
          onSaveConnection: (_) {},
          onDeleteConnection: (_) {},
          onConnectSampleData: () {},
        ),
        size: const Size(1200.0, 800.0),
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    final closeButton = find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton && widget.semanticLabel == 'Close',
    );
    expect(tester.widget<CompassIconButton>(closeButton).onTap, isNotNull);

    await tester.tap(
      find.widgetWithText(CompassPrimaryButton, 'Connect').last,
    );
    await pumpFrame(tester);
    expect(tester.widget<CompassIconButton>(closeButton).onTap, isNull);

    pending.complete('Connection failed');
    await tester.pumpAndSettle();
    expect(tester.widget<CompassIconButton>(closeButton).onTap, isNotNull);
  });

  testWidgets('phone-width export modal stacks format cards horizontally', (
    tester,
  ) async {
    phoneSurface(tester, const Size(320.0, 800.0));
    final books = databaseEngine.getTable('library', 'public', 'books')!;
    await tester.pumpWidget(
      isolatedFrame(
        ImportExportModal(
          isOpen: true,
          onClose: () {},
          mode: ImportExportMode.export,
          dbName: 'library',
          schemaName: 'public',
          tableName: 'books',
          rows: books.rows,
          onImportComplete: () {},
        ),
        size: const Size(320.0, 800.0),
        scrollable: false,
      ),
    );
    await pumpFrame(tester);

    final json = find.text('JSON');
    final csv = find.text('CSV');
    final sql = find.text('SQL');
    expect(json, findsOneWidget);
    expect(csv, findsOneWidget);
    expect(sql, findsOneWidget);

    Finder iconFor(String svg) => find.byWidgetPredicate(
          (widget) => widget is CompassSvg && widget.svgString == svg,
        );
    expect(iconFor(CompassSvgIcons.json), findsOneWidget);
    expect(iconFor(CompassSvgIcons.csv), findsOneWidget);
    expect(iconFor(CompassSvgIcons.sql), findsOneWidget);

    final jsonRect = tester.getRect(json);
    final csvRect = tester.getRect(csv);
    final sqlRect = tester.getRect(sql);
    expect(csvRect.left, greaterThan(jsonRect.right));
    expect(sqlRect.left, greaterThan(csvRect.right));
    expect(find.widgetWithText(CompassSecondaryButton, 'Copy'), findsOneWidget);
    expect(
      find.widgetWithText(CompassPrimaryButton, 'Download'),
      findsOneWidget,
    );
  });

  test('a large export streams to disk', () async {
    // 20k rows: far larger than a naive "build one String" path handles
    // comfortably, and enough to cross several flushes.
    final rows = <SqlRow>[
      for (var i = 0; i < 20000; i++)
        SqlRow('r$i', <String, dynamic>{
          'id': 'r$i',
          'title': 'Row number $i',
          'padding': 'x' * 80,
        }),
    ];
    final exporter = RowExporter(
      rows: rows,
      format: SqlExportFormat.json,
      tableName: 'big',
    );

    final dir = await Directory.systemTemp.createTemp('rusa_big_export');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/big.json');

    final summary =
        await runSqlExport(exporter, SqlFileSink(file), totalRows: rows.length);

    expect(summary.rows, 20000);
    expect(summary.bytes, greaterThan(2 * 1024 * 1024));
    expect(await file.length(), summary.bytes);

    // The file is valid JSON and holds every row.
    final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;
    expect(decoded, hasLength(20000));
    expect((decoded.first as Map<String, dynamic>)['id'], 'r0');
  });

  testWidgets('export dialog streams a large clipboard copy to completion', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var copied = 0;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied++;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final rows = <SqlRow>[
      for (var i = 0; i < 3000; i++)
        SqlRow('r$i', <String, dynamic>{'id': 'r$i', 'title': 'Row $i'}),
    ];

    await tester.pumpWidget(
      isolatedFrame(
        ImportExportModal(
          isOpen: true,
          onClose: () {},
          mode: ImportExportMode.export,
          dbName: 'library',
          schemaName: 'public',
          tableName: 'big',
          rows: rows,
          onImportComplete: () {},
        ),
        size: const Size(1200.0, 900.0),
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    await tester.tap(
      find.widgetWithText(CompassSecondaryButton, 'Copy'),
    );
    // The modal must finish on its own: the streaming loop yields with
    // Duration.zero, which the widget-test clock needs pumped.
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 1));
      if (find.byKey(const Key('import-export-progress')).evaluate().isEmpty) {
        break;
      }
    }

    expect(find.byKey(const Key('import-export-progress')), findsNothing);
    expect(copied, 1);
    expect(
      find.textContaining(RegExp(r'^Copied 3000 rows to clipboard \(')),
      findsOneWidget,
    );
  });

  testWidgets('export dialog copies SQL INSERT statements', (tester) async {
    final books = databaseEngine.getTable('library', 'public', 'books')!;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      isolatedFrame(
        ImportExportModal(
          isOpen: true,
          onClose: () {},
          mode: ImportExportMode.export,
          dbName: 'library',
          schemaName: 'public',
          tableName: 'books',
          rows: books.rows,
          onImportComplete: () {},
        ),
        size: const Size(1200.0, 900.0),
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    await tester.tap(find.text('SQL'));
    await pumpFrame(tester);
    // The modal is 512 px wide, so it uses the compact footer ("Copy").
    await tester.tap(
      find.widgetWithText(CompassSecondaryButton, 'Copy'),
    );
    await pumpFrame(tester);
    // The progress panel is up while serialization runs.
    expect(find.byKey(const Key('import-export-progress')), findsOneWidget);
    expect(find.textContaining('Preparing 50 rows'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-export-progress')), findsNothing);
    expect(find.textContaining('INSERT INTO books'), findsOneWidget);
    // The status now also reports the serialised size.
    expect(
      find.textContaining(RegExp(r'^Copied 50 rows to clipboard \(')),
      findsOneWidget,
    );
  });

  testWidgets('export download hands the file to the share sheet on phones', (
    tester,
  ) async {
    debugForceShareSheet = true;
    File? shared;
    debugShareFileOverride = (File file, {String? subject}) async {
      shared = file;
    };
    addTearDown(() {
      debugForceShareSheet = false;
      debugShareFileOverride = null;
      shared?.parent.deleteSync(recursive: true);
    });

    final rows = <SqlRow>[
      for (var i = 0; i < 5; i++)
        SqlRow('r$i', <String, dynamic>{'id': 'r$i', 'title': 'Row $i'}),
    ];
    await tester.pumpWidget(
      isolatedFrame(
        ImportExportModal(
          isOpen: true,
          onClose: () {},
          mode: ImportExportMode.export,
          dbName: 'library',
          schemaName: 'public',
          tableName: 'books',
          rows: rows,
          onImportComplete: () {},
        ),
        size: const Size(1200.0, 900.0),
        scrollable: false,
        positioned: true,
      ),
    );
    await pumpFrame(tester);

    await tester.tap(
      find.widgetWithText(CompassPrimaryButton, 'Download'),
    );
    // The export chain both yields on the test clock (`Future.delayed`) and
    // does real file IO, so alternate pumping with a real event-loop turn.
    for (var i = 0; i < 200 && shared == null; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byKey(const Key('import-export-progress')).evaluate().isEmpty) {
        break;
      }
    }

    // No save dialog on Android/iOS: the export is written to a cache file and
    // handed to the share sheet, so the "getSavePath has not been implemented"
    // failure cannot happen.
    expect(shared, isNotNull);
    expect(shared!.readAsStringSync(), contains('"id": "r0"'));
    expect(find.byKey(const Key('import-export-progress')), findsNothing);
    expect(find.textContaining(RegExp(r'^Exported 5 rows \(')), findsOneWidget);
    expect(find.textContaining('share sheet'), findsOneWidget);
    expect(find.textContaining('Could not save file'), findsNothing);
  });

  testWidgets('phone action sheet is capped to the viewport height', (
    tester,
  ) async {
    phoneSurface(tester, const Size(320.0, 640.0));
    await tester.pumpWidget(
      isolatedFrame(
        CompassActionSheet(
          isOpen: true,
          title: 'Actions',
          onClose: () {},
          items: [
            for (var i = 0; i < 30; i++)
              CompassActionSheetItem(
                label: 'Item $i',
                svg: CompassSvgIcons.table,
                onTap: () {},
              ),
          ],
        ),
        size: const Size(320.0, 640.0),
        scrollable: false,
      ),
    );
    await pumpFrame(tester);

    expect(find.text('Actions'), findsOneWidget);
    expect(find.text('Item 0'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    final sheetSize = tester.getSize(find.byType(CompassActionSheet));
    expect(sheetSize.width, lessThanOrEqualTo(320.0));
    expect(sheetSize.height, lessThanOrEqualTo(640.0));
  });

  testWidgets(
    'first run shows the welcome tour instead of the connection popup',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      desktopSurface(tester);
      await pumpApp(tester);

      expect(find.byType(OnboardingModal), findsOneWidget);
      expect(find.text('hello, I am'), findsOneWidget);
      expect(find.text('a SQL database client'), findsOneWidget);
      expect(find.text('1 / 4'), findsOneWidget);
      expect(find.text('Connect to SQL Server'), findsNothing);
    },
  );

  testWidgets('Skip reaches the terms slide but cannot bypass EULA consent', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    desktopSurface(tester);
    await pumpApp(tester);

    await tester.tap(find.text('Skip'));
    await pumpFrame(tester);
    expect(find.text('Accept License Agreement'), findsOneWidget);
    expect(find.text('4 / 4'), findsOneWidget);

    Finder doneButton() => find.widgetWithText(CompassPrimaryButton, 'Done');
    expect(tester.widget<CompassPrimaryButton>(doneButton()).onTap, isNull);

    await tester.tap(
      find.text('I accept the End User License Agreement (EULA).'),
    );
    await pumpFrame(tester);
    expect(tester.widget<CompassPrimaryButton>(doneButton()).onTap, isNotNull);

    await tester.tap(doneButton());
    await pumpFrame(tester);
    expect(find.text('hello, I am'), findsNothing);
    expect(find.text('Accept License Agreement'), findsNothing);
    // Finishing the tour goes to the connection dialog, not the local data.
    expect(find.byType(ConnectionModal), findsOneWidget);
    expect(find.text('Connect to SQL Server'), findsOneWidget);
  });

  testWidgets('disconnect opens the connection dialog', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);

    // Connect to the bundled sample data through the dialog.
    final sampleRow = find
        .ancestor(
          of: find.text('Bundled SQL sample data'),
          matching: find.byType(Row),
        )
        .first;
    await tester.tap(
      find.descendant(
        of: sampleRow,
        matching: find.widgetWithText(CompassPrimaryButton, 'Connect'),
      ),
    );
    await pumpFrame(tester);
    // A closed modal's contents are not mounted; its title disappears.
    expect(find.text('Connect to SQL Server'), findsNothing);
    expect(find.byType(CompassSidebar), findsOneWidget);

    await tester.tap(find.text('Disconnect'));
    await pumpFrame(tester);

    expect(find.byType(ConnectionModal), findsOneWidget);
    expect(find.text('Connect to SQL Server'), findsOneWidget);
  });

  testWidgets('Show DDL tab is available for tables', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    expect(find.text('Show DDL'), findsOneWidget);
    await tester.tap(find.text('Show DDL'));
    await pumpFrame(tester);

    expect(find.byType(ShowDdlView), findsOneWidget);
    expect(find.text('Table DDL — library.public.books'), findsOneWidget);

    final ddlEditor = find.descendant(
      of: find.byType(ShowDdlView),
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(ddlEditor).controller,
      isA<SqlSyntaxTextController>(),
      reason: 'the DDL script is rendered with SQL colours',
    );
    expect(find.text('Update View'), findsNothing);
    expect(find.widgetWithText(CompassSecondaryButton, 'Copy DDL'),
        findsOneWidget);

    final editor = find.descendant(
      of: find.byType(ShowDdlView),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editor).readOnly, isTrue);
    expect(
      tester.widget<EditableText>(editor).controller.text,
      contains('CREATE TABLE "public"."books"'),
    );
    expect(
      tester.widget<EditableText>(editor).controller.text,
      contains('PRIMARY KEY ("id")'),
    );
  });

  testWidgets('Show DDL tab shows a view definition read-only', (
    tester,
  ) async {
    await databaseEngine.createView(
      'library',
      'public',
      'book_titles',
      'SELECT title FROM books',
    );
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('book_titles').first);
    await pumpFrame(tester);
    await tester.tap(find.text('Show DDL'));
    await pumpFrame(tester);

    expect(find.byType(ShowDdlView), findsOneWidget);
    expect(find.text('View DDL — library.public.book_titles'), findsOneWidget);
    expect(find.text('Update View'), findsNothing);
    expect(
      find.widgetWithText(CompassSecondaryButton, 'Copy DDL'),
      findsOneWidget,
    );

    final editor = find.descendant(
      of: find.byType(ShowDdlView),
      matching: find.byType(EditableText),
    );
    expect(tester.widget<EditableText>(editor).readOnly, isTrue);
    expect(
      tester.widget<EditableText>(editor).controller.text,
      'CREATE OR REPLACE VIEW "public"."book_titles" AS\n'
      'SELECT title FROM books;',
    );
  });

  testWidgets('Relations and Triggers tabs show table metadata', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('Relations'));
    await pumpFrame(tester);
    expect(find.byType(RelationsView), findsOneWidget);
    Finder inRelations(String text) => find.descendant(
          of: find.byType(RelationsView),
          matching: find.text(text),
        );
    expect(inRelations('books_publisher_id_fkey'), findsOneWidget);
    expect(inRelations('publisher_id'), findsOneWidget);
    expect(inRelations('publishers'), findsOneWidget);
    expect(inRelations('CASCADE'), findsOneWidget);
    expect(inRelations('SET NULL'), findsOneWidget);

    await tester.tap(find.text('Triggers'));
    await pumpFrame(tester);
    expect(find.byType(TriggersView), findsOneWidget);
    Finder inTriggers(String text) => find.descendant(
          of: find.byType(TriggersView),
          matching: find.text(text),
        );
    expect(inTriggers('books_updated_at'), findsOneWidget);
    expect(inTriggers('BEFORE'), findsOneWidget);
    expect(inTriggers('UPDATE'), findsOneWidget);
    expect(
      inTriggers('EXECUTE FUNCTION set_updated_at()'),
      findsOneWidget,
    );
  });

  testWidgets('Indexes tab shows unique and primary flags', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Indexes'));
    await pumpFrame(tester);

    expect(find.text('UNIQUE'), findsOneWidget);
    expect(find.text('PRIMARY'), findsOneWidget);
    expect(find.text('SIZE'), findsNothing);
    expect(find.text('PROPERTIES'), findsNothing);
    // books_isbn_key is unique but not primary; books_pkey is both.
    expect(find.text('books_isbn_key'), findsOneWidget);
    expect(find.text('books_pkey'), findsOneWidget);
  });

  testWidgets('sidebar lists functions and opens their definition', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    expect(find.text('FUNCTIONS'), findsWidgets);
    await tester.tap(find.text('set_updated_at()'));
    await pumpFrame(tester);

    expect(find.byType(ShowDdlView), findsOneWidget);
    expect(
      find.textContaining('Function DDL — library.public.set_updated_at()'),
      findsOneWidget,
    );
    expect(
      find.textContaining('CREATE FUNCTION public.set_updated_at()'),
      findsOneWidget,
    );
    // Function tabs have no section tabs.
    expect(find.text('Relations'), findsNothing);
    expect(find.text('Triggers'), findsNothing);

    // Desktop keeps the compact one-line row: type on the right, no prefix.
    final sidebar = find.byType(CompassSidebar);
    expect(
      find.descendant(of: sidebar, matching: find.text('trigger')),
      findsWidgets,
    );
    expect(
      find.descendant(of: sidebar, matching: find.text('returns trigger')),
      findsNothing,
    );
  });

  testWidgets('phone-width sidebar gives function rows finger-sized rows', (
    tester,
  ) async {
    // A 320 dp phone shows the drawer at 85 % of the viewport (272 dp).
    const size = Size(272.0, 760.0);
    phoneSurface(tester, size);
    await databaseEngine.reload();

    await tester.pumpWidget(
      isolatedFrame(
        CompassSidebar(
          databases: databaseEngine.databases,
          selectedDb: 'library',
          selectedSchema: 'public',
          selectedTable: 'books',
          onOpenTable: (_, __, ___) {},
          onOpenFunction: (_, __, ___) {},
          onRefresh: () {},
        ),
        size: size,
        scrollable: false,
      ),
    );
    await pumpFrame(tester);

    // The return type moves under the signature, so the signature gets the full
    // row width instead of showing "search_books(ne…SETOF books".
    expect(find.text('search_books(needle text)'), findsOneWidget);
    expect(find.text('returns SETOF books'), findsOneWidget);
    // Both sample databases are expanded, and both have a trigger function.
    expect(find.text('returns trigger'), findsWidgets);
    expect(find.text('SETOF books'), findsNothing);

    Rect rowFor(String label) => tester.getRect(
          find
              .ancestor(
                of: find.text(label),
                matching: find.byType(CompassHover),
              )
              .first,
        );

    final first = rowFor('search_books(needle text)');
    final second = rowFor('set_updated_at()');

    // A finger-sized row like the table rows above it, with a visible gap
    // between neighbours instead of the ~23 dp rows touching each other.
    expect(first.height, greaterThanOrEqualTo(44.0));
    expect(second.height, greaterThanOrEqualTo(44.0));
    // `CompassHover` owns the row's margin, so compare the text blocks: the
    // bottom line of one row and the signature of the next must be apart.
    final firstBottom = tester.getRect(find.text('returns SETOF books')).bottom;
    final secondTop = tester.getRect(find.text('set_updated_at()')).top;
    expect(secondTop - firstBottom, greaterThanOrEqualTo(10.0));

    // The type sits below the signature, not beside it.
    final signature = tester.getRect(find.text('search_books(needle text)'));
    final returns = tester.getRect(find.text('returns SETOF books'));
    expect(returns.top, greaterThanOrEqualTo(signature.bottom));
    expect(returns.left, closeTo(signature.left, 0.5));
  });

  testWidgets('Partitions tab lists the partitions of a table', (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    expect(find.text('Partitions'), findsOneWidget);
    await tester.tap(find.text('Partitions'));
    await pumpFrame(tester);

    expect(find.byType(PartitionsView), findsOneWidget);
    expect(find.text('books_2022'), findsOneWidget);
    expect(find.text('books_2023'), findsOneWidget);
    expect(find.text('RANGE'), findsWidgets);
  });

  testWidgets('partition create, rename and drop work from the UI', (
    tester,
  ) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);
    await tester.tap(find.text('Partitions'));
    await pumpFrame(tester);

    await tester.tap(find.text('Create Partition'));
    await pumpFrame(tester);
    expect(find.byType(PartitionModal), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(PartitionModal),
      matching: find.byType(EditableText),
    );
    await tester.enterText(fields.at(0), 'books_2024');
    await tester.enterText(
      fields.at(1),
      "FOR VALUES FROM ('2024-01-01') TO ('2025-01-01')",
    );
    await tester.tap(
      find.descendant(
        of: find.byType(PartitionModal),
        matching: find.widgetWithText(CompassPrimaryButton, 'Create'),
      ),
    );
    await tester.pumpAndSettle();
    drainExceptions(tester);
    expect(find.text('books_2024'), findsOneWidget);

    final rename = find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton &&
          widget.semanticLabel == 'Rename partition books_2024',
    );
    await tester.tap(rename);
    await pumpFrame(tester);
    final renameFields = find.descendant(
      of: find.byType(PartitionModal),
      matching: find.byType(EditableText),
    );
    await tester.enterText(renameFields.at(0), 'books_latest');
    await tester.tap(
      find.descendant(
        of: find.byType(PartitionModal),
        matching: find.widgetWithText(CompassPrimaryButton, 'Rename'),
      ),
    );
    await tester.pumpAndSettle();
    drainExceptions(tester);
    expect(find.text('books_latest'), findsOneWidget);

    final drop = find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton &&
          widget.semanticLabel == 'Drop partition books_latest',
    );
    await tester.tap(drop);
    await pumpFrame(tester);
    expect(find.byType(DropPartitionModal), findsOneWidget);
    await tester.tap(
      find.widgetWithText(CompassDangerButton, 'Drop Partition'),
    );
    await tester.pumpAndSettle();
    drainExceptions(tester);
    expect(find.text('books_latest'), findsNothing);
    expect(
      databaseEngine
          .getTable('library', 'public', 'books')!
          .partitions
          .map((p) => p.name),
      <String>['books_2022', 'books_2023'],
    );
  });

  testWidgets('Partitions tab is hidden for views', (tester) async {
    await databaseEngine.createView(
      'library',
      'public',
      'book_titles',
      'SELECT title FROM books',
    );
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    await tester.tap(find.text('book_titles').first);
    await pumpFrame(tester);

    expect(find.text('Partitions'), findsNothing);
    expect(find.text('Show DDL'), findsOneWidget);
  });

  testWidgets('expanding a live database loads its catalogue', (tester) async {
    desktopSurface(tester);
    final gate = Completer<void>();
    final loaded = <String>[];
    final staging = SqlDatabase('staging');

    final hostKey = GlobalKey<_SidebarHostState>();
    await tester.pumpWidget(
      isolatedFrame(
        _SidebarHost(
          key: hostKey,
          databases: <SqlDatabase>[staging],
          onExpandDatabase: (db) async {
            loaded.add(db);
            await gate.future;
            staging.schemas['public'] = SqlSchema(
              'public',
              <String, SqlTable>{
                'orders': SqlTable(name: 'orders', schemaName: 'public'),
              },
            );
          },
        ),
        size: const Size(1000.0, 700.0),
        scrollable: false,
      ),
    );
    await pumpFrame(tester);
    expect(find.text('staging'), findsOneWidget);

    await tester.tap(find.byWidgetPredicate(
      (widget) =>
          widget is CompassIconButton &&
          widget.semanticLabel == 'Expand staging',
    ));
    await pumpFrame(tester);
    expect(loaded, <String>['staging']);
    expect(find.text('Loading schemas…'), findsOneWidget);

    gate.complete();
    await pumpFrame(tester);
    await pumpFrame(tester);
    expect(find.text('Loading schemas…'), findsNothing);
    expect(find.text('public'), findsOneWidget);

    // A new selection reopens the tree at the selected schema automatically.
    hostKey.currentState!.selectSchema('public');
    await pumpFrame(tester);
    expect(find.text('orders'), findsOneWidget);
  });

  testWidgets('document values are selectable in tree, JSON and table views',
      (tester) async {
    desktopSurface(tester);
    await pumpApp(tester);
    await closeConnectionPopup(tester);

    // Tree leaf values are read-only fields, so drag/long-press selection and
    // the custom copy menu work on them.
    await tester.tap(find.byKey(const ValueKey<String>('view-mode-tree')));
    await pumpFrame(tester);
    final treeValue = find.descendant(
      of: find.byType(DocumentTreeView),
      matching: find.byWidgetPredicate(
        (w) =>
            w is EditableText &&
            w.readOnly &&
            w.controller.text.contains('The Silent Horizon'),
      ),
    );
    expect(treeValue, findsOneWidget);
    expect(
        tester.widget<EditableText>(treeValue).contextMenuBuilder, isNotNull);

    // The read-only JSON body is a selectable field too.
    await tester.tap(find.byKey(const ValueKey<String>('view-mode-json')));
    await pumpFrame(tester);
    final jsonValue = find.descendant(
      of: find.byType(DocumentJsonView),
      matching: find.byWidgetPredicate(
        (w) =>
            w is EditableText &&
            w.readOnly &&
            w.controller.text.contains('"title": "The Silent Horizon"'),
      ),
    );
    expect(jsonValue, findsOneWidget);
    expect(
        tester.widget<EditableText>(jsonValue).contextMenuBuilder, isNotNull);

    // Table cells are no longer plain, unselectable Text widgets either.
    await tester.tap(find.byKey(const ValueKey<String>('view-mode-table')));
    await pumpFrame(tester);
    final tableValue = find.descendant(
      of: find.byType(DocumentTableView),
      matching: find.byWidgetPredicate(
        (w) =>
            w is EditableText &&
            w.readOnly &&
            w.controller.text == 'The Silent Horizon',
      ),
    );
    expect(tableValue, findsOneWidget);
    expect(
        tester.widget<EditableText>(tableValue).contextMenuBuilder, isNotNull);
  });

  testWidgets('a selectable document value can be copied from the menu',
      (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<String, dynamic>)['text'] as String?;
      }
      return null;
    });
    addTearDown(() =>
        messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (context) => CompassDensity.forWidth(
                width: 800.0,
                child: const MediaQuery(
                  data: MediaQueryData(size: Size(800.0, 600.0)),
                  child: CompassTheme(
                    variant: CompassThemeVariant.defaultVariant,
                    child: DefaultTextEditingShortcuts(
                      child: Center(
                        child: SizedBox(
                          width: 400.0,
                          child: CompassSelectableText(
                            'copy me',
                            style: TextStyle(fontSize: 14.0),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    // Open the custom menu on the read-only field. Select all first so Copy
    // is enabled, then reopen the menu and copy the whole value.
    tester.state<EditableTextState>(find.byType(EditableText)).toggleToolbar();
    await tester.pump();
    final selectAll = find.text('Select all');
    expect(selectAll, findsOneWidget, reason: 'the custom menu must be shown');
    await tester.tap(selectAll);
    await tester.pump();

    tester.state<EditableTextState>(find.byType(EditableText)).toggleToolbar();
    await tester.pump();
    final copy = find.text('Copy');
    expect(copy, findsOneWidget, reason: 'the custom menu must offer Copy');
    await tester.tap(copy);
    await tester.pump();

    expect(copied, isNotNull);
    expect(copied, 'copy me');
  });

  testWidgets('dragging across a selectable value highlights the text',
      (tester) async {
    // Flutter's test platform defaults to Android, where a mouse drag moves the
    // caret instead of selecting a range. Drive the desktop gesture path the
    // app actually uses on Windows/Linux/macOS.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (context) => CompassDensity.forWidth(
                width: 800.0,
                child: const MediaQuery(
                  data: MediaQueryData(size: Size(800.0, 600.0)),
                  child: CompassTheme(
                    variant: CompassThemeVariant.defaultVariant,
                    child: DefaultTextEditingShortcuts(
                      child: Center(
                        child: SizedBox(
                          width: 400.0,
                          child: CompassSelectableText(
                            'copy me please',
                            style: TextStyle(fontSize: 24.0),
                            maxLines: null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    final editable = find.byType(EditableText);
    final rect = tester.getRect(editable);
    final TextEditingController controller =
        tester.widget<EditableText>(editable).controller;

    final gesture = await tester.startGesture(
      Offset(rect.left + 4.0, rect.center.dy),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pump();
    await gesture.moveTo(Offset(rect.right - 4.0, rect.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(controller.selection.isCollapsed, isFalse,
        reason: 'dragging with the mouse must select a range');
    expect(controller.selection.textInside(controller.text), 'copy me please');
  });

  testWidgets('the text context menu stays compact in the overlay',
      (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Overlay(
          initialEntries: [
            OverlayEntry(
              builder: (context) => CompassDensity.forWidth(
                width: 800.0,
                child: const MediaQuery(
                  data: MediaQueryData(size: Size(800.0, 600.0)),
                  child: CompassTheme(
                    variant: CompassThemeVariant.defaultVariant,
                    child: DefaultTextEditingShortcuts(
                      child: Center(
                        child: SizedBox(
                          // Narrow on purpose: the JSON body is a multi-line
                          // field, whose bottom edge is far from the selection.
                          width: 90.0,
                          child: CompassSelectableText(
                            'copy me please',
                            style: TextStyle(fontSize: 24.0),
                            maxLines: null,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    final editable = find.byType(EditableText);
    tester
        .state<EditableTextState>(editable)
        .selectAll(SelectionChangedCause.toolbar);
    await tester.pump();
    tester.state<EditableTextState>(editable).toggleToolbar();
    await tester.pump();

    final Rect menu = tester.getRect(find.byType(CompassTextContextMenu));
    expect(menu.width, lessThan(250.0),
        reason: 'four short rows must not stretch across the viewport');
    expect(menu.height, lessThan(160.0),
        reason: 'the menu must size to its rows, not the overlay');

    // A multi-line field's bottom-left is far from the selected text (that is
    // why the JSON view used to lose its menu). The menu must be offset to the
    // selection anchor instead of to the field edge.
    final anchors =
        tester.state<EditableTextState>(editable).contextMenuAnchors;
    final Offset fieldTopLeft = tester.getRect(editable).topLeft;
    final Offset ownOffset = find
        .ancestor(
          of: find.byType(CompassTextContextMenu),
          matching: find.byType(CompositedTransformFollower),
        )
        .evaluate()
        .map(
            (element) => (element.widget as CompositedTransformFollower).offset)
        // Flutter's own wrapper cancels the field position with a negative
        // offset; ours is the positive one.
        .firstWhere((offset) => offset.dx >= 0.0 && offset.dy >= 0.0);
    final Offset menuTopLeft = fieldTopLeft + ownOffset;
    expect(menuTopLeft.dx, closeTo(anchors.primaryAnchor.dx - 8.0, 1.0));
    expect(menuTopLeft.dy, closeTo(anchors.primaryAnchor.dy + 4.0, 1.0));
  });
}
