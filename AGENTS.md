# AGENTS.md — Rusa (SQL database client)

Read this first. It is the index and the rulebook; **do not rescan the whole repo** —
open only the specific doc and file listed for your task.

## What this is

**Rusa** is a SQL database client written in Flutter (Dart) for **PostgreSQL**,
**MySQL/MariaDB** and **SQL Server**. By default it runs fully against an in-memory local SQL engine
seeded with sample tables; connecting to a real server swaps the global engine
instance (`PostgresService`, `MysqlService` or `SqlServerService`).

- Active product: `lib/` (Dart/Flutter) — this is what you modify.
- **Repository:** <https://github.com/kodebineri/rusa-sql-community> (public, GPL-3.0).
  Note the repo slug is `rusa-sql-community`, while the *package* names stay `rusasql`
  (`README.md`, workflow `Homepage`/`URL`, Pages site `https://kodebineri.github.io/rusa-sql-community/`).
  The GitHub Pages base URL follows the repo name, so any rename must be mirrored in
  `README.md`, `docs/play-store-listing.md`, and the RPM `.repo`/Pages URLs in
  `.github/workflows/build-linux-packages.yml` (the RPM `baseurl` derives from
  `github.event.repository.name`, so it follows automatically; hard-coded ones do not).
- **State:** no Provider/Riverpod/Bloc; app state lives in `_CompassAppState` (`lib/main.dart`)
  and is updated with `setState`. Tabs are state, not routes.
- The React/TSX reference app it was ported from is **deleted from the repo** (commit
  `36cbc8d`; it lives only in git history). Dart comments saying "Converted from
  `src/components/X.tsx`" point at those deleted files — don't go looking for them in the tree.
- Platform dirs: `windows/`, `android/`, `ios/`, `linux/`, `macos/`. Linux/Windows ship as
  packages, Android via Play; iOS is source-build only. **macOS ships unsigned DMGs** built by
  `.github/workflows/build-macos.yml` (universal + Apple-Silicon-only); there is still no
  App Store / Mac App Store distribution, and the DMGs are ad-hoc signed and **notarization-free**,
  so users must Control-click → Open on first launch. The macOS Runner is preconfigured with the
  Rusa bundle id and icon set.
- **macOS entitlements are load-bearing.** `macos/Runner/Release.entitlements` must keep
  `com.apple.security.network.client` (database + SSH sockets) and
  `com.apple.security.files.user-selected.read-write` (file import/export). The app is
  sandboxed, so a missing network entitlement makes every connection fail **in release only**
  (`SocketException: Operation not permitted, errno = 1`) while debug still works — the debug
  profile carries its own network exceptions. `DebugProfile.entitlements` additionally needs
  `network.server` (Flutter tooling / hot reload) and `cs.allow-jit`. The macOS workflow
  asserts both release entitlements on the signed bundle, so a regression fails CI instead of
  shipping a DMG nobody can connect with.
- **Saving an export is platform-split.** `file_selector` only implements `getSaveLocation` on
  desktop; on Android/iOS the platform interface falls back to `getSavePath`, which throws
  `UnimplementedError: getSavePath() has not been implemented` (it used to surface as
  "Could not save file" in the export dialog). `lib/services/export_share.dart` streams the export
  into `<cache>/rusa_export/<stamp>/` and shares it from there. **Android** passes that exact path
  to the `rusa/export_share` channel (`MainActivity.kt`), which turns it into a `FileProvider`
  content URI and starts the chooser — the file is never written a second time. Do **not** route
  Android back through `share_plus`: it copies anything outside its own `cache/share_plus/` folder
  (a second full write) and throws `IOException` for files already inside it. **iOS** uses
  `share_plus` (that path does not copy). Day-old export directories are swept on the next export.
  Desktop keeps the `FileSaveLocation` path, and the streamed `SqlFileSink` writes bytes straight to
  disk on every platform, so a large export never has to fit in RAM. The provider root that makes
  this work is `android/app/src/main/res/xml/export_file_paths.xml` (`rusa_export/` under the cache
  dir) — a file outside it makes `getUriForFile` throw.
- Saved connection profiles live in platform secure storage (`flutter_secure_storage`;
  Android `minSdk 24`, Linux needs `libsecret-1-dev` to build); EULA/theme flags stay in
  `SharedPreferences`.
