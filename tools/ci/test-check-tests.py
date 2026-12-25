#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/check-tests.py self-tests (test ci_check_tests):
  - valid registered test files and [exit 0] / EXPECT_NONZERO goldens pass;
  - planted orphan .lisp / .py / .c / .cmake test files are refused;
  - file(GLOB), foreach interpolation, unittest discover, and same-dir helper references are accepted;
  - stale or duplicate allowlist entries in unregistered-tests-ok.txt are refused;
  - planted goldens ending in [exit 1] without EXPECT_NONZERO are refused;
  - stale EXPECT_NONZERO on [exit 0] goldens are refused;
  - real checkout passes cleanly.
"""

from __future__ import annotations

import importlib.util
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
CHECK_PATH = HERE / 'check-tests.py'

spec = importlib.util.spec_from_file_location('check_tests_mod', CHECK_PATH)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

bad: list[str] = []


def make_tree(base: Path, files: dict[str, str]) -> Path:
    if base.exists():
        shutil.rmtree(base)
    base.mkdir(parents=True)
    for rel, content in files.items():
        p = base / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(content, encoding='utf-8')
    return base


def check_case(name: str, files: dict[str, str], want_bad: bool, want_substrings: tuple[str, ...] = ()):
    where = Path(tempfile.mkdtemp(prefix='check-tests-'))
    try:
        make_tree(where, files)
        issues = mod.check_repo(where)
        got_bad = bool(issues)
        joined = '\n'.join(issues)
        if got_bad != want_bad or any(w not in joined for w in want_substrings):
            bad.append(f'{name}: got {issues!r} (want_bad={want_bad}, want={want_substrings!r})')
    finally:
        shutil.rmtree(where, ignore_errors=True)


# 1. Clean synthetic repo exercising direct refs, GLOB, foreach, unittest discover, helper refs, and EXPECT_NONZERO
BASE_GOOD = {
    'tests/CMakeLists.txt': """
