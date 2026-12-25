#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/check-paths.py self-tests (test ci_check_paths): valid paths pass, while reserved Windows
device names, forbidden characters, trailing dots/spaces, and case-insensitive file/directory collisions
are refused. Prints OK, or each failing case."""

import importlib.util
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

CHECK_PATH = Path(__file__).resolve().parent / 'check-paths.py'
spec = importlib.util.spec_from_file_location('check_paths_mod', CHECK_PATH)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

bad = []


def check_list(name, paths, want_bad, want_substrings=()):
    issues = mod.check_paths(paths)
    got_bad = bool(issues)
    joined = '\n'.join(issues)
    if got_bad != want_bad or any(w not in joined for w in want_substrings):
        bad.append(f'{name}: got {issues!r} (want_bad={want_bad}, want={want_substrings!r})')


# Valid paths
check_list('valid normal paths', [
    'README.md',
    'src/os/dos/console.lisp',
    'src/os/dos/con_io.lisp',
    'src/isa/arm/a64/enc.lisp',
    'tools/ci/check-paths.py',
    'docs/plan.md',
    '.github/workflows/ci-sync.yml',
    'src/dev/com10.lisp',
    'src/dev/lpt10.lisp',
    'src/dev/auxdev.lisp',
    'src/dev/null.lisp',
    'src/dev/prn0.lisp',
], False)

# Windows reserved device names (files and directories, with extensions, mixed case, superscripts)
check_list('reserved con.lisp', ['src/os/dos/con.lisp'], True, ['src/os/dos/con.lisp', "reserved Windows device name 'CON'"])
check_list('reserved NUL.txt', ['foo/NUL.txt'], True, ['foo/NUL.txt', "reserved Windows device name 'NUL'"])
check_list('reserved dir com1', ['a/com1/b.lisp'], True, ['a/com1/b.lisp', "reserved Windows device name 'COM1'"])
check_list('reserved PRN bare', ['PRN'], True, ['PRN', "reserved Windows device name 'PRN'"])
check_list('reserved AUX multi-dot', ['dir/aux.tar.gz'], True, ['dir/aux.tar.gz', "reserved Windows device name 'AUX'"])
check_list('reserved LPT9', ['src/Lpt9.c'], True, ['src/Lpt9.c', "reserved Windows device name 'LPT9'"])
check_list('reserved COM0', ['src/com0.h'], True, ['src/com0.h', "reserved Windows device name 'COM0'"])
check_list('reserved LPT0', ['src/lpt0.h'], True, ['src/lpt0.h', "reserved Windows device name 'LPT0'"])
check_list('reserved superscript COM1', ['src/com\u00b9.txt'], True, ["reserved Windows device name 'COM\u00b9'"])

# Forbidden characters and control chars
for ch in '<>:"\\|?*':
    check_list(f'forbidden {ch!r}', [f'src/a{ch}b.lisp'], True, ['forbidden Windows character'])
check_list('control char tab', ['src/a\tb.lisp'], True, ['forbidden Windows character'])
check_list('control char 0x01', ['src/a\x01b.lisp'], True, ['forbidden Windows character'])

# Trailing space or dot
check_list('trailing space file', ['a/b '], True, ['trailing dot or space'])
check_list('trailing dot file', ['a/b.'], True, ['trailing dot or space'])
check_list('trailing space dir', ['a /b.lisp'], True, ['trailing dot or space'])
check_list('trailing dot dir', ['a./b.lisp'], True, ['trailing dot or space'])

# Case-insensitive collisions (file, directory, and file/directory)
check_list('case file collision', ['src/Foo.c', 'src/foo.c'], True, ['case-insensitive path collision', 'src/Foo.c', 'src/foo.c'])
check_list('case dir collision', ['Src/a.c', 'src/b.c'], True, ['case-insensitive directory collision', 'Src', 'src'])
check_list('case file/dir collision', ['src/foo', 'src/Foo/bar.c'], True, ['case-insensitive file/directory collision', 'src/Foo', 'src/foo'])

# End-to-end CLI on temporary git repos (valid and invalid)
where = tempfile.mkdtemp(prefix='check-paths-')
try:
    good = Path(where) / 'good'
    subprocess.run(['git', 'init', '-q', str(good)], check=True)
    (good / 'src/os/dos').mkdir(parents=True)
    (good / 'src/os/dos/console.lisp').write_text(';;;; ok\n', encoding='utf-8')
    subprocess.run(['git', '-C', str(good), 'add', '-A'], check=True)
    r = subprocess.run([sys.executable, '-B', str(CHECK_PATH), str(good)], capture_output=True, text=True)
    if r.returncode != 0 or 'OK: 1 tracked paths' not in r.stdout:
        bad.append(f'cli good repo: exit {r.returncode}, out={r.stdout + r.stderr!r}')

    # Stage problematic paths in git index without needing OS filesystem support for every edge case
    evil = Path(where) / 'evil'
    subprocess.run(['git', 'init', '-q', str(evil)], check=True)
    blob = subprocess.check_output(
        ['git', '-C', str(evil), 'hash-object', '-w', '--stdin'],
        input=b';;;; x\n',
    ).decode().strip()
    for p in ('src/os/dos/con.lisp', 'src/Foo.c', 'src/foo.c', 'a/b '):
        subprocess.run(['git', '-C', str(evil), 'update-index', '--add', '--cacheinfo', '100644', blob, p], check=True)
    r = subprocess.run([sys.executable, '-B', str(CHECK_PATH), str(evil)], capture_output=True, text=True)
    out = r.stdout + r.stderr
    if r.returncode != 1 or 'src/os/dos/con.lisp' not in out or 'case-insensitive path collision' not in out or 'trailing dot or space' not in out:
        bad.append(f'cli evil repo: exit {r.returncode}, out={out!r}')
finally:
    shutil.rmtree(where)

print('\n'.join(bad) if bad else 'OK')
sys.exit(1 if bad else 0)
