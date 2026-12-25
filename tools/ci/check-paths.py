#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check-paths.py - refuse tracked paths that break Windows or case-insensitive checkouts.

Checks every path from `git ls-files -z` for:
- Windows reserved device basenames (CON, PRN, AUX, NUL, COM0-COM9, LPT0-LPT9, and superscript
  COM/LPT 1-3 variants), matched case-insensitively on the stem before the first `.` in any path
  component (file or directory), e.g. `src/os/dos/con.lisp` or `a/com1/b`.
- Windows forbidden characters (`< > : " \\ | ? *` and ASCII control characters `< 0x20`).
- Trailing spaces or trailing dots in any path component.
- Case-insensitive duplicate file paths or directory component spelling collisions (`Foo.c` vs
  `foo.c`, `Dir/a.c` vs `dir/b.c`), which corrupt Windows and macOS checkouts.

  check-paths.py [ROOT]   check the repository (default: checkout root); exit 1 on any violation.
"""

import collections
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve()

RESERVED_BASENAMES = frozenset(
    {'CON', 'PRN', 'AUX', 'NUL'}
    | {f'COM{d}' for d in '0123456789\u00b9\u00b2\u00b3'}
    | {f'LPT{d}' for d in '0123456789\u00b9\u00b2\u00b3'}
)
FORBIDDEN_CHARS = set('<>:"\\|?*')


def check_paths(paths) -> list[str]:
    """Return sorted list of human-readable path violations for iterable PATHS."""
    issues = []
    by_lower = collections.defaultdict(list)
    dir_spellings = collections.defaultdict(set)

    for raw in paths:
        if not raw:
            continue
        by_lower[raw.lower()].append(raw)
        parts = raw.split('/')
        for idx, comp in enumerate(parts):
            if idx < len(parts) - 1:
                prefix_key = '/'.join(parts[:idx + 1]).lower()
                dir_spellings[prefix_key].add('/'.join(parts[:idx + 1]))

            bad_chars = sorted({c for c in comp if c in FORBIDDEN_CHARS or ord(c) < 0x20})
            if bad_chars:
                shown = ', '.join(repr(c) for c in bad_chars)
                issues.append(f'{raw}: forbidden Windows character(s) {shown} in {comp!r}')

            if comp.endswith(' ') or comp.endswith('.'):
                issues.append(f'{raw}: trailing dot or space in path component {comp!r}')

            # Windows strips trailing spaces/dots and checks the stem before the first dot.
            stem = comp.split('.', 1)[0].rstrip(' ').upper()
            if stem in RESERVED_BASENAMES:
                issues.append(f'{raw}: reserved Windows device name {stem!r} in {comp!r}')

    for lower, originals in sorted(by_lower.items()):
        if len(originals) > 1:
            joined = ', '.join(sorted(originals))
            issues.append(f'case-insensitive path collision: {joined}')

    for prefix_key, spellings in sorted(dir_spellings.items()):
        if len(spellings) > 1:
            joined = ', '.join(sorted(spellings))
            issues.append(f'case-insensitive directory collision: {joined}')
        if prefix_key in by_lower:
            joined = ', '.join(sorted(set(by_lower[prefix_key]) | spellings))
            issues.append(f'case-insensitive file/directory collision: {joined}')

    return sorted(issues)


def git_paths(root: Path) -> list[str]:
    res = subprocess.run(
        ['git', 'ls-files', '-z'],
        cwd=root,
        capture_output=True,
        check=True,
    )
    return [p for p in res.stdout.decode('utf-8', 'surrogateescape').split('\0') if p]


def main(argv: list[str]) -> int:
    if len(argv) > 1 or any(a.startswith('-') for a in argv):
        print(__doc__, file=sys.stderr)
        return 2
    root = Path(argv[0] if argv else HERE.parents[2]).resolve()
    paths = git_paths(root)
    issues = check_paths(paths)
    if issues:
        for line in issues:
            print(line)
        return 1
    print(f'OK: {len(paths)} tracked paths are Windows- and case-safe')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
