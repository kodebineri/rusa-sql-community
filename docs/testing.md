# Testing — `test/`

Companion to root `AGENTS.md`. The suite targets the SQL-only app; keep it green and follow
the patterns below when adding or updating tests.

| Typical file | What it covers |
|---|---|
| `test/widget_test.dart` | widget-level tests for the whole app (the bulk): boot, theme, onboarding, connection profiles, phone layouts |
| `test/sql_result_limit_test.dart` | unit tests for Query-tab paging (`capSqlStatement`, `pagedQueryResult`) |
| `test/sql_ddl_test.dart` | unit tests for the Show DDL scripts (table + view) |
| `test/compass_density_test.dart` | unit tests for the desktop/touch density profiles |
| `test/json_auto_indent_formatter_test.dart` | unit tests for the JSON auto-indent formatter used by editors |
| `test/export_share_test.dart` | unit tests for the mobile export path (`exportUsesShareSheet`, cache file per export, share seam) |

The Mongo-specific parser/interpreter tests were removed, as were the docked SQL prompt
(`CompassTerminal`) and its interpreter/completer tests — that feature was replaced by the
Query tab. Legacy class and file names in `lib/` (for example `CollectionTab`) are retained
for compatibility, but their behavior and copy are SQL-only.

## Commands

```bash
flutter test                              # all tests
flutter test test/widget_test.dart        # just the widget tests
flutter analyze                           # 1 pre-existing deprecation info on Flutter >=3.47
```

Run `flutter analyze` before `flutter test` — analyzer errors usually mean a finder or API
misuse that would fail the test anyway.

## Three behaviors every full-app test must respect

These were introduced before the rewrite and still apply:

1. **A returning user boots into the connection popup.** `_isConnectModalOpen` is decided by
   `_loadPreferences` (a first-time user gets the welcome tour instead), so the
   `ConnectionModal` overlay covers the shell and `tester.tap(...)` on shell widgets lands on
   the backdrop. Full-app tests call the `closeConnectionPopup(tester)` helper immediately
   after pumping `const CompassApp()`. It taps the modal's close icon and is a no-op if the
   popup is already closed. `find.byType(ConnectionModal)` always matches (the widget is a
   permanent root-Stack child); assert openness with `find.text('Connect to SQL Server')`.
   Finishing the tour and disconnecting both open the dialog again.
2. **Queries do not execute on type.** `CompassQueryBar` commits the SQL options only when
   **Find** is tapped; typing just validates. Tap `find.text('Find')` before asserting
   `onChangeOptions` fired — typing alone leaves the recorded value unchanged.
3. **The first run is the welcome tour, which ends in EULA acceptance.** The app reads
   `SharedPreferences` on startup; if `eula_accepted` is unset (or `onboarding_done` is
   `false`), `OnboardingModal` covers everything. The global `setUp` in `widget_test.dart`
   calls `SharedPreferences.setMockInitialValues({'eula_accepted': true})`, so every test except
   the onboarding ones sees a returning user (an absent `onboarding_done` counts as *done*).
   Without the plugin mock the read throws and the app would deadlock behind the cover.
   (`closeConnectionPopup` also does one extra `pump()` to let the stored flags load.)

## Recurring techniques (copy these patterns)

### Desktop surface

Most tests need the app's desktop width or it lays out differently/overflows:

```dart
tester.view.physicalSize = const Size(1920.0, 1080.0);
tester.view.devicePixelRatio = 1.0;
addTearDown(tester.view.resetPhysicalSize);
addTearDown(tester.view.resetDevicePixelRatio);
```

Safe-area tests additionally use `tester.view.padding = FakeViewPadding(top: 48.0)` +
`addTearDown(tester.view.resetPadding)`. Widget-level tests can instead pump inside an explicit
`MediaQuery(data: MediaQueryData(size: …))` wrapper; wrap in an `Overlay` when the custom
copy/paste menu is involved (see `compass_text_menu.dart`).

### Exception drain loop

```dart
await tester.pump();
for (var i = 0; i < 50 && tester.takeException() != null; i++) {}
```

Place after almost every `pump()` (including after taps). It swallows `RenderFlex` overflow
artifacts caused by the test placeholder font (font metrics differ from runtime). If a real
bug surfaces, it will fail an `expect`, not this loop — but if an assertion mysteriously
fails, comment the loop out temporarily to see the hidden exception.

### Pump pattern

```dart
await tester.pumpWidget(
  const DefaultTextEditingShortcuts(child: CompassApp()),
);
await tester.pump();
for (var i = 0; i < 50 && tester.takeException() != null; i++) {}
```

Avoid `pumpAndSettle` for the full app (animations/timers can hang it); use it only for
standalone views with a definite end state.

### Tapping icons (no Material `Icon`, so no semantic labels)

```dart
await tester.tap(find.byWidgetPredicate(
  (w) => w is CompassSvg && w.svgString == CompassSvgIcons.sun,
));
```

Icons: `moreVertical` (header options / theme menu), `close` (tab close), `copy` (row clone),
`trash` (indexes table). Scope with `find.descendant(of: find.byType(SomeWidget), matching: …)`
when several of the same icon exist.

### Scoping finders (critical — same strings appear in multiple places)