- Tests live in `test/` (see `docs/testing.md`). Keep them green during the SQL rewrite.
- Sample data sources of truth: `sample_library.json`, `sample_social_network.json` (repo root),
  mirrored as SQL tables in `SampleSqlEngine.seedSampleData()`.
- Legal text: `EULA.md` and `PRIVACY.md` (repo root) — bundled as Flutter assets
  (`pubspec.yaml`) and rendered by `EulaModal` / `OnboardingModal` (its last slide) /
  `PrivacyPolicyModal` via `CompassMarkdownView`; edit the Markdown, not the widgets.
- `README.md` is the user-facing README (about + per-OS install instructions). Keep its
  commands, URLs, and GPG fingerprint in sync when the release pipeline, package names,
  Pages repo layout, or signing key change (`public.key` at the repo root is that signing
  key, published to the Pages site as `KEY.gpg`).
- **Branding:** the product name is **Rusa SQL**, tagline "a SQL database client". The
  letterspaced wordmark reads `r u s a   s q l` (onboarding header + slide 1, About). The
  internal/technical names are `rusasql`: Dart package `rusa_sql`, icon constant
  `CompassSvgIcons.rusa`, Linux package/repo `rusasql`, Windows binary `rusasql.exe`. User-visible
  strings must not say "Compass" and must not use any project's logo — the brand mark is
  `CompassSvgIcons.rusa` (deer mark). PostgreSQL, MySQL/MariaDB and SQL Server appear only
  descriptively, and About / EULA / Privacy carry a non-affiliation disclaimer.
- **Launcher icon:** `assets/icon/icon.png` (1024×1024, no alpha) is the source of truth.
  `flutter_launcher_icons` (dev dependency; `flutter_launcher_icons:` in `pubspec.yaml` covers
  android, ios, windows and `macos: generate: true`) generates the Android resources, both
  `AppIcon.appiconset`s (iOS and `macos/Runner/Assets.xcassets/`) and
  `windows/runner/resources/app_icon.ico`. **Android is not fed the poster PNG.** `icon.png` is a
  square poster (deer + an `SQL` pill in the bottom-right corner); a launcher masks the icon into
  its own shape, so a plain square bitmap is treated as a *legacy* icon and Android shrinks it onto
  a white plate — the "small logo in a big white circle" look. `tool/generate_android_icons.dart`
  cuts the deer out of the poster (the mark is symmetric, the pill is not, so the crop is measured
  on the left half and mirrored; the pill never leaks in) and writes three files:
  `assets/icon/android_foreground.png` (deer over the icon's own navy `#123354`, sized so nothing
  is clipped by the visible 72 dp circle), `assets/icon/android_legacy.png` (square icon for
  API < 26, mark at 88 % of the canvas) and `assets/icon/android_monochrome.png` (Android 13
  themed-icon silhouette). `pubspec.yaml` points `image_path_android`, `adaptive_icon_*` and
  `adaptive_icon_foreground_inset: 0` at them (the default 16 % inset would shrink the layers a
  second time). So after replacing `icon.png` run
  `dart run tool/generate_android_icons.dart && dart run flutter_launcher_icons` — then check
  `ios/Runner.xcodeproj/project.pbxproj`: the plugin wrongly rewrites
  `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` to `AppIcon` (it must stay
  `YES`). It also rewrites `windows/runner/resources/app_icon.ico` and normalizes
  `macos/.../AppIcon.appiconset/Contents.json`, neither of which it should own — `git checkout`
  those two after a run (the Windows workflows regenerate the `.ico` from
  `tool/generate_installer_icon.dart` anyway).
- **Identifiers:** OS app id is **`com.kodebineri.rusasql`** (Android `applicationId`/`namespace`
  + `MainActivity` package under `kotlin/com/kodebineri/rusasql/`, iOS/macOS
  `PRODUCT_BUNDLE_IDENTIFIER`; macOS `macos/Runner/Configs/AppInfo.xcconfig`, where
  `PRODUCT_NAME = rusasql` is only the binary name). Hyphens are **not** valid in an Android
  application id, which is why the id has no `-`. Windows `Runner.rc` uses
  `CompanyName = kodebineri` / `ProductName = Rusa SQL` (binary is `rusasql.exe`). The **Dart
  package name is `rusa_sql`** (`name:` in `pubspec.yaml`, so imports use
  `package:rusa_sql/…`); the Linux package/repo is **`rusasql`**. The OS-visible
  display name is **Rusa SQL** (Android label, iOS `CFBundleDisplayName`/`CFBundleName`,
  Linux window title, Windows ProductName), and the in-app brand copy (onboarding, About,
  connection dialog, EULA, Privacy) uses "Rusa SQL" too. macOS `PRODUCT_NAME = rusasql` stays
  the bundle/binary name (`rusasql.app`); its menu-bar title comes from the
  `CFBundleDisplayName`/`CFBundleName` entries in `macos/Runner/Info.plist`.
