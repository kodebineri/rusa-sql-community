# Microsoft Store listing — Rusa SQL

Ready-to-paste metadata for the Windows listing. Character limits come from Microsoft's
Partner Center reference for MSIX submissions
([Store listing fields](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/add-and-edit-store-listing-info),
[create a submission](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msi/create-app-submission)).
Counts next to each field were measured with a script, not estimated.

The Store's field limits are **not** the Play limits — the description is 10,000 characters
(not 4,000), screenshots are **landscape 1366 × 768+** (not phone portrait), and there is a
separate "Product features" list that has no Play equivalent. Do not paste the Play copy
across.

## Positioning

Microsoft Store shoppers are not Play shoppers. They arrive from Start-menu search and the
"install an app" habit, they are already at a keyboard, and they expect to be told what the
thing does in the first line. The Play angle (*in your pocket*) is wrong here in the same way
that *desktop-class power* would be wrong there.

The claim that works on Windows:

> **A fast, native PostgreSQL / MySQL / SQL Server client that opens instantly and stays out
> of your RAM.**

It is credible because it is measurable and local. The Windows release bundle is
**~31.0 MB** and idles at **~234 MB** working set, with a **~0.9 s** warm start to first window
(measured 2026-12-10 against build `1.0.2+6` on one machine — see
`docs/performance-benchmarks.md`). That is the honest version of "fast", and it is the one
thing a Store shopper can verify in ten seconds.

If you re-measure before publishing, update both this sentence and the benchmarks doc. If you
do not re-measure, keep the date attached to the number — an undated claim ages badly.

Three rules follow from that:

1. **Lead with the job.** "SQL client" / "PostgreSQL client" are the search phrases. Say them
   plainly, then spend the description on what a developer *does*: browse, query, edit, index.
2. **Do not name a competitor.** The benchmark lives in `docs/`, not in the copy. Store
   reviewers read comparisons as marketing, and a table of rivals reads as disparagement.
3. **Do not repeat the Play copy.** *"A real SQL client that fits in your pocket"* is the
   wrong hook for someone already sitting at a desk. Delete it from this listing.

## Product name

```text
Rusa SQL
```

Reserve it in Partner Center first — names are unique per Store and held for 3 months. This
must match `msix_config.display_name` in `pubspec.yaml`, because the manifest's
`Package/Properties/DisplayName` is validated against your **reserved** names and certification
fails with *"uses a display name that you have not reserved"* otherwise.

If `Rusa SQL` is taken or review objects, the ladder is `Rusa: SQL Client`, then
`Rusa: Database Client`. Never `PostgreSQL Client` alone, and never a name implying this is
the PostgreSQL project's or Microsoft's app.

## Short description (max 1000; this copy is 274)

Partner Center accepts up to 1,000 characters but most views truncate near **270**, so this copy
is written so the useful part lands in the first two sentences. Do not repeat the opening of
the description.

```text
A fast, native SQL client for Windows. Connect to PostgreSQL, MySQL, MariaDB and SQL Server
with a connection string or an SSH tunnel, browse and edit rows, run SQL, and manage indexes —
with no account, no ads and no telemetry. Bundled sample tables let you try it offline.
```

Front-loads the category and the four engines, then answers the two objections a Store shopper
has: *do I need an account* (no) and *can I try it* (offline sample data).

If you want the whole string guaranteed to fit inside the 270-character views, use:
`A fast, native SQL client for Windows. PostgreSQL, MySQL, MariaDB and SQL Server — browse, query, edit, with no account and no telemetry. Try it offline.` (147 chars).

## Description (max 10,000; this copy is 3,600)

Microsoft's guidance for this field: open with what the app does and why it is different, use
plain text (no HTML, no links), and let keywords appear naturally.

