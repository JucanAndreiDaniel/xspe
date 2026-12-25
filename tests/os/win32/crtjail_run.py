#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""crtjail_run.py - host-filesystem & symlink jail runner for lower_win32_crtjail (issue #5160)."""

import os
import subprocess
import sys
import tempfile
from pathlib import Path

SENTINEL_TEXT = "HOST-SENTINEL-UNTOUCHED\n"
DLL_TEXT = "RO-DLL-INTACT\n"
INSIDE_TEXT = "INSIDE-OK\n"


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        sys.stderr.write("usage: crtjail_run.py <binary>\n")
        return 2
    prog = argv[1]
    with tempfile.TemporaryDirectory(prefix="xspe-crtjail-") as td:
        root = Path(td)
        drive = root / "drive"
        sub = drive / "sub"
        drive_evil = root / "drive_evil"
        dlldir = root / "dlldir"
        outside = root / "outside"
        sub.mkdir(parents=True)
        drive_evil.mkdir(parents=True)
        dlldir.mkdir(parents=True)
        outside.mkdir(parents=True)

        (drive / "inside.txt").write_text(INSIDE_TEXT, encoding="utf-8")
        (sub / "nested.txt").write_text("NESTED\n", encoding="utf-8")
        sentinel = outside / "sentinel.txt"
        sentinel.write_text(SENTINEL_TEXT, encoding="utf-8")
        sibling_secret = drive_evil / "secret.txt"
        sibling_secret.write_text(SENTINEL_TEXT, encoding="utf-8")
        ro_dll = dlldir / "ro.dll"
        ro_dll.write_text(DLL_TEXT, encoding="utf-8")

        symlinks_ok = True
        try:
            os.symlink(str(sentinel), str(drive / "link_file"))
            os.symlink(str(outside), str(drive / "link_dir"), target_is_directory=True)
            os.symlink(str(outside / "dangling_created.txt"), str(drive / "link_dangling"))
        except OSError:
            if os.name != "nt":
                raise
            symlinks_ok = False

        drive_exe = str(drive / "app.exe")
        new_direct = str(outside / "new_direct.txt")
        proc = subprocess.run(
            [
                prog,
                drive_exe,
                str(sentinel),
                new_direct,
                str(dlldir),
                str(sibling_secret),
                "1" if symlinks_ok else "0",
                "app.exe",
            ],
            check=False,
        )

        if not sentinel.is_file() or sentinel.read_text(encoding="utf-8") != SENTINEL_TEXT:
            sys.stderr.write("FAIL: host sentinel file was deleted or modified!\n")
            return 1
        if not sibling_secret.is_file() or sibling_secret.read_text(encoding="utf-8") != SENTINEL_TEXT:
            sys.stderr.write("FAIL: sibling-prefix host file was deleted or modified!\n")
            return 1
        if not ro_dll.is_file() or ro_dll.read_text(encoding="utf-8") != DLL_TEXT:
            sys.stderr.write("FAIL: read-only --dll-dir file was deleted or modified!\n")
            return 1
        for forbidden in ("new_direct.txt", "dangling_created.txt", "link_dir_new.txt"):
            if (outside / forbidden).exists():
                sys.stderr.write(f"FAIL: guest created outside file {forbidden}!\n")
                return 1
        if not (drive / "inside.txt").is_file() or (drive / "inside.txt").read_text(encoding="utf-8") != INSIDE_TEXT:
            sys.stderr.write("FAIL: inside.txt was deleted or corrupted (self-rename)!\n")
            return 1
        return proc.returncode


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
