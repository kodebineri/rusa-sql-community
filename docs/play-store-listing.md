# Google Play listing — Rusa SQL

Ready-to-paste store metadata. Character limits are shown next to each field.

Live listing: <https://play.google.com/store/apps/details?id=com.kodebineri.rusasql>
(package `com.kodebineri.rusasql`).

## Positioning

The app is not trying to beat a desktop client (DBeaver, TablePlus, DataGrip already
own that). The claim that converts is narrower and more credible:

> **A real SQL client that fits in your pocket — for when you're away from your desk.**

Every listing asset should answer one doubt in the first two seconds: *is this a serious
tool, or a viewer?* Lead with a populated query result (proof of substance), then bundled
sample data (proof you can try it with zero setup). Features are supporting evidence, not
the pitch. Two things to avoid: claiming desktop parity (unwinnable, and developers
distrust overreach) and selling cosmetics — themes are a setting, not a value proposition.

## App name (max 30)

```text
Rusa SQL: Database Client
```

25 characters. `Rusa SQL` is the product name and must match the launcher label
(`android:label` in `android/app/src/main/AndroidManifest.xml`), the Windows MSIX
`display_name` and the README title — the store title and the icon caption should not
disagree. `Database Client` supplies the category keywords without borrowing a server
project's trademark. Keep the non-affiliation disclaimer in the full description.

The brand already contains `SQL`, so repeating it is legal but redundant:

```text
Rusa SQL: SQL Database Client
```

29 characters — still inside the limit, if you want `SQL` twice for search weight.

Runner-up, if you want the server names in the title for search:

```text
Rusa SQL: PostgreSQL & MySQL Client
```

35 characters — **over the 30 limit**, so it cannot ship as-is. `Rusa SQL: MySQL Client`
(23) fits but names only one server; server names belong in the short and full
descriptions, not the title.

Fallback if Play review objects:

```text
Rusa SQL: SQL Client
```

20 characters. The older pre-1.0 form `Rusa: SQL Database Client` (25) is also valid if
`Rusa SQL` is rejected as a title, but then the store title no longer matches the app
label. Name PostgreSQL, MySQL, MariaDB and SQL Server descriptively in the full
description only, never in the app title.

## Short description (max 80)

Recommended:

```text
SQL client for PostgreSQL, MySQL, MariaDB & SQL Server — on the go.
```

67 characters (69 bytes — the em dash is 3 bytes in UTF-8, and Play counts bytes).
Category keyword first, all four supported servers, then the differentiator. This is the
string that appears in search results next to the icon, so it carries the positioning for
anyone who never opens the listing.

Alternative if you prefer the actions over the server list:

```text
Query, browse & edit PostgreSQL, MySQL and SQL Server from your phone.
```

70 characters / 70 bytes. Leads with verbs; still names three servers.

Both are ≤ 80. Check with `python -c "print(len(open('f','rb').read()))"` or `wc -c` before
pasting — Play measures bytes, not characters.

## Full description (max 4000)

