#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Synthetic workspace tests for 1-level + 2-level src/sys/ layout and src/os/ layers (test ci_sys_layout).

Exercises:
  1. cmake/machine.cmake resolution (1-level, 2-level, unique short alias, ambiguous alias
     rejection, 3-level/traversal rejection, xspe_discover_machines, xspe_os_dir, xspe_area_added).
  2. tools/ci/check-sys.py layout and src/os/ validation (mixed 1-level + 2-level + src/os/,
     family containers not flagged as skeletons, empty skeletons rejected, 3-level nesting
     rejected, unqualified duplicate board names rejected, src/os/ README and boundary checks).
  3. tools/ci/check-docs.py 2-level machine + short alias + src/os/ validation.
  4. tools/ci/suite-set.py area-rule fallback for 2-level machines, short aliases, and src/os/.
"""
import importlib.util
import os
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
CI_DIR = Path(__file__).resolve().parent
REPO_ROOT = CI_DIR.parents[1]
MACHINE_CMAKE = REPO_ROOT / 'cmake' / 'machine.cmake'
CHECK_SYS = CI_DIR / 'check-sys.py'
CHECK_DOCS = CI_DIR / 'check-docs.py'
SUITE_SET = CI_DIR / 'suite-set.py'


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, str(path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


check_sys = load_module('check_sys', CHECK_SYS)
suite_set = load_module('suite_set', SUITE_SET)


def write_tree(root, files):
    for rel, content in files.items():
        p = root / rel
        if content is None:
            p.mkdir(parents=True, exist_ok=True)
        else:
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(content, encoding='utf-8')


def run_cmake_probe(cmake_exe, script_body):
    with tempfile.NamedTemporaryFile('w', suffix='.cmake', delete=False, encoding='utf-8') as f:
        f.write(script_body)
        script_path = Path(f.name)
    try:
        done = subprocess.run(
            [cmake_exe, '-P', str(script_path)],
            capture_output=True,
            text=True,
            timeout=30,
        )
        return done.returncode, done.stdout + done.stderr
    finally:
        script_path.unlink(missing_ok=True)


def parse_kv(output):
    out = {}
    for line in output.splitlines():
        if line.startswith('KV:'):
            k, _, v = line[3:].partition('=')
            out[k] = v
    return out


def test_cmake_machine(cmake_exe, bad):
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        write_tree(
            root,
            {
                'src/sys/foo/machine.cmake': 'set(XSPE_MACHINE_CPU foo0)\n',
                'src/sys/mac/quadra800/machine.cmake': 'set(XSPE_MACHINE_CPU m68040)\n',
                'src/sys/famA/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
                'src/sys/famB/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
                'src/os/README.md': '# OS layers\n',
                'src/os/horizon/README.md': '# Horizon\n',
            },
        )
        sys_dir = (root / 'src' / 'sys').as_posix()
        os_dir = (root / 'src' / 'os').as_posix()
        mod_path = MACHINE_CMAKE.as_posix()

        def resolve(spec):
            return run_cmake_probe(
                cmake_exe,
                f'include("{mod_path}")\n'
                f'xspe_resolve_machine("{sys_dir}" "{spec}")\n'
                'message("KV:PATH=${XSPE_MACHINE_PATH}")\n'
                'message("KV:DIR=${XSPE_MACHINE_DIR}")\n'
                'message("KV:CMAKE=${XSPE_MACHINE_CMAKE}")\n'
                'message("KV:ID=${XSPE_MACHINE_ID}")\n'
                'message("KV:FAMILY=${XSPE_MACHINE_FAMILY}")\n'
                'message("KV:BOARD=${XSPE_MACHINE_BOARD}")\n'
                'message("KV:ALIAS=${XSPE_MACHINE_ALIAS}")\n',
            )

        # 1. 1-level direct match
        rc, out = resolve('foo')
        kv = parse_kv(out)
        if rc != 0 or kv.get('PATH') != 'foo' or kv.get('ID') != 'foo' or kv.get('FAMILY') != '' or kv.get('BOARD') != 'foo' or kv.get('ALIAS') != 'OFF':
            bad.append(f'cmake 1-level foo: rc={rc} kv={kv} out={out!r}')

        # 2a. 2-level direct match
        rc, out = resolve('mac/quadra800')
        kv = parse_kv(out)
        if rc != 0 or kv.get('PATH') != 'mac/quadra800' or kv.get('ID') != 'quadra800' or kv.get('FAMILY') != 'mac' or kv.get('BOARD') != 'quadra800' or kv.get('ALIAS') != 'OFF':
            bad.append(f'cmake 2-level mac/quadra800: rc={rc} kv={kv} out={out!r}')

        # 2b. 2-level unique short alias match
        rc, out = resolve('quadra800')
        kv = parse_kv(out)
        want_status = 'XSPE_MACHINE=quadra800: resolved short alias to src/sys/mac/quadra800'
        if rc != 0 or kv.get('PATH') != 'mac/quadra800' or kv.get('ID') != 'quadra800' or kv.get('FAMILY') != 'mac' or kv.get('BOARD') != 'quadra800' or kv.get('ALIAS') != 'ON' or want_status not in out:
            bad.append(f'cmake short alias quadra800: rc={rc} kv={kv} out={out!r}')

        # 3a. Ambiguous short alias rejection
        rc, out = resolve('dup')
        if rc == 0 or 'ambiguous' not in out or 'famA/dup' not in out or 'famB/dup' not in out:
            bad.append(f'cmake ambiguous alias dup: expected failure listing famA/dup and famB/dup, got rc={rc} out={out!r}')

        # 3b. Qualified 2-level selection on colliding board name
        for fam in ('famA', 'famB'):
            rc, out = resolve(f'{fam}/dup')
            kv = parse_kv(out)
            if rc != 0 or kv.get('PATH') != f'{fam}/dup' or kv.get('ID') != f'{fam}_dup' or kv.get('FAMILY') != fam or kv.get('BOARD') != 'dup' or kv.get('ALIAS') != 'OFF':
                bad.append(f'cmake qualified {fam}/dup: rc={rc} kv={kv} out={out!r}')

        # 4. Rejections: empty, 3-level, traversal, missing
        for label, spec, want in (
            ('empty spec', '', 'XSPE_MACHINE is empty'),
            ('3-level spec', 'a/b/c', 'too many path levels'),
            ('traversal spec', '../foo', 'invalid machine name'),
            ('missing 1-level', 'nope', 'no src/sys/nope/machine.cmake'),
            ('missing 2-level', 'mac/nope', 'no src/sys/mac/nope/machine.cmake'),
        ):
            rc, out = resolve(spec)
            if rc == 0 or want not in out:
                bad.append(f'cmake {label}: expected error containing {want!r}, got rc={rc} out={out!r}')

        # 5. xspe_discover_machines
        rc, out = run_cmake_probe(
            cmake_exe,
            f'include("{mod_path}")\n'
            f'xspe_discover_machines(found "{sys_dir}")\n'
            'string(JOIN "," joined ${found})\n'
            'message("KV:FOUND=${joined}")\n',
        )
        kv = parse_kv(out)
        if rc != 0 or kv.get('FOUND') != 'famA/dup,famB/dup,foo,mac/quadra800':
            bad.append(f'cmake xspe_discover_machines: rc={rc} kv={kv} out={out!r}')

        # 6. xspe_os_dir (valid + missing + invalid)
        rc, out = run_cmake_probe(
            cmake_exe,
            f'set(XSPE_OS_DIR "{os_dir}")\n'
            f'include("{mod_path}")\n'
            'xspe_os_dir(hdir horizon)\n'
            'message("KV:OS=${hdir}")\n',
        )
        kv = parse_kv(out)
        if rc != 0 or kv.get('OS') != f'{os_dir}/horizon':
            bad.append(f'cmake xspe_os_dir horizon: rc={rc} kv={kv} out={out!r}')

        for label, os_name, want in (
            ('missing os layer', 'missing', 'no OS/HLE layer directory at src/os/missing'),
            ('invalid os layer', '../sys', 'invalid OS layer name'),
        ):
            rc, out = run_cmake_probe(
                cmake_exe,
                f'set(XSPE_OS_DIR "{os_dir}")\n'
                f'include("{mod_path}")\n'
                f'xspe_os_dir(odir "{os_name}")\n',
            )
            if rc == 0 or want not in out:
                bad.append(f'cmake xspe_os_dir {label}: expected {want!r}, got rc={rc} out={out!r}')


def test_cmake_area_added(cmake_exe, bad):
    """what an area added: its own files, and the form that it names though an area before it did"""
    head = f'include("{MACHINE_CMAKE.as_posix()}")\n'
    for name, before, appended, want in (
        ('the first that names it', 'core', 'pkg;form;a', 'pkg;form;a'),
        ('one after it', 'core;form;a', 'pkg;form;b', 'form;pkg;b'),
        ('one that does not name it', 'core;form;a', 'pkg;b', 'pkg;b'),
        ('another file twice is the first area\'s', 'core;save;form', 'save;b', 'b'),
        ('both forms', 'core;form;map', 'map;form;b', 'form;map;b'),
        ('nothing', 'core;form', '', ''),
    ):
        rc, out = run_cmake_probe(
            cmake_exe,
            head + f'set(before "{before}")\nset(now ${{before}})\nlist(APPEND now {appended.replace(";", " ")})\n'
            'xspe_area_added(added before now map form)\nmessage("KV:ADDED=${added}")\n',
        )
        if rc != 0 or parse_kv(out).get('ADDED') != want:
            bad.append(f'xspe_area_added, {name}: rc={rc}, want {want!r}, out={out!r}')


def test_check_sys_layout(bad):
    base_tree = {
        'src/sys/foo/machine.cmake': 'set(XSPE_MACHINE_GPUS vk)\n',
        'src/sys/foo/files.cmake': 'list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/bus.lisp)\n',
        'src/sys/foo/bus.lisp': '(defun foo-bus () nil)\n',
        'src/sys/mac/README.md': '# Mac family\n',
        'src/sys/mac/quadra800/machine.cmake': 'set(XSPE_MACHINE_GPUS vk)\n',
        'src/sys/mac/quadra800/files.cmake': 'list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/board.lisp)\n',
        'src/sys/mac/quadra800/board.lisp': '(defun q800-board () nil)\n',
        'src/sys/famA/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
        'src/sys/famB/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
        'src/os/README.md': '# OS layers\n',
        'src/os/horizon/README.md': '# Horizon OS\n',
        'src/os/horizon/files.cmake': 'list(APPEND XSPE_LISP ${CMAKE_CURRENT_LIST_DIR}/svc.lisp)\n',
        'src/os/horizon/svc.lisp': '(defun svc-noop () nil)\n',
    }

    def run_case(name, extra, want_substr):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            files = dict(base_tree)
            for k, v in extra.items():
                if v == '__DELETE__':
                    files.pop(k, None)
                else:
                    files[k] = v
            write_tree(root, files)
            failures = list(
                check_sys.check(
                    root,
                    legacy_backend_files=frozenset(),
                    legacy_cmake_branches=frozenset(),
                    legacy_frame_loop_files=frozenset(),
                    check_stale=False,
                )
            )
            if not want_substr:
                if failures:
                    bad.append(f'check-sys {name}: expected pass, got {failures}')
            else:
                if not any(want_substr in line for line in failures):
                    bad.append(f'check-sys {name}: expected {want_substr!r}, got {failures}')
            if name == 'mixed 1-level + 2-level + src/os/ passes':
                discovered = check_sys.discover_machines(root)
                if discovered != ['famA/dup', 'famB/dup', 'foo', 'mac/quadra800']:
                    bad.append(f'check-sys discover_machines: got {discovered}')

    run_case('mixed 1-level + 2-level + src/os/ passes', {}, '')
    run_case(
        'unqualified duplicate short board names rejected',
        {'src/sys/famB/dup/machine.cmake': '# no XSPE_MACHINE_QUALIFIED\n'},
        "src/sys/famB/dup/machine.cmake: duplicate short board name 'dup'",
    )
    run_case(
        '3-level machine.cmake rejected',
        {'src/sys/a/b/c/machine.cmake': 'set(XSPE_MACHINE_GPUS vk)\n'},
        'src/sys/a/b/c/machine.cmake: machine.cmake nested 3+ levels under src/sys/',
    )
    run_case(
        'machine.cmake inside 1-level machine rejected',
        {'src/sys/foo/sub/machine.cmake': 'set(XSPE_MACHINE_GPUS vk)\n'},
        'src/sys/foo/sub/machine.cmake: machine.cmake nested inside 1-level machine src/sys/foo/',
    )
    run_case(
        'empty dir under src/sys/ rejected',
        {'src/sys/empty': None},
        'src/sys/empty: empty or skeleton directory under src/sys/',
    )
    run_case(
        'README-only skeleton under src/sys/ rejected',
        {'src/sys/skel/README.md': '# skeleton\n'},
        'src/sys/skel: empty or skeleton directory under src/sys/',
    )
    run_case(
        'empty skeleton board under family dir rejected',
        {'src/sys/mac/empty_board/README.md': '# empty\n'},
        'src/sys/mac/empty_board: empty or skeleton directory under family src/sys/mac/',
    )
    run_case(
        'missing src/os/README.md rejected',
        {'src/os/README.md': '__DELETE__'},
        'src/os/README.md: missing or empty README.md',
    )
    run_case(
        'missing src/os/<os>/README.md rejected',
        {'src/os/horizon/README.md': '__DELETE__'},
        'src/os/horizon/README.md: missing or empty README.md',
    )
    run_case(
        'machine.cmake under src/os/ rejected',
        {'src/os/horizon/machine.cmake': 'set(XSPE_MACHINE_GPUS vk)\n'},
        'src/os/horizon/machine.cmake: machine.cmake is not allowed under src/os/',
    )
    run_case(
        'XSPE_GPU branch inside src/os/ rejected',
        {'src/os/horizon/files.cmake': 'if(XSPE_GPU STREQUAL "vk")\nendif()\n'},
        'src/os/horizon/files.cmake:1: branches on XSPE_GPU inside src/os/',
    )


def fake_kit(root, text):
    help_file = root / 'help.txt'
    help_file.write_text(text, encoding='utf-8')
    if os.name == 'nt':
        kit = root / 'kit.cmd'
        script = root / 'kit.py'
        script.write_text(
            'import sys\nfrom pathlib import Path\n'
            'sys.stdout.write(Path(__file__).with_name("help.txt").read_text(encoding="utf-8"))\n',
            encoding='utf-8',
        )
        kit.write_text(f'@echo off\n"{sys.executable}" "{script}" %*\nexit /b %errorlevel%\n', encoding='utf-8')
        return kit
    kit = root / 'kit'
    kit.write_text(f'#!/bin/sh\ncat "{help_file}"\n', encoding='utf-8')
    kit.chmod(kit.stat().st_mode | stat.S_IXUSR)
    return kit


def test_check_docs_2level(bad):
    shared = (
        '(defparameter *shared-options*\n'
        '  \'((:flag "--headless" *opt-headless* "no window")\n'
        '    (:flag "--help" *opt-help* "this text")))\n'
        '(defparameter *shared-settings* \'())\n'
        '(defun say-run-mode ()\n'
        '  (host-write-string "; cpu recompiled (--interp: interpreted)")\n'
        '  (host-write-string "; cpu interpreted (--interp)")\n'
        '  (host-write-string "; cpu interpreted (-DXSPE_MACHINE_INTERP=ON)")\n'
        '  (host-write-string "; cpu interpreted (no recompiler for this machine on x86)")\n'
        '  (host-write-string "; time paced")\n'
        '  (host-write-string "; time deterministic")\n'
        '  (host-write-string "; guest threads on host threads")\n'
        '  (host-write-string "; guest threads on the deterministic scheduler"))\n'
    )
    run_doc = (
        '# Running\n\n'
        'A run says `run: machine quadra800, mode hle; cpu recompiled (--interp: interpreted); '
        'time paced; guest threads on host threads`, `cpu interpreted (--interp)`, '
        '`cpu interpreted (-DXSPE_MACHINE_INTERP=ON)`, '
        '`cpu interpreted (no recompiler for this machine on x86)`, `time deterministic`, '
        '`guest threads on the deterministic scheduler`.\n\n'
        '<!-- options -->\n'
        '| Option | Default | |\n'
        '|---|---|---|\n'
        '| `--headless` | off | no window |\n'
        '| `--help` | off | this text |\n\n'
        'See [quadra800](../src/sys/mac/quadra800/README.md) and [OS layers](../src/os/README.md).\n'
    )
    q800_main = (
        '(define-machine-options "IMAGE: a ROM"\n'
        '  (:path "--rom" *opt-rom* "FILE" "a ROM image"))\n'
    )
    q800_readme = (
        '# Quadra 800\n\n'
        '<!-- modes -->\n'
        'Modes: `lle`.\n\n'
        '<!-- options -->\n'
        '| Option | Default | |\n'
        '|---|---|---|\n'
        '| `--rom FILE` | required | a ROM image |\n'
    )
    q840_cmake = (
        'set(XSPE_MACHINE_MODES lle)\n'
        'set(XSPE_MACHINE_MAIN ${CMAKE_CURRENT_LIST_DIR}/../quadra800/main.lisp)\n'
    )
    q840_readme = '# Quadra 840AV\n\n<!-- modes -->\nModes: `lle`.\n'
    dup_main = '(define-machine-options "IMAGE: a ROM")\n'
    dup_readme = '# dup\n\n<!-- modes -->\nModes: `hle`.\n'

    base_files = {
        'src/run/machine.lisp': shared,
        'src/sys/aa/main.lisp': '(define-machine-options "IMAGE: a ROM")\n',
        'src/sys/aa/machine.cmake': 'set(XSPE_MACHINE_MODES hle)\n',
        'src/sys/aa/README.md': '# aa\n\n<!-- modes -->\nModes: `hle`.\n',
        'src/sys/mac/quadra800/main.lisp': q800_main,
        'src/sys/mac/quadra800/machine.cmake': 'set(XSPE_MACHINE_MODES lle)\n',
        'src/sys/mac/quadra800/README.md': q800_readme,
        'src/sys/mac/quadra840/machine.cmake': q840_cmake,
        'src/sys/mac/quadra840/README.md': q840_readme,
        'src/sys/famA/dup/main.lisp': dup_main,
        'src/sys/famA/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
        'src/sys/famA/dup/README.md': dup_readme,
        'src/sys/famB/dup/main.lisp': dup_main,
        'src/sys/famB/dup/machine.cmake': 'set(XSPE_MACHINE_QUALIFIED ON)\n',
        'src/sys/famB/dup/README.md': dup_readme,
        'src/os/README.md': '# OS layers\n\nSee [horizon](horizon/README.md).\n',
        'src/os/horizon/README.md': '# Horizon\n',
        'tools/ctil/resolute/unix/unix.c': '/* none */\n',
        'docs/run.md': run_doc,
        'docs/tools.md': '# Tools\n\n| Tool | What it does |\n|---|---|\n| `tools/ctil` | transpiler |\n',
        'README.md': '# x\n\n[run](docs/run.md) [tools](docs/tools.md)\n',
    }

    def run_docs(root, *extra):
        done = subprocess.run(
            [sys.executable, '-B', str(CHECK_DOCS), '--root', str(root), *extra],
            capture_output=True,
            text=True,
            timeout=30,
        )
        return done.returncode, done.stdout + done.stderr

    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        write_tree(root, base_files)
        rc, out = run_docs(root)
        if rc != 0:
            bad.append(f'check-docs 2-level clean tree: rc={rc} out={out!r}')

        help_q800 = (
            'usage: kit [options] IMAGE\n'
            'this build: machine quadra800, mode lle (the build\'s, -DXSPE_MODE)\n'
            '  --headless             no window\n'
            '  --help                 this text\n'
            '  --rom FILE             a ROM image\n'
        )
        kit = fake_kit(root, help_q800)
        for m in ('mac/quadra800', 'quadra800'):
            rc, out = run_docs(root, '--kit', str(kit), '--machine', m)
            if rc != 0:
                bad.append(f'check-docs --kit --machine {m}: rc={rc} out={out!r}')

        kit_q840 = fake_kit(root, help_q800.replace('machine quadra800,', 'machine quadra840,'))
        rc, out = run_docs(root, '--kit', str(kit_q840), '--machine', 'mac/quadra840')
        if rc != 0:
            bad.append(f'check-docs --kit --machine mac/quadra840: rc={rc} out={out!r}')

        kit_dup = fake_kit(
            root,
            'usage: kit [options] IMAGE\n'
            'this build: machine famA_dup, mode hle (the build\'s, -DXSPE_MODE)\n'
            '  --headless             no window\n'
            '  --help                 this text\n',
        )
        rc, out = run_docs(root, '--kit', str(kit_dup), '--machine', 'famA/dup')
        if rc != 0:
            bad.append(f'check-docs --kit --machine famA/dup: rc={rc} out={out!r}')

        rc, out = run_docs(root, '--kit', str(kit_dup), '--machine', 'dup')
        if rc == 0 or 'ambiguous' not in out:
            bad.append(f'check-docs --kit --machine dup (ambiguous): expected error, got rc={rc} out={out!r}')

    # Missing option row on 2-level machine fails naming its 2-level README
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        files = dict(base_files)
        files['src/sys/mac/quadra800/main.lisp'] = (
            '(define-machine-options "IMAGE: a ROM"\n'
            '  (:path "--rom" *opt-rom* "FILE" "a ROM image")\n'
            '  (:flag "--adb" *opt-adb* "ADB"))\n'
        )
        write_tree(root, files)
        rc, out = run_docs(root)
        want = "src/sys/mac/quadra800/main.lisp:3: --adb has no row in src/sys/mac/quadra800/README.md"
        if rc == 0 or want not in out:
            bad.append(f'check-docs 2-level missing option: expected {want!r}, got rc={rc} out={out!r}')


def test_suite_set_2level(bad):
    class FakeTree:
        def __init__(self):
            self.tests = {}
            self.files = set()
            self.prefixes = []
            self.configure = set()
            self.ninja = 'n'

    t = FakeTree()
    go, _, _ = suite_set.decide('mac/quadra800', ['src/sys/mac/quadra800/board.lisp'], t, None)
    if not go:
        bad.append('suite-set 2-level explicit own file: expected run=True')
    go, _, _ = suite_set.decide('quadra800', ['src/sys/mac/quadra800/board.lisp'], t, None)
    if not go:
        bad.append('suite-set 2-level short alias own file: expected run=True')
    go, _, _ = suite_set.decide('ps1', ['src/os/horizon/svc.lisp'], t, None)
    if not go:
        bad.append('suite-set src/os/ shared area fallback: expected run=True')
    go, _, _ = suite_set.decide('mac/quadra800', ['src/sys/ps3/bus.lisp'], t, None)
    if go:
        bad.append('suite-set 2-level unrelated machine file: expected run=False')


def main():
    cmake_exe = sys.argv[1] if len(sys.argv) > 1 else 'cmake'
    bad = []
    test_cmake_machine(cmake_exe, bad)
    test_cmake_area_added(cmake_exe, bad)
    test_check_sys_layout(bad)
    test_check_docs_2level(bad)
    test_suite_set_2level(bad)
    for line in bad:
        print('FAIL:', line)
    if bad:
        return 1
    print('OK: sys 1-level + 2-level + short alias + src/os/ layout tests')
    return 0


if __name__ == '__main__':
    sys.exit(main())
