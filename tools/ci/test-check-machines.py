#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Self-test for ctil --check and tools/ci/check-machines.py."""

import argparse
import importlib.util
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CORE_FILES = (
    'src/core/package.lisp',
    'src/core/types.lisp',
    'src/core/bits.lisp',
    'src/core/host.lisp',
)


def run_check(ctil: Path, files: list[Path], cache: Path | None = None):
    cmd = [str(ctil), '--check']
    if cache is not None:
        cmd.extend(['--cache', str(cache)])
    cmd.extend(str(f) for f in files)
    return subprocess.run(cmd, capture_output=True, text=True, timeout=30)


NAMES_LISP = """(in-package :core)
(defmacro un-test-call (x) `(un-test-gone-in-macro ,x))
(defmacro un-test-symbol-only (x) (if (symbolp x) x (error "UN-TEST-SYMBOL-ONLY wants a symbol")))
(defun un-test-direct (x) (un-test-gone x))
(defun un-test-by-macro (x) (un-test-call x))
(defun un-test-by-name (xs) (mapcar #'un-test-gone-function xs))
(defun un-test-refused (x) (un-test-symbol-only (car x)))
(defun un-test-after-refused (x) (un-test-gone-after x))
(defun un-test-listed (x) (un-test-gone-listed x))
(defun un-test-guarded (x) (when (fboundp 'un-test-guarded-name) (un-test-guarded-name x)))
(defun un-test-local (x) (labels ((a (y) (b y)) (b (y) (car y))) (a x)))
(defun un-test-scope (x) (labels ((un-test-inner (y) (car y))) (un-test-inner x)) (un-test-inner x))
(defun un-test-macrolet (x) (macrolet ((m (y) `(car ,y))) (m x)))
(defun un-test-template (x) `(un-test-not-a-call ,(car x)))
(defun un-test-dead (x) (cond (t (car x)) (0)))
(defun un-test-left-out (x) (un-test-defined-elsewhere x))
(defun un-test-long (x) (cond CLAUSES (t (un-test-gone-far x))))
""".replace('CLAUSES', ' '.join(f'((eql x {k}) {k})' for k in range(4000)))
NAMES_WANTED = {
    ('UN-TEST-GONE', 'UN-TEST-DIRECT'),
    ('UN-TEST-GONE-IN-MACRO', 'UN-TEST-BY-MACRO'),
    ('UN-TEST-GONE-FUNCTION', 'UN-TEST-BY-NAME'),
    ('UN-TEST-GONE-AFTER', 'UN-TEST-AFTER-REFUSED'),
    ('UN-TEST-GONE-LISTED', 'UN-TEST-LISTED'),
    ('UN-TEST-INNER', 'UN-TEST-SCOPE'),
    ('UN-TEST-GONE-FAR', 'UN-TEST-LONG'),
}


def check_names(ctil: Path, core, td: Path) -> str:
    """'' when check-machines.py's names_of says of NAMES_LISP what it should, else what differs"""
    spec = importlib.util.spec_from_file_location('check_machines', ROOT / 'tools/ci/check-machines.py')
    cm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cm)
    lisp, left_out = td / 'names-test.lisp', td / 'left-out.lisp'
    lisp.write_text(NAMES_LISP, encoding='utf-8')
    left_out.write_text('(in-package :core)\n(defun un-test-defined-elsewhere (x) x)\n', encoding='utf-8')
    missed, refused = cm.names_of(ctil, ROOT, td, [*core, lisp], [left_out], 60)
    ours = {m for m in missed if m[1].startswith('UN-TEST-')}
    if ours != NAMES_WANTED:
        return f'missing {sorted(NAMES_WANTED - ours)}, too many {sorted(ours - NAMES_WANTED)}'
    if [f for f, _ in refused] != ['UN-TEST-REFUSED'] or 'wants a symbol' not in refused[0][1]:
        return f'the refused forms are {refused}'
    (td / 'tools/ci').mkdir(parents=True)
    (td / cm.NAMES_OK).write_text('# why\nA B a reason of words\n', encoding='utf-8')
    if cm.names_ok(td) != {('A', 'B'): 'a reason of words'}:
        return f'the list reads as {cm.names_ok(td)}'
    (td / cm.NAMES_OK).write_text('A B\n', encoding='utf-8')
    try:
        cm.names_ok(td)
    except ValueError:
        return ''
    return 'a line of the list with no reason is taken'