- **Version:** `version:` in `pubspec.yaml` is duplicated in `lib/app_info.dart`
  (`AppInfo.version` / `buildNumber`); bump both or the
  `AboutModal.appVersion mirrors pubspec.yaml` test fails. Release workflows derive package
  versions from the pushed `v*` tag.

## Current status — read before you change anything

_The MongoDB → SQL rewrite is in progress. `docs/sql-api-contract.md` is the API contract
for the new models, engine and widget callbacks; read it before touching data or view code._

- **Keep tests green.** The phone-layout tests guard the 320 px table/schema/index views,
  the action sheet height cap, the connection-modal footer, the export format cards, the
  `SQL` header action opening a Query tab, and the keyboard inset above the shell content.
- **`flutter analyze` is not clean on Flutter ≥3.47.** It reports 1 `deprecated_member_use`
  info — `package:flutter/cupertino.dart` in `lib/utils/json_syntax_text_controller.dart` —
  and exits 1. It is a pre-existing, harmless core-type import; CI does not run analyze, so
  don't assume you caused it. `analysis_options.yaml` excludes `build/` and all native
  platform dirs, so native-side edits are never analyzed.
- **Theme source of truth:** `rainForestNight` is the default (not Dracula), with eight
  variants (four dark / four light). If docs or comments drift again, trust
  `CompassThemeVariant` / `defaultVariant` and `OnboardingModal.previewVariants`.
- **A returning user boots into the connection popup** (`_isConnectModalOpen = true`, decided
  by `_loadPreferences`). Full-app widget tests must dismiss it first — use the
  `closeConnectionPopup(tester)` helper in `test/widget_test.dart`, or shell taps land on the
  modal backdrop. A first-time user boots into the welcome tour instead (see below).
- **Queries do not execute on type.** `CompassQueryBar` commits the SQL options only on
  **Execute**; typing just validates. Tests must tap Execute before asserting `onChangeOptions`.
- **First run is the welcome tour, which ends in EULA acceptance.** `OnboardingModal`
  (`lib/widgets/modals/onboarding_modal.dart`) covers the whole window with four slides —
  welcome → sample data → theme → terms — and its last slide is the only way past it (no
  close button, no backdrop dismiss; **Skip** jumps *to* the terms slide, never past it).
  The terms slide renders the **full `EULA.md` inline** and the primary action stays
  **disabled until the "I accept the End User License Agreement (EULA)." box is ticked**
  (first run only; a replay shows **Done** with no acceptance box).
  Accepting persists `eula_accepted`; the "don't show this again" box persists
  `onboarding_done`; the theme slide persists `theme_variant`. All three go through
  `AppPreferences` (`lib/services/app_preferences.dart`). The tour is shown when
  `!eula_accepted || !onboarding_done` (an absent `onboarding_done` means *done*, so
  upgrades never see it), and while it is shown the **connect popup does not auto-open**.
  Finishing the tour (first run) then opens the **connection dialog** — the local sample
  database is never presented as the default view (`_finishOnboarding` sets
  `_isConnectModalOpen = _connection == null`, so a replay from a live session keeps its
  connection). The same applies to **Disconnect**: `_handleDisconnect` falls back to the
  sample engine and re-opens the connection dialog. Re-open the tour from
  the header `⋮` menu / touch action sheet → **Show Welcome Screen** (above About).
  **Design language:** mirrors the reference `OnboardingPage.tsx` (minimal header +
  `n / N` counter + Skip, one centered 448 px column, 12 px-radius cards with an accent
  border/ring when selected, quiet bottom bar). Keep new slides in that vocabulary
  (see `docs/ui.md` → `OnboardingModal`).
- **Theme menu:** the header options menu and touch action sheet group the eight variants as
  `DARK THEMES` / `LIGHT THEMES`; the variant names are in invariant 11.
