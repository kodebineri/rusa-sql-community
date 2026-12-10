# Performance & size benchmarks (Windows)

Measured to validate (or correct) marketing claims for Rusa SQL on Windows. This document records **actual measurements**, the **methodology**, and a comparison to the proposed web copy.

> **Scope:** local measurements on one Windows machine/environment, 2026-12-10 against Rusa SQL `1.0.2+6`. Results are not universal; re-measure on representative target hardware before publishing absolute numbers.
>
> **Current product context:** Rusa SQL is a SQL client for PostgreSQL, MySQL/MariaDB and Microsoft SQL Server. MongoDB Compass appears below only as the historical Electron-based comparator used for these one-off measurements; it is not a Rusa SQL feature, dependency, or supported server.

## Test environment

| Item | Value |
|---|---|
| OS | Microsoft Windows 11 Pro 10.0.26300 build 26300 |
| CPU | 13th Gen Intel(R) Core(TM) i7-13620H (10C / 16T) |
| RAM | 15.7 GB |
| Disk | WD PC SN5000S SDEPMSJ-512G-1101 (SSD) |
| GPU | Intel(R) UHD Graphics, 1920x1200 |
| Power plan | Balanced |
| Elevated | No |
| Runs per app | 5 (plus one discarded warm-up per app) |
| Idle sample | 12 s after the window appears |
| Launch type | Warm launch — OS file cache retained, standby list not dropped |

## Binaries & versions

| Item | Path / version | Notes |
|---|---|---|
| Rusa SQL (this repo) | `build\windows\x64\runner\Release\rusasql.exe` | Flutter Windows release bundle; repo/app version `1.0.2+6` (`pubspec.yaml` / `lib/app_info.dart`), PE `FileVersion` `1.0.2+6`. |
| MongoDB Compass (installed) | `C:\Users\Zamahsyari\AppData\Local\MongoDBCompass\MongoDBCompass.exe` | Installed app versions observed: `app-1.53.3`, `app-1.53.4` (measured against installed Compass 1.53.4). |
| MongoDB Compass installer (downloaded) | `C:\Users\Zamahsyari\Downloads\mongodb-compass-1.53.2-win32-x64.exe` | Not re-downloaded for this sample; last recorded size 190.03 MB for 1.53.2 (win32 x64). |

## Measurement methodology

Same procedure used for **Rusa SQL** and **MongoDB Compass** so results are comparable:

- **Runs:** 5 runs per app, plus one discarded warm-up run per app so run 1 is not systematically different from the rest.
- **Order:** interleaved (A, B, A, B, …) so slow drift in machine load affects both apps equally.
- **Between runs:** terminate existing app processes, short pause (Rusa SQL: 0.8 s before start / 1.2 s after kill; Compass needs more time for multi-process shutdown).
- **Launch (warm):** fresh process each run. Time measured from `Start-Process` until **any app process reported a non-zero `MainWindowHandle`** (first native window handle). OS file cache is **not** dropped between runs, so this is a **warm launch**, never a cold start.
  - Rusa SQL timeout: 30 s.
  - Compass timeout: 60 s.
- **Idle memory:** wait **12 s** after a window handle was detected, then sample process memory **with no user interaction**. Initial on-screen state depends on local app prefs/state (e.g. welcome tour or connection popup).
- **Multi-process apps:** for Compass (Electron), **Working Set** and **Private Bytes** are **summed across all `MongoDBCompass` processes** at sample time.
- **Metrics reported:**
  - **Working Set (MB):** physical memory in use by the process(es).
  - **Private Bytes (MB):** committed private memory.
  - **Launch (ms):** milliseconds to first detected window handle (proxy for window creation; not "time to fully interactive").

Tooling: PowerShell (`System.Diagnostics.Stopwatch`, `Start-Process -PassThru`, `Get-Process`), sampling `WorkingSet64` / `PrivateMemorySize64`. Mean, median and standard deviation are reported for launch time.

## Runtime benchmark results

### Rusa SQL 1.0.2+6 (Flutter, Windows release)

| Run | Launch (ms, to window handle) | Main window | Idle Working Set (MB) | Idle Private Bytes (MB) |
|---:|---:|:---:|---:|---:|
| 1 | 790 | Yes | 240.70 | 256.76 |
| 2 | 1293 | Yes | 236.89 | 283.86 |
| 3 | 695 | Yes | 232.95 | 248.88 |
| 4 | 793 | Yes | 229.94 | 245.53 |
| 5 | 1029 | Yes | 231.86 | 252.54 |
| **Average** | **920** | — | **234.47** | **257.51** |
| **Median** | **793** | — | — | — |
| **Std. dev.** | **242.21** | — | **4.31** | — |