# three machines of small files, two by names that DEFAULT_CASES has:
# - psp is in three modes, two named by a list(APPEND), and its lle has a card of its own; the lle has a type that no run
#   time holds, which only a case of that mode can see. DEFAULT_CASES has psp interpreted with vk and recompiled with sw,
#   and neither is its hle as a build is, so that is a case;
# - gc is in one mode, which DEFAULT_CASES has as a build is: no case;
# - bb/cc takes a card by itself that is not its first, and its entry calls what only the recompiler's file defines.
MODES_TREE = {
    'src/files.cmake': '''include("${SRC}/src/core/list.cmake")
include("${SRC}/src/sys/${XSPE_MACHINE}/machine.cmake")
if(NOT DEFINED XSPE_MACHINE_INTERP AND NOT XSPE_MACHINE_REC_PAIRS)
    set(XSPE_MACHINE_INTERP ON)
endif()
if(NOT XSPE_MODE)
    list(GET XSPE_MACHINE_MODES 0 XSPE_MODE)
endif()
set(XSPE_LISP ${CORE_LISP})
if(NOT XSPE_MACHINE_INTERP)
    list(APPEND XSPE_LISP ${SRC}/src/isel/recplans.lisp)
endif()
set(XSPE_MAIN ${SRC}/src/sys/${XSPE_MACHINE}/${XSPE_MODE}.lisp)
''',
    'src/sys/psp/machine.cmake': '''set(XSPE_MACHINE_MODES hle)
list(APPEND XSPE_MACHINE_MODES mle lle)
set(XSPE_MACHINE_GPUS vk sw)
if(XSPE_MODE STREQUAL "lle")
    set(XSPE_MACHINE_GPUS sw)
endif()
''',
    'src/sys/gc/machine.cmake': 'set(XSPE_MACHINE_MODES hle)\n',
    'src/sys/bb/cc/machine.cmake': '''set(XSPE_MACHINE_MODES mle)
set(XSPE_MACHINE_GPUS vk sw)
set(XSPE_MACHINE_AUTO_GPUS sw)
set(XSPE_MACHINE_REC_PAIRS aabb)
''',
    'src/sys/psp/hle.lisp': '(in-package :core)\n(define-entry main "main" () (wrap 32 1))\n',
    'src/sys/psp/mle.lisp': '(in-package :core)\n(define-entry main "main" () (wrap 32 3))\n',
    'src/sys/psp/lle.lisp': '(in-package :core)\n(define-entry main "main" () (let ((x 0)) (declare (type i64 x)) (wrap 32 x)))\n',
    'src/sys/bb/cc/mle.lisp': '(in-package :core)\n(define-entry main "main" () (wrap 32 (only-recompiled)))\n',
    'src/isel/recplans.lisp': '(in-package :core)\n(defun only-recompiled () 2)\n',
    'src/hostisa/body.lisp': '(in-package :core)\n',
    'src/hostisa/platform/unixbody.lisp': '(in-package :core)\n',
    'src/hostisa/gpu/vkbody.lisp': '(in-package :core)\n',
    'tools/ci/sample-plans.lisp': '(defpackage :isel (:use :cl))\n',
    'tools/ci/undefined-names-ok.txt': '',
}
# with the two files whose functions CORE_FILES call: such a case walks every function
MODES_CORE = (*CORE_FILES, 'src/core/refusal.lisp', 'src/core/worker.lisp')
MODES_SHARED = ('cmake/gpudefault.cmake', 'cmake/costauto.cmake', 'tools/ci/undefined-names.lisp', *MODES_CORE)


