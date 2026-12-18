# Personal iOS fork

This fork uses [ryanbr/noop](https://github.com/ryanbr/noop) as its iOS
upstream. The initial base is `2a1de7609843b095505274ad6fc811757210be80`.
GitHub identifies [muftiarfan/noop](https://github.com/muftiarfan/noop) as the
original repository. The iOS app, interface and persistence come from the Ryan
Br fork. Use is subject to [PolyForm Noncommercial 1.0.0](../LICENSE). Preserve
the license, copyright and [third-party notices](../NOTICE).

## One-time setup

1. Open [ryanbr/noop](https://github.com/ryanbr/noop) and select **Fork → Create fork**
   under the personal GitHub account. Keep the `main` branch.
2. In the Codex GitHub connection settings, grant access to this fork. Codex
   needs permission to push a branch containing a workflow and open a pull request.
3. Review and merge the setup PR into `main`. In the fork's **Actions** tab,
   enable workflows if GitHub prompts. The repository's Actions policy must allow
   GitHub-hosted runners, `actions/checkout`, `actions/upload-artifact` and
   `actions/download-artifact`, and the publish job's scoped `contents: write`
   permission. The workflow uses the built-in `GITHUB_TOKEN`.
4. Under **Actions → Personal iOS release → Run workflow**, choose `main`.
   After the run succeeds, download `NOOP-ios-unsigned-v<VERSION>.ipa` from
   **Releases** in this fork. The `.sha256` file is available for verification.
5. Set up [SideStore](https://sidestore.io/) once using its current instructions
   for the supported computer and iPhone. Then open SideStore on the iPhone,
   choose **My Apps → +** and select the downloaded IPA. Keep the widget
   extension if SideStore offers it and the signing account can provision it.

GitHub's macOS runner operates Xcode from the command line. SideStore signs the
IPA with the user's Apple Account. Apple credentials, certificates and provisioning
profiles belong outside GitHub and Codex. A free account typically requires
refreshing the installed app every seven days. Widgets, Live Activities and
Apple Health depend on the capabilities SideStore can provision.
The IPA follows upstream's iPhone package and omits the Apple Watch bundle.

## Day-to-day releases

- Codex opens a PR for a requested change. For a release, include a version
  increment in `project.yml` (`MARKETING_VERSION` and
  `CURRENT_PROJECT_VERSION`) and follow the upstream versioning convention in
  [AGENTS.md](../AGENTS.md). The first release can use the existing version.
- A merged change to `project.yml` on `main` starts the build. A manual run
  on `main` also works. Each successful version publishes an `ios-vX.Y.Z` tag
  and IPA on this fork. Existing releases are preserved. For a new build,
  increment the version and build number. For a failed run without a published
  release, inspect the Actions log and rerun after addressing the failure.
- Download the new IPA from this fork's Releases and install it over the current
  copy through the same SideStore installation and Apple Account. Use Releases
  as the update channel. The inherited in-app update check and
  `altstore-source.json` still reference upstream.
- Use **Personal iOS release** for this fork. The inherited
  **Release build (fork)** and **Testing build (fork)** workflows produce builds
  with the upstream bundle identity and serve the upstream cross-platform workflow.

## Data and device verification

The workflow derives a fixed bundle ID prefix from the numeric GitHub repository
ID. Keep using this repository and the same signing account and installation when
updating. Moving to a newly created fork or changing the signing identity can
give the app a different container.

Before the first move from another NOOP copy, and before updates with migrations,
export a `.noopbak` from **Settings → Backup & restore** and save it in Files,
outside the app. The personal fork is designed to install alongside upstream
NOOP, so transfer existing data by importing that backup into the personal app.
Keep the previous installation until the restored history is verified. For
subsequent updates, install over the existing personal copy. Verify that history
persists after launch. Restoring an older IPA alone may be insufficient after a
database migration.

On the first release, verify launch, strap pairing/sync, and backup export on
a real iPhone. Then install a second version over it and verify existing history
and settings. Check HealthKit and widgets if enabled by the signing account.

## Code map and build references

- `project.yml` and `Config/BundleId.xcconfig` define the Xcode targets and
  identity settings. Generate the project through XcodeGen.
- `StrandiOS`, `StrandiOSShared` and `StrandiOSWidgets` contain the SwiftUI
  iPhone entry point, shared widget data and extension. `NOOPWatch*` contains
  the watch app and complications. `Strand` includes macOS UI and shared
  CoreBluetooth, collection, repository, application screens and system code.
- `Packages` holds Swift packages for WHOOP/Oura/Polar protocols, SQLite/GRDB
  storage, analytics, imports, design and local access. The app also uses
  MarkdownUI and ZIPFoundation. Consult the SwiftPM lockfiles and package
  definitions to review resolved dependencies.
- `android` contains a separate Kotlin/Compose/Room app. `StrandTests`,
  package test targets, `Tools` and inherited workflows cover checks,
  parity, diagnostics and releases.
- The personal workflow uses `macos-26-intel`, XcodeGen and the `NOOPiOS` Release
  device build. It follows the upstream packaging script
  `Tools/prepare-ios-sideload-app.sh`, which embeds an ad-hoc capability
  template. The declared minimum deployment target is iOS 17.
- For future work see [architecture](ARCHITECTURE.md), [build](BUILD.md),
  [iOS](IOS.md), [contributing](CONTRIBUTING.md) and [data model](DATA_MODEL.md).

## Performance dashboard (12.2.0)

The iPhone dashboard uses native SwiftUI and the existing NOOP data store. The
gear on Today opens Settings or More. More keeps Trends, Coach (when enabled),
Alarms, Backup & Sync and the rest of the index accessible. The sliders edit
Today sections. Settings → Dashboard and training switches back to classic
navigation and controls pinned steps, comparisons and lifting rest defaults.
The app registers a plain background and 0–21 effort as fallbacks. Explicit
preferences win. Effort is rescaled for display only.

For each new configurable feature, document the default and the path to change
it. Keep a stable preference key across upgrades. Review on an iPhone before
relying on a new release.

- Check the three rings and the five tabs. Compare two consecutive days and a
  missing day. A dash represents a missing reading. The ring may carry a prior
  night's score while the comparison requires an exact day.
- Tap steps and verify the source. Tap Sleep and drag across heart rate after
  selecting a stage. Check that vertical scrolling still works.
- Start a lifting program with one unspecified rest and one explicit rest.
  The first defaults to 90 seconds. Exercise overrides take priority.
  Test end, early and disabled rest alerts on a connected strap. Check locked
  and unlocked behavior separately. The app schedules these alerts locally.
- Verify history and backup after an in-place SideStore update.

## Daily performance (12.3.0)

The iPhone performance dashboard compares the selected logical day to the
immediately preceding calendar day, including across month and year boundaries.
For example, 90% after 80% is +10 percentage points. Missing readings stay
blank (dash), including when an older scored day exists. This supersedes the
prior-night carry described above. Detailed charts may show long-term history.
The target band uses the same recovery bands as the NOOP target notification.

The personal dashboard omits body composition, Journal, medical-grade features,
cycle and pregnancy coaching, lab panels and Apple Health. Preserve existing
records during updates. Do not add integrations for these modules.
Use the gear to export a trends report. Open a comparison group for details,
then tap a metric for its own history. Review at narrow phone widths and with
larger text, including missing nights and changes of year.

## Sleep history on iPhone

Sleep history uses the wake day. The upper chevrons page through periods and
the lower chevrons move one calendar day. Windows end on the selected night.
Compare averages against the immediately preceding window, omitting missing
observations. Home keeps its previous-day reference. The sleep overview shows
a separate mean of available readings in the 30 preceding calendar days.

Overnight stress is experimental. Baevsky SI is computed over five-minute RR
windows with at least 150 beats spanning at least 270 seconds. The local bands
are below 50, 50 through 150 and above 150. Only nights with at least half
the span covered receive a result. The index is an exploratory estimate of
autonomic activity, independent of the WHOOP score. Check on-device coverage
and performance on long histories before relying on the charts.

### iPhone design and validation notes

Use the user's WHOOP screenshots for the Sleep → Recovery → Strain order,
score colors, period selection and comparison hierarchy. The public
[OpenStrap Edge screenshots](https://github.com/OpenStrap/edge#readme)
inform the compact paired readings, night summary and within-night inspection.
This is an independent SwiftUI implementation using NOOP's local data,
design system and scoring. Keep Edge source, assets, firmware and hosted
services out of this fork. The visual references do not establish algorithm
equivalence. Continue to exclude the modules listed above.

- Today groups resting HR and steps under the existing pinned steps switch.
  Compare each to the previous calendar day from the same source. Check a
  missed day and the transition between estimated and measured steps.
- Sleep keeps the user's section order and hidden sections. The default
  Classic chart appears before weekly history. Tap a stage to filter the
  heart-rate summary, tap again to clear, and drag the line for minute detail.
  Extremes use sample minima and maxima. The mean averages one-minute means.
  Only complete, sufficiently confident minute buckets inside a stage qualify
  for that stage. A dash indicates insufficient readings. Stage times are
  estimates. Imports containing only totals show a proportional breakdown.
- Test a fragmented night, missing heart rate, a totals-only import, a wake
  time edit and fast night changes. Check portrait scrolling, horizontal
  inspection, week/month/six-month navigation and a 70% or 85% score.
- The shared stage display also guards totals-only imports on macOS. The
  presentation changes target the personal iPhone fork. Android scoring,
  device communication, backup format and stored records are unchanged.
  Run both app-build jobs, including SleepPulseRangeTests, before merging.
