#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""nopaths.py - check that generated C files (xcc.c, cbcaot*.c) hold neither source nor build paths.

Checks both plain ASCII/UTF-8 occurrences (string literals, comments) and byte-by-byte integer literal
sequences (as ctil emits when a Lisp macro writes a path one byte per line, e.g. st-lit or mem-write 8).

Usage:
    python3 tests/xcc/nopaths.py --source DIR --build DIR FILE.c [FILE.c ...]
"""
import argparse
import os
import re
import sys


def _byte_token_re(b: int) -> re.Pattern:
    hx = f"{b:x}"
    hpat = "".join(f"[{c}{c.upper()}]" if c.isalpha() else c for c in hx)
    return re.compile(
        rf"(?<![0-9A-Za-z_])(?:{b}|0[xX]0*{hpat})[uUlL]*(?![0-9A-Za-z_])".encode()
    )


def _byte_seeds(b: int) -> list[bytes]:
    return sorted({
        str(b).encode(),
        f"0x{b:x}".encode(),
        f"0x{b:X}".encode(),
        f"0X{b:x}".encode(),
        f"0X{b:X}".encode(),
        f"0x{b:02x}".encode(),
        f"0x{b:02X}".encode(),
    })


def _collect_needles(paths: list[str]) -> list[str]:
    out: list[str] = []
    seen: set[str] = set()
    for raw in paths:
        if not raw:
            continue
        candidates = [raw]
        try:
            real = os.path.realpath(raw)
            if real != raw:
                candidates.append(real)
        except OSError:
            pass
        for p in candidates:
            p = p.rstrip("/\\")
            if len(p) < 4:
                continue
            for v in (p, p.replace("\\", "/"), p.replace("/", "\\")):
                if len(v) >= 4 and v not in seen:
                    seen.add(v)
                    out.append(v)
    return out


def _find_plain(data: bytes, needle: str) -> int:
    for variant in (needle, needle.replace("\\", "\\\\")):
        idx = data.find(variant.encode("utf-8"))
        if idx >= 0:
            return idx
    return -1


def _find_byte_sequence(data: bytes, needle: bytes) -> int:
    if len(needle) < 4:
        return -1
    toks = [_byte_token_re(b) for b in needle]
    seeds = _byte_seeds(needle[0])
    seen: set[int] = set()
    for seed in seeds:
        pos = 0
        while True:
            i = data.find(seed, pos)
            if i < 0:
                break
            pos = i + 1
            if i in seen:
                continue
            seen.add(i)
            m0 = toks[0].match(data, i)
            if not m0:
                continue
            cur = m0.end()
            ok = True
            for k in range(1, len(toks)):
                m2 = toks[k].search(data, cur, cur + 256)
                if not m2:
                    ok = False
                    break
                cur = m2.end()
            if ok:
                return i
    return -1


def check_file(path: str, needles: list[str]) -> list[str]:
    if not os.path.isfile(path):
        return [f"{path}: generated C file does not exist"]
    with open(path, "rb") as f:
        data = f.read()
    if not data:
        return [f"{path}: generated C file is empty"]
    errors: list[str] = []
    for needle in needles:
        idx = _find_plain(data, needle)
        if idx >= 0:
            line = data.count(b"\n", 0, idx) + 1
            errors.append(f"{path}:{line}: contains plain path {needle!r}")
            continue
        idx = _find_byte_sequence(data, needle.encode("utf-8"))
        if idx >= 0:
            line = data.count(b"\n", 0, idx) + 1
            errors.append(f"{path}:{line}: contains byte-encoded path {needle!r}")
    return errors


def main() -> int:
    ap = argparse.ArgumentParser(description="Check generated C files contain no source or build paths.")
    ap.add_argument("--source", required=True, help="Source tree path (PROJECT_SOURCE_DIR)")
    ap.add_argument("--build", required=True, help="Build directory path (PROJECT_BINARY_DIR)")
    ap.add_argument("files", nargs="+", help="Generated C files to check")
    args = ap.parse_args()

    needles = _collect_needles([args.source, args.build])
    if not needles:
        print("nopaths.py: no valid source/build paths given", file=sys.stderr)
        return 2

    all_errors: list[str] = []
    for path in args.files:
        all_errors.extend(check_file(path, needles))

    if all_errors:
        for err in all_errors:
            print(err, file=sys.stderr)
        return 1

    print(f"nopaths: {len(args.files)} generated C file(s) clean of source and build paths")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
