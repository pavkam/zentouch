<!--
SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
SPDX-License-Identifier: MIT
-->

# Developing ZenTouch

This guide covers building ZenTouch, adding hardware support and diagnosing input. For setup and gestures, start with the [README](../README.md). The [model list](supported-models.md) separates tested hardware from monitors still needing compatibility work.

The implemented controller profile is **eGalaxTouch EXC3200-2505**, USB **0eef:c000**, tested in the ASUS ZenScreen Touch MB16AMTR. ZenTouch checks its exact HID descriptor before changing the controller or translating contacts.

## Build from source

Install [Apple Command Line Tools](https://developer.apple.com/xcode/resources/) or Xcode, with Swift 6 or newer. You'll also need a code-signing identity. Full Xcode isn't required.

If you don't have an identity, open **Keychain Access → Certificate Assistant → Create a Certificate**. Create a self-signed **Code Signing** certificate and configure its Code Signing trust for local use. List available identities with `security find-identity -v -p codesigning`.

```sh
git clone https://github.com/pavkam/zentouch.git
cd zentouch
make check
make install
open ~/Applications/ZenTouch.app
```

If several identities are available, choose one on the first build:

```sh
ZENTOUCH_SIGNING_IDENTITY="Your signing identity" make install
```

The installer verifies the bundle, checks that an existing app has the same signing requirement, requests a clean quit, and stages the replacement before installing it at **~/Applications/ZenTouch.app**. It registers that path with LaunchServices.

The build pins the signing certificate's public fingerprint in ignored **.zentouch-signing-identity**. Later builds reuse the key and fail if it is unavailable. There is no ad-hoc fallback.

Follow [First run](../README.md#first-run) to grant permissions and start input. Developers can launch with **--test-touch** for contact-only capture without posting input; that option isn't in the normal UI.

Normal Stop/Quit releases active gestures, cancels pending recovery and requests the controller's previous mode. An abrupt kill cannot run cleanup; reconnect the USB cable if the controller needs resetting.

## Packaging

```sh
make package
```

This runs the checks and produces **dist/ZenTouch.app**, a compressed DMG with an Applications shortcut, a ZIP, and SHA-256 checksums. The artifact name includes the version and build architecture. This Mac builds **arm64**.

The package check extracts the ZIP and mounts the DMG read-only, verifies both relocated apps, checks signatures and checksums, and tests clean failure when the helper's controller profile or model catalog is missing.

The release also includes a SHA-256 manifest. Download both archives and that manifest into the same folder, then run `shasum -a 256 -c ZenTouch-*.sha256` from that folder.

The bundle includes explicit ZenTouch names, version/build metadata, custom app and menu bar artwork, menu bar activation settings, bundled help, third-party notices, the hardware profile, and a separately signed **zentouch-cli** helper. The helper has a distinct filename because macOS filesystems commonly treat case-only names as the same file.

Local and automated release builds use the same stable maintainer certificate. They are not notarized Developer ID builds; macOS may require **Privacy & Security → Open Anyway**. Developer ID signing and notarization remain separate work.

### Automated releases

CI checks macOS 15 and 26, then builds and verifies the Apple silicon package. Pull requests use a disposable signing certificate; their artifacts are labelled **do-not-install**. Only runs on **main** import the stable certificate, and only the final publishing job has `contents: write`.

`set-ci-version.py` keeps the source version's major/minor and adds the CI run number to its patch component (for example, source `0.4.0` + run `42` produces `0.4.42`, build `42`). The generated bundle and shared GUI/CLI version agree. No version commit is pushed. Numbers can have gaps because PR runs use the same counter; re-running a run retains its version. Increase the source major/minor together in **Info.plist** and **AppVersion.swift** for a new series.

Each successful main run publishes a release for that exact commit, with generated notes, DMG, ZIP and SHA-256 manifest. Manual CI runs on main also release. Failed or cancelled runs do not publish. The publisher checks archive hashes, uploads into a draft, then publishes. A re-run resumes the draft or verifies an already published release; a mismatched tag or published asset fails without overwriting it. Release tags remain protected against updates and deletion.

Configure these encrypted repository secrets for stable signing:

- **ZENTOUCH_CERTIFICATE_P12**: base64-encoded PKCS#12 containing only the maintainer signing identity.
- **ZENTOUCH_CERTIFICATE_PASSWORD**: that export's password.
- **ZENTOUCH_CERTIFICATE_SHA1**: the certificate's public SHA-1 fingerprint, matching the local pinned identity.

The main runner imports the identity into a temporary keychain and verifies the expected fingerprint. Missing secrets or a mismatched certificate stop packaging; release signing never falls back to the disposable PR key. Secrets are not available to pull request packaging. The runner is discarded after the job.

### Launch at login

The Settings checkbox uses Apple's `SMAppService.mainApp`, available on all supported macOS versions. macOS owns its state; no UserDefaults copy or custom LaunchAgent is installed. Enabled, disabled, pending approval and unavailable states are distinct. Pending approval offers **Open Login Items**; errors remain visible without claiming success. The one-second UI refresh and app activation read back external changes. Login registration is independent of monitor availability and touch input. A login launch uses the existing saved input/reconnect flow and starts in the menu bar.

Injected checks cover approval, external changes, duplicate requests, failures and unavailable services without modifying the runner's Login Items. The signed Settings smoke check exercises each presentation state and the approval row at minimum, default and large sizes.

## Logs

Logs live at **~/Library/Logs/ZenTouch/events.jsonl**. The current file and two archives are each limited to **8 MiB**, for **24 MiB** of retained event data. Oversized records become a bounded diagnostic entry. Files use mode **0600**, and the directory uses **0700**.

The log records permission changes, controller enumeration/open/mode operations, every received controller report, decoded contacts, translated actions, posting attempts, heartbeat totals and cleanup. Each entry identifies its process and session. It does not monitor other input devices.

A file lock coordinates GUI/CLI writers during rotation, while a thread lock protects each logger. Normal quit flushes writes. **Open Logs Folder** is in Settings → App and behind Option in the menu.

## Source layout and verification

| Target | Responsibility |
| --- | --- |
| **ZenTouchCore** | Touch models, exact HID decoder, gesture state machine, bounded JSON logger, suspension reasons |
| **ZenTouchMac** | HID access, permissions, display geometry, event posting, injectable session lifecycle |
| **ZenTouchApp** | Menu bar, Settings, preferences, sleep/lock handling, app entry point |
| **ZenTouchCLI** | Explicit diagnostic commands; shipped as zentouch-cli |
| **ZenTouchChecks** | Protocol, gesture, logging and mocked session checks, plus real packet fixtures |

```sh
make check       # Formatting, warnings-as-errors builds, checks and CLI behavior
make format      # Apply the repository's Swift format
make build       # Signed app and nested CLI; validate metadata/resources/signatures
```

Command Line Tools does not provide XCTest/Swift Testing in this environment, so checks use a standalone Swift executable with a nonzero failure status. No external dependencies are required. The native SwiftPM backend is selected explicitly for this Command Line Tools setup; Swift currently warns that this backend is deprecated.

The tests cover real one-, two-, three-contact and lift packets; synthetic ten-contact hybrid frames; invalid reports; gesture phases and cancellation; residual-finger suppression; concurrent and multi-process log rotation; oversized/invalid log records; session permission gates; failed and duplicate startup; idempotent cleanup; permission revocation; display changes; timeouts; disconnect errors; and independent sleep/lock reasons.

The packaged GUI also has a smoke check for its own menu bar state, permissions, icons, Settings layout and close-window behavior:

```sh
open ~/Applications/ZenTouch.app --args --smoke-test /tmp/zentouch-smoke.json
```

Run this with ZenTouch stopped. It opens Settings, writes a report and quits without starting a touch session.

## Diagnostic commands

```sh
~/Applications/ZenTouch.app/Contents/Helpers/zentouch-cli --help
~/Applications/ZenTouch.app/Contents/Helpers/zentouch-cli models
~/Applications/ZenTouch.app/Contents/Helpers/zentouch-cli inspect
~/Applications/ZenTouch.app/Contents/Helpers/zentouch-cli capture --multitouch --seconds 30
~/Applications/ZenTouch.app/Contents/Helpers/zentouch-cli bridge --seconds 30
```

Plain capture leaves the mode unchanged. Multi-touch capture writes feature report 5 and restores the read mode on stop. This controller returns mode 0 even while reporting multiple contacts, so actual input packets confirm multi-touch. When launched from a terminal, macOS can attribute grants to the terminal; use the signed GUI for normal operation.

## Adding a monitor model

Model names, exact display aliases, ASUS source URLs, advertised contact counts and test status belong in [supported-models.json](../Sources/ZenTouchCore/Resources/supported-models.json). The app and diagnostic helper load the same packaged file. Don't hardcode marketing model names in display detection or UI code.

1. Add the model with an official ASUS source and `unverified` status.
2. Capture its USB identity, HID descriptor and representative touch reports. Confirm whether it uses an existing controller profile; otherwise implement a profile and decoder with report fixtures.
3. Test contact decoding, clicks, scrolling, disconnect and reconnect on the actual monitor. Record the hardware, OS and gestures tested in the quality notes.
4. Link the confirmed profile and mark the entry `verified`. Update the [model list](supported-models.md) and README support table to match.

Adding a catalog row doesn't implement hardware support. Capture still requires the controller's product identity and HID descriptor to match exactly. The loader rejects duplicate model names/aliases, invalid contact counts, unsupported schema versions, unofficial source URLs and invalid profile associations.

Display matching uses complete model tokens, ignoring case and punctuation. A shorter name cannot match a longer model sharing its prefix. Automatic selection only uses verified entries with an implemented profile. A saved display UUID wins across reconnects; losing that display must never redirect input to another screen.

## Three-finger swipes

`ThreeFingerSwipe` recognizes three contacts moving together, locks the dominant axis after 24 pixels, and maps 240 pixels to one unit of cumulative swipe progress. Right/down are positive in the recognizer; the Dock adapter negates both axes. A first lift finishes the gesture. A fourth finger, contact replacement, lost report, Stop, timeout or environment failure cancels it and suppresses residual contacts until all fingers lift. Three-finger taps have no action. Staged placement promotes an uncommitted one/two-finger tap within 250 ms; an active drag, scroll or pinch never becomes navigation.

`DockSwipeEvents` isolates the private horizontal Dock event ABI. It posts paired DockControl/Gesture events to the session tap, with began/changed/ended/cancelled phases, cumulative progress and bounded lift velocity. macOS 27 additionally requires the packed IOHID fluid-gesture payload in serialized field 4205. Explicit little-endian records avoid Swift struct padding; the outer field header is big-endian. Unknown CGEvent serialization versions fail closed and log `input.swipe.error`.

`VerticalSwipeCommit` commits Mission Control (up) or App Exposé (down) once on lift after at least 0.2 progress, provided the final movement is away from the origin. Reversal, cancellation, invalid input or short travel discards the command. `DockActions` resolves `CoreDockSendNotification` in HIServices at runtime; this native Dock command opens the same system view but is discrete rather than a finger-tracked animation. The vertical serialized event path did not respond in live testing on this Mac, so it is not posted alongside the command.

Each three-finger direction has an independent switch in Settings → Gestures. Changes are saved separately from macOS trackpad preferences and can be applied while input runs. Automated checks use injected posters and never trigger Mission Control or switch desktops. The normal app logs horizontal `input.swipe.post`, vertical `input.systemGesture.post` and `app.activeSpace.changed`; the latter can corroborate a horizontal desktop transition but does not identify which input device caused it. A three-finger upward swipe opening Mission Control is confirmed on the attached MB16AMTR; desktop switching and App Exposé still need live confirmation.

## Monitor sleep and reconnect recovery

The HID manager uses `IOHIDManagerOptions.independentDevices` and stays open and scheduled in the main run loop’s common modes for its entire lifetime, including while waiting or stopped. Each capture session opens, schedules, unschedules and closes its device directly. Manager operations therefore cannot close or schedule a capture connection, and stopping capture cannot stop discovery. `hid.discovery.open` records the watcher’s result independently of `hid.open`/`hid.close` for capture. The session polls connectivity as a backup when a removal callback is delayed. Merely leaving a closed manager scheduled did not detect the controller’s return in live testing. The independent discovery path is physically confirmed: removal, re-add, reopen and fresh touch reports occur in the same app process after turning the monitor off and on.

`SessionRecovery` keeps the user’s Active intent across monitor power saving, USB/display loss and permission changes. It revalidates resources before reopening; failures back off from one to fifteen seconds without repeatedly opening Settings. Explicit Stop and contact testing clear the intent, and separate Mac sleep, screen sleep and session-lock suspension reasons prevent resuming early. Screen wake reapplies multi-touch mode even if USB remained connected. The selected display is saved by UUID because its numeric ID may change on wake; a reused ID never overrides a saved UUID.

`--trace-dock-swipes` enables a developer-only, two-minute event trace for comparing real trackpad Dock swipes with translated swipes. It listens only to event type 30 and records gesture metadata/serialized envelopes, never keyboard, mouse or ordinary scrolling. It stops automatically or on quit and is disabled by default.

`--probe-system-gesture up` or `down` runs one real Dock command under the signed GUI’s existing grants, then exits. Unlike the no-input smoke check, this changes Mission Control/App Exposé and is an explicit developer test.

Developer launch options **--enable-input**, **--test-touch** and **--show-settings** start input, show a contact test, or open Settings explicitly.

Display configuration notifications and HID discovery callbacks queue a coalesced main-thread refresh after their snapshots update. Discovery callbacks remain installed while capture is stopped. The one-second refresh remains a fallback. Losing availability stops input even if the session's own geometry/USB snapshot has not caught up. The UI uses the same availability checks for the slashed menu bar icon and Start/gesture/indicator controls. Stop can cancel pending recovery; the display chooser remains usable when a connected controller and a catalog-supported display need selection. Availability transitions and refresh reasons are logged as `app.hardware.changed` and `app.environment.changed`.

Model strings and ASUS product sources live in [the model catalog](supported-models.md). `ModelCatalog` validates its schema and matches complete display-name tokens. Automatic target selection considers verified entries with an implemented profile; saved UUID selection still wins. Both packaged executables load the same JSON, and packaged resource loading never falls back to SwiftPM development files. The CLI's `models` command prints the catalog with verification status. USB availability requires one controller with the implemented product identity and exact captured descriptor.

The GUI smoke check exercises display-only, USB-only, fully detached, attached, running, permission-denied and suspended states, plus detach with retained Active intent. It invokes the screen notification and controller-change handler without touching physical hardware or posting input. Synthetic overlay checks use the selected awake screen or another awake display when the ZenScreen is absent.

## Touch indicators

`TouchIndicatorOverlay` renders keyed Core Animation layers in one transparent, nonactivating panel on the selected display. Normalized top-left controller coordinates map to AppKit's bottom-left display coordinates with the bridge's edge clamping. Existing layers move without implicit position animation; each finger has a steady center and an expanding, fading outer ring. Reduce Motion disables the pulse. Idle/lift removes all animated layers and hides the panel; Stop, display loss or disabling the option closes it. A two-second contact timeout also clears stalled reports.

The **Show touch indicators** checkbox can change while input runs, persists independently and defaults off. **--show-touch-indicators** enables it explicitly for a developer launch. The signed GUI smoke check exercises synthetic contacts, focus preservation, pulse configuration, lift, opt-out, stopped state, invalid coordinates and stale-contact cleanup without capturing touch reports or posting input. It also renders only the overlay's own layer into a sibling PNG for visual inspection.

See [the platform investigation](feasibility.md) and [the quality pass](quality-pass.md) for verified behavior and remaining limits.

## Stationary-pointer routing

The GUI's saved **Keep pointer stationary (experimental)** checkbox selects `WindowEventRouter` when a session starts; normal input and the CLI bridge keep the HID-tap poster. Turn off touch input before changing the option. The same factory is used by automatic reconnects.

The router reads WindowServer IDs, owner PIDs and bounds in front-to-back order, without taking screenshots or reading window titles. It excludes ZenTouch's mouse-transparent overlay windows. Accessibility hit testing resolves interactive windows beneath utility overlays that WindowServer still reports; regular-app windows provide a fallback when no AX hit is available. A button press activates the touched application and raises a matching window through Accessibility; queued events wait briefly for activation and revalidate the owner before delivery. Drags and phased scrolling stay attached to their original window. Window disappearance and ID reuse discard events. Presses that hit no window, or a window at or above the Dock's level (menu bar, menus, Dock, status items), go to the HID tap as a whole press: the saved pointer location is restored 50 ms after the release unless another such press has started. Scroll and pinch over system UI are still dropped.

`WindowEventFactory` uses a hidden borderless AppKit window with the target's current geometry to construct window-local event coordinates. Setting only `CGEvent.location` gave incorrect receiver coordinates in the foreign-process experiment. The factory changes the destination PID and window metadata, preserves click counts, modifiers and fractional scroll fields, then posts with `CGEvent.postToPid`. Window identity uses undocumented field 51. This is an experimental OS adapter, separate from the ordinary public mouse/scroll path.

Logs add `app.pointerMode.changed`, `input.window.post` and transition-limited `input.window.drop` records. Automated routing checks inject window lists, activation scheduling and event delivery, so they never click other apps. The separate native-control diagnostic is restricted to an owned receiver process. AppKit controls establish a useful baseline; desktop/menu bar behavior, menu tracking, cross-application drop operations and other app frameworks require live compatibility testing.

## Gesture settings and pinch zoom

`GestureOptions` in ZenTouchCore holds independent click, scroll, pinch, desktop, Mission Control and App Exposé switches. GUI preferences use `gesture.<feature>` keys and fall back to explicit legacy pinch/three-finger values. New installations enable all features. `TouchSession.updateGestureOptions` emits cancellation with the old sink settings before updating the sink, then waits for complete lift. Recovery receives the full stored options on every reopen; no HID reopen is needed for a live switch change.

`MagnificationEvents` isolates the undocumented CG-to-AppKit magnify fields. Only changed phases carry finite, bounded deltas; begin/end/cancel carry zero. The engine uses finger distance ratios and includes threshold travel in the first delta. Scroll and pinch lock once recognized, and remaining contacts cannot turn into clicks. The stationary router captures the original pinch window, maintains its local coordinates and refuses closed or reused targets.

Settings is a toolbar-style preferences window with Touch, Gestures and App panes. Each pane uses grouped rows from `SettingsComponents.swift`, and the window fits the visible pane's height (animated unless Reduce Motion is on) while keeping a fixed width. Hidden panes carry no bottom constraint, so they can't stretch the window. A status header with the **Touch input** switch sits above every pane. Because the app has no main menu, the window handles ⌘W, ⌘M, ⌘Q and ⌘1–⌘3 itself. Gesture cards toggle only on a press that starts and ends on the card. All six cards fit without a scroll view. Gesture cards draw local demonstrations only; their timer runs while the Gestures section is visible and unoccluded, stops on close, and respects Reduce Motion. The signed smoke check verifies every pane for ambiguous or clipped layout, a non-resizable window, independent switch states, animation lifecycle, preference migration, permission states and disconnected controls. Its PNGs render only ZenTouch's own view hierarchy.

A local separate-process diagnostic passed production engine → EventSink → WindowEventRouter delivery into native `NSScrollView` magnification, `NSMagnificationGestureRecognizer` and responder handlers with no pointer movement. This verifies event delivery on the tested OS, not every application's pinch support or physical controller use.

For events directed at ZenTouch's own process, `WindowEventFactory` seeds the real destination `NSWindow` rather than its hidden foreign-window template. AppKit resolves a known seed window before retargeted CG metadata; using the template caused clicks to land in a hidden window even though hit testing and CG field 51 identified Settings correctly. Native controls and keyboard/accessibility navigation remain standard AppKit behavior.

## Screenshots for documentation

`--capture-media <directory>` exports the three real Settings tabs and the menu on macOS 14.4+. It uses `SCShareableContent.currentProcess` and verifies the owner PID before capturing a window. Capture never falls back to desktop or foreign-window enumeration and does not request Screen Recording access. Menu screenshots use background callbacks while AppKit runs its nested tracking loop, then close the menu on the main run loop. Normal launches never capture media.

See [the media gallery](media/README.md) for refresh instructions. The PNGs ship with local Help, and bundle verification requires all four images. The README uses the same captures.
