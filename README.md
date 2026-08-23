# NetHunter ADB Manager

A free, open-source, **fully local** Windows desktop application for managing
an Android 16 device running Kali NetHunter over **Android Wireless
Debugging / ADB** — no USB cable required after initial pairing, no cloud
services, no paid APIs, no subscriptions.

Pair once → save the device → the app reconnects automatically whenever your
phone is back on the same network.

![Dashboard](assets/screenshots/dashboard.png)

---

## Table of contents

1. [What this application does](#1-what-this-application-does)
2. [Supported Windows versions](#2-supported-windows-versions)
3. [Android 16 support](#3-android-16-support)
4. [NetHunter setup](#4-nethunter-setup)
5. [Enabling Developer Options](#5-enabling-developer-options)
6. [Enabling Wireless Debugging](#6-enabling-wireless-debugging)
7. [Pairing](#7-pairing)
8. [First connection](#8-first-connection)
9. [Automatic reconnect](#9-automatic-reconnect)
10. [Troubleshooting](#10-troubleshooting)
11. [Security considerations](#11-security-considerations)
12. [Building from source](#12-building-from-source)
13. [Creating the Windows executable](#13-creating-the-windows-executable)
14. [License](#14-license)

---

## 1. What this application does

NetHunter ADB Manager is a PySide6 (Qt) desktop app that wraps the official
**Android SDK Platform-Tools `adb`** executable to give you a graphical,
always-on connection manager for wireless ADB, plus the everyday tools you
need once connected:

- Wireless pairing wizard (Android 11+ "Wireless debugging", including
  Android 16)
- Automatic device discovery via ADB's built-in mDNS support
  (`_adb-tls-connect._tcp` / `_adb-tls-pairing._tcp`)
- A background connection manager with intelligent retry/backoff that
  automatically reconnects when your phone rejoins the network
- Persistent, multi-device profiles (SQLite) with per-device auto-reconnect
- An integrated ADB shell terminal
- A file manager for `/sdcard` and other accessible paths (push/pull,
  rename, delete, new folder)
- An APK installer
- A dynamic device-information panel (nothing hard-coded)
- A graphical Logcat viewer with filtering, search, and export
- A raw ADB command console for anything else (`adb devices`,
  `adb shell dumpsys battery`, etc.)
- Windows "Start with Windows" + system tray with live status
- Local Windows toast notifications for connect/disconnect events

Nothing here reimplements the ADB protocol, bypasses Android's Wireless
Debugging authentication, or talks to any server other than your own phone
on your own local network.

**Screenshots:** [dashboard](assets/screenshots/dashboard.png) ·
[pairing wizard](assets/screenshots/pairing_wizard.png) ·
[ADB shell](assets/screenshots/shell.png) ·
[file manager](assets/screenshots/file_manager.png) ·
[saved devices](assets/screenshots/saved_devices.png) ·
[settings](assets/screenshots/settings.png)

---

## 2. Supported Windows versions

- Windows 10 (64-bit), version 1809 or later
- Windows 11 (all versions)

The app is a standard PySide6/Qt desktop application; there are no
Windows-11-only APIs in use. Windows notifications use `winotify`, which
targets the modern Windows notification center on Windows 10/11.

---

## 3. Android 16 support

Android 16 uses the same **Wireless Debugging** feature introduced in
Android 11, exposed through Developer Options. NetHunter ADB Manager talks
to it exclusively through the official `adb` client (`adb pair`,
`adb connect`, `adb mdns ...`), so it supports Android 16 (and NetHunter's
Android 16 base) the same way it supports Android 11–15: via ADB itself,
not device-specific hacks. Device manufacturer, model, Android version, SDK
level, and so on are all read dynamically from the device with
`getprop` / `dumpsys` — nothing is hard-coded to a specific Android version.

---

## 4. NetHunter setup

This app does not install or configure Kali NetHunter itself — it assumes
you already have NetHunter set up on your Android 16 device (via the
NetHunter app / chroot / rootfs, per the official Kali NetHunter
documentation). What this app manages is the **ADB connection** to that
device. Once connected, the ADB Shell tool lets you manually launch your
configured NetHunter shell/Kali environment (e.g. `nethunter` command or
your chroot launcher) — the app does not do this automatically and does not
elevate privileges on its own.

---

## 5. Enabling Developer Options

On the Android 16 device:

1. Open **Settings**
2. Go to **About phone**
3. Tap **Build number** 7 times until you see "You are now a developer"
4. Developer options now appears under **Settings → System**

The app never enables Developer Options for you — this is always a manual,
explicit action on the device, by design (see [Security
considerations](#11-security-considerations)).

---

## 6. Enabling Wireless Debugging

1. **Settings → System → Developer options → Wireless debugging**
2. Toggle **Wireless debugging** on
3. You may see a one-time confirmation dialog — Android may ask you to
   confirm this over USB the very first time on some devices/manufacturers.
   After that, everything is wireless.

The exact menu path can vary by manufacturer (Samsung, Pixel/AOSP, etc.).
The app's pairing wizard shows these instructions and lets you edit them if
your device's menu differs — see Step 1 of the wizard
(`app/ui/pairing_wizard.py`).

---

## 7. Pairing

1. On the device's **Wireless debugging** screen, tap **Pair device with
   pairing code**. Android shows an IP address, a port, and a 6-digit code.
2. In NetHunter ADB Manager, click **PAIR NEW DEVICE** (dashboard) or use
   **File → Pair New Device...**
3. Step 1 shows the security warning and Developer Options instructions.
4. Step 2: enter the **Phone IP**, **Pairing Port**, and **Pairing Code**
   exactly as shown on the device, then click **Pair Device**. This runs
   `adb pair <ip>:<port> <code>` under the hood.
5. Step 3: once paired, the app connects to the device's debug endpoint
   (default port 5555) and shows the confirmed device name, Android
   version, and `CONNECTED` status. Give the device a friendly name and
   finish the wizard — it's now saved.

The 6-digit pairing code is **never written to disk** — see [Security
considerations](#11-security-considerations).

---

## 8. First connection

After pairing, the wizard immediately attempts
`adb connect <ip>:<port>` and pulls live device information
(`getprop`, `dumpsys battery`, `df -h`, `/proc/meminfo`) to populate the
Device Info panel and the dashboard. If your device uses a different debug
port than 5555, adjust it on the "Connect & Save" step, or check the
device's Wireless debugging screen for the current IP/port.

---

## 9. Automatic reconnect

This is the app's core feature. A background worker per saved device (with
`Auto Reconnect` enabled) runs this loop:

```
CONNECTED
    |
Connection lost
    |
Wait 2 seconds
    |
Attempt discovery (ADB mDNS)
    |
Device found?
   /    \
 NO      YES
  |        |
Retry   Connect
  |        |
  +--------+
```

Retry backoff (configurable in Settings):

```
Attempt 1 -> immediately
Attempt 2 -> 2 seconds
Attempt 3 -> 5 seconds
Attempt 4 -> 10 seconds
Attempt 5+ -> every retry_interval..max_retry_interval seconds (default 10-30s)
```

This all runs on a background thread (`app/services/reconnect.py`), so the
GUI never freezes. When your phone rejoins the network, the app rediscovers
it via ADB's mDNS client and reconnects — no manual action needed. Status
indicators (`● Connected`, `● Reconnecting...`, `● Device unavailable`) are
shown on the dashboard, the tray icon, and the tray tooltip; a matching
Windows notification is shown on real state transitions (connect / lose /
regain), with spam suppressed during repeated retries.

Enable **Start with Windows** + **Start minimized** in Settings for the
full "pair once, forget about it" experience:

```
Windows starts
      |
NetHunter ADB Manager starts minimized (tray)
      |
ADB server starts
      |
Search for saved devices
      |
Device found
      |
Automatically connect
```

---

## 10. Troubleshooting

**"ADB was not found."**
Install Android SDK Platform-Tools (see [Building from
source](#12-building-from-source)) or, in **Settings → ADB executable**,
browse to your existing `adb.exe`.

**"Device detected but ADB is offline."**
The device appeared but `adb get-state` reports `offline`. This usually
means the device needs to be re-authorized (unplug/replug once, or toggle
Wireless debugging off/on), or another ADB client is holding an exclusive
connection.

**"Wireless Debugging is unavailable."**
Wireless debugging is turned off on the device, or the device left the
Wi-Fi network. Re-enable it in Developer options.

**"NetHunter is currently unreachable."**
Normal while the phone is off, asleep with Wi-Fi radio suspended, or off
the network — the reconnection manager keeps retrying automatically and
will connect the moment the device is reachable again.

**Pairing fails**
The app shows the raw `adb pair` error plus a plain-language explanation
(wrong/expired code, connection refused, timeout). Pairing codes expire
quickly — generate a fresh one on the device if it's been more than a
minute or two.

**Port changed after reconnecting to Wi-Fi**
Android can choose a new ephemeral port for `_adb-tls-connect._tcp` each
time Wireless debugging restarts. The reconnection manager re-runs mDNS
discovery on every retry specifically to pick up the current port
automatically — you shouldn't need to re-pair.

**The app opens and immediately closes, with no visible error**
This is almost always a startup crash with nowhere to display itself,
because the normal build runs `--windowed` (no console). Check, in order:

1. `crash.log`, written next to the `.exe`, by our own top-level error
   handler (`run.py`) — this catches essentially anything, including
   import failures, and writes the full traceback there.
2. `%LOCALAPPDATA%\NetHunterADBManager\logs\app.log` — the normal rotating
   application log (see [Project structure](#project-structure); this
   moved out of a `logs\` folder next to the `.exe` specifically so it's
   never blocked by a read-only install location).
3. Run `build_windows.bat debug` to additionally produce
   `dist\NetHunterADBManagerDebug.exe` — a console-attached build. Launch
   it from a `cmd.exe` window (not by double-clicking) and the real
   Python traceback prints directly to that console.

If none of those exist, the crash happened before Python code could run at
all — check that your PyInstaller/PySide6 versions match
`requirements.txt` and that antivirus isn't quarantining files out of
`dist\`.

**Still stuck?** Check `app.log` (see path above) for a detailed,
timestamped record of ADB detection, discovery, pairing attempts, and
connection state changes (pairing codes and PINs are never written there —
see below).

---

## 11. Security considerations

> ⚠️ **Wireless ADB provides powerful access to your Android device. Only
> pair devices you own or are authorized to administer, and avoid exposing
> ADB to untrusted networks.**

This application is designed with the following hard rules:

- It **never** bypasses Android's Wireless Debugging authentication — all
  pairing and connecting goes through the official `adb` client exactly as
  Android designed it.
- It **never** attempts to exploit or root the device.
- It **never** disables Android security controls.
- It **never** automatically enables Developer Options or Wireless
  Debugging — both are always a manual, explicit action you take on the
  phone itself.
- It **never** exposes ADB to the public internet; all discovery is local
  mDNS on your current network, and network scanning only happens when you
  explicitly click **Scan Network** (no aggressive background IP sweeping).
- It **never** uploads device information anywhere — everything stays in a
  local SQLite database and local log file. When running from source these
  live in `data/` and `logs/` next to the project; in a built `.exe` they
  live under `%LOCALAPPDATA%\NetHunterADBManager\` instead (a stable,
  always-writable per-user location, regardless of where the `.exe` itself
  is installed — see `app/paths.py`).
- The Wireless Debugging **pairing PIN/code is never stored**, not even
  encrypted. It's a one-time value used only for the initial `adb pair`
  handshake; once paired, ADB itself maintains a persistent RSA keypair
  under your Windows user profile (`~/.android`), and no PIN is needed
  again. Debug logs actively redact any 6-digit sequence near the word
  "pair" as a second line of defense (see `app/main.py`'s
  `_RedactingFilter` and `app/adb/manager.py`'s `_redact`).
- Prefer trusted, private Wi-Fi networks for wireless ADB. Avoid public or
  shared networks where another device could attempt to connect to your
  phone's debug endpoint.

---

## 12. Building from source

### Requirements

- Windows 10/11 (or any OS with Python 3.12+ for development — the GUI
  itself is cross-platform, though "Start with Windows"/registry/tray
  notification features are Windows-specific)
- Python 3.12+
- [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools)
  (**not bundled** — see licensing note below)

### Steps

```bash
git clone <sikunju/Nethunter--ADB-Wireless-Connect-for-android-devices>
cd NetHunterADBManager
python -m venv .venv
.venv\Scripts\activate        # Windows
pip install -r requirements.txt
python -m app.main
```

### ADB / Platform-Tools licensing note

Android SDK Platform-Tools (`adb.exe`) is distributed by Google under the
Android SDK License Agreement, not this project's MIT license. **This
project does not bundle, redistribute, or modify `adb.exe`.** You must
download Platform-Tools yourself from the official source:

<https://developer.android.com/tools/releases/platform-tools>

...and either place it on your `PATH`, or point the app at it via
**Settings → ADB executable**. The app will also look in a few common
Windows install locations automatically.

### Running tests

```bash
pip install -r requirements.txt   # includes pytest, pytest-mock
python -m pytest tests/ -v
```

The test suite covers ADB detection, mDNS discovery parsing, pairing
(success/failure/validation), connect/disconnect/state, the reconnection
backoff state machine and thread lifecycle, database persistence
(devices/settings/multi-device), file listing/push/pull, APK install, and
Logcat filtering — all against mocked `adb` subprocess output, so it runs
without a real device attached.

---

## 13. Creating the Windows executable

From a Windows machine (or VM) with Python 3.12+:

```bat
build_windows.bat
```

This script creates a virtual environment, installs dependencies, and runs
[PyInstaller](https://pyinstaller.org/) to produce a single-file
executable, built from the top-level `run.py` launcher (not `app\main.py`
directly — see the comment at the top of `run.py` for why that distinction
matters for a frozen build):

```
dist\NetHunterADBManager.exe
```

This `.exe` is self-contained — **Python does not need to be installed on
the target machine**. `adb.exe` is **not** bundled inside it (see the
licensing note above); on first run, use Settings to point the app at your
own Platform-Tools installation.

Run `build_windows.bat debug` instead to also produce
`dist\NetHunterADBManagerDebug.exe`, a console-attached build for
troubleshooting — see [Troubleshooting](#10-troubleshooting) if the app
ever closes immediately with no visible error.

---

## 14. License

This project is licensed under the [MIT License](LICENSE).

Android SDK Platform-Tools (`adb`) is a separate, Google-distributed
component under its own license and is **not** included in this
repository or in built executables — see [ADB / Platform-Tools licensing
note](#12-building-from-source) above.

---

## Project structure

```
NetHunterADBManager/
├── run.py                      # PyInstaller entry point / launcher (see file header)
├── app/
│   ├── main.py                 # app bootstrap: logging, QApplication, error handling
│   ├── paths.py                 # resolves writable log/data dirs (dev vs. frozen .exe)
│   ├── adb/
│   │   ├── manager.py          # adb.exe detection, server start/stop, command runner
│   │   ├── discovery.py        # ADB mDNS discovery (_adb-tls-connect/_pairing._tcp)
│   │   ├── pairing.py          # adb pair wrapper
│   │   ├── connection.py       # adb connect/disconnect/get-state
│   │   └── commands.py         # shell, push/pull, install, device info, file listing
│   ├── ui/
│   │   ├── main_window.py      # navigation, tray icon, wiring
│   │   ├── dashboard.py        # device status + tool launcher
│   │   ├── shell.py            # interactive ADB shell terminal
│   │   ├── file_manager.py     # /sdcard file browser
│   │   ├── logcat.py           # graphical logcat viewer
│   │   ├── device_info.py      # dynamic device info panel
│   │   ├── apk_installer.py    # APK install panel
│   │   ├── adb_console.py      # raw ADB command console
│   │   ├── saved_devices.py    # saved device manager + network scan
│   │   ├── pairing_wizard.py   # first-time setup wizard
│   │   ├── settings.py         # settings dialog
│   │   ├── theme.py            # dark stylesheet
│   │   └── workers.py          # background QThread helper
│   ├── services/
│   │   ├── reconnect.py        # background auto-reconnect state machine
│   │   ├── notifications.py    # Windows toast notifications
│   │   └── startup.py          # "Start with Windows" registry helper
│   └── database/
│       └── database.py         # SQLite: saved devices, settings, event log
├── assets/                     # icons, screenshots
├── tests/                      # pytest suite (mocked adb subprocess)
├── logs/, data/                # created at runtime when running from source
│                                 (a built .exe uses %LOCALAPPDATA%\NetHunterADBManager\ instead)
├── requirements.txt
├── build_windows.bat
├── LICENSE
└── README.md
```