```text
Rusa SQL is an independent SQL database client for Android, built for developers who need to inspect and fix a database while away from their desk — on a train, in a meeting, or on call.

Try it immediately: bundled sample tables are included, so you can explore every screen without a server, an account, or a connection string.

WHY DEVELOPERS KEEP IT INSTALLED
• A real SQL client, not a viewer: raw SQL, paginated results, working schema tools
• Nothing connects until you press Find — large tables are never scanned by accident
• No account, no ads, no analytics, no telemetry

CONNECT
• PostgreSQL, MySQL, MariaDB and Microsoft SQL Server
• postgresql://, mysql:// and sqlserver:// connection strings, or fill in host, port and credentials
• SSL/TLS modes (disable, prefer, require) with a plain warning when you weaken them
• SSH tunnel through a jump host, with password or private-key authentication
• Save profiles on your device and reconnect after a restart

BROWSE AND QUERY
• Databases, schemas and tables in a collapsible, searchable sidebar
• Rows as a table, formatted JSON, or a tree
• Filter, sort, skip and limit results — committed explicitly with Find
• Query time and row counts on every result

SQL
• Syntax-aware SQL editor with an Auto Format button
• Full SELECT support: joins, GROUP BY, ORDER BY, and aggregate functions
• Paged result grid you can export straight to a file or the clipboard
• A dedicated SQL tab you can keep open while you browse

EDIT ROWS SAFELY
• Insert, edit, clone and delete rows through a form, not raw JSON
• Every field is validated against its column type as you type — a string in an integer column is flagged before you save
• Set a value to NULL or let the column default apply, with the two states kept distinct
• Import and export JSON, CSV, and SQL INSERT statements, from a file or the clipboard
• Choose append or replace on import, and which row wins a primary-key clash
• Live progress and row counts during long imports and exports

SCHEMA, INDEXES AND PARTITIONS
• Structure tab: column types, nullability, defaults, comments and primary-key flags
• Indexes: create and drop, including unique indexes; primary keys clearly marked
• Relations (foreign keys) and triggers per table
• Partitions for PostgreSQL and MySQL, with the dialect-specific clause shown before it runs
• Show DDL for any table or view, generated from the live catalogue
• Edit an existing view's definition

LOOK AND FEEL
• Eight themes across dark and light palettes
• Responsive layouts for phone, tablet and desktop, with finger-sized touch targets
• Works on Android 7.0 and later, on both phones and tablets

PRIVATE BY DESIGN
• No account, ads, analytics, or telemetry
• Credentials and database contents travel only between your device and the server you choose
• Saved connection profiles stay in encrypted platform storage on your device, never on a server of ours
• Bundled sample tables contain no personal information

ABOUT
Rusa SQL is an independent, unofficial client. It is not affiliated with, endorsed by, or sponsored by the PostgreSQL, MySQL/MariaDB or Microsoft SQL Server projects or their trademark owners. Those names are used only to describe the servers Rusa SQL can connect to.

Rusa SQL requires Android 7.0 or later. A PostgreSQL, MySQL, MariaDB, or SQL Server instance is required for live connections; sample tables are included so you can explore without one.
```

Count before pasting (limit 4000 bytes): 3510 bytes / 3432 characters. Comfortable headroom.

## What's new (max 500)

```text
• PostgreSQL, MySQL, MariaDB and SQL Server support
• SSH tunnels, password or private-key auth
• Form-based row editing with live type checks
• Insert, edit, clone and delete rows; NULL or defaults
• Rows as table, JSON or tree
• Raw SQL editor with paged, exportable results
• Structure, indexes, relations, triggers, partitions
• Show DDL for any table or view
• Import and export JSON, CSV and SQL
• Eight themes, responsive phone and tablet layouts
• Bundled sample tables, no server needed
```

517 bytes / 495 characters (limit 500 bytes). The `•` bullets cost 3 bytes each, so trim
bullets before trimming words if you need room.

## Store settings

