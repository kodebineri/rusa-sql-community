# Rusa SQL

**Rusa SQL — a SQL database client for PostgreSQL, MySQL/MariaDB and SQL Server, on desktop and mobile.**

[![Linux packages](https://github.com/kodebineri/rusa-sql-community/actions/workflows/build-linux-packages.yml/badge.svg)](https://github.com/kodebineri/rusa-sql-community/actions/workflows/build-linux-packages.yml)
[![Windows build](https://github.com/kodebineri/rusa-sql-community/actions/workflows/build-windows.yml/badge.svg)](https://github.com/kodebineri/rusa-sql-community/actions/workflows/build-windows.yml)
[![Google Play](https://img.shields.io/badge/Google_Play-Rusa_SQL-3DDC84?logo=googleplay&logoColor=white)][play]

Rusa SQL is an independent, open-source GUI client for PostgreSQL, MySQL/MariaDB
and Microsoft SQL Server, built with [Flutter](https://flutter.dev). Browse and
edit rows, run raw SQL queries, analyse schemas, manage indexes, and run SQL in
dedicated tabs — from a Linux, Windows or macOS desktop, an Android phone, or a
tablet.

Out of the box, Rusa SQL runs fully offline against a built-in local SQL engine
seeded with sample tables, so you can explore every feature without a server.
When you are ready for live data, connect with a standard `postgresql://`,
`mysql://` or `sqlserver://` URI — self-hosted PostgreSQL servers, MySQL or
MariaDB servers, and SQL Server instances are all supported.

**Private by design:** no account, no ads, no analytics, no telemetry. Saved
connection profiles are kept in your device's encrypted platform storage
(libsecret on Linux, DPAPI on Windows, Keychain on macOS and iOS, Keystore on
Android), and your data only ever travels between your device and the server you
point it at.

Rusa SQL is free software under the **GPL-3.0** licence.

---

## Contents

- [About Rusa SQL](#about-rusa-sql) — features and platform support
- [Installing](#installing) — Linux (APT / pacman / DNF), Windows, macOS, Android, iOS, and from source
- [Verifying packages](#verifying-packages) — the repository signing key
- [Documentation](#documentation)
- [Licence and trademark](#licence-and-trademark)

## About Rusa SQL

### Features

**Connect**

- `postgresql://`, `mysql://` and `sqlserver://` connection strings
- Self-hosted PostgreSQL, MySQL, MariaDB and SQL Server servers
- SQL Server uses SQL Server authentication (username and password); Windows
  integrated authentication is not supported
- SSH tunnel (jump host) support with password or private-key authentication
- Save connection profiles in encrypted platform storage and reuse them after
  a restart

**Browse and query**

- Databases, PostgreSQL schemas, and tables in a searchable sidebar
- Rows as a tree, formatted JSON, or a table
- Filter, select columns, sort, skip, and limit — queries only run when you
  press **Execute**, so large result sets are never fetched by accident

**SQL queries**

- Raw SQL query view with syntax-aware editing
- `SELECT`, `JOIN`, `GROUP BY`, `ORDER BY`, and aggregate functions
- Paginated previews and a query history in the SQL prompt
- Save a query as a SQL view

**Schema and indexes**

- Schema analysis: column types, distributions, distinct counts, missing
  values, min/max
- Create and drop indexes, including unique indexes
- Primary-key indexes are clearly marked

**Rows and data**

- Insert, edit, clone, and delete rows
- Import JSON, CSV or SQL `INSERT` dumps, and export JSON, CSV or SQL `INSERT` statements - clipboard or file
- Choose append vs replace on import, and which row wins a primary-key clash
- Live progress bar and row count for long imports and exports
- Inspect a view's DDL and update the view definition

**SQL prompt**

- SQL terminal with command history and Tab completion
- Destructive operations ask for confirmation before they run

**Look and feel**

- Eight themes across dark and light palettes (Rain Forest Night, Dracula,
  Tokyo Night, Night Owl, and their light variants)
- Responsive layouts for desktop, tablet, and phone, with finger-sized touch
  targets

### Platform support

| Platform | Status | How to get it |
| --- | --- | --- |
| Linux — Debian, Ubuntu, Mint… | Supported | APT repository or `.deb` (see below) |
| Linux — Arch Linux | Supported | pacman repository or `.pkg.tar.zst` (see below) |
| Linux — Fedora, RHEL, CentOS… | Supported | DNF repository or `.rpm` (see below) |
| Windows 10/11 (x64) | Supported | Portable `.zip` from [releases] |
| Windows 11 (Arm64) | Supported | Portable `.zip` from [releases] |
| Android 7.0+ | Supported | [Google Play][play] or sideload an APK |
| iOS | Source builds only | Build with Flutter + Xcode (needs macOS) |
| macOS (Apple Silicon) | Supported | `.dmg` from [releases] |
| macOS (Intel via Rosetta) | Supported (universal `.dmg`) | `.dmg` from [releases] |

macOS ships two unsigned disk images per release: `..._macos_universal.dmg` (native
Apple Silicon **and** Intel) and `..._macos_arm64.dmg` (Apple Silicon only, smaller). They
are ad-hoc signed rather than notarized, so the first launch needs **Control-click → Open**
(or *System Settings → Privacy & Security → Open Anyway*).

All Linux repositories publish both `x86_64`/`amd64` and `aarch64`/`arm64`
builds. Every release is also attached to the [releases page][releases] as
plain `.deb`, `.pkg.tar.zst`, and `.rpm` files if you prefer one-off
downloads.

### Stable download links

Every versioned release is mirrored to a rolling `latest` release with the
version segment replaced by `latest`, so a download URL can stay fixed:

```text
.../releases/download/latest/rusasql_latest_windows_x64_setup.exe
.../releases/download/latest/rusasql_latest_macos_universal.dmg
.../releases/download/latest/rusasql_latest_amd64.deb
```

The files are **byte-identical copies** of the newest versioned release — nothing
is rebuilt — so signatures and checksums still match. The versioned release
remains the canonical one: GitHub's "Latest" badge and the `releases/latest`
link below both keep pointing at it.

[releases]: https://github.com/kodebineri/rusa-sql-community/releases/latest
[play]: https://play.google.com/store/apps/details?id=com.kodebineri.rusasql

## Installing

All Linux packages are published to a single signed repository at
<https://kodebineri.github.io/rusa-sql-community/>, and install the package
`rusasql`. After installing, launch **Rusa SQL** from your application
menu, or run `rusasql` in a terminal.

### Debian, Ubuntu, Mint… (APT)

```bash
# 1. Install the repository signing key
sudo install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://kodebineri.github.io/rusa-sql-community/KEY.gpg \
  | sudo gpg --dearmor -o /etc/apt/keyrings/rusasql.gpg

# 2. Add the repository
echo "deb [signed-by=/etc/apt/keyrings/rusasql.gpg] https://kodebineri.github.io/rusa-sql-community/apt/ stable main" \
  | sudo tee /etc/apt/sources.list.d/rusasql.list

# 3. Install
sudo apt update
sudo apt install rusasql
```

> **Note for early adopters:** the first `rusa-community` release shipped a
> broken launcher symlink. If you still have it installed, remove it
> (`sudo apt remove rusa-community`) before following the steps above.

### Arch Linux (pacman)

```bash
# 1. Add the repository to /etc/pacman.conf
sudo tee -a /etc/pacman.conf <<'EOF'

[rusasql]
Server = https://kodebineri.github.io/rusa-sql-community/arch/$arch
EOF

# 2. Trust the signing key
curl -fsSLO https://kodebineri.github.io/rusa-sql-community/arch/KEY.gpg
sudo pacman-key --add KEY.gpg
sudo pacman-key --lsign-key D68976D14E51EB9F
rm KEY.gpg

# 3. Install
sudo pacman -Syu rusasql
```

The repository database is named `rusasql.db`, so the `pacman.conf` section is
`[rusasql]`.

To install without adding the repository, download the `.pkg.tar.zst` for
your architecture from the [releases page][releases] and run
`sudo pacman -U <file>`.

### Fedora, RHEL, CentOS… (DNF)

```bash
# Fedora 41+ / CentOS Stream 10
sudo dnf config-manager addrepo \
  --from-repofile=https://kodebineri.github.io/rusa-sql-community/rpm/rusasql.repo

# Fedora 40 and older / RHEL 8–9
sudo dnf config-manager --add-repo \
  https://kodebineri.github.io/rusa-sql-community/rpm/rusasql.repo

sudo dnf install rusasql
```

The `.repo` file enables both package and repository metadata signature
checks, so `dnf` verifies everything automatically.

### Windows

1. Download `rusasql_<version>_windows_x64.zip` (Intel/AMD) or
   `rusasql_<version>_windows_arm64.zip` (Snapdragon / Copilot+ PCs)
   from the [latest release][releases].
2. Extract it anywhere (for example `C:\Tools\RusaSQL`) - Rusa SQL is fully
   portable: no installer, no admin rights, no registry entries.
3. Run `rusasql.exe`.

### Android

Rusa SQL runs on Android 7.0 (API 24) or later. Install it from [Google Play][play].

To sideload the APK instead, build it from source:

```bash
flutter build apk --release
adb install build/app/outputs/flutter-apk/app-release.apk
```

### iOS

Rusa SQL is not yet distributed on the App Store, but the iOS platform is part of
the source tree. With a Mac running Xcode:

```bash
flutter pub get
open ios/Runner.xcworkspace   # then pick your signing team and run
```

### macOS

Download the `.dmg` for your Mac from the [releases page][releases]:

| File | Use it for |
|---|---|
| `rusasql_<version>_macos_universal.dmg` | Any Mac — native on Apple Silicon, native on Intel |
| `rusasql_<version>_macos_arm64.dmg` | Apple Silicon (M1 and later) only; smaller download |

Open the image and drag **Rusa SQL** into *Applications*. The builds are not notarized, so
macOS blocks the first launch; open the app once with **Control-click → Open**, or allow it
under *System Settings → Privacy & Security*.

Requires macOS 12 (Monterey) or later.

To build it yourself with a Mac running Xcode:

```bash
flutter pub get
open macos/Runner.xcworkspace   # then pick your signing team and run
```

### Any OS — build from source

Requirements: the [Flutter SDK](https://docs.flutter.dev/get-started/install)
(3.24 or newer) and the platform toolchains (Visual Studio + Windows SDK on
Windows, Xcode on macOS, or the packages below on Linux).

```bash
git clone https://github.com/kodebineri/rusa-sql-community.git
cd rusa-sql-community
flutter pub get
flutter run                 # first available device
flutter run -d windows      # or: -d linux, -d macos, -d <android-device-id>
```

Linux build prerequisites (Debian/Ubuntu package names):

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libsecret-1-dev
```

Release builds:

```bash
flutter build linux --release      # → build/linux/*/release/bundle/
flutter build windows --release    # → build/windows/x64/runner/Release/ (or arm64)
flutter build macos --release      # → build/macos/Build/Products/Release/
flutter build apk --release        # → build/app/outputs/flutter-apk/
flutter build appbundle --release  # → build/app/outputs/bundle/release/
```

The Windows target architecture follows the host: an Arm64 build needs an
Arm64 Windows machine **and** a Flutter SDK checked out from git rather than the
stable archive (Flutter does not publish a Windows Arm64 SDK archive yet; the
tool then downloads the Arm64 Dart SDK itself). See the `arm64` leg of
`.github/workflows/build-windows.yml` for the exact CI steps.

Contributions should keep `flutter analyze` clean and `flutter test` green.

## Verifying packages

Everything published to the package repositories is signed with one GPG key:

```text
fingerprint: 17D8 446B 856B 5B50 98C0 E137 D689 76D1 4E51 EB9F
key id:      D68976D14E51EB9F
uid:         Kodebineri Software <kodebineri@gmail.com>
```

The public key is available at
<https://kodebineri.github.io/rusa-sql-community/KEY.gpg>.

- **APT** — the `Release` files are signed; the key is installed by the
  `signed-by` step above.
- **pacman** — the database and packages carry detached signatures.
- **RPM** — packages and `repomd.xml` are signed, and the `.repo` file
  enables `gpgcheck` and `repo_gpgcheck`.

## Documentation

| Document | Contents |
| --- | --- |
| [`docs/architecture.md`](docs/architecture.md) | App shell, state, navigation, modal orchestration |
| [`docs/engine.md`](docs/engine.md) | SQL engine, models, connecting to PostgreSQL/MySQL/SQL Server |
| [`docs/ui.md`](docs/ui.md) | Widgets, themes, icons |
| [`docs/testing.md`](docs/testing.md) | Test suite and patterns |

The in-app end-user licence agreement ([`EULA.md`](EULA.md)) and privacy policy
([`PRIVACY.md`](PRIVACY.md)) also live in this repository.

## Licence and trademark

Rusa SQL is © Kodebineri Software and licensed under the
[GNU General Public License v3](LICENSE).

Rusa SQL is an independent, unofficial client. It is not affiliated with,
endorsed by, or sponsored by the PostgreSQL, MySQL/MariaDB or Microsoft SQL Server
projects or their trademark owners. Those names are used only to describe the
servers Rusa SQL can connect to. Rusa SQL uses its own deer brand mark, not any
project's logo.

Bugs and feedback: <https://github.com/kodebineri/rusa-sql-community/issues>.
