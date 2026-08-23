"""
Standalone launcher for NetHunter ADB Manager.

This file intentionally lives at the project ROOT (NOT inside app/), and is
the script PyInstaller should be pointed at (see build_windows.bat).

Why a separate launcher: app/main.py uses absolute imports of its own
containing package (`from app.adb.commands import AdbCommands`, etc.).
Freezing app/main.py *directly* as the PyInstaller entry point is a
well-known footgun - the entry script sits inside the very package it's
importing from, and PyInstaller's import analysis can fail to resolve
`app` as a top-level package in the frozen build. The practical symptom is
exactly "the app opens and instantly closes with no error", because
--windowed mode has no console to show the resulting ImportError. Building
from this top-level run.py instead avoids the problem entirely.

This wrapper also acts as a last-resort safety net: if anything goes wrong
before app.main's own error handling can even initialize (including an
import failure), it writes a crash log next to the executable and shows a
native Windows message box - dependency-free, so it works even if PySide6
itself failed to import.
"""

from __future__ import annotations

import sys
import traceback
from pathlib import Path


def _crash_log_path() -> Path:
    base = Path(sys.executable).resolve().parent if getattr(sys, "frozen", False) else Path(__file__).resolve().parent
    return base / "crash.log"


def _show_native_error(message: str) -> None:
    if sys.platform != "win32":
        return
    try:
        import ctypes
        ctypes.windll.user32.MessageBoxW(0, message, "NetHunter ADB Manager - Startup Error", 0x10)
    except Exception:  # noqa: BLE001
        pass


def main() -> int:
    try:
        from app.main import main as app_main
        return app_main()
    except Exception as exc:  # noqa: BLE001
        tb = traceback.format_exc()
        crash_path = _crash_log_path()
        try:
            with open(crash_path, "a", encoding="utf-8") as f:
                f.write("\n--- run.py launch failure ---\n")
                f.write(tb)
        except Exception:  # noqa: BLE001
            pass
        _show_native_error(
            f"NetHunter ADB Manager failed to start.\n\n{exc}\n\n"
            f"Full details written to:\n{crash_path}"
        )
        return 1


if __name__ == "__main__":
    sys.exit(main())