- **Structure tab:** the former Schema tab is now **Structure** (`_activeTab == 'structure'`;
  saved `'schema'` tabs migrate on activation). `StructureView` lists `SqlTable.columns`;
  add/edit goes through `ColumnModal` → `ColumnSqlConfirmationModal`, and delete goes straight
  to that confirmation. `buildColumnAlterStatements` is the only source of the displayed and
  executed ALTER SQL; do not hand-build a second preview in a widget.
- **Releases:** pushing a `v*` tag triggers `.github/workflows/build-linux-packages.yml`.
  It builds Debian, Arch and Fedora packages for amd64/arm64 (native arm runners), then
  publishes one GitHub Pages site with `apt/`, `arch/` and `rpm/` subdirectories plus one
  GitHub release. **No CI runs analyze or tests.** Windows is two workflows, each with an
  x64 + Arm64 matrix: the Arm64 leg runs on the native `windows-11-arm` runner (public repos
  only) and clones the SDK from git because Flutter ships no Windows Arm64 SDK archive yet;
  each leg asserts the built `rusasql.exe` PE machine field (`0x8664` / `0xAA64`) before
  packaging.
  - `build-windows.yml` → portable `.zip` + NSIS setup EXE (`windows/installer.nsi`).
  - `build-windows-msix.yml` → `.msix` for the Microsoft Store. MSIX (not the NSIS EXE) is
    the Store route because policy 10.2.9 requires a CA-chained signature on every PE file;
    Store-submitted MSIX is signed by Microsoft. Identity comes from repository **variables**
    (`MSIX_IDENTITY_NAME`, `MSIX_PUBLISHER`, `MSIX_PUBLISHER_DISPLAY`, `MSIX_DISPLAY_NAME`) —
    see the `msix_config:` block in `pubspec.yaml` plus its "three publishers" note.
  Both workflows run `dart run tool/generate_installer_icon.dart` before building, so a stale
  committed `.ico` cannot reach a release. That tool is the single source of the icon
  pipeline: `app_icon.ico` (launcher/EXE) is the deer at 9 sizes; `installer.ico` /
  `uninstaller.ico` use `assets/icon/setup.png` at ≥48 px and fall back to the deer below
  that, because the "INSTALL" lettering in the setup art is unreadable at 16–32 px. It is
  pure Dart (`package:image`) so a stock Windows runner needs no Python.
  **The `latest` release is a copy, never a build.** `.github/workflows/publish-latest-release.yml`
  (via `tool/publish_latest_release.py`) downloads the newest versioned release's assets,
  renames the version segment to `latest` (`rusasql_1.0.1_windows_x64.zip` →
  `rusasql_latest_windows_x64.zip`), and recreates the `latest` release. It runs after any of
  the four build workflows completes, on a `latest` tag push, or manually. Bytes are never
  modified, so signatures stay valid; `make_latest: false` keeps GitHub's "Latest" badge (and
  the README's `releases/latest` link) on the versioned release. All four build workflows
  trigger on `v*` only, and each version derivation treats a tag literally named `latest` as
  the dev build, so pushing `latest` can never trigger a real build over the copy.
  **Pages must be enabled with Source: GitHub Actions** (not "Deploy from a branch"), or
  `deploy-pages@v4` fails and the README's `KEY.gpg` / `apt/` / `arch/` / `rpm/` URLs 404.
  `KEY.gpg` is *generated* by the job (`gpg --armor --export`), not uploaded — so the
  `GPG_PRIVATE_KEY` secret must be the same key committed as `public.key`, or the published
  key won't match the fingerprint the README tells users to trust. The
  `preflight-signing-key` job enforces this: it imports the secret, compares its fingerprint
  with `public.key`, and gates `build-deb`/`build-arch`/`build-rpm` on a match, so a wrong
  key fails in seconds rather than after six artifact builds. Current signing key:
  **Ed25519** `17D8 446B 856B 5B50 98C0 E137 D689 76D1 4E51 EB9F` (uid
  `Kodebineri Software <kodebineri@gmail.com>`); the README's fingerprint and
  `pacman-key --lsign-key` must be updated whenever it changes.
  **RPM signing gotcha:** `rpmsign` accepts no gpg options. `--pinentry-mode` /
  `--passphrase-fd` belong in `%_gpg_sign_cmd_extra_args` in `~/.rpmmacros`; passing them
  to `rpmsign` aborts with `unknown option` and leaves the package unsigned, which used to
  slip through to the "RPM build warnings" block instead of failing the job. The step now
  runs `rpm -Kv` and exits non-zero if a package is unsigned.
  **Unattended signing in `publish`:** every tool there shells out to `gpg --batch`, so a
  passphrase-protected key fails with `Sorry, we are in batchmode - can't get input`
  (aptly's message is `ERROR: unable to publish: unable to detached sign file`). Each needs
  a different hook: aptly takes `-passphrase-file` (run it via `mktemp` + `chmod 600`, never
  `-passphrase`, which exposes the secret in argv); `repo-add --sign` has no such flag, so
  the `Build Pacman Repository` step presets the passphrase into gpg-agent
  (`allow-preset-passphrase` + `gpg-preset-passphrase --preset <keygrip>`, keygrip taken
  from the `S`-capable secret key); the Fedora container signs with `--passphrase-fd 0`
  directly. `GPG_PASSPHRASE` must be set on each of those steps' `env:`.

## Commands

| Task | Command |
|---|---|
| Static analysis | `flutter analyze` (1 pre-existing deprecation info; see status) |
| Tests | `flutter test` |
| Run a single test file | `flutter test test/widget_test.dart` |
| Run one test by name | `flutter test test/widget_test.dart --plain-name "exact test name"` |
| Run desktop app (Windows) | `flutter run -d windows` |
| Run desktop app (Linux) | `flutter run -d linux` |
| Run desktop app (macOS) | `flutter run -d macos` (needs Xcode) |
| Run on Android | `flutter run -d <device>` (needs `INTERNET` — already in the main manifest) |
| Build Linux release | `flutter build linux --release` |
| Build Windows release | `flutter build windows --release` |
| Build macOS release | `flutter build macos --release` |
| Build Android APK | `flutter build apk --release` |
| Regenerate launcher icons | `dart run flutter_launcher_icons` (after replacing `assets/icon/icon.png`) |

Run `flutter analyze` before `flutter test`; keep tests green and introduce no new analyze
issues (the 3 above are pre-existing). There is no JS/npm build step, codegen, or `build_runner`
in the repo — Flutter tooling only.

## Doc index

| Doc | Read when you need to… |
|---|---|
| `docs/sql-api-contract.md` | check the target API shapes for the SQL rewrite (models, engine, widget callbacks) |
| `docs/architecture.md` | understand app shell, state fields, navigation, tabs, CRUD handlers, modal orchestration, `build()` layout, or edit `lib/main.dart` |
| `docs/engine.md` | touch SQL engine behavior, seed tables, indexes, models, or connect/live-server logic (`lib/services/*`, `lib/models/*`) |
| `docs/ui.md` | touch any widget: modals, table views, header/sidebar/query bar/tab bar/Query tab, icons, or theme (`lib/widgets/*`, `lib/theme/*`, `lib/icons/*`) |
| `docs/testing.md` | write or fix tests in `test/` |
| `docs/play-store-listing.md` | prepare Google Play metadata, screenshots, data-safety answers, or a release checklist |
| `docs/microsoft-store-listing.md` | prepare Microsoft Store metadata (description, features, keywords), desktop screenshots, MSIX certification notes, or the Windows Store release checklist |
| `docs/performance-benchmarks.md` | refresh/cite Windows startup, memory and binary-size numbers (one-off local measurements, 2026-12-10) |

## Hard invariants (do not break)

1. **No Material app.** No `MaterialApp`, `Scaffold`, `Navigator`, `Theme`, or `Icon` widgets
   (`pubspec.yaml` sets `uses-material-design: false`). Root is `AnnotatedRegion` →
   `CompassTheme` → manual `MediaQuery` → `Directionality` →
   `TapRegionSurface` → `Overlay(key: _overlayKey, initialEntries: [_shellEntry])`; the shell
   (`_buildShell`) is a `Stack` living inside that overlay (see `docs/architecture.md`). The
   `TapRegionSurface` + `Overlay` exist so tap-outside dismissal reaches the custom copy/paste
   menu. `runApp(const DefaultTextEditingShortcuts(child: CompassApp()))` is **load-bearing** —
   `CompassInput` uses `CompassEditableText` (bare `EditableText`), which loses
   Backspace/arrows/Ctrl+C without it.
2. **No external sample data.** Seed data comes only from the two root JSON files, mirrored as
   Dart literals inside `SampleSqlEngine.seedSampleData()` as `library` and `social_networks`
   SQL tables. Never add third-party datasets.
3. **JSON files ⇄ Dart seed are hand-mirrored.** The JSON files are NOT loaded at runtime
   (not in pubspec assets). If you edit `sample_library.json` / `sample_social_network.json`,
   you must edit `seedSampleData()` in `lib/services/sample_sql_engine.dart` to match
   (`$oid` becomes the textual primary key `id`; `$date` becomes ISO-8601 with `.000Z`).
4. **Engine access is only through the global `databaseEngine`** (`lib/services/sql_engine.dart`):
   `SqlEngine databaseEngine = SampleSqlEngine.instance;`. It is a mutable top-level
   global, swapped to a `PostgresService`/`MysqlService` on connect and back on disconnect;
   call `setState` afterwards. Synchronous reads (`findRows`, `analyzeSchema`) happen in
   `build()`; async loads/mutations must call `notifyChanged()` so the shell rebuilds.
5. **Closed modals render `SizedBox.shrink()`.** Every root-stack modal returns shrink when
   `!isOpen`, so closed modal children are constructed but **not mounted** (finders won't see
   them; no stray hit-testing). Most use `CompassModalShell`; `ConnectionModal` has its own
   `Positioned.fill` overlay. All modals plus the
   two `CompassActionSheet` overlays (header + query bar) live permanently in the root
   `Stack`. `OnboardingModal` follows the same rule but is a full-window cover.
6. **Row form callbacks return `String?`**: `null` = success (modal closes itself), non-null
   = error message shown in the modal's `CompassErrorBanner`. The handler in `main.dart` must
   NOT close the modal on failure.
7. **Insert-vs-update guard:** update only when editing an existing row and it is not a clone.
   A clone must always insert a new row with a fresh primary key.
8. **Surface real driver errors.** SQL services report server/driver messages verbatim via
   `onError`/`lastError` and the connecting modal; never fabricate legacy Mongo-style codes.
9. **Never throw out of `build()`.** `findRows` returns an empty result on parse errors;
   SQL input parsing uses try/catch in the services. Keep it that way.
10. **Icons are `CompassSvg` + `CompassSvgIcons.<name>`** (inline SVG string constants in
    `lib/icons/compass_svg_icons.dart`), never Material `Icon`. Add new ones as new
    `static const String` SVG literals. The dialect marks (`postgresql`, `mysql`,
    `sqlServer`) are reached through `SqlDialectIcon` (`lib/icons/sql_dialect_icon.dart`),
    never referenced directly; SQL Server keeps its neutral DNA-helix glyph because
    Microsoft's mark is not redistributable.
11. **Theme:** colors come from `CompassTheme.of(context)` getters, which resolve the
    selected `CompassThemeVariant`'s `CompassPalette` (`lib/theme/compass_theme_presets.dart`:
    dark = `rainForestNight` (**default**), `dracula`, `tokyoNight`, `nightOwl`; light =
    `sunnyRainForest`, `monokaiLight`, `tokyoNightLight`, `materialLight`). The
    `CompassTheme` InheritedWidget carries the `variant`; `CompassColors` still holds semantic
    tokens (error/warning/info, `modalOverlay`, scrollbars). Styles come from
    `CompassTypography` factories. In `main.dart` State use
    `CompassTheme.palette(_themeVariant)` — the State's context sits *above* the provider, so
    `CompassTheme.of(context)` would silently fall back to the default. Users pick a theme from
    the header options menu (above Report Bug) or the touch action sheet; both call
    `onSelectTheme` → `setState(_themeVariant)`.