def check_modes(ctil: Path, td: Path) -> str:
    """'' when --which modes checks each mode that a machine.cmake sets, with the card it takes there, else what it did"""
    root = td / 'modes'
    for f, text in MODES_TREE.items():
        (root / f).parent.mkdir(parents=True, exist_ok=True)
        (root / f).write_text(text, encoding='utf-8')
    for f in MODES_SHARED:
        (root / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / f, root / f)
    (root / 'src/core/list.cmake').write_text(f'set(CORE_LISP {" ".join("${SRC}/" + f for f in MODES_CORE)})\n', encoding='utf-8')

    def run(*args):
        cmd = [sys.executable, str(ROOT / 'tools/ci/check-machines.py'), '--ctil', str(ctil), '--root', str(root), '--which', 'modes']
        r = subprocess.run([*cmd, *args], cwd=str(td), capture_output=True, text=True, timeout=120)
        cases = [' '.join(line.split()[:3]) for line in r.stdout.splitlines() if line.startswith(('PASS', 'FAIL'))]
        return r.returncode, sorted(cases), r.stdout + r.stderr

    rc, cases, said = run('--root', str(td / 'nothing'))
    if rc != 1 or 'no machine.cmake under' not in said:
        return f'a tree without a machine (rc={rc}): {said}'
    red = 'FAIL psp gpu=sw+lle+default'
    green = ['PASS bb/cc gpu=sw+mle+default', 'PASS psp gpu=vk+hle+default', 'PASS psp gpu=vk+mle+default']
    rc, cases, said = run()
    if rc != 1 or cases != [red, *green] or 'no fixed-width runtime representation' not in said:
        return f'every mode (rc={rc}): {said}'
    parts = [run('--part', p) for p in ('1/2', '2/2')]
    if sorted(parts[0][1] + parts[1][1]) != [red, *green] or not parts[0][1] or not parts[1][1]:
        return f'two parts: {parts}'
    (root / 'src/sys/psp/lle.lisp').write_text(MODES_TREE['src/sys/psp/hle.lisp'], encoding='utf-8')
    rc, cases, said = run()
    if rc != 0 or cases != sorted([red.replace('FAIL', 'PASS'), *green]):
        return f'the mode mended (rc={rc}): {said}'
    (root / 'src/sys/bb/cc/machine.cmake').write_text('message(FATAL_ERROR "bb/cc names no mode")\n', encoding='utf-8')
    rc, cases, said = run()
    if rc != 1 or 'FAIL check-machines: bb/cc: ' not in said or 'bb/cc names no mode' not in said:
        return f'a machine whose description does not load (rc={rc}): {said}'
    return ''


