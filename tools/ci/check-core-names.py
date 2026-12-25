#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check-core-names.py [--root DIR]: a package that uses CORE defines no macro or function under a name that CORE exports.

The symbol is CORE's own there, and a name has one macro: ctil refuses the second DEFMACRO, but only where both files are in
one program. A name that src/core/package.lisp exports newly can so break a machine that no search and no kit of the change
reads. A package that means its own operator names it in its (:shadow ...).

Only what CORE defines by DEFMACRO, or somebody else does, is a clash: a function of CORE's that a file defines again is a
hook, and a type's name may be a function's. Exit 1 when there is one."""
import argparse
import collections
import os
import re
import subprocess
import sys

# read in place of the core's file that defines the name, never beside it
STAND_INS = {'tests/os/win32/featpre.lisp'}
DEFINE = re.compile(r'\((defmacro|defun|in-package)\s+([^\s()]+)')


def bare(name):
    return name.lstrip('#:').strip('"').lower()


def strip(text):
    """TEXT without comments, with nothing but the line ends left of every string"""
    return re.sub(r'"(?:[^"\\]|\\.)*"|#\\.|;[^\n]*', lambda m: '"%s"' % ('\n' * m[0].count('\n')) if m[0][0] == '"' else ' ', text, flags=re.S)


def form(text, at):
    """the form that opens at AT"""
    depth = 0
    for i in range(at, len(text)):
        if text[i] == '(':
            depth += 1
        elif text[i] == ')':
            depth -= 1
            if depth == 0:
                return text[at:i + 1]
    return text[at:]


def packages(texts):
    """the names that each DEFPACKAGE uses, shadows and exports"""
    out = {k: collections.defaultdict(set) for k in ('use', 'shadow', 'export')}
    for text in texts.values():
        for m in re.finditer(r'\(defpackage\s+([^\s()]+)', text):
            body = form(text, m.start())
            for kind, table in out.items():
                for names in re.findall(r'\(:%s\b([^)]*)\)' % kind, body):
                    table[bare(m[1])] |= {bare(n) for n in names.split()}
    return out


def definitions(texts):
    """(package, name, DEFMACRO or DEFUN, file, line) of each definition"""
    for path, text in texts.items():
        package = None
        for m in DEFINE.finditer(text):
            if m[1] == 'in-package':
                package = bare(m[2])
            elif ':' not in m[2]:
                yield package, m[2].lower(), m[1], path, text.count('\n', 0, m.start()) + 1


def clashes(texts):
    tables = packages(texts)
    exported = tables['export']['core']
    if len(exported) < 100:
        sys.exit('check-core-names.py: CORE exports %d names, not even 100: the package is not read right' % len(exported))
    found = list(definitions(texts))
    macros = {name for package, name, kind, _, _ in found if package == 'core' and kind == 'defmacro'}
    known = {name for package, name, _, _, _ in found if package == 'core'}
    for package, name, kind, path, line in found:
        if package == 'core' or name not in exported or 'core' not in tables['use'][package]:
            continue
        if name in tables['shadow'][package] or name not in known:
            continue
        if name in macros or kind == 'defmacro':
            yield package, name, kind, path, line


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--root', default=os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
    root = ap.parse_args().root
    names = subprocess.run(['git', '-C', root, 'ls-files', '*.lisp'], check=True, capture_output=True, text=True).stdout.split('\n')
    texts = {}
    for name in sorted(set(names) - STAND_INS - {''}):
        path = os.path.join(root, name)
        if os.path.exists(path):
            with open(path, encoding='utf-8', errors='replace') as f:
                texts[name] = strip(f.read())
    bad = sorted(clashes(texts), key=lambda c: (c[3], c[4]))
    for package, name, kind, path, line in bad:
        print('%s:%d: (%s %s) in %s, where the name is CORE\'s: shadow it in the package, or name it otherwise'
              % (path, line, kind, name, package))
    print('check-core-names.py: %d files, %d clashes' % (len(texts), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
