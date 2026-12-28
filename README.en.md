# Notch-Pilot

[Deutsch](README.md) · **English**

Notch-Pilot is a native Swift and SwiftUI utility for the macOS menu bar. It brings together a countdown timer, a stopwatch with lap times, and battery status. On macOS 15 and later, the native **NP** menu bar item shows the active countdown; clicking it opens the full dashboard. macOS 14 retains the original SwiftUI menu bar item. On a primary display with a detected camera housing, **Settings → Show notch preview** briefly shows a compact preview directly below it. The preview does not intercept clicks and closes after six seconds or when the display configuration or Space changes. Hover activation is not implemented.

For a running or paused timer, choose **Show timer at the notch** in the
Finder timer window or the dashboard settings menu. This optional live
display remains visible when the timer window is closed. **Hide notch display**
closes it; the app also dismisses it when the timer is cancelled or finishes,
or the display configuration or Space changes. It is not a native menu bar
item and does not appear automatically at launch.

## Open the timer, file shelf and dashboard from Finder

If the menu bar icon is not visible, open the app in Finder. A normal cold
launch opens neither the timer nor the shelf window. When Notch-Pilot is
already running and none of its windows are visible, reopen the same app
in Finder to show the compact timer window. Click **File Shelf** in that
window to open the separate shelf. On macOS 15 or later, **Open dashboard in a window**
or **Window → Notch-Pilot** opens the full dashboard. Closing the timer window does not reset a running
or paused timer. Use **Cancel** or quit the app to stop it early.

