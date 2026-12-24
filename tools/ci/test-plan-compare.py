#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/plan-compare.py on small plan sets (test ci_plan_compare): lists shared otherwise, the two ways to write a quote and
conditions twice are no difference; a price, a variant, an instruction, a file or a set lost exits 1; what the script cannot
judge is named and exits 3, what it cannot read 2. Prints OK, or each case that differs. With an argument that script is tried."""
import os
import subprocess
import sys
import tempfile

SCRIPT = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), 'plan-compare.py')
HEAD = ';;;; toy plans. GENERATED.\n(in-package :isel)\n'
TILES = '((ISA.X::ADD :OP 1) ((:CC ISA.X::CMP) :OP 2))'


def file(plans, notes='((ISA.T::HALT "no case"))', tiles=TILES, does='(setq V (cons (append (car V) (car p)) (cdr p)))'):
    return HEAD + "(let ((p '((%s) . %s))) %s)\n(setq W (append '%s W))\n" % (plans, notes, does, tiles)


ADD = '(ISA.T::ADD (504 ((= ISA.T::RC 0) (/= ISA.T::RD 0)) (((:GPR ISA.T::RD) :OP ISA.X::ADD :I64 (:I64 :I64))) NIL))'
SUB = '(ISA.T::SUB (252 ((= ISA.T::RC 0)) (((:GPR ISA.T::RD) :LEAF 0)) NIL) (756 ((= ISA.T::RC 1)) (((:GPR ISA.T::RD) :LEAF 1)) NIL))'
MUL = '(ISA.T::MUL (100 ((= ISA.T::RC 0)) (((:GPR ISA.T::RD) :LEAF 0)) NIL) (200 ((= ISA.T::RC 0)) (((:GPR ISA.T::RD) :LEAF 1)) NIL))'
PICK = '(ISA.T::SEL (504 NIL (((:GPR ISA.T::RD) :STATIC (= ISA.T::RC 0) (:LEAF 0) (:LEAF 1))) NIL))'
DEEP = PICK.replace('(:LEAF 1))', '(:STATIC (= ISA.T::RD 0) NIL (:LEAF 1)))')
BASE = file(ADD + ' ' + SUB)
# the same with labels, a shared tail and a condition that stands twice, in another order
SHARED = file('(ISA.T::ADD . #1=((504 ((/= ISA.T::RD . #2=(0)) (= ISA.T::RC . #2#) (/= ISA.T::RD 0)) (((:GPR . #3=(ISA.T::RD)) '
              ':OP ISA.X::ADD :I64 (:I64 . #4=(:I64)))) NIL))) (ISA.T::SUB (252 ((= ISA.T::RC . #2#)) (((:GPR . #3#) :LEAF . #2#)) NIL) '
              '(756 ((= ISA.T::RC 1)) (((:GPR . #3#) :LEAF 1)) NIL))')
QUOTED = ("((X . '0) (Y '(A B)))", "((X . #1=(COMMON-LISP:QUOTE . #2=(0))) (Y (COMMON-LISP:QUOTE (A B . COMMON-LISP:NIL))))")
OTHER = HEAD + '(define-other-plans :T (("add" 1025 ("OpIAdd" 0 1))))\n'
FINE = 'Nothing is dearer or lost, and all that differs was judged.'
CASES = [  # what, NEW, OLD, exit, words that must stand in what it prints, words that must not
    ('the same bytes', BASE, BASE, 0, ['1 same bytes', FINE], ['| plan file']),
    ('shared otherwise, a condition twice', SHARED, BASE, 0, ['1 same plans', FINE], ['| plan file']),
    ('a quote written out', file(ADD, tiles=QUOTED[1]), file(ADD, tiles=QUOTED[0]), 0, ['1 same plans'], ['differs,']),
    ('cheaper', BASE.replace('(504 ', '(252 '), BASE, 0, ['**Cheaper**', 'add, in 1 of 1 sets', FINE], ['**Dearer**']),
    ('dearer', BASE.replace('(756 ', '(1008 '), BASE, 1, ['**Dearer**', 'sub 756 to 1008', 'Something is dearer.'], ['**Lost**']),
    ('an instruction lost', file(SUB), BASE, 1, ['**Lost**', 'add, in 1 of 1 sets', 'Something is lost.'], ['**Dearer**']),
    ('and refused now', file(SUB, '((ISA.T::HALT "no case") (ISA.T::ADD "no covering"))'), BASE, 1, ['add, in 1 of 1 sets', 'Something is lost.'], []),
    ('a variant lost', file(ADD + ' ' + SUB.replace(' (756 ((= ISA.T::RC 1)) (((:GPR ISA.T::RD) :LEAF 1)) NIL)', '')), BASE, 1,
     ['sub, 1 of 2 variants', 'Something is lost.'], ['**New**']),
    ('all plans lost', file(''), BASE, 1, ['add, in 1', 'sub, in 1'], []),
    ('an instruction new', BASE, file(SUB), 0, ['**New**', 'add, only for (/= ISA.T::RD 0) (= ISA.T::RC 0), in 1 of 1 sets'], ['**Lost**']),
    ('a guest named beside', file(ADD.replace('ISA.T::ADD ', 'ISA.T::ADD ISA.T::T16 ')), file(ADD), 1, ['add (t16)', '**Lost**'], []),
    ('of two with one condition, one dearer', file(MUL.replace('(200 ', '(900 ')), file(MUL), 1, ['mul 200 to 900'], []),
    ('of two with one condition, one lost', file(MUL.replace(' (200 ((= ISA.T::RC 0)) (((:GPR ISA.T::RD) :LEAF 1)) NIL)', '')), file(MUL), 1,
     ['mul, 1 of 2 variants', 'Something is lost.'], []),
    ('cut otherwise', BASE.replace('(= ISA.T::RC 1)', '(/= ISA.T::RC 0)'), BASE, 3, ['conditions cut otherwise: sub', 'Not judged'], ['**Lost**', FINE]),
    ('a condition more, and dearer', BASE.replace('(756 ((= ISA.T::RC 1))', '(7560 ((= ISA.T::RC 1) (= ISA.T::RD 1))'), BASE, 3,
     ['conditions cut otherwise: sub'], [FINE]),
    ('another body', BASE.replace(':LEAF 1)', ':LEAF NIL)'), BASE, 3, ['another body at the same price: sub'], [FINE]),
    ('another body beside a cheaper variant', BASE.replace(':LEAF 1)', ':LEAF NIL)').replace('(252 ', '(1 '), BASE, 3,
     ['**Cheaper**', 'another body at the same price: sub'], [FINE]),
    ('cheaper, and a case left out', file(PICK.replace('(504 ', '(252 ').replace('(:LEAF 1))', 'NIL)')), file(PICK), 3,
     ['**Cheaper**', 'another body, and one that leaves cases out: sel'], [FINE]),
    ('cheaper, and the case was out before', file(PICK.replace('(504 ', '(252 ').replace('(:LEAF 1))', 'NIL)')), file(PICK.replace('(:LEAF 1))', 'NIL)')), 0,
     ['**Cheaper**', FINE], []),
    ('cheaper, and more cases reach the gap', file(DEEP.replace('(504 ', '(252 ').replace('RC 0', 'RC 9')), file(DEEP), 3,
     ['**Cheaper**', 'another body, and one that leaves cases out: sel'], [FINE]),
    ('a case refused beside a plan', file(ADD, '((ISA.T::ADD "no covering of one of its cases"))'), file(ADD, 'NIL'), 3,
     ['refused in part: no covering of one of its cases: add', 'Not judged'], [FINE]),
    ('and refused no more', file(ADD, 'NIL'), file(ADD, '((ISA.T::ADD "no covering of one of its cases"))'), 0, ['refused in part before, and not now: add', FINE], []),
    ('variants in another order', file(MUL), file('(ISA.T::MUL ' + ' '.join(reversed(['(100' + MUL.split('(100')[1].split(' (200')[0],
                                                                                    '(200' + MUL.split('(200')[1][:-1]])) + ')'), 3, ['in another order: mul'], [FINE]),
    ('refused for another reason', file(ADD, '((ISA.T::HALT "past the budget"))'), file(ADD), 0, ['**Refused**', 'past the budget: halt', FINE], []),
    ('refusals in another order', file(ADD, '((ISA.T::ADD "b") (ISA.T::ADD "a"))'), file(ADD, '((ISA.T::ADD "a") (ISA.T::ADD "b"))'), 0,
     ['1 same plans', FINE], ['**Refused**']),
    ('refused before, not searched now', file(ADD, 'NIL'), file(ADD), 3, ['not searched now: halt'], [FINE]),
    ('a tile more', file(ADD, tiles=TILES[:-1] + ' (ISA.X::NEG :OP 3))'), file(ADD), 0, [FINE], []),
    ('a tile gone that no plan uses', file(ADD, tiles='((ISA.X::ADD :OP 1))'), file(ADD), 0, [FINE], []),
    ('a tile changed that a plan uses', file(ADD, tiles=TILES.replace(':OP 1', ':OP 7')), file(ADD), 3, ['in use: ISA.X::ADD'], [FINE]),
    ('the plans go elsewhere', file(ADD, does='(setq V p)'), file(ADD), 3, ['what the file does with its plans'], [FINE]),
    ('another kind of file', OTHER.replace('1025', '999999'), OTHER, 3, ['no list of plans: the whole file', 'Not judged'], [FINE]),
    ('empty', '', BASE, 2, ['OLD is a list of plans, and NEW is none, or is one of another form'], [FINE]),
    ('cut after its first form', HEAD, BASE, 2, ['OLD is a list of plans, and NEW is none, or is one of another form'], [FINE]),
    ('cut before its last form', BASE[:BASE.index('(setq W')], BASE, 2, ['OLD is a list of plans, and NEW is none, or is one of another form'], [FINE]),
    ('cut within a list', BASE[:-20], BASE, 2, ['the file ends within a list'], [FINE]),
    ('a label that is not there', BASE.replace(':LEAF 1', ':LEAF #7#'), BASE, 2, ['#7# stands before what it names'], [FINE]),
    ('no text', BASE.encode() + b'\xff', BASE, 2, ['cannot be read', 'a.lisp in s:'], [FINE]),
    ('a price that is none', BASE.replace('(756 ', '(X '), BASE, 2, ['SUB has a variant that is no (price'], [FINE]),
]
SHUT = None    # a file, or a planfiles/, that nobody may read
TREES = [  # what, NEW, OLD, each {set: {file: text}}, arguments, then as above
    ('no set in common', {'s': {'a.lisp': BASE}}, {'t': {'a.lisp': BASE}}, [], 2, ['no set * in common'], []),
    ('a file new', {'s': {'a.lisp': BASE, 'b.lisp': BASE}}, {'s': {'a.lisp': BASE}}, [], 0, ['Only in NEW: `b.lisp`', FINE], []),
    ('a file lost', {'s': {'a.lisp': BASE}}, {'s': {'a.lisp': BASE, 'b.lisp': BASE}}, [], 1, ['Only in OLD: `b.lisp`', 'the whole file', 'Something is lost.'], [FINE]),
    ('no file at all', {'s': {}}, {'s': {'a.lisp': BASE}}, [], 1, ['Only in OLD: `a.lisp`', 'Something is lost.'], [FINE]),
    ('a set new', {'s': {'a.lisp': BASE}, 't': {'a.lisp': BASE}}, {'s': {'a.lisp': BASE}}, [], 0, ['Sets that only NEW has: t', FINE], []),
    ('a set lost', {'s': {'a.lisp': BASE}}, {'s': {'a.lisp': BASE}, 't': {'a.lisp': BASE}}, [], 1, ['sets that only OLD has: t', 'Something is lost.'], [FINE]),
    ('but not asked for', {'s': {'a.lisp': BASE}}, {'s': {'a.lisp': BASE}, 't': {'a.lisp': BASE}}, ['--kits', 's*'], 0, [FINE], ['only OLD']),
    ('each lost name', {'s': {'a.lisp': file('')}}, {'s': {'a.lisp': BASE}}, ['--names', '1'], 1, ['add, in 1', 'sub, in 1'], ['more']),
    ('a file that cannot be opened', {'s': {'a.lisp': SHUT}}, {'s': {'a.lisp': BASE}}, [], 2, ['cannot be read', 'a.lisp in s:'], [FINE]),
    ('a folder that cannot be listed', {'s': SHUT}, {'s': {'a.lisp': BASE}}, [], 2, ['plan-compare.py: ', 'planfiles'], [FINE]),
    ('the first of the others', {'s': {'a.lisp': BASE}}, {'s': {'a.lisp': file('')}}, ['--names', '1'], 0, ['and 1 more', FINE], []),
]


def run(new, old, args):
    with tempfile.TemporaryDirectory() as d:
        for side, sets in (('new', new), ('old', old)):
            for s, files in sets.items():
                folder = os.path.join(d, side, s, 'planfiles')
                os.makedirs(folder)
                shut = [folder] if files is SHUT else [os.path.join(folder, f) for f, text in files.items() if text is SHUT]
                for f, text in (files or {}).items():
                    with open(os.path.join(folder, f), 'wb') as o:
                        o.write(text if isinstance(text, bytes) else (text or '').encode())
                for path in shut:
                    os.chmod(path, 0)
                    if os.access(path, os.R_OK):    # root may read it all the same
                        return None
        r = subprocess.run([sys.executable, SCRIPT, os.path.join(d, 'new'), os.path.join(d, 'old')] + args, capture_output=True, text=True, timeout=60)
        for s, files in new.items():
            if files is SHUT:
                os.chmod(os.path.join(d, 'new', s, 'planfiles'), 0o700)    # so that it can go
        return r.returncode, r.stdout + r.stderr


def main():
    wrong = 0
    trees = [(w, {'s': {'a.lisp': n}}, {'s': {'a.lisp': o}}, [], c, h, x) for w, n, o, c, h, x in CASES] + TREES
    for what, new, old, args, code, has, hasnot in trees:
        got = run(new, old, args)
        if got is None:
            print('not tried here: %s' % what)
            continue
        bad = ['exit %d, not %d' % (got[0], code)] if got[0] != code else []
        bad += ['no "%s"' % h for h in has if h not in got[1]] + ['"%s"' % h for h in hasnot if h in got[1]]
        if bad:
            wrong += 1
            print('%s: %s\n%s' % (what, '; '.join(bad), got[1]))
    print('%d of %d cases differ' % (wrong, len(trees)) if wrong else 'OK: %d cases' % len(trees))
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
