# macOS smoke test

[Deutsch](macos-acceptance.md)

Use this checklist to validate what the hosted build cannot exercise. Run it
against the exact candidate you intend to distribute. Mark each check **Pass**,
**Fail**, or **Not run**, with the commit, macOS version and architecture.
For a DMG, also note its SHA-256 and how it was obtained. Don't include
personal files, listening history, calendar entries, or screenshots of them.

## Prepare a local test build from the reviewed commit

For Finder, live playback and Siri, make an isolated Xcode build from the
reviewed source. Take the full commit ID from the successful GitHub Actions
run, not just a branch name. From an existing Notch-Pilot checkout:

```sh
test_root="$(mktemp -d "${TMPDIR:-/tmp}/notch-acceptance.XXXXXXXX")" &&
snapshot="$(bash scripts/stage-acceptance-source.sh '<full commit ID>' "$test_root")" &&
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  bash "$snapshot/scripts/build-local-app.sh" "$test_root"
```

Staging does not fetch anything and exports the existing commit rather than
local edits, then verifies that its files match that commit. Use full Xcode for the build; the first build may resolve the
project's pinned dependencies. Test only the app path printed in the new
directory. If another Notch-Pilot instance is already running, keep the test
separate rather than terminating that app without permission. Remove only
the temporary test directory after the run. A local build does not replace
section 1.

## Close test windows and clean up

After each check, close only the windows and tabs you opened for it. This
includes Finder, the browser, Music, and Apple Calendar. Leave previously
open apps and windows as they were; only quit an app you started specifically
for the test. Eject only the test disk image and remove only the disposable
files and folders you created for the test. Verify that no test windows or
test disk images remain open.

## 1. Browser download and first launch

1. Download the candidate DMG through the same link and browser intended for
   testers. Verify its checksum before opening it.
2. In Finder, open the disk image and try to launch the app from the mounted
   image. Don't install it, override Gatekeeper or remove the quarantine
   attribute. Note separately whether the image mounted and whether the app
   launched. If macOS blocks either, record the dialog and stop this check.
3. If the app launches, open its menu. Set a short timer and confirm it updates,
   pauses, resumes and finishes. Switch between System, Light and Dark in the
   app, then restore the starting choice. Quit the app and eject the image.

A successful runner build, checksum, or launch from a copy without quarantine
does not pass the browser-download check.

### Check the menu bar item separately

1. Launch only the reviewed test copy without launch arguments. On the main
   display, first check whether the idle icon is visible. If it is, start a
   short test timer and check the remaining-time display separately.
