#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""test-check-changed-names.py: check-changed-names.py on a small tree with a check-machines.py that says what the test wants, and
lisp_names.py on single files"""

import importlib.util
import json
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import lisp_names  # noqa: E402

spec = importlib.util.spec_from_file_location('check_changed_names', HERE / 'check-changed-names.py')
check = importlib.util.module_from_spec(spec)
spec.loader.exec_module(check)

# two machines, whose lists are src/NAME.cmake; answers.json says what ctil would
MACHINES = """import json, pathlib, sys
RESOLVE_CMAKE = ''
DEFAULT_CASES = (('one', 'sw', set()), ('two', 'sw', {'left.lisp'}))
def every_mode(root, cmake, work, script, timeout, jobs):
    return ()
def resolve(root, cmake, work, script, machine, gpu, timeout, modes=False):
    where = root / f'src/{machine}.cmake'
    (work / 'asked').write_text('')
    (work / 'trace').write_text('{"file":"%s"}' % where)
    return work, [str(root / f) for f in where.read_text().split()], ''
if __name__ == '__main__':
    root = pathlib.Path(__file__).resolve().parents[2]
    case = sys.argv[-1]
    answer = json.loads((root / 'answers.json').read_text()).get(case, 'green')
    once = pathlib.Path(sys.argv[sys.argv.index('--ctil') + 1] + '.once')
    if answer == 'once':
        answer = 'green' if once.exists() else 'red'
        once.write_text('')
    if answer == 'green':
        print('check-machines: 1/1 passed in 0.1s (jobs=1)')
        sys.exit(0)
    print(f'FAIL {case} gpu=sw  (2 files, check 0.1s)')
    print({'red': '  NEW is called in F, and nobody defines it', 'slow': '  ctil --check timed out after 90s',
           'other': '  ctil: engine E is not the e.lisp this ctil was built from'}[answer])
    sys.exit(1)