12. **State field names (easy to get wrong):** section = `_activeTab`
    (`rows|sql|structure|relations|indexes|triggers|partitions|ddl`; `ddl` — the "Show DDL"
    tab — is shown for tables and views alike, while `relations`, `triggers` and `partitions`
    are tables only),
    view mode = `_docViewMode` (`tree|json|table`), tab index = `_activeTabIndex`
    (`-1` = none sentinel). There is no `_activeSection` or `_activeTabId`.
    A **SQL tab** (`CollectionTab.isSqlTab`, opened by the header **SQL** / touch sheet) is
    pinned to `_activeTab == 'sql'` and skips `_buildTableHeader`: no section tabs, no rows
    query bar. Its editor buffer and last result live on the tab (`sqlText`, `lastSql`,
    `lastResult`, `lastResultPage`), not in the widget, so switching tabs and coming back
    restores what was typed and shown.
    A **function tab** (`CollectionTab.isFunctionTab`, sidebar → `FUNCTIONS`) stores the
    function name in `tableName`, pins `_activeTab` to `'ddl'`, hides the section tabs and
    renders the read-only `CREATE FUNCTION` text via `ShowDdlView(objectLabel: 'Function')`.
13. **Touch layer (mobile/tablet):** metrics come from `CompassDensity.of(context)`
    (`lib/theme/compass_density.dart`; tap target 20 dp desktop / **44 dp** touch). The touch
    profile is used when the viewport is < 768 dp wide **or**
    `CompassDensity.isTouchPrimaryPlatform` is true (Android/iOS/Fuchsia, read from `dart:io`,
    so tests and macOS use the desktop profile) — this keeps 8-inch tablets in landscape
    finger-sized. The docked desktop layout switches at 1024 dp on touch platforms
    (`desktopBreakpointFor`). Icon-only controls use `CompassIconButton` (guarantees the hit
    area without changing the glyph size); hover/tap feedback uses `CompassHover` (builder
    API — the control paints its own hover fill); actions that do not fit go into
    `CompassActionSheet`, which is a root-`Stack` child like the modals. Never hard-code
    tap-target sizes. The OS text scale is clamped to **0.8–1.3** and the shell `Column` is
    wrapped in `SafeArea(top: false)` (both in `_CompassAppState.build`), so the dense layout
    survives an Android/iOS font-size setting and the bottom inset (nav bar / home indicator)
    — see `docs/ui.md` → "System insets and OS text scaling".
