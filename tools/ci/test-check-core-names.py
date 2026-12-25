#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""test-check-core-names.py: check-core-names.py on small trees of its own"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
# CORE has to export a hundred names, or the check says that it was not read right
CORE = '(defpackage :core\n  (:use :cl)\n  (:export #:oc-add #:hook #:s16 %s))\n' % ' '.join('#:n%d' % i for i in range(100))
MATHS = "(in-package :core)\n(defmacro oc-add (w a b) `(+ ,a ,b))\n(defun hook () nil)\n(deftype s16 () '(signed-byte 16))\n"
OLD = '(defpackage :isa.old\n  (:use :cl :core)%s)\n'

CASES = [
    ('a macro of the name', OLD % '', "(in-package :isa.old)\n(defmacro oc-add (n a b) `(- ,a ,b))\n", 1),
    ('a function of the name', OLD % '', '(in-package :isa.old)\n(defun oc-add (x y) (- x y))\n', 1),
    ('a macro where the core has a function', OLD % '', '(in-package :isa.old)\n(defmacro hook () 1)\n', 1),
    ('below a string of three lines', OLD % '', '(in-package :isa.old) (defvar *x* "a\nb\nc")\n(defmacro oc-add () 1)\n', 1, 4),
    ('shadowed', OLD % '\n  (:shadow #:oc-add)', '(in-package :isa.old)\n(defmacro oc-add (n a b) (list n a b))\n', 0),
    ('a hook defined again', OLD % '', '(in-package :isa.old)\n(defun hook () 1)\n', 0),
    ("a function by a type's name", OLD % '', '(in-package :isa.old)\n(defun s16 (x) x)\n', 0),
    ('no use of the core', '(defpackage :isa.old (:use :cl))\n', '(in-package :isa.old)\n(defmacro oc-add () 1)\n', 0),
    ('in a comment and in a string', OLD % '', '(in-package :isa.old)\n; (defmacro oc-add () 1)\n(defvar *x* "(defmacro oc-add () 1)")\n', 0),
    ("another package's name", OLD % '', '(in-package :isa.old)\n(defmacro isa.new::oc-add () 1)\n', 0),
]


def run(files):
    with tempfile.TemporaryDirectory() as tree:
        for name, text in files.items():
            path = os.path.join(tree, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, 'w', encoding='utf-8') as f:
                f.write(text)
        subprocess.run(['git', 'init', '-q', tree], check=True)
        subprocess.run(['git', '-C', tree, 'add', '-A'], check=True)
        return subprocess.run([sys.executable, os.path.join(HERE, 'check-core-names.py'), '--root', tree], capture_output=True, text=True)


def main():
    bad = 0
    for what, package, code, want, *line in CASES:
        got = run({'src/core/package.lisp': CORE, 'src/core/maths.lisp': MATHS, 'src/isa/old/package.lisp': package, 'src/isa/old/sem.lisp': code})
        ok = got.returncode == want and (want == 0 or 'src/isa/old/sem.lisp:%d:' % (line or [2])[0] in got.stdout)
        print('%s: %s' % ('ok' if ok else 'FAIL', what))
        if not ok:
            print(got.stdout + got.stderr)
        bad += not ok
    got = run({'src/core/package.lisp': '(defpackage :core (:use :cl) (:export #:a))\n'})
    ok = got.returncode == 1 and 'not even 100' in got.stderr
    print('%s: a package that is not read right' % ('ok' if ok else 'FAIL'))
    return 1 if bad or not ok else 0


if __name__ == '__main__':
    sys.exit(main())