```text
Rusa SQL is an independent SQL database client for Windows. It connects to PostgreSQL, MySQL,
MariaDB and Microsoft SQL Server, and lets you browse tables, run queries, edit rows and manage
indexes from a fast native desktop app — no browser, no Electron runtime, no account.

Open it and start immediately. Rusa ships with bundled sample databases, so there is no server
and no sign-up before you can open a table, run a query or edit a row. Connect to your own
server when you are ready.

CONNECT
* PostgreSQL, MySQL, MariaDB and Microsoft SQL Server
* postgresql://, mysql:// and sqlserver:// connection strings, or fill in host, port and credentials
* SSL/TLS modes (disable, prefer, require), with a plain warning when you weaken them
* Optional SSH tunnel through a jump host, with password or private-key authentication
* Saved connection profiles in Windows' encrypted credential storage
* SQL Server uses SQL Server authentication; Windows integrated authentication is not supported

BROWSE AND QUERY
* Searchable sidebar of databases, schemas and tables
* Rows as a table, formatted JSON, or a tree
* Filter, sort, skip and limit — queries run only when you press Find, so a large table is
  never scanned by accident
* Row counts and query time on every result

SQL
* Syntax-aware SQL editor with an Auto Format button
* SELECT with joins, GROUP BY, ORDER BY and aggregate functions
* A dedicated SQL tab you can keep open while you browse
* Paged result grid you can export to a file or the clipboard

EDIT AND IMPORT
* Insert, edit, clone and delete rows through a form, not raw JSON
* Every field is checked against its column type as you type — a string in an integer column is
  flagged before you save
* Set a value to NULL, or let the column's DEFAULT apply; the two states are kept distinct
* Import and export JSON, CSV and SQL INSERT statements, from a file or the clipboard
* Choose append or replace on import, and which row wins a primary-key clash
* Large exports stream to disk with a progress bar and a Stop button, so a big result is never
  held in memory

SCHEMA, INDEXES AND PARTITIONS
* Structure tab: column types, nullability, defaults, comments and primary-key flags
* Create and drop indexes, including unique indexes; primary keys are clearly marked
* Foreign keys (Relations) and Triggers per table
* Partitions for PostgreSQL and MySQL, with the dialect-specific clause shown before it runs
* Show DDL for any table or view, generated from the live catalogue
* Inspect and update a view's definition

BUILT FOR WINDOWS
* Native desktop layout: resizable sidebar, keyboard-friendly controls, selectable values
* Eight dark and light themes, including Rain Forest Night and Dracula
* Runs on Windows 10 and 11 on x64, and Windows 11 on Arm64
* Light on resources: the release bundle is about 30 MB

PRIVATE BY DESIGN
* No account, no ads, no analytics, no telemetry
* Saved profiles stay in your device's encrypted storage, never on our servers
* Your data only ever travels between your device and the server you point it at

FREE AND OPEN SOURCE
* GPL-3.0 licensed; the full source is on GitHub

ABOUT
Rusa SQL is an independent, unofficial client. It is not affiliated with, endorsed by, or
sponsored by the PostgreSQL, MySQL/MariaDB or Microsoft SQL Server projects or their trademark
owners. Those names are used only to describe the servers Rusa can connect to.

Rusa SQL requires Windows 10 or later. Live connections need a PostgreSQL, MySQL, MariaDB or
SQL Server instance. Bundled sample tables are included so you can explore every feature
without one.
```

Two things deliberately in this copy and not in the Play version: **streamed export with a Stop
button** (the reason a large table exports on a small laptop) and **the ~30 MB bundle size**
(the honest, verifiable form of "fast"). Both belong in the first Store release rather than a
"What's new" nobody reads.

## Product features (20 max, 200 characters each — these 16 are all well under)

Partner Center renders these as a scannable bullet list above the description. Enter them
**without** bullet characters — the Store adds the bullets.

```text
Connect to PostgreSQL, MySQL, MariaDB and SQL Server
Browse tables as a table, formatted JSON, or a tree
Filter, sort, skip and limit queries
Queries run only when you press Find
Syntax-aware SQL editor with Auto Format
Edit rows in a form, with live column-type validation
Insert, clone and delete rows
Import and export JSON, CSV and SQL
Streamed exports with progress and a Stop button
Manage indexes, relations, triggers and partitions
Show the DDL for any table or view
Optional SSH tunnel through a jump host
Encrypted, reusable connection profiles
Eight dark and light themes
Works offline with bundled sample tables
No account, no ads, no analytics, no telemetry
```

## What's new (max 1500; this copy is 494)