14. **Text selection is hand-rolled** (`lib/widgets/compass_text_menu.dart`). Material's
    `AdaptiveTextSelectionToolbar` needs `MaterialLocalizations`, so bare `EditableText`s get
    `contextMenuBuilder: compassTextContextMenuBuilderFor(link, density: …)` +
    `onTapOutside: compassHandleTapOutside`, and must be wrapped in a
    `CompositedTransformTarget(link: …)` carrying a matching `LayerLink` (otherwise the menu
    opens in the window corner). Copy/paste do nothing at all without this. A bare `EditableText`
    also has **no gesture handlers**: Flutter 3.50 puts tap/drag/long-press/right-click selection in
    `TextSelectionGestureDetectorBuilder`, so every editable field uses `CompassEditableText`
    (`lib/widgets/compass_editable_text.dart`) and the read-only values use `CompassSelectableText`;
    do not replace either with a bare `EditableText`. `CompassEditableText` supplies a default
    `theme.accent.withValues(alpha: 0.35)` selection highlight, so all inputs visibly highlight
    selected text. The menu is offset from `EditableTextState.contextMenuAnchors` and content-sized
    in the root overlay. Read-only document values use `CompassSelectableText`
    (`lib/widgets/compass_selectable_text.dart`), a read-only `EditableText` wrapped in
    `TextSelectionGestureDetectorBuilder` — the tree badge and leaf values, JSON body and table
    cells are selectable/copyable; headers, keys and collapsed summaries stay plain `Text`.

