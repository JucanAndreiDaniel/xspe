#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""vfs_run.py - host-filesystem, symlink & APK-fallback runner for lower_android_vfs (issue #5160)."""

import os
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

SECRET_TEXT = "OUTSIDE-SECRET\n"


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        sys.stderr.write("usage: vfs_run.py <binary>\n")
        return 2
    prog = argv[1]
    with tempfile.TemporaryDirectory(prefix="xspe-android-vfs-") as td:
        root = Path(td)
        vfs = root / "vfsroot"
        data = vfs / "data"
        lib64 = vfs / "system" / "lib64"
        outside = root / "outside"
        data.mkdir(parents=True)
        lib64.mkdir(parents=True)
        outside.mkdir(parents=True)

        (lib64 / "libok.so").write_bytes(b"\x7fELF")
        secret = outside / "secret.txt"
        secret.write_text(SECRET_TEXT, encoding="utf-8")
        secret_so = outside / "secret.so"
        secret_so.write_bytes(b"\x7fELF")

        apk = root / "test.apk"
        with zipfile.ZipFile(apk, "w", compression=zipfile.ZIP_STORED) as zf:
            zf.writestr("assets/sub/deep.txt", b"FROM-APK")

        symlinks_ok = True
        try:
            os.symlink(str(secret), str(data / "link_secret.txt"))
            os.symlink(str(outside), str(data / "link_dir"), target_is_directory=True)
            os.symlink(str(secret_so), str(lib64 / "libesc.so"))
        except OSError:
            if os.name != "nt":
                raise
            symlinks_ok = False

        proc = subprocess.run([prog, str(vfs), str(apk), "1" if symlinks_ok else "0"], check=False)
        if not secret.is_file() or secret.read_text(encoding="utf-8") != SECRET_TEXT:
            sys.stderr.write("FAIL: outside secret was modified!\n")
            return 1
        return proc.returncode


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
