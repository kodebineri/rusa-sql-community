# Google Play listing — Rusa

Ready-to-paste store metadata. Character limits are shown next to each field.

Live listing: <https://play.google.com/store/apps/details?id=com.kodebineri.rusasql>
(package `com.kodebineri.rusasql`).

## App name (max 30)

```text
Rusa: SQL Database Client
```

25 characters. `Rusa` stays the brand; `SQL Database Client` supplies the category keywords
without borrowing a server project's trademark. Keep the non-affiliation disclaimer in the
full description.

Fallback if Play review objects:

```text
Rusa: Database Client
```

21 characters. `Rusa: SQL Client` (16) is a shorter option. Name PostgreSQL, MySQL and MariaDB
descriptively in the full description only, never in the app title.

## Short description (max 80)

```text
SQL client for PostgreSQL, MySQL & MariaDB: browse, query, manage.
```

66 characters. Opens with the category keywords and the three supported servers, then the
main actions.

## Full description (max 4000)

```text
Rusa is an independent SQL database client for Android, built for developers who want to inspect and work with their databases from a phone or tablet.

Try it immediately with bundled sample tables — no server or account required.

CONNECT
• Connect with postgresql:// or mysql:// connection strings
• Works with self-hosted PostgreSQL, MySQL, and MariaDB servers
• Save connection profiles on your device and reuse them after a restart

BROWSE AND QUERY
• Browse databases, PostgreSQL schemas, and tables in a collapsible sidebar
• View rows as a table, formatted JSON, or a tree
• Filter rows, sort, skip, and limit results
• Run queries explicitly with Execute, so large result sets are never fetched by accident

SQL QUERIES
• Run raw SQL: SELECT, JOIN, GROUP BY, ORDER BY, and aggregate functions
• Save a query as a SQL view
• Open a SQL tab with the query editor and a paged, exportable result grid

SCHEMA AND INDEXES
• Analyze table schemas with column types, distributions, and sample values
• Inspect distinct counts, missing values, and min/max values
• Create and drop indexes, including unique indexes
• Primary-key indexes are clearly marked

ROWS, IMPORTS, AND VIEWS
• Insert, edit, clone, and delete rows
• Import and export JSON and CSV
• Inspect a view's DDL and update the view definition

PRIVATE BY DESIGN
• No account, ads, analytics, or telemetry
• Credentials and database contents stay between your device and the server you choose
• Bundled sample tables contain no personal information
• Saved connection profiles stay in encrypted platform storage on your device, never on our servers

ABOUT
Rusa is an independent, unofficial client. It is not affiliated with, endorsed by, or sponsored by the PostgreSQL or MySQL/MariaDB projects or their trademark owners. PostgreSQL and MySQL/MariaDB are named only to describe the servers Rusa supports.

Rusa requires Android 7.0 or later. A PostgreSQL, MySQL, or MariaDB server is required for live connections. Sample tables are included so you can explore the app without one.
```

## What's new (max 500)

```text
Initial release.
• Connect to PostgreSQL, MySQL, and MariaDB with postgresql:// or mysql:// URIs
• Browse rows as table, JSON, or tree
• Run raw SQL queries and export results
• Analyze schemas and manage indexes
• Insert, edit, clone, and delete rows
• Import and export JSON and CSV
• SQL tabs with a paged result grid and export
• Eight themes and responsive phone/tablet layouts
• Bundled sample tables — no server required to try it
```

## Store settings

| Setting | Value |
|---|---|
| App name | `Rusa: SQL Database Client` (25 / 30) |
| Short description | `SQL client for PostgreSQL, MySQL & MariaDB: browse, query, manage.` (66 / 80) |
| Category | **Productivity** (the live listing's category; Tools is the alternative) |
| Tags | Developer tools, Database, Productivity |
| Contact email | `support@deveditortools.com` (monitored) |
| Privacy policy URL | `https://github.com/kodebineri/rusa-sql-community/blob/main/PRIVACY.md` |
| Website | Optional: `https://github.com/kodebineri/rusa-sql-community` |
| Ads | No |
| In-app purchases | No |
| Target audience | **18+** (developer tool; keeps it out of Families) |
| Content rating | **Rated for 3+** (questionnaire complete) |
| App access | No account. Reviewers can use the bundled sample data; live connections need a PostgreSQL or MySQL URI |
| Data safety | No data collected or shared; saved profiles stay on-device in encrypted platform storage; no analytics or telemetry. Credentials go only to the server the user configures |
| Government app | No |
| News app | No |

### App access instructions for reviewers

```text
No account or login is required.

1. Open the app. The first-run welcome screen explains the bundled sample data.
2. Choose the sample data to explore library and social_networks offline.
3. To test a live connection, open Connect and enter a PostgreSQL or MySQL URI
   (postgresql:// or mysql://). No credentials are bundled.
4. All main screens — rows, SQL, schema, and indexes — work against the bundled
   sample tables without a server.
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

Suggested screenshot captions, in order:

1. Your databases, on your phone
2. Table, JSON, and tree views
3. Run raw SQL queries
4. Understand schemas at a glance
5. Create and manage indexes
6. A SQL tab in your pocket
7. Light and dark themes
8. Sample tables included

## Release checklist

- The live listing still shows the previous title, short description, and full description.
  Paste the copy above into Play Console — metadata updates ship without a new build.
- **Release signing is configured** through `android/key.properties` (keystore path and
  passwords, kept out of Git) and `signingConfigs.release` in
  `android/app/build.gradle.kts`. Verify both are present before building.
- Bump `version:` in `pubspec.yaml` **and** `AppInfo` in `lib/app_info.dart` together — a test
  asserts they match. The build number after `+` is the Play version code, so it must increase
  for every upload; for example the next build is `1.0.2+4`. Play rejects a duplicate version
  code.
- Build the bundle with `flutter build appbundle --release`, then upload
  `build/app/outputs/bundle/release/app-release.aab`.
- Confirm the current Play target-API requirement against the Flutter SDK's
  `targetSdkVersion`; update the Flutter/Android toolchain if needed.
- `PRIVACY.md` is hosted at the URL in the table above; keep that page reachable and its text
  identical to the bundled asset.
- Make the Data safety answers match `PRIVACY.md`: no collection, no sharing, no analytics,
  no ads, no account.
- Upload the 512 × 512 Play icon separately — `flutter_launcher_icons` only generates the
  in-app launcher assets.
- Test each build on the **Internal testing** track (first-run tour, connection flow,
  phone/tablet layouts) before promoting it to production.
- Verify the package name stays `com.kodebineri.rusasql`; it cannot change after the first
  upload.
- Keep Rusa the prominent mark in the icon and feature graphic. Do not use any server
  project's logo or imply endorsement. PostgreSQL and MySQL/MariaDB appear descriptively only,
  in the full description and Data safety answers.
