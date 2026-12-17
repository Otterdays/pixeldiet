<h1 align="center">PixelDiet</h1>

<p align="center"><strong>Make gigantic desktop UIs fit small screens.</strong><br>
Your 720p TV isn't the problem. The UI is.</p>

<p align="center">
  <img src="https://img.shields.io/badge/platform-Windows%2010%20%7C%2011-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Platform: Windows 10 | 11">
  <img src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell 5.1+">
  <img src="https://img.shields.io/badge/dependencies-none-2ea043?style=flat-square" alt="Dependencies: none">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue?style=flat-square" alt="License: MIT"></a>
</p>

<p align="center">
  <img src="docs/demo.svg" alt="PixelDiet interactive menu: choosing OpenCode Desktop at 67% zoom" width="820">
</p>

## The problem

Windows will happily scale your UI up to 150% or 200%. It won't go below 100%. So on a 720p TV or a small laptop, chat apps, launchers and Electron apps eat half the screen — and "just turn down your font size" stops at the same wall.

There is no clean system-wide "shrink everything" switch. But most of the apps that feel huge are Chromium or Electron underneath, and they *do* have a scale switch. PixelDiet pulls the right lever for each app:

| App type | What PixelDiet does | Sticks across restarts? |
| --- | --- | --- |
| **OpenCode Desktop** | Sets its built-in `zoomLevel` (50%–200%, in the app's own steps) | Yes — stored by the app |
| **Electron / Chromium apps** | Launches with `--force-device-scale-factor=<scale>` | With a PixelDiet shortcut |
| **Any other `.exe`** | Pass a path; if it's Chromium-based, it scales | With a PixelDiet shortcut |

> **Only here for OpenCode?** You don't need PixelDiet. OpenCode Desktop has built-in zoom: press `Ctrl` + `-` in the app. It steps `100 → 90 → 80 → 75 → 67 → 50%`, remembers the level, and `Ctrl` + `0` resets it. PixelDiet makes that zoom scriptable — and brings the same relief to other apps.

## Quick start

```powershell
git clone https://github.com/Otterdays/pixeldiet.git
cd pixeldiet
.\pixeldiet.ps1
```

Double-clicking `pixeldiet.cmd` opens the same menu. No installer, no dependencies, no admin rights — the whole tool is one PowerShell script.

### Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 (already included with Windows)

## Commands

| Command | What it does |
| --- | --- |
| `.\pixeldiet.ps1` | Interactive menu; detects installed apps |
| `.\pixeldiet.ps1 list` | Show detected apps, paths, and how each one scales |
| `.\pixeldiet.ps1 launch <app> -Scale 0.75` | Launch an app at 75% UI scale |
| `.\pixeldiet.ps1 launch "C:\Path\App.exe" -Scale 0.8` | Same, for any Electron/Chromium app not in the list |
| `.\pixeldiet.ps1 opencode -Scale 0.67` | Save OpenCode Desktop's built-in zoom (quit OpenCode first) |
| `.\pixeldiet.ps1 shortcut <app> -Scale 0.8` | Create a desktop shortcut with the scale baked in |
| `.\pixeldiet.ps1 restore opencode` | Put OpenCode's settings back from PixelDiet's backup |
| `-DryRun` | Print what would happen and change nothing |

Scale accepts `0.8`, `80`, or `80%`.

### Examples

```powershell
# What's installed?
.\pixeldiet.ps1 list

# A permanent 80% shortcut for Discord
.\pixeldiet.ps1 shortcut discord -Scale 0.8

# Launch Brave at 75% just this once
.\pixeldiet.ps1 launch brave -Scale 0.75

# More chat in OpenCode Desktop (quit OpenCode first)
.\pixeldiet.ps1 opencode -Scale 0.67

# Preview a launch without starting anything
.\pixeldiet.ps1 launch edge -Scale 0.8 -DryRun
```

## Scales that work

| Scale | Feel | Good for |
| --- | --- | --- |
| `0.9` | Subtle | 1080p screens that want a bit more room |
| `0.8` | Comfortable | **720p TVs** — the default |
| `0.75` | Small but sharp | 720p when you want more on screen |
| `0.67` | Tiny | Maximum content, minimum chrome |
| `0.5` | Microscope | Emergency use |

PixelDiet accepts 50%–200%. For OpenCode Desktop it snaps to the nearest zoom the app actually supports: `50, 67, 75, 80, 90, 100, 110, 125, 150, 175, 200%`.

## OpenCode Desktop: quit it before you set the zoom

OpenCode keeps its settings in memory and can rewrite `opencode.settings` when settings change or when it exits. If PixelDiet edited that file while OpenCode was running, OpenCode could overwrite the change. So PixelDiet refuses to touch it while OpenCode is open:

1. Quit OpenCode Desktop completely (tray icon included).
2. Run `.\pixeldiet.ps1 opencode -Scale 0.67` — or use the menu.
3. Start OpenCode Desktop again.

In a hurry and don't want to quit? Press `Ctrl` + `-` inside OpenCode instead; the app saves the new level itself.

Under the hood, PixelDiet changes only the `zoomLevel` value, leaves every other byte of the file alone, validates the result as JSON, and saves the original as `opencode.settings.pixeldiet.bak` before its first write. Unless you pass `-SettingsFile`, it also refuses to write while OpenCode is running.

## Supported apps

Auto-detected:

**OpenCode Desktop** · **VS Code** · **Cursor** · **Discord** · **Slack** · **Spotify** · **Notion** · **Obsidian** · **Signal** · **Brave** · **Chrome** · **Edge**

Anything else: pass the full path to its `.exe`.

```powershell
.\pixeldiet.ps1 launch "D:\Apps\SomeElectronApp\App.exe" -Scale 0.8
```

## What about Steam?

Steam's desktop client is Chromium-based, but there is no clean per-app zoom hook on Windows:

- Its Interface option "Scale text and icons to match monitor settings" only follows Windows DPI, which can't go below 100%.
- The `-forcedesktopscaling` flag you'll find online lives in the Linux Steam wrapper; it isn't in the Windows client.
- The Windows client builds its own Chromium command line and only passes through a fixed list of `-cef-*` flags — there is no scale switch in that list.

So PixelDiet doesn't pretend to fix Steam. No file patching, no broken flags.

## How it works

- **Electron / Chromium:** Chromium understands `--force-device-scale-factor=<scale>`. PixelDiet passes it at launch and gets out of the way. Nothing is installed or patched.
- **OpenCode Desktop:** the app validates `zoomLevel` in `%APPDATA%\ai.opencode.desktop\opencode.settings` against its own discrete list and applies it with `setZoomFactor` at startup. PixelDiet writes the nearest allowed value so the zoom is waiting at next launch.
- **Shortcuts:** a normal Windows `.lnk` whose target arguments include the scale flag. No background process, no resident launcher.
- **Detection:** plain PowerShell checks of the usual install paths. Nothing is uploaded or phoned home.

## Safety

- No admin rights. No registry edits. No DLL injection. No system-wide changes.
- No background process, no service, no auto-update.
- The only config file PixelDiet writes is OpenCode's settings file — only while OpenCode is closed, and only after making a backup.
- `restore opencode` copies the backup back.

## Troubleshooting

**"Running scripts is disabled on this system."**
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\pixeldiet.ps1
```
Or double-click `pixeldiet.cmd`.

**The app ignored the scale.**
Single-instance apps usually ignore launch flags when they're already running. Quit the app completely (tray icons count), then launch it through PixelDiet.

**OpenCode says it's running and refuses.**
That's intentional — see [above](#opencode-desktop-quit-it-before-you-set-the-zoom). Quit OpenCode fully and retry, or press `Ctrl` + `-` inside the app.

**The shortcut launches the app, but the UI looks the same.**
A few Electron apps set their own zoom and override Chromium's switch. For those, use the app's built-in zoom controls.

**It's too small now.**
Launch without `-Scale` (defaults to 80%), or pass `-Scale 1` to return to 100%. For OpenCode, run `.\pixeldiet.ps1 restore opencode` with OpenCode closed (or press `Ctrl` + `0` inside it).

**I want a scale the menu doesn't list.**
Type it at the menu's scale prompt (for example `0.72`), or pass it on the command line with `-Scale`.

## FAQ

**Why not just change Windows display scaling?**
Windows won't go below 100%. PixelDiet goes where the slider can't.

**Does it work on a 1080p monitor?**
Yes. `-Scale 0.9` is a nice subtle step if 100% feels bulky.

**Will an app update break it?**
No. PixelDiet doesn't patch binaries. It passes a launch flag and, for OpenCode only, edits one JSON value.

**Can it shrink games?**
Only if a game's UI is Chromium/CEF-based and honours the switch. Most games ignore it.

**Is 50% the limit?**
For OpenCode Desktop, yes — that's the app's own floor. For other Chromium apps, PixelDiet allows 50%–200%.

**Why "PixelDiet"?**
Because your desktop is on a diet.

## Uninstall

Delete the folder and any shortcuts you created. If you used `opencode`, run `.\pixeldiet.ps1 restore opencode` with OpenCode closed first, or delete `opencode.settings.pixeldiet.bak` afterwards.

## License

[MIT](LICENSE) © 2026 Otterdays