Leave this **blank on the first submission** — Microsoft's guidance. Fill it in on the first
update. Draft for that update:

```text
First update on the Microsoft Store.

* Export the current page or the whole result set
* Large exports stream to disk with progress and a Stop button
* Edit rows through a validated form, including NULL and column DEFAULT
* Import and export JSON, CSV and SQL INSERT statements
* Structure, indexes, relations, triggers and partitions tabs
* Show DDL for any table or view
* Optional SSH tunnel with password or private-key authentication
* Bundled sample tables — no server required to try it
```

## Keywords (7 terms max, 40 characters each, 21 unique words total)

```text
sql client
postgresql client
mysql client
sql server client
database gui
database viewer
ssh tunnel database
```

Seven terms, 10 unique words — half the 21-word budget is free, so `sql editor` or `mariadb`
can be added later if the listing needs more reach.

## Copyright and trademark info (max 200; this copy is 174)

```text
Rusa SQL is an independent client. Not affiliated with, endorsed by, or sponsored by the
PostgreSQL, MySQL/MariaDB or Microsoft SQL Server projects or their trademark owners.
```

## Notes for certification (max 2000; this copy is 1,113)

This field is the difference between a clean certification and a three-day round trip. Testers
will not have a database server, and the app boots into a connection dialog — say so, and say
exactly how to dismiss it.

```text
No account or login is required to review this app.

1. Launch Rusa SQL. The first-run welcome tour explains the bundled sample data.
2. Accept the EULA to reach the workspace. The app then shows a Connect dialog; close it
   (the X in its header) to browse the sample data offline.
3. The bundled `library` and `social_networks` databases work with no server, so every screen
   can be reviewed: rows (table, JSON, tree), the SQL tab, Structure, Indexes, Relations,
   Triggers, Partitions and Show DDL.
4. A live connection is optional. Connect accepts a standard postgresql://, mysql:// or
   sqlserver:// URI. No credentials are bundled and none are needed to pass certification.

Package: MSIX (x64 and Arm64), full-trust desktop app. It declares the internetClient
capability because it connects to a user-configured database server or SSH jump host; nothing
is contacted unless the user configures one. There is no telemetry, analytics or update check.

The app writes only to its per-user AppData package location; no machine-wide changes and no
admin rights are needed. Uninstall is handled by the Store.
```

## Restricted capability approval (`runFullTrust`)

Uploading the `.msix` reports **"Package acceptance validation warning: The following restricted
capabilities require approval before you can use them in your app: runFullTrust."** That is
expected, not a defect in the package.

`dart run msix:create` injects it unconditionally — `_getCapabilities()` in the `msix` package's
`appx_manifest.dart` does `capabilities.add('runFullTrust')` — because the manifest entry point it
writes is `EntryPoint="Windows.FullTrustApplication"`. A full-trust (`mediumIL`) app **needs** the
capability, and removing the element makes the package uninstallable, so there is nothing to fix
in `msix_config`. Sideloading needs no approval; only the Store submission does.

