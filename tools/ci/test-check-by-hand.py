#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/check-by-hand.py on small trees (test ci_check_by_hand): as many places as the number pass, one more is refused
with every place, fewer say that the number may fall, an issue without a number is refused, the list of places without a line
counts with them and is refused where it is wrong, and --update writes the numbers. Prints OK, or each case that differs."""
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

CHECK = Path(__file__).resolve().parent / 'check-by-hand.py'
BUS = ';;; BY HAND (#1259): the decode. Wanted: DEFBUSMAP.\n'
bad = []


def tree(where, files, left, untagged=None):
    """a repository with FILES, a copy of the check whose numbers are LEFT, and the list UNTAGGED"""
    root = Path(where)
    subprocess.run(['git', 'init', '-q', str(root)], check=True)
    script = CHECK.read_text(encoding='utf-8')
    rows = ''.join(f"    '{i}': {n},\n" for i, n in left.items())
    script, n = re.subn(r'^LEFT = \{\n.*?^\}\n', lambda _: 'LEFT = {\n' + rows + '}\n', script, count=1, flags=re.S | re.M)
    assert n == 1, 'LEFT is not where the check writes it'
    files = {**files, 'tools/ci/check-by-hand.py': script}
    if untagged is not None:
        files['tools/ci/by-hand-untagged.txt'] = untagged
    for path, text in files.items():
        (root / path).parent.mkdir(parents=True, exist_ok=True)
        (root / path).write_text(text, encoding='utf-8')
    subprocess.run(['git', '-C', str(root), 'add', '-A'], check=True)
    return root


def run(root, *args):
    p = subprocess.run([sys.executable, '-B', str(root / 'tools/ci/check-by-hand.py'), *args], capture_output=True, text=True)
    return p.returncode, p.stdout + p.stderr


def case(name, files, left, want_rc, want=(), without=(), untagged=None):
    where = tempfile.mkdtemp(prefix='by-hand-')
    try:
        rc, out = run(tree(where, files, left, untagged))
    finally:
        shutil.rmtree(where)
    if rc != want_rc or any(w not in out for w in want) or any(w in out for w in without):
        bad.append(f'{name}: exit {rc} (want {want_rc}), output:\n{out}')


TWO = {'src/a.lisp': ';;;; a\n' + BUS, 'src/b.lisp': BUS}
case('as many as the number', TWO, {'#1259': 2}, 0, ['2 places by hand, 0 of them without'], ['may fall'])
case('one more, with its places', TWO, {'#1259': 1}, 1, ['#1259: 2 places are by hand, and 1 are allowed', 'src/a.lisp:2', 'src/b.lisp:1'])
case('fewer', TWO, {'#1259': 5}, 0, ['the numbers may fall (--update): #1259 5 -> 2'])
case('an issue that is done', {'src/a.lisp': ';;;; a\n'}, {'#1259': 1}, 0, ['#1259 1 -> 0'])
case('an issue without a number', TWO, {'#1': 9}, 1, ['#1259: 2 places are by hand, and 0 are allowed'])
case('fewer of one do not pay for another', {**TWO, 'src/c.lisp': ';; BY HAND (#7): x.\n'}, {'#1259': 5, '#7': 0}, 1,
     ['#7: 1 places'], ['#1259: 2'])
case('two in one file', {'src/a.lisp': BUS + BUS}, {'#1259': 1}, 1, ['src/a.lisp:1', 'src/a.lisp:2'])
case('a document in place of an issue', {'tools/t.py': '# BY HAND (docs/plan.md, the back ends): x.\n'}, {}, 1, ['docs/plan.md: 1 places'])
case('documents, tests and the checks are no places', {'docs/a.md': BUS, 'tests/a.lisp': BUS, 'tools/ci/x.py': BUS}, {}, 0, ['0 places by hand'])
case('the words alone are no line', {'src/a.lisp': ';; written BY HAND, as (#1259) says\n'}, {}, 0)

SOUND = {'src/s.lisp': ';;;; s\n', 'src/d.lisp': ';;;; d\n(defun f ())\n'}
case('a place without a line counts', {**SOUND, 'src/a.lisp': ';; BY HAND (#4131): x.\n'}, {'#4131': 2}, 1,
     ['#4131: 3 places are by hand, and 2 are allowed', 'src/s.lisp (sound, no line of its own)'],
     untagged='# places\n\nsound src/s.lisp\ndevice src/d.lisp\n')
case('... and passes at its number', SOUND, {'#4131': 2}, 0, ['2 places by hand, 2 of them without a line of their own'],
     untagged='sound src/s.lisp\ndevice src/d.lisp\n')
case('... two kinds in one file', SOUND, {'#4131': 2}, 0, untagged='sound src/s.lisp\ndevice src/s.lisp\n')
case('... named twice', SOUND, {'#4131': 2}, 1, [':2: sound src/s.lisp: twice'], untagged='sound src/s.lisp\nsound src/s.lisp\n')
case('... whose file is gone', SOUND, {'#4131': 1}, 1, ['no such file'], untagged='sound src/gone.lisp\n')
case('... of no known kind', SOUND, {'#4131': 1}, 1, ['not "KIND PATH"'], untagged='noise src/s.lisp\n')
FORM = {'src/d.lisp': ';;;; d\n(core:defdevice d ()\n  (r 0))\n', 'src/m.lisp': '(DEFBUSMAP m (:bits 16))\n'}
case('... that has its form by now', FORM, {'#4131': 1, '#1259': 1}, 1,
     [':1: device src/d.lisp: the file has the form now', ':2: bus src/m.lisp: the file has the form now'],
     untagged='device src/d.lisp\nbus src/m.lisp\n')
case('... whose sound is left when its registers are done', FORM, {'#4131': 1}, 0, untagged='sound src/d.lisp\n')

where = tempfile.mkdtemp(prefix='by-hand-')
try:
    root = tree(where, {**TWO, 'src/c.lisp': ';; BY HAND (#905): x.\n;; BY HAND (docs/plan.md): y.\n'}, {'#1259': 5, '#3': 1},
                'picture src/a.lisp\n')
    rc, out = run(root, '--update')
    text = (root / 'tools/ci/check-by-hand.py').read_text(encoding='utf-8')
    want = "LEFT = {\n    '#905': 1,\n    '#1259': 2,\n    '#4507': 1,\n    'docs/plan.md': 1,\n}\n"
    if rc or want not in text or '#1259: 5 -> 2' not in out or '#3: 1 -> 0' not in out:
        bad.append(f'--update: exit {rc}, output:\n{out}')
    if run(root)[0]:
        bad.append('--update: the tree does not pass afterwards')
    (root / 'tools/ci/by-hand-untagged.txt').write_text('picture src/gone.lisp\n', encoding='utf-8')
    if run(root, '--update')[0] != 1 or (root / 'tools/ci/check-by-hand.py').read_text(encoding='utf-8') != text:
        bad.append('--update: writes numbers although the list is wrong')
finally:
    shutil.rmtree(where)

print('\n'.join(bad) if bad else 'OK')
sys.exit(1 if bad else 0)