### MongoDB Compass 1.53.4 (Electron, installed)

| Run | Launch (ms, to window handle) | Window | Processes | Idle Working Set (MB, sum) | Idle Private Bytes (MB, sum) |
|---:|---:|:---:|---:|---:|---:|
| 1 | 4961 | Yes | 7 | 834.66 | 634.71 |
| 2 | 5788 | Yes | 7 | 819.43 | 628.84 |
| 3 | 4945 | Yes | 7 | 833.94 | 630.64 |
| 4 | 4227 | Yes | 7 | 831.56 | 626.58 |
| 5 | 5786 | Yes | 7 | 826.41 | 622.39 |
| **Average** | **5141.4** | — | **7** | **829.20** | **628.63** |
| **Median** | **4961** | — | — | — | — |
| **Std. dev.** | **659.71** | — | — | **6.35** | — |

### Direct comparison (measured averages)

| Metric | Rusa SQL 1.0.2 | MongoDB Compass 1.53.4 | Difference |
|---|---:|---:|---|
| Launch to window handle | ~0.92 s | ~5.14 s | Compass ~5.6× slower (this method/sample) |
| Idle Working Set | ~234.47 MB | ~829.20 MB | Compass ~3.5× higher |
| Idle Private Bytes | ~257.51 MB | ~628.63 MB | Compass ~2.4× higher |
| Processes at idle sample | 1 | 7 | — |

### Change since the 2026-11-12 sample (`1.0.1+3`, 3 runs)

| Metric | 2026-11-12 | 2026-12-10 | Change |
|---|---:|---:|---|
| Launch to window handle (average) | 2026.3 ms | 920 ms | ~2.2× faster |
| Idle Working Set (average) | 252.85 MB | 234.47 MB | −7% |
| Idle Private Bytes (average) | 274.30 MB | 257.51 MB | −6% |

The launch-time improvement is larger than the memory change and includes methodology differences (3 → 5 runs, a discarded warm-up per app, and an explicitly warm rather than "cold proxy" launch), so treat it as directional rather than a like-for-like regression test.

## Application / package size measurements

| Item | Size (MB) | How measured |
|---|---:|---|
| Rusa SQL Windows release folder (`build\windows\x64\runner\Release`, all files) | **30.96** | Sum of file sizes in release bundle, 26 files (includes `flutter_windows.dll` ~20.34 MB, `data/` ~10.12 MB, plugins, `rusasql.exe` ~0.09 MB). This is the content packaged for Windows distribution (e.g. zipped). |
| Rusa SQL Android release APK (`build\app\outputs\flutter-apk\app-release.apk`) | **51.84** | Last recorded release artifact (previous build); not rebuilt for the 1.0.2 sample. |
| Rusa SQL Android App Bundle (`build\app\outputs\bundle\release\app-release.aab`) | **50.81** | Last recorded release artifact (previous build); not rebuilt for the 1.0.2 sample. |
| MongoDB Compass installer (`mongodb-compass-1.53.2-win32-x64.exe`) | **190.03** | Downloaded installer file size (previous sample; not re-downloaded). |
| MongoDB Compass installed folder (`%LOCALAPPDATA%\MongoDBCompass`, all files) | **1211.62** | Sum of all files (includes multiple app versions/update artifacts). |
| MongoDB Compass `app-1.53.4` folder | **508.17** | Installed application payload for that version. |
| MongoDB Compass `app-1.53.3` folder | **506.78** | Installed application payload for that version. |

## Comparison to proposed web claims

Proposed copy (for reference):

> **Built Native. Measured Against Electron.**  
> | Metric | Rusa SQL (Flutter AOT) | Electron-based GUIs |
> |---|---|---|
> | Idle Memory (RAM) | ~68 MB | 650 MB – 1.1 GB |
> | Cold Startup Time | < 0.4 seconds | 3.2 – 6.5 seconds |
> | Application Bundle Size | ~28 MB | 140 MB – 220 MB |
> | Mobile Support (iOS & Android) | Native Phone & Tablet | Unsupported |
> | Rendering Engine | Impeller / Skia GPU Direct | Chromium DOM Reflow |
> | Telemetry & Privacy | Zero Trackers / Local Only | Third-party analytics SDKs |

