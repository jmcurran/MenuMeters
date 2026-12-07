# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

MenuMeters is a macOS menu bar system monitor (CPU, disk, memory, network), written in Objective-C. This repository (jmcurran/MenuMeters, version 3) is a standalone fork of yujitach's fork of the original Raging Menace project; it is never merged back upstream. The original was a System Preferences pane that loaded `NSMenuExtra` bundles into SystemUIServer. Apple stopped allowing that, so the fork runs as a faceless standalone app that uses `NSStatusItem`s. Much of the code still carries the names and structure of that old design.

## Building

There are no tests, no linter and no CI. To build, open `MenuMeters.xcodeproj` in Xcode, or run:

```sh
xcodebuild -project MenuMeters.xcodeproj -scheme MenuMeters -configuration Release build CODE_SIGN_IDENTITY='-' DEVELOPMENT_TEAM=''
```

Build both Debug and Release before pushing; some warnings are errors only in one configuration.

- There is one target and scheme, `MenuMeters`. The app is Apple Silicon only.
- The deployment target is macOS 27.2 (this fork targets only current macOS, so don't add availability checks or fallbacks for older versions). ARC is on for every target. Warnings are errors (`-Werror`), including deprecated-API and unreachable-code warnings, so use the current API rather than silencing the warning.
- The version is set in `InfoPlistPreprocessor.h` (`MM_VERSION`). Info.plist preprocessing reads it, and `CURRENT_PROJECT_VERSION` is set to `MM_VERSION`.
- At launch the app kills any running copy (bundle ID `com.yujitach.MenuMeters`) whose version is the same or older. It also refuses to run from a read-only volume (App Translocation). Run builds from a writable location.

## Architecture

- **`MenuMetersApp/`** holds the app shell. `AppDelegate` migrates old prefs, sets up the update checker and the preferences window, and then creates the four meter objects. The meters are created **last** on purpose: if a meter throws during init, the updater and prefs window still work.
- **`MenuMetersMenuExtraBase.{h,m}`** (repo root) is the shared base class for every meter. It owns the `NSStatusItem`, the update `NSTimer`, light/dark colour handling and the standard menu entries. The line `#define NSMenuExtra MenuMetersMenuExtraBase` lets the legacy meter code, which still subclasses `NSMenuExtra`, build against it unchanged.
- **`MenuExtras/MenuMeter{CPU,Disk,Mem,Net}/`** contains one directory per meter.
  - `*Extra.m` draws the menu bar image and builds the drop-down menu.
  - The `*Stats` / `*IO` / `*Config` / `*TopProcesses` classes collect the data through Mach, sysctl, IOKit, SystemConfiguration and CoreWLAN.
- **`hardware_reader/`** reads temperatures from the Apple Silicon HID sensors (`applesilicon_hardware_reader`). The CPU meter uses it through `TemperatureReader`, once per timer tick, not while drawing.
- **`PrefPane/`** holds `MenuMetersPref`, the preferences window. It is no longer a real `.prefPane`, but it keeps that name. Launch at login uses `SMAppService.mainAppService` (`setupLaunchAtLogin`); Debug builds never register themselves. The folder also holds the scale/icon assets.
- **`Common/`** holds shared code:
  - `MenuMeterDefaults` is a singleton wrapper around `NSUserDefaults`. The pref keys are in `MenuMeterDefaults.h` and the per-meter headers. Colours are stored as `NSKeyedArchiver` data; colours saved by 2.x in the old `NSArchiver` format are converted when first read. `com.ragingmenace.MenuMeters.plist` is only used when migrating prefs from the original app's domain.
  - `MenuMeters.h` holds shared constants.
  - `MenuMeterWorkarounds` holds helpers for updating an open menu in place.

### Communication between components

The meters and the prefs window communicate through `NSNotificationCenter`, not direct references:

- When a pref changes, `kPrefChangeNotification` is posted with the meter's bundle ID as the object. Each meter observes it and re-runs `configFromPrefs:`.
- The meters post `openPref` and `menuExtraUnloaded`, and `MenuMetersPref` handles them.
- Each meter is still identified by its legacy bundle-ID string from the original extras, and the prefs keys are tied to those IDs.

## Localization

- UI strings are in `*.lproj/Localizable.strings` under `MenuMetersApp/` and `PrefPane/`.
- The prefs UI is in `PrefPane/Base.lproj/MenuMetersPref.xib`, with per-language `MenuMetersPref.strings` keyed by xib object ID. When you delete a xib object or stop using a string, remove its entries from every language.

## Licence notices

MenuMeters is GPL v2. When you change an existing source file, make sure its header carries a "Changed <date> in the jmcurran/MenuMeters fork" notice (most already do).

## Running a development build

Debug builds use the bundle ID `com.yujitach.MenuMeters.debug`, so they have their own preferences, never quit an installed MenuMeters (the "kill older instances" check matches only the app's own bundle ID), and are never registered as login items. Never run a Debug build under the release bundle ID: macOS tracks login items by bundle ID, and launching such a build re-points the user's real login item at the DerivedData copy.

## Updates

`MMUpdateChecker` (in `MenuMetersApp/`) asks the GitHub API for the latest release of the repository named by the `MMUpdateRepository` key in `MenuMeters-Info.plist`. If that release is newer than `CFBundleShortVersionString`, it offers to open the release page. It never downloads or installs anything. Release tags must be version numbers, optionally prefixed with `v` (`v3.0.0`).

All update logic is in that one class. To switch to Sparkle 2 later (once releases are Developer ID-signed and notarized), replace `MMUpdateChecker` and keep its interface: `automaticallyChecksForUpdates`, `updateCheckInterval`, `start` and `checkForUpdates:`.
