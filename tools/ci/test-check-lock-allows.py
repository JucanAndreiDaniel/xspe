#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Unit tests for tools/ci/check-lock-allows.py (#5210)."""

import os
import subprocess
import sys
import tempfile

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'check-lock-allows.py')


def write(root, rel, text):
    p = os.path.join(root, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, 'w', encoding='utf-8') as fh:
        fh.write(text)


def run(root, *extra):
    return subprocess.run([sys.executable, SCRIPT, *extra, root], capture_output=True, text=True)


def main():
    with tempfile.TemporaryDirectory() as d:
        # 1. Empty tree passes (comments, #| block comments |#, docstrings, |foo"bar|, and lock-allow-p ignored)
        write(d, 'tools/ci/lock-allows-left.txt', '# empty\n')
        write(
            d,
            'src/a.lisp',
            '; (lock-allow machine :file ignored)\n'
            '#| (lock-allow machine :file block-ignored #| nested |#) |#\n'
            '(defun |foo"bar| (x) x)\n'
            '(defun lock-allow-p (x) "mentions (lock-allow machine :file in-doc)" x)\n'
            '(defun ok () (lock-allow-p (|foo"bar| #\\))))\n',
        )
        r = run(d)
        assert r.returncode == 0, f'empty tree failed: {r.stderr}'

        # 2. Unlisted lock-allow (including whitespace after '(' and |LOCK-ALLOW|) is rejected
        for form in (
            '(  lock-allow machine :file bad-fn :issue 5210)\n',
            '(|LOCK-ALLOW| machine :file bad-fn :issue 5210)\n',
        ):
            write(d, 'src/a.lisp', form)
            r = run(d)
            assert r.returncode != 0 and 'exceeds baseline 0' in r.stderr, f'expected grow refusal for {form!r}: {r.stderr}'

        # 3. --update records baseline and passes
        write(d, 'src/a.lisp', '(lock-allow machine :file bad-fn :issue 5210)\n')
        r = run(d, '--update')
        assert r.returncode == 0, f'update failed: {r.stderr}'
        r = run(d)
        assert r.returncode == 0, f'baseline pass failed: {r.stderr}'

        # 4. Missing :issue/:owner, :issue nil, :owner "", or whitespace-only :owner "   " are rejected
        for bad_form in (
            '(lock-allow machine :file bad-fn)\n',
            '(lock-allow machine :file bad-fn :issue nil)\n',
            '(lock-allow machine :file bad-fn :owner NIL)\n',
            '(lock-allow machine :file bad-fn :owner "")\n',
            '(lock-allow machine :file bad-fn :owner "   ")\n',
            '(lock-allow machine :file bad-fn :owner "\t  ")\n',
        ):
            write(d, 'src/a.lisp', bad_form)
            r = run(d)
            assert r.returncode != 0 and ':issue or :owner' in r.stderr, f'expected owner refusal for {bad_form!r}: {r.stderr}'

        # 4b. Non-empty string :owner and embedded #\) char literal pass within baseline
        write(d, 'src/a.lisp', '(lock-allow machine :file bad-fn :owner "dravee")\n')
        r = run(d)
        assert r.returncode == 0, f'string owner failed: {r.stderr}'

        # 5. Direct *ctil-lock-allows* mutation and defmacro wrapper outside src/core/lock.lisp are refused
        write(d, 'src/evade.lisp', '(push (list \'machine :file \'fn 1 nil) *ctil-lock-allows*)\n')
        r = run(d)
        assert r.returncode != 0 and '*ctil-lock-allows*' in r.stderr, f'expected mutation refusal: {r.stderr}'
        write(d, 'src/evade.lisp', '(defmacro my-allow (f) `(lock-allow machine :file ,f :issue 1))\n')
        r = run(d)
        assert r.returncode != 0 and 'may not wrap lock-allow' in r.stderr, f'expected macro wrap refusal: {r.stderr}'
        os.remove(os.path.join(d, 'src/evade.lisp'))

        # 6. src/core/lock.lisp is NOT skipped for real lock-allow entries
        write(d, 'src/core/lock.lisp', '(lock-allow line :file bad-core :issue 5210)\n')
        r = run(d)
        assert r.returncode != 0 and 'src/core/lock.lisp' in r.stderr, f'expected lock.lisp check: {r.stderr}'
        os.remove(os.path.join(d, 'src/core/lock.lisp'))

        # 7. Shrinking below baseline requires --update (strictly downward ratchet)
        write(d, 'src/a.lisp', '(defun fixed () 0)\n')
        r = run(d)
        assert r.returncode != 0 and 'below baseline 1' in r.stderr, f'expected shrink-update prompt: {r.stderr}'
        r = run(d, '--update')
        assert r.returncode == 0, f'shrink update failed: {r.stderr}'
        r = run(d)
        assert r.returncode == 0, f'post-shrink pass failed: {r.stderr}'

    print('test-check-lock-allows: PASS')
    return 0


if __name__ == '__main__':
    sys.exit(main())