| Claim | Measured / evidence (this doc) | Assessment |
|---|---|---|
| **Idle Memory (RAM): Rusa SQL ~68 MB** | Rusa SQL measured **~234 MB Working Set / ~258 MB Private Bytes** (12 s after window, idle). | **Not supported** by this measurement (actual ~3.4×–3.8× higher by these metrics). |
| **Idle Memory (RAM): Electron 650 MB–1.1 GB** | Compass 1.53.4 measured **~829 MB Working Set / ~629 MB Private Bytes** (sum of 7 processes). | **Partly consistent** depending on metric (Working Set in-range; Private Bytes below range). Compass is one Electron app, not all "Electron-based GUIs". |
| **Cold Startup: Rusa SQL < 0.4 s** | Rusa SQL measured **~0.70–1.29 s** to window handle (avg ~0.92 s) — warm launch. | **Not supported** by this method. |
| **Cold Startup: Electron 3.2–6.5 s** | Compass measured **~4.23–5.79 s** (avg ~5.14 s) — warm launch. | **Matched** in this sample (inside the stated range). |
| **Bundle Size: Rusa SQL ~28 MB** | Windows release folder **~30.96 MB**; Android APK **~51.84 MB** / AAB **~50.81 MB** (previous build). | **Plausible for Windows bundle**; **not representative of Android package size**. State platform. |
| **Bundle Size: Electron 140–220 MB** | Compass installer **190.03 MB** (previous sample); installed `app-1.53.4` payload **~508.17 MB** (total installed folder ~1211.62 MB due to multiple versions). | Installer size falls in range; on-disk installed app is much larger. Metric definition matters (installer vs installed). |
| **Mobile Support (iOS & Android)** | Repo/platforms: Android supported, iOS present but distributed as source-build-only per README (not App Store). | **Overclaim risk for iOS** if presented as shipped/supported like Android. |
| **Rendering Engine** | Rusa SQL is Flutter (no Chromium/DOM). Renderer (Impeller/Skia) is platform/version-dependent. | **Imprecise** as stated; better "Flutter GPU-accelerated rendering (no embedded Chromium)". |
| **Telemetry & Privacy: Zero Trackers / Local Only** | No analytics/telemetry SDKs found in `pubspec.yaml`; README/PRIVACY state no ads/analytics/telemetry/tracking; data local or only to user-configured servers. | **Supported by repo evidence** (keep aligned with actual behavior, e.g. network only to configured servers and browser for bug-report link). |

## Reproducibility notes & caveats

- Single machine/environment; the environment block above records OS build, CPU, RAM, disk, GPU, display and power plan. Background load was not controlled.
- Launch is measured to **window-handle availability**, not first meaningful paint or interactivity, and is a **warm launch** (OS file cache retained; the standby list is not dropped, which needs RAMMap and administrator rights).
- Idle measured at **12 s** after window detection; longer-session steady state may differ.
- Memory depends on metric (**Working Set vs Private Bytes**), allocator/runtime behavior, and app state (onboarding/connect screen, local sample DB, etc.).
- Compass results reflect **one Electron-based application/version (1.53.4)** on this machine; they do not establish a universal range for all Electron GUIs.
- To publish benchmarks, prefer: documented hardware/OS, fixed app state/dataset, n≥5 runs, cold vs warm clearly defined, and the exact metric names.

## Raw data summary (for copy/paste)

```text
Rusa SQL (Windows release, build\windows\x64\runner\Release\rusasql.exe, 1.0.2+6), 5 runs (+1 discarded warm-up), warm launch:
  launch_ms=[790, 1293, 695, 793, 1029] avg=920 median=793 sd=242.21
  idle_workingset_mb=[240.70, 236.89, 232.95, 229.94, 231.86] avg=234.47 sd=4.31
  idle_private_mb=[256.76, 283.86, 248.88, 245.53, 252.54] avg=257.51
  procs=[1,1,1,1,1]

MongoDB Compass 1.53.4 (%LOCALAPPDATA%\MongoDBCompass\MongoDBCompass.exe), 5 runs, summed across all MongoDBCompass processes:
  launch_ms=[4961, 5788, 4945, 4227, 5786] avg=5141.4 median=4961 sd=659.71
  procs=[7,7,7,7,7]
  idle_workingset_mb=[834.66, 819.43, 833.94, 831.56, 826.41] avg=829.20 sd=6.35
  idle_private_mb=[634.71, 628.84, 630.64, 626.58, 622.39] avg=628.63

Sizes:
  Rusa SQL release folder: 30.96 MB (26 files)
  Rusa SQL app-release.apk: 51.84 MB (previous build)
  Rusa SQL app-release.aab: 50.81 MB (previous build)
  Compass installer (1.53.2-win32-x64): 190.03 MB (previous sample)
  Compass installed total (%LOCALAPPDATA%\MongoDBCompass): 1211.62 MB
  Compass app-1.53.4: 508.17 MB
  Compass app-1.53.3: 506.78 MB
```
