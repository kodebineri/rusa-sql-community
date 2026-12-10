# Performance & size benchmarks (Windows)

Measured to validate (or correct) marketing claims for Rusa SQL on Windows. This document records **actual measurements**, the **methodology**, and a comparison to the proposed web copy plus the one same-category desktop SQL client installed on this machine.

> **Scope:** local measurements on one Windows machine/environment, 2026-12-10 against Rusa SQL `1.0.2+6`. Results are not universal; re-measure on representative target hardware before publishing absolute numbers.
>
> **Comparator:** **DBeaver Community 26.2.5** (`%LOCALAPPDATA%\DBeaver`, installed) — the closest same-category competitor available here: a desktop client for PostgreSQL, MySQL/MariaDB and SQL Server, built on Java/Eclipse SWT with a bundled JRE. **MongoDB Compass is no longer used as the comparator.** It is a MongoDB GUI, not a SQL client, so its startup and memory numbers say nothing about the tool a Rusa SQL user would otherwise install.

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
| Runs per app | 5 (plus one discarded warm-up per app); DBeaver 14 in 3 batches — see methodology |
| Idle sample | 12 s after the window appears |
| Launch type | Warm launch — OS file cache retained, standby list not dropped |

## Binaries & versions

| Item | Path / version | Notes |
|---|---|---|
| Rusa SQL (this repo) | `build\windows\x64\runner\Release\rusasql.exe` | Flutter Windows release bundle; repo/app version `1.0.2+6` (`pubspec.yaml` / `lib/app_info.dart`), PE `FileVersion` `1.0.2+6`. |
| DBeaver Community (installed) | `C:\Users\Zamahsyari\AppData\Local\DBeaver\dbeaver.exe` | PE `FileVersion` / `ProductVersion` **26.2.5** (`ProductName` "DBeaver Community"). Installed payload **198.01 MB / 1,261 files**, including the bundled `jre\` and `p2\` update metadata. Workspace (`%APPDATA%\DBeaverData\workspace6`) already initialised, so these are warm, non-first-launch runs. |
| DBeaver Community installer | `dbeaver-ce-26.2.5-windows-x86_64.exe` | **109.67 MB**, read from the GitHub release asset metadata for tag `26.2.5`; not downloaded for this sample. |

## Measurement methodology

Same procedure used for **Rusa SQL** and **DBeaver** so results are comparable:

- **Runs:** 5 runs per app, plus one discarded warm-up run per app so run 1 is not systematically different from the rest. (Exception: DBeaver's launch time was unstable, so it has 14 measured runs in 3 batches — see below.)
- **Order:** interleaved when both apps are being measured (A, B, A, B, …) so slow drift in machine load affects both equally. DBeaver alone was measured here in three batches (n=4, n=5, n=5); **all 14 measured runs are reported** because launch time proved unstable, and each batch had its own discarded warm-up.
- **Between runs:** terminate existing app processes, short pause (Rusa SQL: 0.8 s before start / 1.2 s after kill; DBeaver: 1.2 s after kill plus a 0.6 s re-check so a lingering JVM cannot be sampled as "idle").
- **Launch (warm):** fresh process each run. Time measured from `Start-Process` until **any app process reported a non-zero `MainWindowHandle`** (first native window handle). OS file cache is **not** dropped between runs, so this is a **warm launch**, never a cold start.
  - Rusa SQL timeout: 30 s.
  - DBeaver timeout: 90 s (observed range 2.77–21.81 s).
- **Idle memory:** wait **12 s** after a window handle was detected, then sample process memory **with no user interaction**. Initial on-screen state depends on local app prefs/state (Rusa: welcome tour or connection popup; DBeaver: its last saved workspace restored, with no query run during the sample).
- **Multi-process apps:** neither app is Electron. DBeaver runs as a **single `dbeaver.exe` process** (the SWT launcher hosts the JVM in-process) and Rusa SQL is also a single process, so Working Set / Private Bytes are **not summed** for either; the process count is reported so that stays visible.
- **Metrics reported:**
  - **Working Set (MB):** physical memory in use by the process(es).
  - **Private Bytes (MB):** committed private memory.
  - **Launch (ms):** milliseconds to first detected window handle (proxy for window creation; not "time to fully interactive").
- **Size units:** MB = 1,048,576 bytes throughout, so "MB" here is binary megabytes (MiB).

Tooling: PowerShell (`System.Diagnostics.Stopwatch`, `Start-Process -PassThru`, `Get-Process`), sampling `WorkingSet64` / `PrivateMemorySize64`, and filtering processes by image path inside the app's install folder so an unrelated `javaw.exe` (or any other Java app) cannot leak into the DBeaver sample. Mean, median and standard deviation are reported for launch time.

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

### DBeaver Community 26.2.5 (Java/Eclipse SWT, installed)

Three batches, per-run values in the raw-data block below.

| Batch | Runs | Launch mean / median (ms) | Launch range (ms) | Idle Working Set mean / median (MB) | Idle Private Bytes mean / median (MB) |
|---|---:|---:|---:|---:|---:|
| B1 | 4 | 5,247 / 5,340 | 3,411 – 6,899 | 273.85 / 273.82 | 306.32 / 304.91 |
| B2 | 5 | 9,438 / 4,775 | 3,241 – 21,808 | 278.72 / 271.98 | 313.95 / 312.80 |
| B3 | 5 | 3,037 / 3,130 | 2,765 – 3,146 | 340.16 / 344.00 | 370.62 / 371.88 |
| **All** | **14** | **5,954 / 3,875** | **2,765 – 21,808** | **299.27 / 286.50** | **332.01 / 317.20** |

Launch standard deviation across all 14 runs is **5,288 ms** (Working Set sd 39.8 MB), so the **median is the number to quote**, not the mean. The batch shape matters: B3 (steady state) launched in 2.8–3.1 s with sd 161 ms, while B1/B2 contained 13–22 s launches — DBeaver paints no window until the Eclipse workspace and plugin registry are up, and that step is occasionally slow on this machine (disk/JVM classloading, antivirus scanning). The two launches ≥13 s also sampled **well below** steady state (244 and 272 MB Working Set vs a 340 MB batch average), i.e. at 12 s those sessions had not finished settling.

### Direct comparison (measured averages, same machine/day)

| Metric | Rusa SQL 1.0.2 | DBeaver 26.2.5 | Difference |
|---|---:|---:|---|
| Launch to window handle (mean) | ~0.92 s | ~5.95 s | DBeaver ~6.5× slower (this method/sample) |
| Launch to window handle (median) | ~0.79 s | ~3.88 s | DBeaver ~4.9× slower |
| Idle Working Set | ~234.47 MB | ~299.27 MB (median 286.50) | DBeaver ~1.22–1.28× higher |
| Idle Private Bytes | ~257.51 MB | ~332.01 MB (median 317.20) | DBeaver ~1.23–1.29× higher |
| Processes at idle sample | 1 | 1 | — |

What that actually supports: **startup** is where Rusa SQL wins decisively (~5–6.5×), and it does so with a **~3.5× smaller installer / ~6.4× smaller on-disk payload** (see sizes below). **Idle memory is only ~18–22% lower** than DBeaver — a real advantage, but nowhere near an order of magnitude, and not a differentiator a shopper would notice without a task manager.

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
| Rusa SQL MSIX (Store package) | *not measured* | No `dist\*.msix` was built for this sample, so the Store download size (x64 / Arm64) is not recorded here. |
| Rusa SQL Android release APK (`build\app\outputs\flutter-apk\app-release.apk`) | **51.84** | Last recorded release artifact (previous build); not rebuilt for the 1.0.2 sample. |
| Rusa SQL Android App Bundle (`build\app\outputs\bundle\release\app-release.aab`) | **50.81** | Last recorded release artifact (previous build); not rebuilt for the 1.0.2 sample. |
| DBeaver installer (`dbeaver-ce-26.2.5-windows-x86_64.exe`) | **109.67** | Release asset size from the GitHub `26.2.5` tag (bytes / 1024²); not downloaded locally. |
| DBeaver installed folder (`%LOCALAPPDATA%\DBeaver`, all files) | **198.01** | Sum of 1,261 files; includes the bundled `jre\` and `p2\` update metadata. |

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

The copy frames the comparison as *native vs Electron*; the measured same-category comparator (**DBeaver, Java/SWT**) is not Electron. Those two columns answer different questions, and only the DBeaver one is measured here.

| Claim | Measured / evidence (this doc) | Assessment |
|---|---|---|
| **Idle Memory (RAM): Rusa SQL ~68 MB** | Rusa SQL measured **~234 MB Working Set / ~258 MB Private Bytes** (12 s after window, idle). | **Not supported** by this measurement (actual ~3.4×–3.8× higher by these metrics). |
| **Idle Memory (RAM): Electron 650 MB–1.1 GB** | DBeaver 26.2.5 (Java/SWT, not Electron) measured **~299 MB Working Set / ~332 MB Private Bytes** (mean; medians 287 / 317). | **Not supported as a category floor**: the closest same-category desktop client uses a fraction of that range. Keep the Electron range only if it is measured against an actual Electron app. |
| **Cold Startup: Rusa SQL < 0.4 s** | Rusa SQL measured **~0.70–1.29 s** to window handle (avg ~0.92 s) — warm launch. | **Not supported** by this method. |
| **Cold Startup: Electron 3.2–6.5 s** | DBeaver measured **~3.88 s median / ~5.95 s mean** (range 2.77–21.81 s) — warm launch. | Range happens to bracket DBeaver's median, but **DBeaver is not Electron**, so this is not evidence for the Electron column. |
| **Bundle Size: Rusa SQL ~28 MB** | Windows release folder **~30.96 MB**; Android APK **~51.84 MB** / AAB **~50.81 MB** (previous build). | **Plausible for Windows bundle**; **not representative of Android package size**. State platform. |
| **Bundle Size: Electron 140–220 MB** | DBeaver installer **109.67 MB**, installed folder **198.01 MB**. | Installer falls *below* the claimed range; installed payload falls inside it. The metric must be named (installer vs installed). |
| **Mobile Support (iOS & Android)** | Repo/platforms: Android supported, iOS present but distributed as source-build-only per README (not App Store). | **Overclaim risk for iOS** if presented as shipped/supported like Android. |
| **Rendering Engine** | Rusa SQL is Flutter (no Chromium/DOM). Renderer (Impeller/Skia) is platform/version-dependent. | **Imprecise** as stated; better "Flutter GPU-accelerated rendering (no embedded Chromium)". |
| **Telemetry & Privacy: Zero Trackers / Local Only** | No analytics/telemetry SDKs found in `pubspec.yaml`; README/PRIVACY state no ads/analytics/telemetry/tracking; data local or only to user-configured servers. | **Supported by repo evidence** (keep aligned with actual behavior, e.g. network only to configured servers and browser for bug-report link). |

**Conclusion for copy:** against a real desktop SQL client, the defensible numbers are *~1 s to a window*, *~31 MB*, and *~234 MB idle* — with startup as the headline win. Any multiplier against "Electron" needs its own measured Electron comparator; do not substitute DBeaver's numbers into an Electron claim.

## Reproducibility notes & caveats

- Single machine/environment; the environment block above records OS build, CPU, RAM, disk, GPU, display and power plan. Background load was not controlled.
- Launch is measured to **window-handle availability**, not first meaningful paint or interactivity, and is a **warm launch** (OS file cache retained; the standby list is not dropped, which needs RAMMap and administrator rights).
- Idle measured at **12 s** after window detection; longer-session steady state may differ.
- Memory depends on metric (**Working Set vs Private Bytes**), allocator/runtime behavior, and app state (onboarding/connect screen, local sample DB, restored workspace, etc.).
- DBeaver results reflect **one packaged Java/SWT client (Community 26.2.5)** on this machine with an already-initialised workspace. Its launch time is unstable — 2.8–3.1 s when the machine is quiet, 13–22 s when JVM/plugin-registry startup is slow — so quote the **median** and keep the range; do not present it as an Electron datapoint.
- To publish benchmarks, prefer: documented hardware/OS, fixed app state/dataset, n≥5 runs, cold vs warm clearly defined, and the exact metric names.

## Raw data summary (for copy/paste)

```text
Rusa SQL (Windows release, build\windows\x64\runner\Release\rusasql.exe, 1.0.2+6), 5 runs (+1 discarded warm-up), warm launch:
  launch_ms=[790, 1293, 695, 793, 1029] avg=920 median=793 sd=242.21
  idle_workingset_mb=[240.70, 236.89, 232.95, 229.94, 231.86] avg=234.47 sd=4.31
  idle_private_mb=[256.76, 283.86, 248.88, 245.53, 252.54] avg=257.51
  procs=[1,1,1,1,1]

