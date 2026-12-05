#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/check-docs.py on small trees (test ci_check_docs): a tree that is in order passes, and each change
that lets the documentation and the declarations drift apart gives the failure that names it. Prints OK, or
each case that differs."""
import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
CHECK = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'check-docs.py')

SHARED = '''(defparameter *shared-options*
  '((:flag "--headless" *opt-headless* "no window")
    (:number "--frames" *opt-frames* "N" "stop after N frames")
    (:setting "--fs-root" "FS_ROOT" "DIR" "the root")
    (:flag "--help" *opt-help* "this text")))
(defparameter *shared-settings*
  '((:env "AUDIO" "none" "none: no audio")))   ; a comment with (:flag "--not-an-option" x "y")
(defun say-run-mode ()
  (host-write-string "; time paced") (host-write-string "; time deterministic")
  (host-write-string "; guest threads on host threads")
  (host-write-string "; guest threads on the deterministic scheduler"))
'''
MAIN = '''(define-machine-options "IMAGE: a disc"
  (:path "--bios" *opt-bios* "FILE" "a BIOS image")
  (:number "--cpi" *opt-cpi* "N" "cycles (default 2)" :range (1 64))
  (:env "AA_RECORD" "FILE" "a record"))
'''
RESOLUTE = '''const char *a = getenv(CTIL_ENV("FS_ROOT")), *b = getenv(CTIL_ENV("AUDIO"));
const char *c = getenv(CTIL_ENV("AA_RECORD"));
'''
RUN = '''# Running

A run says `run: machine aa, mode hle; time paced; guest threads on host threads`, or
`time deterministic` and `guest threads on the deterministic scheduler`.

<!-- modes -->
| Machine | Modes |
|---|---|
| `aa` | `hle`, `lle` |
| `bb` | `hle` |

<!-- options: shared -->
| Option | Default | |
|---|---|---|
| `--headless` | off | no window |
| `--frames N` | 0: no limit | stop after N frames |
| `--fs-root DIR` | `./kit-fs` | the root |
| `--help` | off | this text |

<!-- options: aa -->
| Option | Default | |
|---|---|---|
| `--bios FILE` | the HLE BIOS | a BIOS image |
| `--cpi N` | 2 | cycles, as in `--cpi 4` |

<!-- settings -->
| Variable | Option | |
|---|---|---|
| `KIT_FS_ROOT` | `--fs-root` | the root |
| `KIT_AUDIO` | | `none`: no audio |
| `KIT_AA_RECORD` | | a record |

```sh
cmake --build build --target kit
build/kit --headless --frames 3 game.iso
```

```
$ build/kit --bioses x game.iso
kit: unknown option --bioses (did you mean --bios?); kit --help lists the options
```

See [the other one](other.md#a-section) and [the machine](../src/sys/aa/README.md).
'''
HELP = '''usage: kit [options] IMAGE
this build: machine aa, mode hle (the build's, -DXSPE_MODE; the machine's modes: hle, lle)
options of every machine:
  --headless             no window
  --frames N             stop after N frames
  --fs-root DIR          the root [KIT_FS_ROOT]
  --help                 this text
options of this machine:
  --bios FILE            a BIOS image
  --cpi N                cycles (default 2)
settings with no option (environment variables; an option's is named in [ ]):
  KIT_AUDIO none         none: no audio
  KIT_AA_RECORD FILE     a record
'''
FILES = {
    'src/run/machine.lisp': SHARED,
    'src/sys/aa/main.lisp': MAIN,
    'src/sys/aa/machine.cmake': 'set(XSPE_MACHINE_MODES hle lle)\n',
    'src/sys/aa/README.md': '# aa\n\nRun it with `--bios FILE`.\n',
    'src/sys/bb/main.lisp': '(define-machine-options "IMAGE: a folder")\n',
    'src/sys/bb/machine.cmake': '# no modes set: hle\n',
    'tools/ctil/resolute/unix/unix.c': RESOLUTE,
    'docs/run.md': RUN,
    'docs/other.md': '# Other\n\n## A section\n\ntext\n',
    'README.md': '# x\n\n[run](docs/run.md) [other](docs/other.md)\n',
}
LONG = '# Long\n\n## One\n\n## Two\n\n### Two a\n\n' + 'line\n\n' * 60

# CASE: name, {file: (old, new) or new text or None to remove}, the text one failure line must hold ('' for none),
# and whether the failures are that one alone
CASES = [
    ('a tree in order', {}, ''),
    (
        'an option with no row',
        {'src/sys/aa/main.lisp': ('(:env "AA_RECORD"', '(:flag "--exe" *opt-exe* "an EXE")\n  (:env "AA_RECORD"')},
        'src/sys/aa/main.lisp:4: --exe has no row in docs/run.md\'s table under <!-- options: aa -->',
    ),
    (
        'a shared option with no row',
        {'src/run/machine.lisp': ('(:number "--frames"', '(:flag "--shot" *opt-shot* "a shot")\n    (:number "--frames"')},
        'src/run/machine.lisp:3: --shot has no row in docs/run.md\'s table under <!-- options: shared -->',
    ),
    (
        'a row of an option that is gone',
        {'src/sys/aa/main.lisp': ('  (:number "--cpi" *opt-cpi* "N" "cycles (default 2)" :range (1 64))\n', '')},
        'docs/run.md:24: --cpi is not an option src/sys/aa/main.lisp declares: no machine does',
    ),
    (
        'a row in the wrong table',
        {'docs/run.md': ('| `--headless` | off | no window |\n', '| `--headless` | off | no window |\n| `--bios FILE` | x | y |\n')},
        'docs/run.md:16: --bios is not an option src/run/machine.lisp declares; src/sys/aa/main.lisp declares it',
    ),
    (
        'a row with no default',
        {'docs/run.md': ('| `--frames N` | 0: no limit |', '| `--frames N` | |')},
        'docs/run.md:16: --frames: the Default cell is empty (a flag\'s is off)',
    ),
    (
        'a table of a machine with no option',
        {'docs/run.md': ('<!-- settings -->', '<!-- options: bb -->\n| Option | Default | |\n|---|---|---|\n\n<!-- settings -->')},
        'docs/run.md:26: <!-- options: bb -->: src/sys/bb/main.lisp declares no option (define-machine-options)',
    ),
    (
        'a machine\'s table gone',
        {'docs/run.md': ('<!-- options: aa -->', '<!-- options aa -->')},
        'docs/run.md: no table under <!-- options: aa --> for the 2 options src/sys/aa/main.lisp declares (--bios, --cpi)',
    ),
    (
        'a setting read and not declared',
        {'tools/ctil/resolute/unix/unix.c': RESOLUTE + 'const char *d = getenv(CTIL_ENV("NEW_ONE"));\n'},
        'tools/ctil/resolute/unix/unix.c:3: KIT_NEW_ONE is read here and no machine declares it',
    ),
    (
        'a setting declared and not read',
        {'tools/ctil/resolute/unix/unix.c': ('const char *c = getenv(CTIL_ENV("AA_RECORD"));\n', '')},
        'src/sys/aa/main.lisp:4: the setting AA_RECORD is declared and no resolute reads it (CTIL_ENV("AA_RECORD"))',
    ),
    (
        'a setting with no row',
        {'docs/run.md': ('| `KIT_AUDIO` | | `none`: no audio |\n', '')},
        'src/run/machine.lisp:7: KIT_AUDIO has no row in docs/run.md\'s table under <!-- settings -->',
    ),
    (
        'a setting\'s row with the wrong option',
        {'docs/run.md': ('| `KIT_FS_ROOT` | `--fs-root` |', '| `KIT_FS_ROOT` | `--root` |')},
        'docs/run.md:29: KIT_FS_ROOT: the Option cell says --root, and src/run/machine.lisp declares --fs-root',
    ),
    (
        'a row of a setting that is gone',
        {'docs/run.md': ('| `KIT_AA_RECORD` | | a record |', '| `KIT_AA_RECORD` | | a record |\n| `KIT_OLD` | | gone |')},
        'docs/run.md:32: KIT_OLD is not a setting any machine declares',
    ),
    (
        'a machine with a mode more',
        {'src/sys/bb/machine.cmake': 'set(XSPE_MACHINE_MODES hle mle)\n'},
        'docs/run.md:10: bb: the Modes cell says hle, and src/sys/bb/machine.cmake sets hle, mle (the first is the default)',
    ),
    (
        'a machine with no modes row',
        {'docs/run.md': ('| `bb` | `hle` |\n', '')},
        'src/sys/bb/machine.cmake: the machine has no row in docs/run.md\'s table under <!-- modes --> (hle)',
    ),
    (
        'the run line\'s words changed in the code',
        {'src/run/machine.lisp': ('"; time paced"', '"; time real"')},
        'src/run/machine.lisp: does not say "time paced", which a run\'s first line is made of (RUN_WORDS)',
    ),
    (
        'the run line\'s words gone from the document',
        {'docs/run.md': ('`guest threads on the deterministic scheduler`', '`the deterministic scheduler`')},
        'docs/run.md: does not say "guest threads on the deterministic scheduler", as a run\'s first line does',
    ),
    (
        'an option no machine has in a command',
        {'docs/run.md': ('build/kit --headless --frames 3 game.iso', 'build/kit --headles --frames 3 game.iso')},
        'docs/run.md:35: --headles is not an option any machine declares',
    ),
    (
        'an option no machine has in a code span',
        {'src/sys/aa/README.md': '# aa\n\nRun it with `--bioses FILE`.\n'},
        'src/sys/aa/README.md:3: --bioses is not an option any machine declares',
    ),
    (
        'a link to a file that is gone',
        {'docs/other.md': None, 'README.md': '# x\n\n[run](docs/run.md)\n'},
        'docs/run.md:43: other.md#a-section: other.md is not there',
    ),
    (
        'a link to a heading that is gone',
        {'docs/other.md': '# Other\n\n## Another section\n\ntext\n'},
        'docs/run.md:43: other.md#a-section: docs/other.md has no heading or name with the anchor #a-section',
    ),
    (
        'a long document with no index',
        {'docs/other.md': LONG + '\n## A section\n'},
        'docs/other.md: over 100 lines with 3 or more sections and no ## Index: run tools/ci/check-docs.py --index',
    ),
    (
        'a document the front page does not link',
        {'docs/new.md': '# New\n'},
        'README.md: does not link docs/new.md',
    ),
]

KIT_CASES = [
    ('a binary whose --help is documented', HELP, ''),
    (
        'a binary with an option that has no row',
        HELP.replace('  --cpi N ', '  --exe                  an EXE\n  --cpi N '),
        '--help lists --exe, which has no row in docs/run.md under <!-- options: shared --> or aa',
    ),
    (
        'a binary with a setting that has no row',
        HELP + '  KIT_NEW_ONE X          new\n',
        '--help lists KIT_NEW_ONE, which has no row in docs/run.md under <!-- settings -->',
    ),
    (
        'a binary without a shared option',
        HELP.replace('  --headless             no window\n', ''),
        'docs/run.md: --headless is in the shared table and',
    ),
    (
        'a binary that does not say its build',
        HELP.replace('this build: machine aa, mode hle', 'machine aa'),
        '--help has no line "this build: machine aa, mode ..."',
    ),
]


def make(root, changes):
    files = dict(FILES)
    for name, change in changes.items():
        if change is None:
            del files[name]
        elif isinstance(change, tuple):
            if change[0] not in files[name]:
                raise SystemExit(f'test-check-docs: {name} has no "{change[0]}" to change')
            files[name] = files[name].replace(change[0], change[1])
        else:
            files[name] = change
    for name, text in files.items():
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')


def run(root, *more):
    done = subprocess.run([sys.executable, CHECK, '--root', str(root), *more], capture_output=True, text=True)
    return done.returncode, [line for line in done.stdout.split('\n') if line]


def verdict(name, want, rc, lines):
    """'' when the check said what the case wants, else what differs"""
    if not want:
        return '' if rc == 0 and not lines else f'{name}: wanted no failure, got (exit {rc}): {lines}'
    if rc != 1 or len(lines) != 1 or want not in lines[0]:
        return f'{name}: wanted the one failure "...{want}..." and exit 1, got (exit {rc}): {lines}'
    return ''


def main():
    bad = []
    for name, changes, want in CASES:
        with tempfile.TemporaryDirectory() as d:
            make(Path(d), changes)
            bad.append(verdict(name, want, *run(Path(d))))
    # --index writes the index a long document lacks, and the check then passes
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        make(root, {'docs/other.md': LONG + '\n## A section\n'})
        run(root, '--index')
        text = (root / 'docs/other.md').read_text(encoding='utf-8')
        want = '# Long\n\n## Index\n\n* [One](#one)\n* [Two](#two)\n  * [Two a](#two-a)\n* [A section](#a-section)\n\n## One\n'
        if not text.startswith(want):
            bad.append(f'--index: the document starts {text[:120]!r}, not {want!r}')
        bad.append(verdict('after --index', '', *run(root)))
    for name, text, want in KIT_CASES:
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            make(root, {})
            kit = root / 'kit'
            (root / 'help.txt').write_text(text, encoding='utf-8')
            kit.write_text(f'#!/bin/sh\ncat "{root}/help.txt"\n', encoding='utf-8')
            kit.chmod(kit.stat().st_mode | stat.S_IXUSR)
            bad.append(verdict(name, want, *run(root, '--kit', str(kit), '--machine', 'aa')))
    bad = [b for b in bad if b]
    for b in bad:
        print(b)
    if bad:
        return 1
    print(f'OK: {len(CASES)} trees, --index, {len(KIT_CASES)} binaries')
    return 0


if __name__ == '__main__':
    sys.exit(main())
