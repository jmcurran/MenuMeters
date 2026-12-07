# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

MenuMeters is a macOS menu bar system monitor (CPU, disk, memory, network), written in Objective-C. This is yujitach's fork of the original Raging Menace project. The original was a System Preferences pane that loaded `NSMenuExtra` bundles into SystemUIServer. Apple stopped allowing that, so the fork runs as a faceless standalone app that uses `NSStatusItem`s. Much of the code still carries the names and structure of that old design.

## Building

There are no tests and no linter. To build, open `MenuMeters.xcodeproj` in Xcode, or use the CI command from `.travis.yml`:

```sh
xcodebuild -project MenuMeters.xcodeproj -scheme MenuMeters -configuration Release build CODE_SIGN_IDENTITY='-' DEVELOPMENT_TEAM=''
```

- There are two schemes and targets, and both produce `MenuMeters.app`:
  - **`MenuMeters`** defines `SPARKLE=1` and embeds the bundled `Sparkle.framework` for auto-update.
  - **`MenuMeters No Sparkle`** leaves Sparkle out.
  
  Sparkle-specific code is wrapped in `#ifdef SPARKLE`, mainly in `MenuMetersApp/AppDelegate.m` and `PrefPane/MenuMetersPref.h`. Make sure a change builds under both schemes.
- Both targets compile the same source files. When you add a source file, add it to **both** targets in the project.
- The deployment target is macOS 27.2 (this fork targets only current macOS, so don't add availability checks or fallbacks for older versions). ARC is on for every target. The compiler treats unreachable code as an error.
- The version is set in `InfoPlistPreprocessor.h` (`MM_VERSION`). Info.plist preprocessing reads it, and `CURRENT_PROJECT_VERSION` is set to `MM_VERSION`.
- At launch the app kills any running copy (bundle ID `com.yujitach.MenuMeters`) whose version is the same or older. It also refuses to run from a read-only volume (App Translocation). Run builds from a writable location.

## Architecture

- **`MenuMetersApp/`** holds the app shell. `AppDelegate` migrates old prefs, sets up Sparkle and the preferences window, and then creates the four meter objects. The meters are created **last** on purpose: if a meter throws during init, the updater and prefs window still work.
- **`MenuMetersMenuExtraBase.{h,m}`** (repo root) is the shared base class for every meter. It owns the `NSStatusItem`, the update `NSTimer`, light/dark colour handling and the standard menu entries. The line `#define NSMenuExtra MenuMetersMenuExtraBase` lets the legacy meter code, which still subclasses `NSMenuExtra`, build against it unchanged.
- **`MenuExtras/MenuMeter{CPU,Disk,Mem,Net}/`** contains one directory per meter.
  - `*Extra.m` draws the menu bar image and builds the drop-down menu.
  - The `*Stats` / `*IO` / `*Config` / `*PPP` / `*TopProcesses` classes collect the data through Mach, sysctl, IOKit and SystemConfiguration.
- **`hardware_reader/`** reads temperatures. `smc_reader` handles Intel SMC and `applesilicon_hardware_reader` handles Apple Silicon sensors. The CPU meter uses them through `TemperatureReader`.
- **`PrefPane/`** holds `MenuMetersPref`, the preferences window. It is no longer a real `.prefPane`, but it keeps that name. Launch at login uses `SMAppService.mainAppService` (`setupLaunchAtLogin`); Debug builds never register themselves. The folder also holds the scale/icon assets.
- **`Common/`** holds shared code:
  - `MenuMeterDefaults` is a singleton wrapper around `NSUserDefaults`. The pref keys and defaults are in `MenuMeterDefaults.h` and `com.ragingmenace.MenuMeters.plist`.
  - `MenuMeters.h` holds shared constants.
  - `MenuMeterWorkarounds` holds OS-version workarounds.
  - `MenuMeterPowerMate` adds Griffin PowerMate support.

### Communication between components

The meters and the prefs window communicate through `NSNotificationCenter`, not direct references:

- When a pref changes, `kPrefChangeNotification` is posted with the meter's bundle ID as the object. Each meter observes it and re-runs `configFromPrefs:`.
- The meters post `openPref`, `hiddenBySystem` and `menuExtraUnloaded`, and `MenuMetersPref` handles them.
- Each meter is still identified by its legacy bundle-ID string from the original extras, and the prefs keys are tied to those IDs.

## Localization

- UI strings are in `*.lproj/Localizable.strings` under `MenuMetersApp/` and `PrefPane/`.
- The prefs UI is in `PrefPane/Base.lproj/MenuMetersPref.xib`.
- `MenuMetersApp/generateLocalizableStrings.perl` and `baselocalizationfixes/` are old one-off helpers from earlier localization changes, not part of the build.

## Running a development build

Debug builds use the bundle ID `com.yujitach.MenuMeters.debug`, so they have their own preferences, never quit an installed MenuMeters (the "kill older instances" check matches only the app's own bundle ID), and are never registered as login items. Never run a Debug build under the release bundle ID: macOS tracks login items by bundle ID, and launching such a build re-points the user's real login item at the DerivedData copy.