DBeaver Community 26.2.5 (%LOCALAPPDATA%\DBeaver\dbeaver.exe), 14 measured runs in 3 batches, one process each:
  launch_ms=[3411, 5365, 6899, 5314, 4775, 21808, 3241, 13026, 4338, 3134, 3130, 3011, 2765, 3146]
    avg=5954.5 median=3874.5 sd=5287.8 min=2765 max=21808
  idle_workingset_mb=[270.36, 277.27, 263.95, 283.80, 289.18, 244.10, 256.82, 271.98, 331.54,
                      344.00, 295.98, 359.98, 358.37, 342.45]
    avg=299.27 median=286.50 sd=39.8 min=244.10 max=359.98
  idle_private_mb=[300.29, 309.52, 299.79, 315.67, 318.68, 279.95, 294.80, 312.80, 363.54,
                   371.84, 332.93, 389.72, 386.74, 371.88]
    avg=332.01 median=317.20 sd=37.2
  procs=[1,1,1,1,1,1,1,1,1,1,1,1,1,1]

Sizes (MB = 1024^2 bytes):
  Rusa SQL release folder: 30.96 MB (26 files)
  Rusa SQL MSIX: not built for this sample
  Rusa SQL app-release.apk: 51.84 MB (previous build)
  Rusa SQL app-release.aab: 50.81 MB (previous build)
  DBeaver installer (dbeaver-ce-26.2.5-windows-x86_64.exe): 109.67 MB (release metadata)
  DBeaver installed total (%LOCALAPPDATA%\DBeaver): 198.01 MB (1,261 files)
```