The Finder route remains an alternative. On 24 December 2026, the tested
source [`456d8e2`](https://github.com/michkffm/Notch-Pilot/commit/456d8e2bc378ac407e71bd31feb3b6c6e1960ea6) displayed **NP**, the live countdown and the dashboard opened by clicking the
item. Dashboard pause, resume and cancel passed. Hands-on testing on macOS 14
remains open.
A test file could be dragged from Finder to the shelf and copied back with
its original contents intact (`915f7a3`). Spotify start, pause, resume and
the corresponding playback status were verified on a Mac with `f3d4021`.
With source revision `b34bef4`, the live countdown visibly continued below
the notch after the timer window closed. Pause, resume, hide and cancel
were exercised; disappearance of the display was not separately visually
confirmed afterwards. On 23 December, expiry, manual hide and cancellation
were checked with the correction `bf7c1b4`.

For `456d8e2`, 128 automated tests and the Release build passed both locally
and in [GitHub Actions run 51590085566](https://github.com/michkffm/Notch-Pilot/actions/runs/51590085566).
The test DMG was mounted, verified and ejected in both environments. These
checks do not establish notarization or first launch of a browser-downloaded DMG.

Additional Mac checks on 24 December covered custom timer durations, stopwatch/CSV, a complete short HIIT session, Tabata controls, light/dark/system appearance, four languages and launching the screenshot toolbar. Calendar rendering and clipboard export used synthetic data. The readable privacy notices (`f00e072`) and synchronized Finder/dashboard duration and clipboard status correction (`1b29a0c`) passed practical checks. On `1b29a0c`, all 128 local tests, Release build and DMG checks passed. A 30-second idle measurement showed no measurable increase in CPU time and about 101 MiB resident memory. This does not establish real calendar or clipboard permissions or long-term performance.

Additional Mac checks on 25 December: spoken timer, lap and HIIT announcements were heard. Blinking stopwatch and timer ticks were visible; the new in-dashboard color editor with presets and RGB sliders, per-lap colors and reset passed hands-on checks (`2266db9`). Spoken lap times now use the same tenth-second precision as the display; the correction (`7451c19`) passed automated checks for four languages but was not separately heard again. All 129 tests, the Release build and DMG checks passed locally and in [GitHub Actions run 51809278976](https://github.com/michkffm/Notch-Pilot/actions/runs/51809278976).

Additional Mac checks on 27 December: The native menu bar item showed the paused countdown and a completion checkmark when the timer ended (`828823f`). Clipboard history rejects future-dated entries after a system clock rollback; loading, copying and exporting were verified with synthetic data. German–English and English–German Quick Translation worked in the native window; after closing and reopening it, the language choices were retained and the input and result were cleared (`37f1fdf`). At that revision, 130 local tests and the Release build passed; [GitHub Actions run 52138140832](https://github.com/michkffm/Notch-Pilot/actions/runs/52138140832) also passed all 130 tests, the build and DMG checks. This is the newer source revision, not the downloadable Alpha 4.

On 27 December, restoring the system output volume after a manual adjustment was corrected (`0e14bb1`). A practical Mac test restored the original raw value exactly; an intervening volume adjustment or output-device change prevents restoration. All 132 local tests and the Release build passed. On 28 December, a DMG was built from [the same source revision](https://github.com/michkffm/Notch-Pilot/commit/0e14bb158898060936ee888c010148b6e94407a5), and its checksum, the app’s ad-hoc signature and the read-only mounted contents were verified before ejection. The two hosted GitHub runner attempts for this commit were cancelled before testing; this does not establish a code failure. The published Alpha 4 is unchanged and is not notarized by Apple.

## Screenshots

The real macOS app with a paused five-minute timer and demo data. The battery status is simulated; the screenshots show the German interface.

| Dark | Light |
| --- | --- |
| ![Notch-Pilot: paused timer in dark mode](docs/screenshots/notch-pilot-timer-dark.png) | ![Notch-Pilot: paused timer in light mode](docs/screenshots/notch-pilot-timer-light.png) |

## Current source features

- Countdown presets and custom durations, pause/resume, and a separate remaining-time display while a timer is active.
- **Start Focus 25/5** in the Timer tab runs four 25-minute focus blocks with three five-minute breaks and no break at the end. An active or paused timer must be ended first. The regular pause, resume, and cancel controls apply to the focus session.
- Stopwatch with laps and lap comparison, appearance settings, and battery/charging status.
- In HIIT and Tabata, **Previous phase** and **Next phase** reset the countdown to the selected phase's full duration. A paused session stays paused.
- Separate volume controls for system output, Apple Music, and the Spotify desktop app. The browser-specific volume control is not part of this build.
- Calendar, file shelf with Finder drop-in, copy-only drag-out, and Show in Finder, translation, and a shortcut to the macOS screenshot toolbar. See the [full German documentation](README.md) for setup, permissions, and limitations.

Drop files from Finder to store references. Drag a filename out to offer it
as a copy to a compatible destination; the original and the shelf entry stay
in place. Notch-Pilot does not upload files from the shelf.

Quick Translation on macOS 15 and later remembers only the two language
choices, never the input or output text. Choosing the other side's language
swaps the direction.

The calendar weather toggle starts off. Turning it on requests a forecast for
**Frankfurt am Main Airport**; it does not request GPS location or fetch in the
background. The provider receives the connection's IP address. The app does not
estimate a range when hourly coverage is incomplete.

Data source: [Deutscher Wetterdienst (DWD), MOSMIX-L](https://www.dwd.de/DE/leistungen/met_verfahren_mosmix/met_verfahren_mosmix.html),
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Hourly forecasts are
summarized into temperature ranges, not observations or warnings.

## Shortcuts and Siri

macOS does not support automatically provided App Shortcuts. In **Shortcuts**,
create a custom shortcut and search the action library for **Notch-Pilot**.
Add **Check Notch-Pilot time remaining** and name your shortcut
**Pilot Remaining Time**. Add **Stop and Output** as the final action and
select the result of the remaining-time action as its output. Under
**If There's Nowhere to Output**, choose **Respond** and use the same result.
This allows the shortcut to return the timer message instead of merely
confirming that it finished.

Run the shortcut in **Shortcuts** first. Then say “Hey Siri, Pilot Remaining
Time” on the Mac. With no timer running, Siri should report that no
Notch-Pilot timer is active. If macOS cannot find or run the action, check
app registration and signing before repeating the voice command.

A locally Apple Development-signed build was tested with Siri both with and
without a running timer. The active-timer test confirms the spoken remaining
time, not the visible countdown in the macOS menu bar itself. It does not
verify downloaded test-release DMGs.

For a focus session, add **Start Focus 25/5** instead. An active or paused
timer will not be replaced. The remaining-time action reports the current
phase, not the entire session. Alpha 1 does not include this action.

[Apple: App actions on Mac](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts) ·
[Apple: Run a shortcut with Siri](https://support.apple.com/guide/shortcuts-mac/run-shortcuts-with-siri-apd07c25bb38/mac)

[Apple: Create a custom shortcut on Mac](https://support.apple.com/en-ie/guide/shortcuts-mac/apd84c576f8c/mac) ·
[Apple: Choose how a shortcut returns its result](https://support.apple.com/en-gb/guide/shortcuts-mac/apda9578f70f/mac)

## Build and test locally

The source targets macOS 14 or later. For the Apple Silicon app build, use full Xcode:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/build-local-app.sh "$HOME/Downloads"
```

The script creates an app in a new subfolder and verifies its local ad hoc signature. It does not install or launch the app, add certificates, or change Gatekeeper settings. The local build is not a notarized distribution.

```sh
swift test
python3 scripts/check-localizations.py
```

You can also open `NotchPilot.xcodeproj` and build the **Notch-Pilot** scheme.
[GitHub Actions](https://github.com/michkffm/Notch-Pilot/actions) runs automated
tests, builds the app on macOS, and checks the integrity of the DMG it builds
from `main`. When a graphical session is available, the test also opens the
dashboard with `--dashboard` and quits the test app. It does not upload a DMG
or test first launch of the downloaded alpha.

Opening the dashboard does not verify normal menu-bar interaction, actual
Apple Music or Spotify playback, spoken Siri commands, or Quick Translation.
For those checks, Finder, and first launch from a browser-downloaded DMG, use
the [macOS smoke test checklist](docs/macos-acceptance.en.md).

## Local test DMG

To also create and check a local test DMG without a Developer ID, pass
`--dmg`. The new output folder also contains `Notch-Pilot-test.dmg` and
`SHA256SUMS.txt`. Nothing is installed, launched, or uploaded. The checksum
and ad hoc signature verify integrity, not Gatekeeper approval. After a browser
download, macOS can assess the same app differently. Do not distribute this
test DMG as a regular installer.

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer bash scripts/build-local-app.sh --dmg "$HOME/Downloads"
```

## GitHub Actions test DMG

The regular checks for `main` verify a locally built DMG but do not upload
a download. The separate **macOS test DMG** workflow uploads an artifact
that expires after seven days. It contains the Apple Silicon test DMG and
`SHA256SUMS.txt`, but it is not a release. Other signed-in GitHub users can
[download it](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/download-workflow-artifacts)
from this public repository. Run this workflow manually only for a build
intended for sharing.

Before a hands-on test, confirm that the run used the intended commit. Then
extract the ZIP and check the image in the same folder:

```sh
shasum -a 256 -c SHA256SUMS.txt
```

## Alpha download

[Notch-Pilot 0.1.0 Alpha 4](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.4)
is the public test release from verified source revision `7451c19` for Apple Silicon.
[Download the DMG](https://github.com/michkffm/Notch-Pilot/releases/download/v0.1.0-alpha.4/Notch-Pilot-test.dmg).
The DMG is ad hoc signed, **not notarized by Apple**. Gatekeeper blocked the
normal first launch of the downloaded Alpha 2. Alpha 4 downloaded first launch
has not been separately verified. Leave security settings unchanged. For regular
use, wait for a notarized build or test from source in Xcode.

SHA-256: `df229ebf7c620c639efb843144cf3129babb7770ae1661714103cd09433d49ad`.
The downloaded asset was compared byte for byte with the checked DMG.
[Alpha 3](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.3),
[Alpha 2](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.2)
and [Alpha 1](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.1)
remain available as earlier previews.

## Third-party notice

ZIPFoundation is pinned to a specific revision and decompresses DWD forecast
archives. Its [MIT license](Sources/NotchPilot/Resources/ZIPFoundation-LICENSE.txt) is kept with the source
and bundled with the app.

## Author

Michael Koch · [GitHub](https://github.com/michkffm)
