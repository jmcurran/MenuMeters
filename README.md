# MenuMeters (unofficial fork)

This is an unofficial fork of [MenuMeters](https://github.com/yujitach/MenuMeters), the menu bar CPU, disk, memory and network monitor.

MenuMeters was written by others:

- **Alex Harper** wrote the original at [Raging Menace](http://www.ragingmenace.com/software/menumeters/).
- **Yuji Tachikawa ([@yujitach](https://github.com/yujitach))** made it run on El Capitan and later and maintained it for years.
- [Many contributors](https://github.com/yujitach/MenuMeters/graphs/contributors) also helped.

This fork starts from Yuji's version 2.1.7 and updates it for current Macs. It is not affiliated with or supported by either author. **Please don't report problems with this fork to the upstream project**: the changes below aren't in upstream, so bugs in them aren't upstream's to fix. Use this repository's [issues](https://github.com/jmcurran/MenuMeters/issues) instead.

## Where to get MenuMeters

For the original version, go to [yujitach/MenuMeters](https://github.com/yujitach/MenuMeters) and its [releases](https://github.com/yujitach/MenuMeters/releases).

That project's README also lists other menu bar monitors and other forks of MenuMeters.

Builds of this fork, if any, are on this repository's [releases](https://github.com/jmcurran/MenuMeters/releases) page.

## How this fork differs

It needs **macOS 27.2 or later on an Apple Silicon Mac**.

**Changes:**
- Launch at login uses `SMAppService`, with a checkbox in the preferences window.
- Wi-Fi link speed comes from CoreWLAN.
- The CPU temperature is read from the Apple Silicon die sensors, once per update rather than while drawing.
- Every meter's menu has a Quit MenuMeters item.
- Update checks look for new releases of this fork on GitHub and offer to open the download page. Sparkle is no longer used.
- Several crash, hang and wrong-value bugs in the data collectors are fixed.
- The disk menu shows read and write throughput, and the menu bar can show it too.
- The CPU menu describes the performance and efficiency cores and shows the load of each type. The menu bar can show one meter for each type.
- With the colour slider at "pure black/white", the CPU, memory and network meters are drawn as template images, so macOS tints them to match its own menu bar icons.

**Removed:**
- Intel Mac support.
- Support for macOS versions before 27.2.
- Griffin PowerMate support.
- PPP/dial-up support.
- The Activity Monitor pane selection.
- The Network Utility menu item.

The git history has the details.

## Building

Clone the repository, open `MenuMeters.xcodeproj` and build the *MenuMeters* scheme, or run:

```sh
xcodebuild -project MenuMeters.xcodeproj -scheme MenuMeters -configuration Release build CODE_SIGN_IDENTITY='-' DEVELOPMENT_TEAM=''
```

## Licence

MenuMeters is free software under the GNU General Public License, version 2; see [LICENSE](LICENSE). Files changed in this fork carry a notice saying so. Third-party code is listed in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
