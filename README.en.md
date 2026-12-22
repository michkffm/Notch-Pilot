# Notch-Pilot

[Deutsch](README.md) · **English**

Notch-Pilot is a native Swift and SwiftUI utility for the macOS menu bar. It brings together a countdown timer, a stopwatch with lap times, and battery status. It opens in the menu bar by default. On a primary display with a detected camera housing, **Settings → Show notch preview** briefly shows a compact preview directly below it. The preview does not intercept clicks and closes after six seconds or when the display configuration or Space changes. Hover activation is not implemented.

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
window to open the separate shelf. On macOS 15 or later, **Window → Notch-Pilot**
opens the full dashboard. Closing the timer window does not reset a running
or paused timer. Use **Cancel** or quit the app to stop it early.

This Finder route does not replace the menu bar item. During the macOS test
on 22 December 2026, the icon was not visible despite a running timer.
A test file could be dragged from Finder to the shelf and copied back with
its original contents intact (`915f7a3`). Spotify start, pause, resume and
the corresponding playback status were verified on a Mac with `f3d4021`.
With source revision `b34bef4`, the live countdown visibly continued below
the notch after the timer window closed. Pause, resume, hide and cancel
were exercised; disappearance of the display was not separately visually
confirmed afterwards.

[macOS checks for `b34bef4`](https://github.com/michkffm/Notch-Pilot/actions/runs/51124457545):
128 automated tests passed; the Release build and local test DMG were built,
with the image mounted, verified and ejected. This was not notarization or
a new download release. These results do not apply to the older Alpha DMG.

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
verify the older alpha DMG.

For a focus session, add **Start Focus 25/5** instead. An active or paused
timer will not be replaced. The remaining-time action reports the current
phase, not the entire session. The older alpha DMG does not include this action.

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
or test the older alpha download.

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

[Notch-Pilot 0.1.0 Alpha 1](https://github.com/michkffm/Notch-Pilot/releases/tag/v0.1.0-alpha.1) is an earlier test release, not the current source build. The DMG is not notarized by Apple and Gatekeeper may block the app. To test the current version, use the local Xcode build above. If macOS blocks the download, leave your security settings unchanged.

## Third-party notice

ZIPFoundation is pinned to a specific revision and decompresses DWD forecast
archives. Its [MIT license](Sources/NotchPilot/Resources/ZIPFoundation-LICENSE.txt) is kept with the source
and bundled with the app.

## Author

Michael Koch · [GitHub](https://github.com/michkffm)