def main() -> int:
    ap = argparse.ArgumentParser(description='Self-test for ctil --check')
    ap.add_argument('ctil', type=Path, help='Path to ctil binary')
    args = ap.parse_args()

    ctil = args.ctil.resolve()
    core = [ROOT / p for p in CORE_FILES]

    with tempfile.TemporaryDirectory(prefix='xspe-test-check-machines-') as td:
        td_path = Path(td)
        cache = td_path / 'cache'
        cache.mkdir()

        # 1. Valid entry with fixed-width runtime types passes (and caches cleanly).
        ok_file = td_path / 'ok.lisp'
        ok_file.write_text(
            '(in-package :core)\n'
            '(defun add-u64 (a b)\n'
            '  (declare (type u64 a b))\n'
            '  (wrap 64 (+ a b)))\n'
            '(define-entry main "main" ()\n'
            '  (wrap 32 (add-u64 1 2)))\n',
            encoding='utf-8',
        )
        r = run_check(ctil, core + [ok_file], cache=cache)
        if r.returncode != 0:
            print(f'FAIL: valid file rejected: {r.stderr}', file=sys.stderr)
            return 1
        r2 = run_check(ctil, core + [ok_file], cache=cache)
        if r2.returncode != 0:
            print(f'FAIL: cached valid file rejected: {r2.stderr}', file=sys.stderr)
            return 1

        # 2. Invalid runtime type `(type i64 ...)` (regression from #2453) must fail.
        bad_type = td_path / 'bad_type.lisp'
        bad_type.write_text(
            '(in-package :core)\n'
            '(defun bad-i64 (a)\n'
            '  (declare (type u64 a))\n'
            '  (let ((x a))\n'
            '    (declare (type i64 x))\n'
            '    x))\n'
            '(define-entry main "main" ()\n'
            '  (wrap 32 (bad-i64 0)))\n',
            encoding='utf-8',
        )
        r = run_check(ctil, core + [bad_type], cache=cache)
        if r.returncode == 0 or 'no fixed-width runtime representation' not in (r.stderr or ''):
            print(f'FAIL: invalid (type i64) not caught (rc={r.returncode}): {r.stderr}', file=sys.stderr)
            return 1

        # 3. Missing package reference must fail.
        bad_pkg = td_path / 'bad_pkg.lisp'
        bad_pkg.write_text(
            '(in-package :core)\n'
            '(defun bad-pkg () (no.such.pkg:missing-fn 1))\n'
            '(define-entry main "main" () (bad-pkg))\n',
            encoding='utf-8',
        )
        r = run_check(ctil, core + [bad_pkg], cache=cache)
        if r.returncode == 0 or 'no package' not in (r.stderr or '').lower():
            print(f'FAIL: missing package not caught (rc={r.returncode}): {r.stderr}', file=sys.stderr)
            return 1

        # 4. Syntax error must fail.
        bad_syn = td_path / 'bad_syn.lisp'
        bad_syn.write_text('(in-package :core)\n(defun broken (x)\n', encoding='utf-8')
        r = run_check(ctil, core + [bad_syn], cache=cache)
        if r.returncode == 0:
            print('FAIL: syntax error not caught', file=sys.stderr)
            return 1

        # 4b. --names: a small tree with one name defined nowhere, one that a macro's expansion calls, a macro that
        # refuses its form, and what is no miss: a guard, a local function, a local macro, a template, a dead branch.
        err = check_names(ctil, core, td_path)
        if err:
            print(f'FAIL: --names: {err}', file=sys.stderr)
            return 1

        # 4c. The modes and cards that the machines' own files name are cases, one a mode, whole and in parts.
        err = check_modes(ctil, td_path)
        if err:
            print(f'FAIL: --which modes: {err}', file=sys.stderr)
            return 1

        # 5. Parallel check-machines jobs isolate CMAKE_BINARY_DIR and never dirty CWD with gen/.
        iso_cwd = td_path / 'cwd'
        iso_cwd.mkdir()
        iso_work = td_path / 'work'
        r = subprocess.run(
            [
                sys.executable,
                str(ROOT / 'tools/ci/check-machines.py'),
                '--ctil',
                str(ctil),
                '--root',
                str(ROOT),
                '--work-dir',
                str(iso_work),
                '--cache',
                str(cache),
                '--jobs',
                '2',
                'ps3:vk',
                'ps3:sw',
            ],
            cwd=str(iso_cwd),
            capture_output=True,
            text=True,
            timeout=90,
        )
        if r.returncode != 0:
            print(f'FAIL: parallel check-machines failed (rc={r.returncode}): {r.stdout}\n{r.stderr}', file=sys.stderr)
            return 1
        if (iso_cwd / 'gen').exists():
            print(f'FAIL: check-machines polluted CWD with {iso_cwd / "gen"}', file=sys.stderr)
            return 1

    print('OK: ctil --check and check-machines.py pass (cold+cached, i64/pkg/syntax checks, isolated per-job bindir)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