"""
BASE = {
    'tools/ci/check-machines.py': MACHINES,
    'src/one.cmake': 'src/pack.lisp src/a.lisp src/b.lisp',
    'src/two.cmake': 'src/pack.lisp src/a.lisp src/left.lisp',
    'src/pack.lisp': '(defpackage :p (:use :cl))\n',
    'src/a.lisp': '(in-package :p)\n(defun f (x) (car x))\n',
    'src/b.lisp': '(in-package :p)\n(defun g (x) (f x))\n(defvar *b* 1)\n',
    'src/left.lisp': '(in-package :p)\n',
    'answers.json': '{}',
}
A = BASE['src/a.lisp']
RED = json.dumps({'two:sw': 'red'})

# what is changed; the cases that ctil is asked about; what it finds with the change; the exit without it (None: it is not asked)
CHANGES = [
    ('a call that one list has no file for', {'src/a.lisp': A + '(defun h (x) (g x))\n', 'answers.json': RED}, ['two:sw'], ['two:sw'], 1),
    ('the same, and ctil is content', {'src/a.lisp': A + '(defun h (x) (g x))\n'}, ['two:sw'], [], None),
    ('the same, and ctil takes too long', {'src/a.lisp': A + '(defun h (x) (g x))\n', 'answers.json': '{"two:sw": "slow"}'}, ['two:sw'], [], None),
    ('the same, by a ctil of another tree', {'src/a.lisp': A + '(defun h (x) (g x))\n', 'answers.json': '{"two:sw": "other"}'}, ['two:sw'], [], None),
    ('the same, refused by chance', {'src/a.lisp': A + '(defun h (x) (g x))\n', 'answers.json': '{"two:sw": "once"}'}, ['two:sw'], [], None),
    ('a special that only the other machine has', {'src/a.lisp': A + '(defun h () *b*)\n', 'answers.json': RED}, ['two:sw'], ['two:sw'], 1),
    ('a call that every list has a file for', {'src/b.lisp': BASE['src/b.lisp'] + '(defun h (x) (f x))\n'}, [], None, None),
    ("a name that nobody defines at all, which is ctil's to say", {'src/a.lisp': A + '(defun h (x) (nowhere x))\n'}, [], None, None),
    ('a file taken from one list', {'src/one.cmake': 'src/pack.lisp src/b.lisp', 'answers.json': '{"one:sw": "red"}'}, ['one:sw'], ['one:sw'], 1),
    (
        'a file put in the list that wants it',
        {'src/a.lisp': A + '(defun h (x) (g x))\n', 'src/two.cmake': 'src/pack.lisp src/a.lisp src/b.lisp'},
        [],
        None,
        None,
    ),
    (
        'a parenthesis too few',
        {
            'src/left.lisp': '(in-package :p)\n(defun k (x) x\n',
            'src/b.lisp': '(in-package :p)\n(defun g (x) (f x)\n',
            'answers.json': '{"one:sw": "red"}',
        },
        ['one:sw'],
        ['one:sw'],
        1,
    ),
    (
        'a function defined twice',
        {'src/b.lisp': BASE['src/b.lisp'] + '(defun f (x) x)\n', 'answers.json': '{"one:sw": "red"}'},
        ['one:sw'],
        ['one:sw'],
        1,
    ),
    (
        'a hook defined again',
        {'src/a.lisp': '(in-package :p)\n(declaim (notinline f))\n(defun f (x) (car x))\n', 'src/b.lisp': BASE['src/b.lisp'] + '(defun f (x) x)\n'},
        [],
        None,
        None,
    ),
    ('no file of a machine', {'src/other.lisp': '(in-package :p)\n(defun h (x) (g x))\n'}, [], None, None),
]

# a file's text, names that it defines, names that it uses, and names that it does neither with
TEXTS = [
    ('(defun f (x) (g x))', 'F', 'G', 'X'),
    ('(defmacro m (a) `(progn (h ,a) (,(pick a) 1)))', 'M', 'PICK', 'A'),
    ('(let ((v (f 1)) (w 2)) (g v))', '', 'F G', 'V W'),
    ('(flet ((here (x) (f x))) (here 1))', '', 'F', ''),
    ('(case x (one (f)) ((two three) (g)))', '', 'F G', 'ONE TWO'),
    ("'(quoted (list of)) (f #'g)", '', 'F G', 'QUOTED OF'),
    ('; (commented)\n#| (this #| too |#) |# "(and this)" (f #\\( )', '', 'F', 'COMMENTED THIS AND TOO'),
    ('#+sbcl (sb-only) #-ctil (host) #+ctil (ours)', '', 'OURS', 'SB-ONLY HOST'),
    ('(default-of 1)', '', 'DEFAULT-OF', ''),
]


def git(tree, *args):
    return subprocess.run(
        ['git', '-C', str(tree), '-c', 'user.name=t', '-c', 'user.email=t@localhost', *args], capture_output=True, text=True, check=True
    ).stdout.strip()


def commit(tree, files):
    for name, text in files.items():
        path = tree / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding='utf-8')
    git(tree, 'add', '-A')
    git(tree, 'commit', '-q', '--allow-empty', '-m', 'x')
    return git(tree, 'rev-parse', 'HEAD')


def run(tree, *args):
    return subprocess.run(
        [sys.executable, str(HERE / 'check-changed-names.py'), '--root', str(tree), *map(str, args)], capture_output=True, text=True
    )


def main():
    bad = 0

    def expect(what, got, want):
        nonlocal bad
        print(f'{"ok" if got == want else "FAIL"}: {what}')
        if got != want:
            print(f'  wanted {want}\n  got    {got}')
            bad += 1

    for text, defines, uses, neither in TEXTS:
        got = lisp_names.summary(text)
        expect(
            text.replace('\n', ' '),
            (
                set(defines.split()) - set(got['defs']),
                set(uses.split()) - set(got['uses']),
                set(neither.split()) & (set(got['uses']) | set(got['defs'])),
            ),
            (set(), set(), set()),
        )
    expect('a file that ends early', lisp_names.summary('(defun f (x)')['err'], 'unterminated list')
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp).resolve()
        tree, keep, ctil = tmp / 'tree', tmp / 'keep', tmp / 'ctil'
        tree.mkdir()
        ctil.write_text('')
        git(tree, 'init', '-q')
        base = commit(tree, BASE)
        got = run(tree, 'main', '--keep', keep)
        expect('main is kept', (got.returncode, 'made anew' in got.stdout), (0, True))
        got = run(tree, 'main', '--keep', keep)
        expect('and stays while nothing changed', (got.returncode, 'as they were' in got.stdout), (0, True))
        expect(
            'without what a case leaves out', [c['files'] for c in json.loads((keep / 'main.json').read_text())][1], ['src/pack.lisp', 'src/a.lisp']
        )
        for what, files, plan, red, without in CHANGES:
            git(tree, 'checkout', '-q', '-f', '--detach', base)
            head = commit(tree, files)
            Path(f'{ctil}.once').unlink(missing_ok=True)
            got = run(tree, 'names', '--keep', keep, base, head)
            said = [json.loads((keep / 'plan.json').read_text()) if got.returncode == 0 else got.stderr]
            expect(f'{what}: the tree is left at the change', git(tree, 'rev-parse', 'HEAD'), head)
            if red is not None:
                got = run(tree, 'head', '--keep', keep, '--ctil', ctil)
                said.append(json.loads((keep / 'red.json').read_text()) if got.returncode == 0 else got.stderr)
            if without is not None:
                git(tree, 'checkout', '-q', '-f', '--detach', base)
                said.append(run(tree, 'base', '--ctil', ctil, '--red', json.dumps(red)).returncode)
            expect(what, said, [x for x in (plan, red, without) if x is not None])
        git(tree, 'checkout', '-q', '-f', '--detach', base)
        old = commit(tree, {'answers.json': RED})
        expect("what the base refuses too is not the change's", run(tree, 'base', '--ctil', ctil, '--red', '["two:sw"]').returncode, 0)
        expect('nor what has no ctil', run(tree, 'base', '--ctil', tmp / 'none', '--red', '["two:sw"]').returncode, 0)
        head = commit(tree, {'src/a.lisp': A + '(defun h (x) (g x))\n'})
        got = run(tree, 'names', '--keep', tmp / 'empty', old, head)
        expect('with nothing kept the base is read first', (got.returncode, 'two:sw' in got.stdout), (0, True))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