2. If no icon is visible, check keyboard access separately. Use
   [Control-F8 or Fn-Control-F8](https://support.apple.com/en-us/102650#accessibility)
   to first confirm focus on a known status menu. Only if that works, look
   for the Notch-Pilot item and check whether it opens the app's panel. If
   the control check fails or focus cannot be observed, record the keyboard
   check as inconclusive. Do not change system settings.
3. Record the timer window after reopening the running test app in Finder
   separately. A working Finder timer or a panel opened by keyboard does
   not prove the menu bar icon was visible.

## 2. Finder and the file shelf

1. Use two disposable files with identical names, for example `One/Note.txt`
   and `Two/Note.txt`, and one empty folder. Give the files different synthetic
   contents. Open **File Shelf**; on macOS 15 and later, open its separate window
   before switching to Finder. Without the menu bar icon, reopen the same
   running test app in Finder while none of its windows are visible. In
   **Notch-Pilot Timer**, click **File Shelf** and check that a separate shelf
   window opens. For the separate `--file-shelf` launch check, quit only the
   test instance and launch the test build with
   `open -a "/path/to/Notch-Pilot.app" --args --file-shelf`. On macOS 15
   or later, the shelf window should open directly. Without the argument,
   the app should still start in the menu bar only. If another instance is
   running, leave it open and skip this launch check.
2. Drag the two files from Finder. Both references should appear, with different
   folder hints. Add one file again: no duplicate reference should appear. Try
   the empty folder: no reference should be added. Use the file chooser as a
   separate check; a successful chooser does not pass the drag test.
3. Open an empty destination folder in Finder on the same volume as the
   source files. In the shelf, drag **the filename** into that Finder window
   without modifier keys. Exactly one copy should appear with the correct
   synthetic contents. Both originals and both shelf entries should remain.
   If helpful, compare the source and copy using SHA-256. Cancel a second
   drag with Escape: there should be no new copy or lost shelf entry. If
   Finder refuses the drop, record **drag-out** as a separate failure. The
   hosted AppKit payload test does not replace this check.
4. Use **Show in Finder** on each row. The matching original should be selected
   without opening it. Remove one reference and confirm the remaining row no
   longer needs a hint. Clear the shelf and check that both original files
   are still in place with their original contents.

Optionally generate disposable files for steps 1–4. Their names include
an umlaut, spaces, a hash, and a percent sign. The script starts neither
the app nor Finder:

```bash
fixture="$(python3 scripts/finder-shelf-fixture.py create)"
printf '%s\n' "$fixture"
python3 scripts/finder-shelf-fixture.py verify "$fixture" --expect none
```

Drag in the files from `one` and `two`, and also try `empty-folder`. Then
drag the entry from `one` to `destination`. Run the same script with
`verify "$fixture" --expect one` after the copy, the canceled drag, and
clearing the shelf. It checks filenames, contents and counts, not gestures
or UI. At the end, remove only the newly created fixture folder.

## 3. Live players and Shortcuts

Run only where the matching desktop player is already installed and permission
to use it is available. Don't change privacy settings just to pass a test.

- **Apple Music / Spotify:** test each player separately with an already
  approved, non-personal test queue. Do not change an existing personal queue.
  1. **Resume:** with the player open and the test track paused, press the
     middle control once. Verify in the player that the same track audibly
     resumes from its paused position. Press again to verify pause, then
     test previous and next.
  2. **Cold start:** only if you may quit the player and it retains the test
     track: quit it, press the middle control once, and check that the player
     opens and audibly plays the test track. Record app launch, command reply
     and actual sound separately. If no test track was retained, record this
     playback check as **Not run**, not passed. Notch-Pilot must not choose
     unrelated music.
  3. **Unclear feedback:** “Command sent. Playback status not confirmed.”
     does not mean playback has been confirmed. If you see that message or
     a timeout, check the player before pressing the control again.

  Automation consent belongs to the Notch-Pilot app bundle under test, not
  a separate test program. If new consent is needed, stop before sending a
  playback command, change nothing and record playback as **Not run**. For
  the optional volume test, record initial values, change only the selected
  control at a low level, and restore the original values.
- **Shortcuts / Siri:** Search the Shortcuts action library for **Notch-Pilot**.
  Do not look for built-in App Shortcuts:
  [macOS does not support them](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts).
  If the app action is missing, search for the built-in **Text** action in
  the same action library. If **Text** appears, record “search works;
  Notch-Pilot action not visible.” If **Text** is also missing, the search
  itself has not passed the positive control. In either case, don't repeat
  the voice command or change Siri settings.
  1. **Idle:** With permission, make a custom shortcut called **Pilot Remaining
     Time** using **Check Notch-Pilot time remaining**. Run it manually to verify it reports
     idle. Only then speak the shortcut name to Siri, if already set up. Use a
     general Siri question as a control.
  2. **Timer:** Use custom test shortcuts to start a two-minute timer, pause,
     resume and cancel. Check the isolated test app counts down, holds steady,
     resumes and returns to idle. Cancel only the test timer.
  3. **Stopwatch:** Use custom test shortcuts to start, record one lap and stop.
     Exactly one test lap should appear and the elapsed timer should stop.

  Record action discovery, manual execution and spoken invocation separately.
  Type to Siri does not pass the voice test. Test Focus separately in section 5.


## 4. Focus timer

1. Open **Timer** with the custom-duration editor closed. Choose **Start Focus
   25/5**. Check the focus label, the initial **25:00** countdown and block 1
   of 4. Close and reopen the menu; the countdown should keep running.
2. Pause, wait a few seconds, and verify the remaining time stays unchanged.
   Resume and then cancel. Starting another session should return to block 1.
3. If time permits, run a fresh full session. After 25 minutes, check the
   five-minute break, then the start of the second focus block. After block 4,
   check that focus ends without another break. Record transitions you did
   not observe as **Not run**.

## 5. Focus from Shortcuts and Siri

1. Create a custom **Pilot Focus** test shortcut with the Notch-Pilot
   **Start Focus 25/5** action. Run it with the menu closed, then reopen the menu and check
   that block 1 is running.
2. Run the shortcut again with focus running, and once more with it paused.
   Both attempts should decline to start. The running countdown must not
   restart, and the paused time must not change. Then cancel the session.
3. Test spoken Siri separately only if Siri is already set up. Say “Pilot
   Focus”. Record discovery, launch from Shortcuts, and
   spoken Siri separately. Then cancel only the test timer.

## 6. Compact notch preview

Use a local build that contains the menu command; the published alpha may
predate it. No screen recording or Accessibility permission is needed, and
display settings do not need to change.

1. Open Notch-Pilot on a Mac with a notch on the primary display. No preview should appear at launch.
2. Select **Settings → Show notch preview**. It should be centered just below the camera housing without covering it or the menu bar.
3. While the preview is up, click inside an empty test window beneath it. The test window should receive the click; the preview must not take focus.
4. The preview should disappear about six seconds after opening. If a second Space already exists, reopen the preview and switch before it expires. When you switch back, the old preview should not reappear.
5. If a primary display without a notch is already available, try the same command there. Expect an inline message and no window on another display. Do not change display settings just for this check.

Placement and timed dismissal can be tested separately. The gear-menu route
is verified only once step 2 passes in the complete app.

### Check the live countdown separately

1. Start a short test timer and select **Show timer at the notch** in the
   Finder timer window or the dashboard settings menu. The display should
   appear below the notch and show the actual time remaining.
2. Close only the timer window and observe for at least ten seconds: the
   display should stay visible and continue counting down.
3. Reopen the same app in Finder while only the display is visible. Check
   pause and resume, including the displayed state.
4. Choose **Hide notch display** and confirm it disappears. Show it again,
   then cancel the timer; it should disappear again. Separately check the
   expiry of a short timer. If another Space or primary display is already
   available, check that change separately without changing system settings.

A visible live countdown does not verify the native menu bar item. Record
individual visual and interaction checks separately.

On macOS 15 or later, you can also start the same dashboard in a regular
window with `open -a "/path/to/Notch-Pilot.app" --args --dashboard`. First quit
only a running test instance. If another instance is running, skip this launch
check. This tests the settings menu without clicking the menu bar icon.
A regular launch does not open the dashboard window.

On macOS 15 or later, the menu bar panel also offers **Settings → Open
dashboard in a window**. Choose it twice: it should bring the existing
dashboard to the front, without creating a duplicate window or timer.

## 7. Battery status on the device

1. Open the menu on a MacBook. Compare the percentage and state with the
   macOS battery indicator. A rounded 100% reading alone does not establish
   that the battery is full.
2. With the menu open, connect and disconnect the existing charger. The
   display should update without reopening it. Check only states you
   actually observe: **Charging**, **Plugged in · not charging**, **Fully
   charged · plugged in**, and battery power. If the battery was already
   full, it should still show as full after unplugging, but not as plugged in.
3. Record unseen states as **Not run**. Don't drain the battery for the test
   or change charging settings. A Mac without an internal battery should
   not display an external device's battery level.

## 8. Clipboard: pause, restart and export

Use an existing, separate macOS test environment and synthetic text only,
never someone's work history. The clipboard is system-wide. Don't grant a
new macOS permission or copy, read, or export private content. If macOS asks
for permission, record this part as **Not run**.

1. With recording off, copy `Sample before recording`. Then choose
   **Enable** in Notch-Pilot. The sample copied earlier should not appear.
2. Copy `Sample A` and wait for it to appear. Copy `Sample B`, wait for it
   to appear, then pause recording. Copy `Sample while paused`: it must not
   appear, even after enabling recording again. Pause before quitting.
3. Quit and reopen the test app. A and B should still be there. Recording
   should remain off, and the sample copied while paused must not appear.
4. Select only A and use **Save…** to export it to a local test folder. The
   file should contain only A. Cancel a second export and check that no new
   file was created. Delete only A from history and verify B remains.
   Remove only the disposable test files you created.

Restarting tests actual restoration. Automated tests cover expired
selections separately without changing the system clock or retention period.

### Denied access (macOS 15.4 or later)

Use the current test build and the isolated environment described
above. If clipboard access is already denied for the test app, choose
**Enable**. Recording must remain off and show “macOS has denied
Notch-Pilot access to the clipboard.”

Test the transition while recording only if the isolated setup already
provides a controlled switch from allowed to denied. Leave recording on
after **Sample A**. Do not copy anything new after the switch. The button
should change from **Pause** to **Enable** and the denial message should
appear. **Sample A** must remain in history. Record starting with access
denied separately from the transition during recording. If either state
is unavailable, mark it **Not run**. Do not change personal permissions.

## 9. Calendar: changes made in Apple Calendar

Use the current app build in an existing macOS test account containing only
synthetic data, with Calendar access already granted. Use a local test
calendar. Do not change permissions, add accounts, or set up syncing.

1. In Apple Calendar, create several sample events for later today or
   tomorrow. In Notch-Pilot, open **Settings → Calendar** and confirm they
   appear. Scroll to one of them and note its position.
2. Leave the view open and change only that sample event's title in Apple
   Calendar. If switching apps dismisses the menu, on macOS 15 or later
   use **Open dashboard in a window** and repeat with a different sample
   title. The new title should appear without reopening the view. The list should not be
   replaced by a loading indicator or jump to the top. If the view still
   closes when switching apps, record this check as **Not run**.
3. Close the calendar view, change the sample title again, and reopen it.
   Expect the newest title, not the one shown before closing. Record this
   result separately from updating while the view stays open.
4. Remove only the events created for this test. Do not include private
   calendar entries, screenshots of them, or permission data in the report.

Synthetic notification tests do not establish that the open view receives
changes from Apple Calendar.

## 10. On-device Quick Translation

Use the current test build and, on macOS 15 or later, a test account with
German and English already available for translation. Type only sample
text. If macOS prompts to download language files, cancel the prompt and
record that language direction as **Not run**. Don't change system settings
or use personal content.

1. Open **Settings → Quick Translation**. With the field empty, choose
   **Translate**: expect a message, not a result. Choose German → English,
   type `Der Zug fährt um neun Uhr ab.`, and translate. Check that the
   English result conveys the train and departure time.
2. Choose **Swap languages**. The selection should switch to English →
   German and the old result should disappear. Replace the input with
   `The train leaves at nine o'clock.` and translate again.
3. If **Cancel** is reachable during a request, choose it and wait briefly.
   The canceled result must not appear later; a new request must still be
   possible. If translation finishes too quickly, record cancellation as
   **Not run**.
4. Close the window while the sample and result are visible, then reopen
   it. The language selection remains; the input and result are empty.
5. Only with an isolated clipboard: enable history as in section 8,
   translate the sample and choose **Copy translation**. Paste into an empty
   test document to verify that the result was copied but does not appear
   in history. Pause recording afterward. Without an isolated clipboard,
   record this step as **Not run**.

If macOS 14 is already available, check it separately: the menu shows
**Quick Translation requires macOS 15**, without opening a translation
window. Successful input validation is not a real translation test.

## 11. Switching phases in HIIT and Tabata

Use a test build that includes **Previous phase** and **Next phase**.
Leave the existing training presets as they are. Start a test session
only when no personal timer or training session is active.

1. Open **HIIT** and choose **Start training**. In the first phase,
   **Previous phase** should be disabled. If you miss the first phase,
   record this check as **Not run**.
2. While **Next phase** is available, pause and choose it. The phase name,
   round, and next phase should match the plan. The countdown should show
   the new phase's full duration and stay there. Wait two seconds: it
   should not count down. Choose **Previous phase** and repeat these checks.
3. Choose **Resume** and check that the countdown starts decreasing.
   If you reach the final phase, **Next phase** should be disabled.
   Choose **Cancel** to end only the test session.
4. Repeat in **Tabata**. Record HIIT, Tabata, and boundaries you did not
   reach separately. Automated tests cover the clock logic, not clicking
   the controls in the menu.