## Known dead-ends / no-op code (don't "fix" silently, don't rely on)

- `google_fonts` is in pubspec but never imported. The UI fonts **do** ship: `Inter`,
  `JetBrains Mono` and `Outfit` are declared under `flutter: fonts:` in `pubspec.yaml` and
  committed in `assets/fonts/` (see `docs/ui.md` → `CompassTypography`), so the same typefaces
  render on Windows, Android, iOS and Linux. Keep `CompassTypography` families/weights in sync
  with `pubspec.yaml`.
- `temp_test.txt` (repo root) is a tracked scratch copy of two tests that already live in
  `test/`; nothing reads it — don't treat it as a source or bother updating it.
- The **sidebar search box works** — `_searchQuery` is mutable and filters the database tree
  client-side (`compass_sidebar.dart`).
- Legacy connection profiles written by MongoDB-only builds are kept in secure storage and
  marked `legacy: true`; the connection dialog labels them unsupported. Do not silently drop
  them — let the user delete them.

## Quick symbol map

| Symbol | File |
|---|---|
| `CompassApp`, `_CompassAppState`, `main()` | `lib/main.dart` |
| `databaseEngine` (global) | `lib/services/sql_engine.dart` |
| `SqlEngine` / `SqlEngineBase` (mirror contract) | `lib/services/database_engine.dart` |
| `SampleSqlEngine` (seed, find, CRUD, SQL) | `lib/services/sample_sql_engine.dart` |
| `PostgresService`, `MysqlService`, `SqlServerService` (live servers) | `lib/services/postgres_service.dart`, `lib/services/mysql_service.dart`, `lib/services/sql_server_service.dart` |
| SQL models (`SqlConnectionProfile`, `SqlDatabase`, `SqlSchema`, `SqlTable`, `SqlRow`, `SqlColumn`, `SqlQueryOptions`, …) | `lib/models/sql_models.dart` |
| `CollectionTab` | `lib/models/collection_tab.dart` |
| Modal primitives (`CompassModalShell`, `CompassInput`, buttons) | `lib/widgets/modals/compass_modal.dart` |
| `ConnectionModal` (dialect + URI + saved profiles) | `lib/widgets/modals/connection_modal.dart` |
| `EulaModal` (renders the bundled `EULA.md`) | `lib/widgets/modals/eula_modal.dart` |
| `OnboardingModal` (first-run welcome tour + EULA acceptance) | `lib/widgets/modals/onboarding_modal.dart` |
| `PrivacyPolicyModal` (renders the bundled `PRIVACY.md`) | `lib/widgets/modals/privacy_policy_modal.dart` |
| `AboutModal` (logo, app name, version) | `lib/widgets/modals/about_modal.dart` |
| `appPreferences` (secure storage + `SharedPreferences` wrapper) | `lib/services/app_preferences.dart` |
| `AppInfo` (app version, mirror of `pubspec.yaml`) | `lib/app_info.dart` |
| `CompassMarkdownView` (dependency-free Markdown renderer) | `lib/widgets/compass_markdown_view.dart` |
| `CompassActionSheet` (touch overflow sheet) | `lib/widgets/modals/compass_action_sheet.dart` |
| `SqlQueryView` (Query tab: SQL editor, Auto Format, paged results, export) | `lib/widgets/views/aggregations_view.dart` |
| `formatSql` (whitespace-only SQL prettifier) | `lib/utils/sql_formatter.dart` |
| `RelationsView`, `TriggersView` (foreign keys / triggers tabs), `SqlRelation`, `SqlTrigger`, `SqlFunction` | `lib/widgets/views/relations_view.dart`, `triggers_view.dart`, `lib/models/sql_models.dart` |
| `SshTunnel` (loopback forward through a jump host), `SshTunnelConfig` | `lib/services/ssh_tunnel.dart`, `lib/models/sql_models.dart` |
| `importRows` (append/replace + duplicate policy + `onProgress`), `parseSqlInsertRows`, `buildSqlInsertStatements`, `SqlImportMode`, `SqlImportConflict`, `SqlImportProgressCallback` | `lib/services/database_engine.dart`, `lib/utils/sql_import_parser.dart`, `lib/utils/sql_export.dart`, `lib/models/sql_models.dart` |
| `RowExporter`, `runSqlExport`, `SqlFileSink`, `SqlMemorySink`, `SqlExportFormat` (streamed export) | `lib/services/row_exporter.dart` |
| `CompassIconButton`, `CompassHover`, `CompassProgressBar` (indeterminate or `value: 0–1`) | `lib/widgets/compass_icon_button.dart`, `lib/widgets/compass_hover.dart`, `lib/widgets/compass_progress_bar.dart` |
| `CompassTheme`, `CompassThemeVariant` / `CompassPalette`, `CompassColors`, `CompassTypography`, `CompassDensity` | `lib/theme/` |
| `CompassSvg`, `CompassSvgIcons` | `lib/icons/compass_svg_icons.dart` |
| `CompassTextContextMenu`, `compassTextContextMenuBuilderFor`, `compassHandleTapOutside` | `lib/widgets/compass_text_menu.dart` |
| `CompassEditableText` (editable fields with selection gestures + custom menu) | `lib/widgets/compass_editable_text.dart` |
| `CompassSelectableText` (read-only, copyable document values), `.rich`, `_SpanTextController` | `lib/widgets/compass_selectable_text.dart` |
| `JsonSyntaxTextController` (legacy JSON syntax colouring controller) | `lib/utils/json_syntax_text_controller.dart` |
| Tests | `test/` (see `docs/testing.md`) |