Partner Center detects the capability when the package is uploaded and adds a **Restricted
capabilities** box to the **Submission options** page (see [Manage submission options for MSIX
app](https://learn.microsoft.com/windows/apps/publish/publish-your-app/manage-submission-options)).
Paste this there:

```text
runFullTrust (required).

Rusa SQL is a packaged Win32 desktop application built with Flutter. Its manifest entry point is
Windows.FullTrustApplication, so the package launches the app in the desktop process instead of an
AppContainer, and Windows requires the runFullTrust restricted capability for that entry point. The
package cannot be installed without it.

The app is a database client. It opens outbound connections only to the PostgreSQL, MySQL/MariaDB
or SQL Server address, or the SSH jump host, that the user enters in the Connect dialog. Saved
connections live in per-user AppData (credentials in Windows secure storage). The app writes only
to its own package data folder. It requests no admin elevation, installs no drivers, shell
extensions, services or startup tasks, and runs nothing in the background.

No other restricted capability is declared.
```

Approval is reviewed with certification and typically adds ~5 business days (longer over
holidays). It is granted per capability, so later updates that declare nothing new do not repeat
it. If the timing matters, the account team can pre-approve before submitting.

`capabilities: internetClient` in `msix_config` is a general-use capability and needs no approval;
on a full-trust app it is a declaration of intent (used for the Store's capability list) rather
than a gate.

## Store settings

| Setting | Value | Note |
|---|---|---|
| Product name | `Rusa SQL` | Reserve before submitting; must equal `msix_config.display_name` |
| Category | **Developer tools** | Where the audience is |
| Subcategory | **Databases** if offered | Otherwise blank |
| Pricing | **Free** | No trial for a free app |
| Discoverability | Available in Microsoft Store | Public listing |
| Markets | All | No regional restrictions |
| License terms | **GPL-3.0** | Required field; Partner Center wants *text*, so paste the licence or a link plus the grant |
| Privacy policy URL | `https://github.com/kodebineri/rusa-sql-community/blob/main/PRIVACY.md` | Required: the app handles credentials and data |
| Website | `https://github.com/kodebineri/rusa-sql-community` | Optional |
| Support contact | `support@deveditortools.com` | Same monitored address as Play |
| Developed by | `Kodebineri Software` | Verified Publisher name; no change needed |
| Age rating | Complete the IARC questionnaire | Developer tool, no user-generated content; answer honestly |
| Accessibility declaration | **Leave unticked** | Microsoft warns against claiming accessibility untested; there has been no audit |

## Graphic assets

For an MSIX **app** (not a game) the requirements are modest — the box-art/poster rules that
appear in some rejection messages are game requirements and do not apply here.

| Asset | Requirement | Status |
|---|---|---|
| Screenshots | **One is required.** Desktop PNG, **1366 × 768 or larger**, up to 4K, ≤50 MB each, up to 10. 4+ recommended | **Missing — the only hard blocker** |
| Store logos | Optional for apps. The Store falls back to the package images, which `msix:create` already generates from `assets/icon/icon.png` | Not needed |
| 1:1 app tile icon (300 × 300) | Optional, "strongly recommended". Overrides the package icon | Optional |
| 2:3 poster / 16:9 super hero art | Games only; super hero art matters only if you upload a trailer | Not required |

### Screenshot capture constraint (read this before you start)

The app's Windows window opens at **1280 × 720** (`windows/runner/main.cpp`), which is *below*
Microsoft's 1366 × 768 minimum. A plain window capture will be rejected or upscaled. Either:

- resize the window to **1366 × 768 or larger** before capturing (the layout is responsive and
  the docked sidebar appears above 1024 dp, so a wider window actually shows the product
  better), or
- capture at **1920 × 1080** (the most common size on the Store's charts) and export as PNG.

Do not upscale a 1280 × 720 grab — the text goes soft and it is obvious at full size.

### Screenshot set (6, desktop landscape)

Same order logic as Play: shot 1 sells, the rest answer objections. Only shot 1 is required;
all six are worth shipping.

| # | Caption | What the frame must show |
|---|---|---|
| 1 | A native SQL client for Windows | Rows tab, table view, sidebar open, real seeded data, dark theme. The whole product in one frame |
| 2 | Write SQL, see results | SQL tab with a real query and a populated result grid, row count and query time visible |
| 3 | Edit rows like a form | Insert Row with a green check on one field and a red one with `"published_year" expects a whole number.` |
| 4 | Know your schema | Structure tab, plus Indexes if a composite reads cleanly |
| 5 | Export without running out of memory | Export dialog mid-export: progress bar, row count and the **Stop** button |
| 6 | Try it with no server | Bundled sample data open, Connect dialog dismissed, `library` tables in the sidebar |

### Verified capture queries

The sample engine is a **mirror, not a real SQL server**: `executeSql` parses only single-table
`SELECT … [WHERE] [ORDER BY] [LIMIT] [OFFSET]` and `SHOW`. **A JOIN returns an error message**,
which would ship as an error banner. These were run against `SampleSqlEngine` and return rows:

| Query | Database | Rows |
|---|---|---|
| `SELECT title, author, published_year, rating FROM books WHERE rating >= 4.5 ORDER BY rating DESC` | `library` | 15 |
| `SELECT title, author, published_year FROM books ORDER BY published_year DESC` | `library` | 50 |
| `SELECT username, followers_count, created_at FROM users ORDER BY followers_count DESC` | `social_networks` | 50 |
| `SELECT content, likes_count FROM posts ORDER BY likes_count DESC` | `social_networks` | 50 |

`flutter test test/sample_screenshot_queries_test.dart` pins all four (and that a join is
rejected), so the screenshots cannot drift onto a statement the sample data does not support.

Rules for the frames:

- **Desktop chrome, not a floating mockup.** The shopper is comparing this to the desktop tool
  they already tolerate; show the real window at a real size.
- **Real seeded data.** The `library` tables contain plausible titles and authors ("The Silent
  Horizon", "Elena Rostova"); never lorem ipsum.
- **Keep the important content in the top two thirds.** Microsoft notes text can be laid over
  the bottom third in some presentations.
- **No vendor logos and no marketing overlays.** Store policy on screenshots is stricter than
  Play's: do not add extra logos or promotional messages into the image. Captions go in the
  caption field, not baked into the picture.
- **One light theme among the six.** Themes are a visual argument, not a bullet point.
- **Leave the SSH tunnel out of the art.** Real value, enterprise-sounding on a store page —
  keep it in the description.

## Release checklist

- **Reserve the name first.** It is held for 3 months; publishing late loses it.
- **Set the Partner Center identity as repository variables** before the first build:
  `MSIX_IDENTITY_NAME`, `MSIX_PUBLISHER`, `MSIX_PUBLISHER_DISPLAY` (`Kodebineri Software`) and
  `MSIX_DISPLAY_NAME` (a **reserved** name — this is the value that fails certification if it
  drifts). See the `msix_config:` block in `pubspec.yaml`.
- **Build the MSIX** with `.github/workflows/build-windows-msix.yml` on a `v*` tag (or
  `dart run msix:create --store` locally). Upload the `.msix`, **not** the setup EXE — the
  Store signs MSIX, so no code-signing certificate is needed.
- **Submit x64 and Arm64 as separate packages** in one submission so Partner Center serves the
  right build per device.
- **Capture at least one desktop screenshot at 1366 × 768 or larger**, PNG.
- **Paste the notes for certification** verbatim; they close the "no server configured"
  objection before a tester opens a ticket.
- **Fill the Restricted capabilities box** on **Submission options** with the `runFullTrust`
  justification (the build injects the capability; the upload warning is expected).
- **Keep `PRIVACY.md`** reachable at the listed URL and identical to the bundled asset.
- **Publish updates** by uploading a new `.msix` with a higher `msix_version` (the fourth field
  stays `0`). Never overwrite a package already submitted.
- **Do not claim accessibility** unless the app has been tested for it.

## Claims to keep honest

The Store listing must not advertise anything the build does not do. This repo has three
existing traps, plus one that is specific to Windows:

- **Do not claim "Save a query as a SQL view."** `SaveViewModal` exists but nothing mounts it.
- **Do not claim a schema-analysis report.** `analyzeSchema` / `SchemaFieldStat` exist in the
  engine but no view calls them, so there is no UI path.
- **Do not claim "Execute".** The button is labelled **Find**.
- **Do not claim Windows integrated (Kerberos) authentication.** SQL Server support uses SQL
  Server authentication; integrated auth is deliberately unsupported and the connect dialog
  says so.

Verify a claim against `lib/` before writing the bullet: grep the symbol first. A store
description is the one place where overstating is easy and embarrassing.

## Differences from the Play listing, in one table

| | Google Play | Microsoft Store |
|---|---|---|
| Description limit | 4,000 chars | **10,000 chars** |
| Short description | 80 chars | 1,000 (first ~270 shown) |
| Feature list | none | **Product features**, 20 × 200 chars |
| Screenshots | phone portrait, 2–8 | **desktop landscape 1366 × 768+**, up to 10 |
| Overlays on screenshots | captions baked in are normal | **do not add logos/promo text**; use the caption field |
| Signing | Play handles it | MSIX only; **EXE route needs a paid CA certificate** |
| Hook that works | "in your pocket" | **"fast, native, ~30 MB"** |