# comment mentioning orphan_in_comment.lisp should not count
xspe_eval_test(core_ok ${XSPE_CORE} ${xspe_tests}/core/ok.lisp)
xspe_eval_test(core_bad EXPECT_NONZERO ${XSPE_CORE} ${xspe_tests}/core/bad.lisp)
file(GLOB rej RELATIVE ${xspe_tests}/reject ${xspe_tests}/reject/*.lisp)
foreach(f ${rej})
    get_filename_component(t ${f} NAME_WE)
    ctil_golden(reject_${t} --emit ${xspe_tests}/reject/${t}.out EXPECT_NONZERO ${xspe_tests}/reject/${f})
endforeach()
foreach(r a b)
    xspe_eval_test(foo_refuse_${r} EXPECT_NONZERO ${xspe_tests}/foo/refuse-${r}.lisp)
endforeach()
add_test(NAME py_suite COMMAND python3 -m unittest discover -s ${PROJECT_SOURCE_DIR}/tests/py -p "test_*.py")
add_test(NAME tool_err COMMAND cmake -DEXPECTED=${XSPE_GOLDEN_DIR}/tool_err.out -DEXPECT_NONZERO=ON -P ${xspe_tests}/foo/run.cmake)
add_test(NAME py_helper_driver COMMAND python3 ${xspe_tests}/foo/driver.py)
""",
    'tests/core/ok.lisp': '(print 1)\n',
    'tests/core/bad.lisp': '(error "boom")\n',
    'tests/reject/r1.lisp': '(error "rej")\n',
    'tests/reject/r1.out': 'ctil: rejected\n[exit 1]\n',
    'tests/foo/refuse-a.lisp': '(error "a")\n',
    'tests/foo/refuse-b.lisp': '(error "b")\n',
    'tests/foo/run.cmake': '# runner\n',
    'tests/foo/driver.py': 'load("helper.lisp")\n',
    'tests/foo/helper.lisp': ';; helper loaded by driver.py\n',
    'tests/py/test_one.py': 'assert True\n',
    'tests/golden/core_ok.out': '1\n[exit 0]\n',
    'tests/golden/core_bad.out': 'boom\n[exit 1]\n',
    'tests/golden/foo_refuse_a.out': 'a\n[exit 1]\n',
    'tests/golden/foo_refuse_b.out': 'b\n[exit 1]\n',
    'tests/golden/tool_err.out': 'err\n[exit 1]\n',
    'tests/golden/guest_text.out': '  stopped 1, exit code 3\n',
}

check_case('valid synthetic repo', BASE_GOOD, False)

# 2. Planted orphan .lisp test file (even if mentioned in a CMake comment!)
check_case(
    'orphan lisp test',
    {**BASE_GOOD, 'tests/core/orphan_in_comment.lisp': '(print 42)\n'},
    True,
    ('unregistered test file: tests/core/orphan_in_comment.lisp',),
)

# 3. Planted orphan .py test file
check_case(
    'orphan python test',
    {**BASE_GOOD, 'tests/core/unwired_test.py': 'assert True\n'},
    True,
    ('unregistered test file: tests/core/unwired_test.py',),
)

# 4. Planted orphan .c test file
check_case(
    'orphan C test',
    {**BASE_GOOD, 'tests/core/unwired.c': 'int main(void) { return 0; }\n'},
    True,
    ('unregistered test file: tests/core/unwired.c',),
)

# 5. Planted orphan .cmake test script
check_case(
    'orphan cmake script',
    {**BASE_GOOD, 'tests/core/unused.cmake': '# not invoked\n'},
    True,
    ('unregistered test file: tests/core/unused.cmake',),
)

# 6. Allowlisted unregistered file passes; stale/missing/duplicate allowlist entries fail
check_case(
    'allowlisted manual harness passes',
    {
        **BASE_GOOD,
        'tests/core/manual.c': 'int main(void) { return 0; }\n',
        'tools/ci/unregistered-tests-ok.txt': '# manual\ntests/core/manual.c\n',
    },
    False,
)
check_case(
    'stale allowlist entry (now registered)',
    {
        **BASE_GOOD,
        'tools/ci/unregistered-tests-ok.txt': 'tests/core/ok.lisp\n',
    },
    True,
    ('stale entry in tools/ci/unregistered-tests-ok.txt (now registered in CMake): tests/core/ok.lisp',),
)
check_case(
    'stale allowlist entry (deleted file)',
    {
        **BASE_GOOD,
        'tools/ci/unregistered-tests-ok.txt': 'tests/core/gone.lisp\n',
    },
    True,
    ('stale entry in tools/ci/unregistered-tests-ok.txt (file does not exist): tests/core/gone.lisp',),
)
check_case(
    'duplicate allowlist entry',
    {
        **BASE_GOOD,
        'tests/core/manual.c': 'int main(void) { return 0; }\n',
        'tools/ci/unregistered-tests-ok.txt': 'tests/core/manual.c\ntests/core/manual.c\n',
    },
    True,
    ('duplicate entry in tools/ci/unregistered-tests-ok.txt: tests/core/manual.c',),
)

# 7. Planted golden ending in [exit 1] without EXPECT_NONZERO is refused
check_case(
    'unasked nonzero golden',
    {**BASE_GOOD, 'tests/golden/core_ok.out': 'crash\n[exit 1]\n'},
    True,
    ('golden ends in [exit 1] without EXPECT_NONZERO: tests/golden/core_ok.out',),
)

# 8. Planted golden ending in [exit 2] without EXPECT_NONZERO is refused
check_case(
    'unasked nonzero golden exit 2',
    {**BASE_GOOD, 'tests/golden/core_ok.out': 'crash\n[exit 2]\n'},
    True,
    ('golden ends in [exit 2] without EXPECT_NONZERO: tests/golden/core_ok.out',),
)

# 9. Stale EXPECT_NONZERO on an [exit 0] golden is refused
check_case(
    'stale EXPECT_NONZERO on exit 0 golden',
    {**BASE_GOOD, 'tests/golden/core_bad.out': 'ok now\n[exit 0]\n'},
    True,
    ('stale EXPECT_NONZERO on [exit 0] golden: tests/golden/core_bad.out',),
)

# 10. Nonzero golden inside xspe_cc_test / xcc_cxx_test / xcc_cxxck_test
XCC_FILES = {
    'tests/CMakeLists.txt': 'include(${CMAKE_CURRENT_SOURCE_DIR}/xcc/tests.cmake)\n',
    'tests/xcc/tests.cmake': """
xspe_cc_test(xcc_ok --tree ok.c)
xspe_cc_test(xcc_err --tree err.c EXPECT_NONZERO)
xcc_cxx_test(xcc_cxx_err OFF "bad.cpp" EXPECT_NONZERO)
xcc_cxxck_test(xcc_cxx_chk chk.cpp EXPECT_NONZERO)
""",
    'tests/xcc/ok.c': 'int f(void) { return 0; }\n',
    'tests/xcc/err.c': 'bad\n',
    'tests/xcc/bad.cpp': 'bad\n',
    'tests/xcc/chk.cpp': 'bad\n',
    'tests/golden/xcc_ok.out': 'ok\n[exit 0]\n',
    'tests/golden/xcc_err.out': 'err\n[exit 1]\n',
    'tests/golden/xcc_cxx_err.out': 'err\n[exit 1]\n',
    'tests/golden/xcc_cxx_chk.out': 'err\n[exit 1]\n',
}
check_case('xcc wrappers with EXPECT_NONZERO', XCC_FILES, False)
check_case(
    'xcc wrapper missing EXPECT_NONZERO',
    {**XCC_FILES, 'tests/golden/xcc_ok.out': 'err\n[exit 1]\n'},
    True,
    ('golden ends in [exit 1] without EXPECT_NONZERO: tests/golden/xcc_ok.out',),
)

# 11. Unincluded tests.cmake is refused; cross-directory multi-var path templates are accepted
check_case(
    'orphan tests.cmake',
    {**BASE_GOOD, 'tests/ghost/tests.cmake': '# never included\n'},
    True,
    ('unregistered test file: tests/ghost/tests.cmake',),
)
check_case(
    'cross-dir multi-var path template',
    {
        'tests/CMakeLists.txt': 'include(${CMAKE_CURRENT_SOURCE_DIR}/sys/vv/tests.cmake)\n',
        'tests/sys/vv/tests.cmake': """
foreach(pair uxn/ops:7)
    add_executable(uxn_ops ${PROJECT_SOURCE_DIR}/tests/isel/${dir}/${prog}.c)
endforeach()
""",
        'tests/isel/uxn/ops.c': 'int main(void) { return 0; }\n',
    },
    False,
)

# 12. goldcmp.cmake refuses -DACCEPT=ON on a new [exit 1] golden unless -DEXPECT_NONZERO=ON is set
cmake_bin = shutil.which('cmake')
if cmake_bin:
    where = Path(tempfile.mkdtemp(prefix='check-goldcmp-'))
    try:
        goldcmp = (ROOT / 'tests' / 'goldcmp.cmake').as_posix()
        script = where / 'check.cmake'
        out_file = (where / 'g.out').as_posix()
        script.write_text(
            f'include("{goldcmp}")\ngolden_check("boom\\n[exit 1]\\n" "{out_file}")\n',
            encoding='utf-8',
        )
        r1 = subprocess.run([cmake_bin, '-DACCEPT=ON', '-P', str(script)], capture_output=True, text=True)
        if r1.returncode == 0 or 'EXPECT_NONZERO' not in (r1.stdout + r1.stderr):
            bad.append(f'goldcmp.cmake accepted [exit 1] without EXPECT_NONZERO: rc={r1.returncode}')
        r2 = subprocess.run(
            [cmake_bin, '-DACCEPT=ON', '-DEXPECT_NONZERO=ON', '-P', str(script)],
            capture_output=True, text=True,
        )
        if r2.returncode != 0 or not Path(out_file).is_file():
            bad.append(f'goldcmp.cmake refused [exit 1] with EXPECT_NONZERO=ON: rc={r2.returncode}\n{r2.stdout}{r2.stderr}')
    finally:
        shutil.rmtree(where, ignore_errors=True)

# 13. End-to-end CLI check on the real repository
r = subprocess.run([sys.executable, str(CHECK_PATH), str(ROOT)], capture_output=True, text=True)
if r.returncode != 0:
    bad.append(f'real repo CLI failed ({r.returncode}):\n{r.stdout}{r.stderr}')

if bad:
    for msg in bad:
        print('FAIL:', msg)
    sys.exit(1)
print('OK')