- `'Insert Row'` matches the header button + modal title + modal footer button — always scope
  with `find.descendant(of: find.byType(InsertRowModal), matching: find.text('Insert Row'))`.
- `find.text` / `find.textContaining` also match `EditableText` controller text — read the
  controller directly when asserting editor content:
  `jsonDecode(tester.widget<EditableText>(editor).controller.text)`.
- Button finder: `find.widgetWithText(CompassPrimaryButton, 'Connect')`.
- `'Drop Index'` matches the modal title + danger button when the modal is open — use
  `find.widgetWithText(CompassDangerButton, 'Drop Index')` to hit only the button.
- Closed modals are `SizedBox.shrink()` → their contents are not in the element tree; don't
  expect to find them. The modal **widget itself** is still mounted as a root-Stack child.

### Selectable document values

The tree badge/leaves, read-only JSON body and table cells are read-only `EditableText`s
(`CompassSelectableText`), so `find.text` still matches their controller text. Scope by
`find.byWidgetPredicate((w) => w is EditableText && w.readOnly && …)` when checking the views;
assert `contextMenuBuilder != null` to prove copying is wired.

Open the custom toolbar in tests with
`tester.state<EditableTextState>(finder).toggleToolbar()` — long-press/right-click does not
reliably select in widget tests and `showToolbar()` returns false without a selection. Select all
first so **Copy** is enabled. Mock clipboard writes on `SystemChannels.platform` with method
`Clipboard.setData` (Flutter 3.50 has no `SystemChannels.clipboard`). To test drag selection, set
`debugDefaultTargetPlatformOverride = TargetPlatform.windows` (Android moves the caret instead)
and drive `tester.startGesture(..., kind: PointerDeviceKind.mouse, buttons: kPrimaryButton)`.
The menu's rect must stay `< 250 × 160` in the root overlay: it needs `IntrinsicWidth` +
`UnconstrainedBox`, and its follower offset is relative to `contextMenuAnchors.primaryAnchor`,
not the bottom edge of a tall field.

### Engine singleton & test isolation

`databaseEngine` is a **shared mutable global across tests in the same run**:

```dart
addTearDown(() => databaseEngine.reload()); // or SampleSqlEngine.instance.resetToDefaults()
final books = databaseEngine.getTable('library', 'public', 'books')!;
final count = books.rows.length;             // capture BEFORE the interaction
```

- Seed facts: `library.books` has 50 rows; `social_networks.users` has 50 rows. Primary keys
  are textual `id` values.
- Mutating tests should be appended at the end of the file and restore the sample engine in
  teardown.
- `SqlTable.rows` is a live list mutated in place — a reference captured before an insert
  still reflects it afterwards.

### Connection profile tests

- `AppPreferences.setSavedConnections([])` must stay empty on the next `load()`; `null` means
  "no stored list yet" and keeps the defaults.
- `SqlConnectionProfile.toJson/fromJson` round-trips dialect, host, port, database,
  credentials, SSL mode and URI. A stored entry without `dialect` decodes as `legacy: true`
  and must remain in the list (the connection dialog labels it unsupported).
- Legacy plaintext `saved_connections` in `SharedPreferences` migrates to secure storage and
  is removed from preferences.

### Reading widget state directly

```dart
tester.widget<CompassTheme>(find.byType(CompassTheme)).variant // variant is authoritative
tester.widget<CollectionTabBar>(find.byType(CollectionTabBar)).tabs
tester.widgetList<Container>(...) // inspect BoxDecoration colors vs variant.palette / CompassColors
```

### Keyboard events

```dart
tester.sendKeyEvent(LogicalKeyboardKey.backspace);
tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
```

Needs `DefaultTextEditingShortcuts` — wrap `Directionality` around a `CompassInput`, or pump
the full `CompassApp` (which includes it via `main()`'s wrapper).

## Recipe: adding a test

1. Append at the end of `main()` so shared-engine mutations can't affect earlier tests.
2. Start with the desktop surface setup + exception-drain loop (copy from the first test).
3. Pump `const CompassApp()` (full-app tests) or wrap a single widget in
   `Directionality(textDirection: TextDirection.ltr)` (+ `MediaQuery` + `CompassTheme` if it
   reads theme/inherits media).
4. Add a teardown that restores the sample engine if you mutate rows.
5. Prefer `find.descendant` scoping; tap icons via `CompassSvg.svgString` predicates; drain
   exceptions after every `pump()`.
6. Verify: `flutter analyze` then `flutter test`.

## Known quirks that look like bugs (they aren't)

- Overflow exceptions after pumps → drained by the loop (placeholder font).
- The default boot state (fresh `CompassApp`): **the connection popup is open** over
  `library.books` (rows section, table view, empty query, Rain Forest Night dark theme,
  sidebar with `library` + `social_networks` pre-expanded). Dismiss the popup before asserting
  on the shell.
- The custom copy/paste menu is inserted into the root `Overlay`; a widget pumped in isolation
  without an `Overlay` ancestor will throw when the menu tries to open.
- Mobile regressions use a 320–360 px surface and check that the table/structure/index views,
  action sheet, connection-modal footer (equal dialect tiles and the 2×2 action grid) and export
  cards do not overflow. The connection modal's phone layout is pinned by asserting the tile and
  footer-button rectangles (`getRect`), not just that the widgets exist.