| Setting | Value |
|---|---|
| App name | `Rusa SQL: Database Client` (25 / 30) |
| Short description | `SQL client for PostgreSQL, MySQL, MariaDB & SQL Server — on the go.` (70 / 80) |
| Category | **Productivity** (the live listing's category; Tools is the alternative) |
| Tags | Developer tools, Database, Productivity |
| Contact email | `support@deveditortools.com` (monitored) |
| Privacy policy URL | `https://github.com/kodebineri/rusa-sql-community/blob/main/PRIVACY.md` |
| Website | Optional: `https://github.com/kodebineri/rusa-sql-community` |
| Ads | No |
| In-app purchases | No |
| Target audience | **18+** (developer tool; keeps it out of Families) |
| Content rating | **Rated for 3+** (questionnaire complete) |
| App access | No account. Reviewers can use the bundled sample data; live connections need a PostgreSQL, MySQL or SQL Server URI |
| Data safety | No data collected or shared; saved profiles stay on-device in encrypted platform storage; no analytics or telemetry. Credentials go only to the server the user configures |
| Government app | No |
| News app | No |

### App access instructions for reviewers

```text
No account or login is required.

1. Open the app. The first-run welcome screen explains the bundled sample data.
2. Choose the sample data to explore the library and social_networks databases offline.
3. To test a live connection, open Connect and enter a PostgreSQL, MySQL or SQL Server
   URI (postgresql://, mysql:// or sqlserver://). No credentials are bundled.
4. All main screens — rows, SQL, structure, indexes, relations, triggers and DDL —
   work against the bundled sample tables without a server.
```

## Graphic assets

| Asset | Requirement |
|---|---|
| App icon | 512 × 512 PNG, 32-bit, ≤ 1 MB |
| Feature graphic | 1024 × 500 PNG or JPEG, no alpha |
| Phone screenshots | 2–8 images, 16:9 or 9:16, shortest side ≥ 320 px, longest side ≤ 3840 px |
| 7-inch tablet screenshots | Recommended (the touch layout is tested) |
| 10-inch tablet screenshots | Recommended |
| Promo video | Optional YouTube URL, 30 s–2 min |

### Screenshot storyboard

Order matters: shots 1–2 must kill the "is this a toy?" doubt. Shot 1 is a **populated query
result, not the connect screen** — a connection form reads as a login wall in a thumbnail.

Each row below gives the caption **and** how to reach that screen with the bundled sample
data, so the shots can be reproduced exactly rather than improvised.

| # | Caption | Screen to capture | How to get there |
|---|---|---|---|
| 1 | A real SQL client in your pocket | Query tab, mid-result, populated grid | **SQL** in the header → paste `SELECT title, author, published_year, rating FROM books WHERE rating >= 4.5 ORDER BY rating DESC` → **Run**. Returns **15 rows** |
| 2 | No server? Explore instantly | Sample data open, rows as a table, sidebar visible | Connection dialog → **Bundled sample data** → `library` → `public` → `books` |
| 3 | Write SQL, see results | Editor plus paged result grid with execution time | Same as #1, but frame the editor **and** the result header so the row count and `Time:` readout are legible |
| 4 | Edit rows like a form | Insert Row with a green check and a red one | Any table → **Insert Row** → type `2026` in `published_year` (green), then `nineteen` (red + `"published_year" expects a whole number.`) |
| 5 | Know your schema | Structure tab, or Structure + Indexes | `books` → **Structure**. Indexes is the stronger proof; a composite of both reads best |
| 6 | Import & export anything | Export modal, JSON / CSV / SQL cards | Any table → **Export** |
| 7 | PostgreSQL, MySQL, SQL Server | Connection dialog with the three dialect chips | **Connect** (or the header connection pill) |
| 8 | Private by design | Short trust card: no account, no ads, no telemetry, encrypted profiles | Designed graphic, not a screenshot |

### Verified screenshot queries

The sample engine is a **mirror, not a real SQL server**: `executeSql` parses only
single-table `SELECT … [WHERE] [ORDER BY] [LIMIT] [OFFSET]` and `SHOW`. **A `JOIN` returns
`Only SELECT and SHOW statements are available in sample data.`** — so do not put a join on
screen; it renders as an error banner. (A live server does run joins, but the store
screenshots are captured against sample data.)

These four were run against `SampleSqlEngine` and confirmed to return rows:

| Query | Database | Rows |
|---|---|---|
| `SELECT title, author, published_year, rating FROM books WHERE rating >= 4.5 ORDER BY rating DESC` | `library` | 15 |
| `SELECT title, author, published_year FROM books ORDER BY published_year DESC` | `library` | 50 |
| `SELECT username, followers_count, created_at FROM users ORDER BY followers_count DESC` | `social_networks` | 50 |
| `SELECT content, likes_count FROM posts ORDER BY likes_count DESC` | `social_networks` | 50 |

`SHOW tables` also works (3 rows) if you want a schema-ish shot with real output.

Re-verify after changing the seed data by running
`flutter test test/sample_screenshot_queries_test.dart` — it asserts these exact statements
return rows and that a join is still rejected.

Notes for capturing them:

- **Captions must survive a thumbnail.** Play crops to roughly 30% width in search results,
  where UI text is illegible — the overlay is the only thing that reads. One idea per shot,
  3–6 words.
- **Zoom into the panel** rather than showing the whole chrome; a dense desktop layout
  photographed on a phone reads as a grey wall.
- **Use the real sample data.** The library tables contain plausible titles and authors
  ("The Silent Horizon", "Elena Rostova"); never lorem ipsum.
- **Show shot 4's validation error deliberately.** A well-handled mistake is more
  convincing than eight perfect screens — it proves the app was actually used.
- **No vendor logos.** The non-affiliation disclaimer and the AGENTS branding rule both
  forbid it. The dialect marks in the connection dialog are the right level; keep the
  Rusa SQL mark dominant.
- **Use `rainForestNight`** (the default dark theme) for the majority, and one light-theme
  shot only if you want to show range. A dark UI photographs well against Play's white
  background and matches how developers actually run their tools.

## Claims to keep honest

The listing must not advertise anything that is not in the build. Three traps here:

- **Do not claim "Save a query as a SQL view."** `SaveViewModal` still exists in
  `lib/widgets/modals/save_view_modal.dart` but nothing mounts it — the architecture notes
  record that the action was removed. Either restore the action or leave the claim out.
- **Do not claim a schema-analysis report.** `SqlEngine.analyzeSchema` /
  `SchemaFieldStat` (distinct counts, missing counts, min/max, sample values) exist in the
  engine but no view calls them, so there is no UI path to it. It was in the old listing
  copy; it is not in the app.
- **Do not claim desktop parity.** Windows/Linux/macOS builds exist, but the Play listing
  is about Android. The credible frame is "for when you're away from your desk".

Verify feature claims against `lib/` before editing this file; a store description is the
one place where overstating is easy and embarrassing. Grep for the symbol before writing
the bullet.

## Release checklist

- The live listing still shows the previous title, short description, and full description.
  Paste the copy above into Play Console — metadata updates ship without a new build.
- **Release signing is configured** through `android/key.properties` (keystore path and
  passwords, kept out of Git) and `signingConfigs.release` in
  `android/app/build.gradle.kts`. Verify both are present before building.
- Bump `version:` in `pubspec.yaml` **and** `AppInfo` in `lib/app_info.dart` together — a test
  asserts they match. The build number after `+` is the Play version code, so it must increase
  for every upload. Play rejects a duplicate version code, so never reuse one: check the
  previous upload in Play Console before bumping. Current version is `1.0.2+6` (the `+`
  number is what Play enforces; the semantic part is for humans).
- Build the bundle with `flutter build appbundle --release`, then upload
  `build/app/outputs/bundle/release/app-release.aab`.
- Confirm the current Play target-API requirement against the Flutter SDK's
  `targetSdkVersion`; update the Flutter/Android toolchain if needed.
- `PRIVACY.md` is hosted at the URL in the table above; keep that page reachable and its text
  identical to the bundled asset.
- Make the Data safety answers match `PRIVACY.md`: no collection, no sharing, no analytics,
  no ads, no account.
- Upload the 512 × 512 Play icon separately — `flutter_launcher_icons` only generates the
  in-app launcher assets. Export it from `assets/icon/android_legacy.png` (the deer the launcher
  shows on Android 8+) rather than the raw poster `assets/icon/icon.png`, so the store listing and
  the installed icon are the same mark.
- Test each build on the **Internal testing** track (first-run tour, connection flow,
  phone/tablet layouts) before promoting it to production.
- Verify the package name stays `com.kodebineri.rusasql`; it cannot change after the first
  upload.
- Keep Rusa SQL the prominent mark in the icon and feature graphic. Do not use any server
  project's logo or imply endorsement. PostgreSQL, MySQL/MariaDB and SQL Server appear
  descriptively only, in the full description and Data safety answers.
