<!--
SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
SPDX-License-Identifier: MIT
-->

# Changelog

## Unreleased — Settings and menu polish

- Rebuild Settings as a toolbar preferences window that fits each pane, with grouped rows, SF Symbol permission states and a status header holding the **Touch input** switch. Pane switches animate unless Reduce Motion is on; ⌘1–⌘3, ⌘W, ⌘M and ⌘Q work without a main menu.
- Draw the live touch preview at the display's aspect ratio, with teal contacts matching the on-screen indicators, a finger count and an empty state that says what to do next.
- Make whole gesture cards clickable, with hover and pressed states. A stray mouse-up no longer flips a card.
- Explain why options are locked while input runs, flag **Keep pointer stationary** as experimental, add an **Allow Access…** shortcut while permissions are missing and move logs and Help into a Troubleshooting group.
- Wait briefly for more fingers before a moving single finger commits to a drag, so a second finger landing a few milliseconds late still scrolls or pinches. **Settings → Touch → Wait for more fingers** sets the window (default 50 ms, or off); a quick flick inside it still drags from where the finger landed. Inside the window, moving 3 pt already counts as a drag; after it, taps keep the usual 8 pt allowance for wobble.
- In **Keep pointer stationary**, make taps work on the menu bar, open menus, the Dock, status items and the desktop. Those presses use a real click and put the pointer back afterwards, instead of being dropped.
- Start the menu with a status light and reason, rename **Active** to **Touch Input**, show permission items only while needed, dim the menu bar icon while input is off and put **Open Logs Folder** behind Option.

## 0.5.0 — gesture controls and pinch zoom

- Enable native two-finger pinch zoom, with phased magnification and safe cancellation in both pointer modes.
- Add independent saved switches for click/drag/right-click, scrolling, pinch, desktop switching, Mission Control and App Exposé. Change them live without reopening the controller; unfinished contacts are suppressed until lift.
- Redesign Settings into Touch, Gestures and App sections, with animated gesture cards, an Active checkbox and a compact status footer. Use a fixed, taller window that shows every gesture without scrolling, and enlarge both menu bar icons by 50%. Pause previews when hidden and respect Reduce Motion.
- Preserve earlier pinch and three-finger opt-outs. Enable every gesture on fresh installs and restore individual choices after reconnects.
- Fix stationary touch in ZenTouch’s own Settings by keeping its real AppKit window identity when routing events. Add native magnification, independent feature, live-change cancellation, reconnect, migration and own-window regression checks.

## 0.4.x — automatic main releases

- Added **Launch at login** in Settings, backed by macOS Login Items. Shows pending approval, reflects changes in System Settings and works without a connected monitor.
- Successful main CI runs publish versioned, consistently signed Apple silicon DMG/ZIP releases with SHA-256 checksums and generated notes. Re-runs resume interrupted drafts without changing published assets.

- Add a saved, opt-in **Keep pointer stationary (experimental)** mode. Route touch events to the window under the finger, lock drag and scroll sequences to their original window, refresh coordinates after window movement and reject closed/reused targets. Activate touched apps without warping the mouse; tapping and scrolling with the pointer stationary are confirmed in live use on macOS 27; wider app compatibility remains under test.

- Move display model matching into a packaged catalog with ASUS sources, exact model aliases and verified/unverified status. Include researched ASUS touch models without claiming untested controller support; expose the catalog through `zentouch-cli models` and reject missing or invalid packaged data.
- Show a slashed menu bar icon when the display or USB touch controller is unavailable, disable hardware-dependent controls and restore them on reconnect. Refresh directly on display and USB attach/detach notifications, retain polling as a fallback and log availability transitions. Keep Stop available while waiting to resume.
- Add optional pulsating touch indicators on the selected ZenScreen. The overlay follows each finger, lets clicks pass through, stays visible with Settings closed and clears on lift, Stop, disconnect or stalled input. Respect Reduce Motion and save the setting.
- Simplify Settings to one Start/Stop button and a live touch preview. Remove contact-test controls and report/frame counters from the UI, fit the window to its contents and use the preview to fill extra height when resized.
- Add three-finger desktop, Mission Control and App Exposé swipes using native Dock gestures and commands.
- Include the raw IOHID payload required by macOS 27, isolated from public mouse/scroll posting.
- Recognize sequential finger placement and suppress residual contacts after lift or cancellation.
- Add a saved Settings toggle, per-phase swipe logs and active Space change diagnostics.
- Restore input after monitor power saving or USB/display loss without restarting the app. Keep independent HID discovery open while capture stops, preserve Active intent, back off reopen failures and match the selected screen by stable UUID.
- Add recognition, cancellation, event encoding, session failure and wake/reconnect tests.
- Use the Dock’s native commands for vertical swipes on lift; avoid the unresponsive animated vertical event path. Short, reversed or cancelled swipes do not toggle Mission Control.
- Three-finger swipe up opening Mission Control and touch recovery after a monitor power cycle are confirmed on the attached MB16AMTR. Desktop switching and App Exposé still need live confirmation.

## 0.3.0 — 2026-10-05

- Replace separate menu status and stop/enable entries with one checked **Active** toggle.
- Make contact testing a separate checked toggle that can also stop a test.
- Add matching app icon, README banner and gesture illustrations from editable artwork.
- Publish the project under MIT with file headers, build instructions and contributor docs.
- Add macOS CI, archive checks, dependency updates and repository protection.

## 0.2.0 — 2026-10-05

- Move the working bridge into a persistent menu bar app with Settings.
- Split protocol, macOS, GUI and CLI sources; add 33 checks and real report fixtures.
- Add bounded, thread/process-safe JSON logging and lifecycle recovery.
- Package the app, helper, help and notices as signed app, DMG and ZIP.
- Preserve Input Monitoring and Accessibility grants across stable-key updates.

Clicks, scrolling and operation with Settings closed are confirmed on the attached MB16AMTR. Native trackpad parity and experimental pinch remain unverified.
