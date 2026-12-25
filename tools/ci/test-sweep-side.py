#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""test-sweep-side.py CTIL: programs on a side that stays loaded (sweep_side.py). Each finds what the files left and nothing of the one before
it, an error or an endless loop ends one program alone, and an evaluator that ended is loaded again."""
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sweep_side

PRELUDE = Path(__file__).resolve().parents[1] / 'ctil/lisp/prelude.lisp'
LOADED = '(defparameter *n* 5)\n(defun twice (x) (* 2 x))\n'
STORES = '''(setq *n* (+ *n* 1)) (setf (symbol-function 'twice) (lambda (x) x)) (format t "~A ~A~%" *n* (twice 4))'''
READS = '(format t "~A ~A~%" *n* (twice 4))'


def main():
    wrong = []

    def is_so(what, got, wanted):
        if got != wanted:
            wrong.append(f'{what}: {got!r}, wanted {wanted!r}')
    with tempfile.TemporaryDirectory(prefix='test-sweep-side-') as tmp:
        tmp = Path(tmp)
        (tmp / 'files.lisp').write_text(LOADED, encoding='utf-8')
        (tmp / 'bad.lisp').write_text('(format t "so far~%") (car 1)', encoding='utf-8')
        with sweep_side.Sides(sys.argv[1], PRELUDE, 60) as sides:
            side = sides.of([str(tmp / 'files.lisp')], tmp)
            is_so('the same files', sides.of([str(tmp / 'files.lisp')], tmp) is side, True)
            is_so('a program that stores', side.run(STORES, tmp / 'a.lisp', 60), ('6 4\n', '', 0))
            is_so('the next one', side.run(READS, tmp / 'a.lisp', 60), ('5 8\n', '', 0))
            out, why, code = side.run('(format t "in f~%") (finish-output) (car 5)', tmp / 'a.lisp', 60)
            is_so('an error', (out, why.startswith('ctil: ') and 'CAR' in why.upper(), code != 0), ('in f\n', True, True))
            jobs = [('(car 5)', tmp / 'b.lisp'), (READS, tmp / 'c.lisp'), (STORES, tmp / 'd.lisp'), ('(error "no")', tmp / 'e.lisp')]
            is_so('four at once', side.runs(jobs, 60), [False, True, True, False])
            out, why, code = side.run('(format t "in f~%") (finish-output) (loop)', tmp / 'a.lisp', 2)
            is_so('one without an end', (out, why.startswith(sweep_side.HANGS), code != 0), ('in f\n', True, True))
            out, why, code = side.run('(format t "in f 0~%") (finish-output) (loop (format t "noise~%") (finish-output))',
                                      tmp / 'a.lisp', 2, progress=b'in ')
            is_so('one that prints without new setting', (why.startswith(sweep_side.STALLS), code != 0), (True, True))
            is_so('one without an end beside another', side.runs([('(loop)', tmp / 'b.lisp'), (READS, tmp / 'c.lisp')], 2), [False, True])
            is_so('loads until here', side.loads, 1)
            side.process.kill()
            time.sleep(0.2)
            is_so('after its end', side.run(READS, tmp / 'a.lisp', 60), ('5 8\n', '', 0))
            is_so('loads', side.loads, 2)
            out, why, code = sides.of([str(tmp / 'bad.lisp')], tmp).run(READS, tmp / 'a.lisp', 60)
            is_so('files that do not load', (out, 'CAR' in why.upper(), code != 0), ('so far\n', True, True))
    print('\n'.join(wrong) or 'OK')
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
