#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/body-sweep.py CTIL on a toy ISA (test ci_body_sweep): the same functions as DEFSEMANTICS pass, each planted
fault is found, also those that only the edge of a comparison shows, and what no state meets or varies is no pass.
Prints OK, or each case that went another way."""
import concurrent.futures
import importlib.util
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
HERE = Path(__file__).resolve().parent

HEAD = """(defpackage :isa.toy (:use :cl :core))
(in-package :isa.toy)
(defstruct (toy (:conc-name toy-))
  (regs (make-array 8 :element-type 'u32 :initial-element 0) :type (simple-array u32 (8)))
  (ctl (make-array 4 :element-type 'u32 :initial-element 0) :type (simple-array u32 (4)))
  (acc 0 :type u32) (flag 0 :type u32)
  (bank (make-array 4 :element-type 'u32 :initial-element 0) :type (simple-array u32 (4))))
(defisa toy :width 16 :endian :big :state toy)
(defparameter *shift* (make-array 4 :element-type 'u8 :initial-contents '(0 4 8 12)))
(declaim (type (simple-array u8 (4)) *shift*))
(defparameter *model* 0)
(declaim (type u8 *model*))
"""
OLD = HEAD + """
(defun toy-sat (cpu v)
  (declare (type toy cpu) (type (signed-byte 64) v))
  (cond ((> v #x7FFFFFFF) (setf (toy-flag cpu) (logior (toy-flag cpu) 1)) #x7FFFFFFF)
        ((< v #x-80000000) (setf (toy-flag cpu) (logior (toy-flag cpu) 2)) #x-80000000)
        (t v)))
(defun toy-mac (cpu a b sh)
  (declare (type toy cpu) (type (unsigned-byte 3) a b) (type (unsigned-byte 2) sh))
  (let ((p (* (sext 32 (aref (toy-regs cpu) a)) (sext 32 (aref (toy-regs cpu) b)))))
    (setf (toy-acc cpu) (wrap 32 (toy-sat cpu (ash p (- (aref *shift* sh))))))))
(defun toy-put (cpu n v)
  (declare (type toy cpu) (type (unsigned-byte 3) n) (type u32 v))
  (case n
    ((0 1) (setf (aref (toy-ctl cpu) n) (wrap 16 v)))
    (2 (setf (aref (toy-ctl cpu) 2) (aref (toy-ctl cpu) 3) (aref (toy-ctl cpu) 3) v))
    (7 (host-mem-write32 (logand v #xFFFFFFFC) (toy-acc cpu)))
    (t (setf (aref (toy-regs cpu) n) v))))
(definsn toy mac "0001 a:3 b:3 sh:2 ...." (toy-mac cpu a b sh))
(definsn toy put "0010 n:3 b:3 ......" (toy-put cpu n (aref (toy-regs cpu) b)))
(definsn toy lim "0011 a:3 b:3 ......"
  (declare (ignore b))
  (setf (toy-acc cpu) (min #x12345678 (aref (toy-regs cpu) a))))
(definsn toy nop "0100 ............" nil)
"""
NEW = HEAD + """
(defsemantics toy toy-sat ((v (signed-byte 64)))
  "V as 32 bits hold it"
  (cond ((> v #x7FFFFFFF) (setf (toy-flag cpu) (logior (toy-flag cpu) 1)) #x7FFFFFFF)
        ((< v #x-80000000) (setf (toy-flag cpu) (logior (toy-flag cpu) 2)) #x-80000000)
        (t v)))
(definsn toy mac "0001 a:3 b:3 sh:2 ...."
  (let ((p (* (sext 32 (aref (toy-regs cpu) a)) (sext 32 (aref (toy-regs cpu) b)))))
    (setf (toy-acc cpu) (wrap 32 (toy-sat cpu (ash p (- (aref *shift* sh))))))))
(defsemantics toy toy-put ((n (unsigned-byte 3)) (v u32))
  "V into register N"
  (case n
    ((0 1) (setf (aref (toy-ctl cpu) n) (wrap 16 v)))
    (2 (setf (aref (toy-ctl cpu) 2) (aref (toy-ctl cpu) 3)) (setf (aref (toy-ctl cpu) 3) v))
    (7 (host-mem-write32 (logand v #xFFFFFFFC) (toy-acc cpu)))
    (t (setf (aref (toy-regs cpu) n) v))))
(definsn toy put "0010 n:3 b:3 ......" (toy-put cpu n (aref (toy-regs cpu) b)))
(definsn toy lim "0011 a:3 b:3 ......"
  (declare (ignore b))
  (let ((x (aref (toy-regs cpu) a))) (setf (toy-acc cpu) (min #x12345678 x))))
(definsn toy nop "0100 ............" nil)
"""
LIM = '(let ((x (aref (toy-regs cpu) a))) (setf (toy-acc cpu) (min #x12345678 x)))'
SET_LIMIT = '(defun toy-reset () (setf *model* 1))\n'


def both(*pairs):
    """OLD and NEW with each PAIR's text put in place on both sides"""
    def put(t):
        for a, b in pairs:
            assert a in t, a
            t = t.replace(a, b)
        return t
    return put


# name, the old file, the new file, options, exit code, what the output has to say
CASES = [
    ('the same', OLD, NEW, [], 0, ['3 instructions', ' 0 differ', 'PASS']),
    ('nothing changed', NEW, NEW, [], 2, ['nothing to compare']),
    ('upper limit one less', OLD, NEW.replace('(> v #x7FFFFFFF)', '(> v #x7FFFFFFE)'), [], 1, ['differ', 'MAC', 'FLAG']),
    ('lower limit one more', OLD, NEW.replace('(< v #x-80000000)', '(< v #x-7FFFFFFF)'), [], 1, ['differ', 'MAC', 'FLAG']),
    ('the other flag', OLD, NEW.replace('(toy-flag cpu) 2)', '(toy-flag cpu) 4)'), [], 1, ['differ', 'FLAG']),
    ('two moves the wrong way round', OLD, NEW.replace(
        '(setf (aref (toy-ctl cpu) 2) (aref (toy-ctl cpu) 3)) (setf (aref (toy-ctl cpu) 3) v)',
        '(setf (aref (toy-ctl cpu) 3) v) (setf (aref (toy-ctl cpu) 2) (aref (toy-ctl cpu) 3))'), [], 1, ['differ', 'PUT', 'CTL 2']),
    ('a key less', OLD, NEW.replace('((0 1) (setf', '((0) (setf'), [], 1, ['differ', 'PUT']),
    ('another address', OLD, NEW.replace('#xFFFFFFFC) (toy-acc', '#xFFFFFFFE) (toy-acc'), [], 1, ['differ', 'PUT', 'event']),
    ('a register one off', OLD, NEW.replace('(sext 32 (aref (toy-regs cpu) b))', '(sext 32 (aref (toy-regs cpu) (logxor b 1)))'), [], 1,
     ['differ', 'MAC']),
    ('one number of 32 bits', OLD, NEW.replace(LIM, f'(if (= (aref (toy-regs cpu) a) #x7654321) (setf (toy-acc cpu) 0) {LIM})'), [], 1,
     ['differ', 'LIM']),
    ('an instruction gone', OLD, NEW.replace('(definsn toy nop "0100 ............" nil)\n', ''), [], 0, ['gone, not compared: ', 'NOP']),
]
never = both(('(min #x12345678 (aref (toy-regs cpu) a))', '(min #x12345678 (logand 255 (aref (toy-regs cpu) a)))'))(OLD)
never_new = NEW.replace('(min #x12345678 x)', '(min #x12345678 (logand 255 x))')
CASES += [
    ('an edge that nothing meets', never, never_new, [], 1, [' 0 differ', 'NO PASS: TOY/LIM 0', 'FAIL']),
    ('that edge taken as given', never, never_new, ['--never', 'TOY/LIM 0'], 0, ['taken as given', "given: --never 'TOY/LIM 0'", 'PASS']),
]
CASES += [
    ('a flag that keeps to its bits', OLD, NEW, ['--stored', 'FLAG=3'], 0, [' 0 differ', "given: --stored 'FLAG=3'", 'PASS']),
    ('a flag that leaves its bits', OLD, NEW, ['--stored', 'FLAG=1'], 1, [' 0 differ', 'NO PASS: other bits than --stored says, new:', 'leaves FLAG.0=', 'FAIL']),
]
CASES += [
    ('a small count, that the instruction makes larger', OLD, NEW, ['--small', 'FLAG=1'], 0, [' 0 differ', "given: --small 'FLAG=1'", 'PASS']),
    ('an instruction left out', OLD, NEW.replace('((0 1) (setf', '((0) (setf'), ['--skip', 'put'], 0, [' 0 differ', "given: --skip 'put'", 'PASS']),
]
# an immediate in two halves, 0 only where both are: no half's own turn gives it, and here no case is at random
IMM = """(definsn toy imm "0101 hi:6 lo:6" ({}))"""
IMM_OLD = OLD + IMM.format('toy-imm cpu hi lo').replace('(definsn', """(defun toy-imm (cpu hi lo)
  (declare (type toy cpu) (type (unsigned-byte 6) hi lo))
  (setf (toy-flag cpu) (if (= (logior (ash hi 6) lo) 0) 1 0)))
(definsn""")
IMM_NEW = NEW + IMM.format('setf (toy-flag cpu) (if (= (logior (ash hi 6) lo) 0) 1 0)')
CASES += [
    ('both halves 0', IMM_OLD, IMM_NEW, ['--insn', 'imm', '--count', '60'], 0, [' 0 differ', 'PASS']),
    ('both halves 0, the other flag', IMM_OLD, IMM_NEW.replace('0) 1 0)', '0) 0 0)'), ['--insn', 'imm', '--count', '60'], 1, ['differ', 'IMM']),
]
# a table of 4 read with an index up to 7: where it stopped is said
TAB = '(definsn toy tab "0110 a:3 ........." (setf (toy-acc cpu) (aref *shift* a)))'
TAB_OLD = OLD + '(defun toy-tab (cpu a) (declare (type toy cpu) (type (unsigned-byte 3) a)) (setf (toy-acc cpu) (aref *shift* a)))' + TAB.replace(
    '(setf (toy-acc cpu) (aref *shift* a))', '(toy-tab cpu a)')
CASES += [('a state that the code cannot take', TAB_OLD, NEW + TAB, ['--insn', 'tab'], 2, ['find0: after the case TAB ', 'out of range'])]
model = OLD.replace('(min #x12345678 ', '(min (+ *model* #x12345678) ') + SET_LIMIT
model_new = NEW.replace('(min #x12345678 ', '(min (+ *model* #x12345678) ') + SET_LIMIT
CASES += [
    ('a variable that is set', model, model_new, [], 1, [' 0 differ', 'NO PASS: *MODEL* is set', 'FAIL']),
    ('that variable as it is', model, model_new, ['--fixed', '*model*'], 0, [' 0 differ', '(--fixed)', 'PASS']),
    ('a table with another number', OLD, NEW.replace("'(0 4 8 12)", "'(0 4 8 13)"), [], 1, ['differ', 'MAC']),
]
# a constant and a table whose readers keep every letter: who reads them runs all the same
HELD = """(defconstant +mask+ 255)
(defparameter *row* (make-array 4 :element-type 'u8 :initial-contents '(1 2 3 4)))
(declaim (type (simple-array u8 (4)) *row*))
(defun toy-held (cpu a) (declare (type toy cpu) (type (unsigned-byte 2) a)) (setf (toy-flag cpu) (logand +mask+ (toy-acc cpu)) (toy-acc cpu) (aref *row* a)))
(definsn toy held "0111 a:2 .........." (toy-held cpu a))
"""
CASES += [
    ('a constant and a table as they were', OLD + HELD, OLD + HELD, [], 2, ['nothing to compare']),
    ('a constant with another number', OLD + HELD, OLD + HELD.replace('+mask+ 255', '+mask+ 127'), [], 1, ['1 instructions', 'differ', 'HELD', 'FLAG']),
    ('a table with another number, its reader untouched', OLD + HELD, OLD + HELD.replace('(1 2 3 4)', '(1 2 3 5)'), [], 1, ['1 instructions', 'differ', 'HELD', 'ACC']),
]
# what the instruction's function returns: cycles, to a step that adds them up
TOOK = """(defun toy-took (cpu a) (declare (type toy cpu) (type (unsigned-byte 3) a)) (setf (toy-acc cpu) a) (if (= a 5) 3 2))
(definsn toy took "0101 a:3 ........." (toy-took cpu a))
"""
TOOK_NEW = '(definsn toy took "0101 a:3 ........." (setf (toy-acc cpu) a) (if (= a 5) 3 2))\n'
CASES += [
    ('the cycles as they were', OLD + TOOK, NEW + TOOK_NEW, ['--insn', 'took'], 0, [' 0 differ', 'PASS']),
    ('a cycle more', OLD + TOOK, NEW + TOOK_NEW.replace(' 3 2)', ' 4 2)'), ['--insn', 'took'], 1, ['differ', 'TOOK', 'old value 3', 'new value 4']),
    ('a cycle more that nobody reads', OLD + TOOK, NEW + TOOK_NEW.replace(' 3 2)', ' 4 2)'), ['--insn', 'took', '--no-value'], 0,
     [' 0 differ', 'given: --no-value\n', 'PASS']),
]
# a vector outside the state that an instruction changes and reads
LINES = """(defparameter *lines* (make-array 8 :element-type 'u8 :initial-element 0))
(declaim (type (simple-array u8 (8)) *lines*))
(definsn toy out "0101 a:3 b:3 ......"
  (setf (toy-flag cpu) (aref *lines* b) (aref *lines* a) (logand 255 (aref (toy-regs cpu) b))))
"""
LINES_NEW = LINES.replace('(toy-regs cpu) b', '(toy-regs cpu) (logand b 7)')
CASES += [
    ('a vector that is set', OLD + LINES, NEW + LINES_NEW, [], 1, ['NO PASS: *LINES* is set', 'NO PASS: the instructions change *LINES*', 'FAIL']),
    ('that vector as it is', OLD + LINES, NEW + LINES_NEW, ['--fixed', '*lines*'], 1, ['NO PASS: the instructions change *LINES*', 'FAIL']),
    ('that vector drawn', OLD + LINES, NEW + LINES_NEW, ['--drawn', '*lines*'], 0, [' 0 differ', '*LINES*: drawn', "given: --drawn '*lines*'", 'PASS']),
    ('another element of it', OLD + LINES, NEW + LINES_NEW.replace('*lines* a)', '*lines* (logxor a 1))'), ['--drawn', '*lines*'], 1, ['differ', 'OUT', '*LINES*']),
    ('a number drawn', model, model_new, ['--drawn', '*model*:8'], 0, [' 0 differ', '*MODEL*: drawn', 'PASS']),
    ('a number of no size drawn', model, model_new, ['--drawn', '*model*'], 2, ['say the bits, *MODEL*:16']),
]
rare = OLD.replace('(toy-put cpu n (aref (toy-regs cpu) b))', '(if (= (* (aref (toy-regs cpu) b) 3) #x1FFFFFFF7) (toy-put cpu n 5) (toy-put cpu n 6))')
rare_new = NEW.replace('(toy-put cpu n (aref (toy-regs cpu) b))', '(if (= (* 3 (aref (toy-regs cpu) b)) #x1FFFFFFF7) (toy-put cpu n 5) (toy-put cpu n 6))')
CASES += [
    ('a state that only its caller knows', rare, rare_new.replace('(toy-put cpu n 5)', '(toy-put cpu n 4)'),
     ['--efforts', '0', '--with', 'put ' + ' '.join(f'REGS.{i}=AAAAAAA7' for i in range(8))], 1, ['differ', 'PUT']),
]
# differences that a weak hash of the state loses: the top bit of two registers, and one bit of both halves of a wide one
WIDE = '(bank (make-array 4 :element-type \'u32'
wide = both((WIDE, """(two (make-array 2 :element-type 'u64 :initial-element 0) :type (simple-array u64 (2)))
  (vec (make-array 1 :element-type '(unsigned-byte 128) :initial-element 0) :type (simple-array (unsigned-byte 128) (1)))
  """ + WIDE))
TWO = """(definsn toy two "0101 a:3 b:3 ......"
  (setf (aref (toy-two cpu) 0) (ash (aref (toy-regs cpu) a) 32) (aref (toy-two cpu) 1) (ash (aref (toy-regs cpu) b) 32)))
"""
VEC = """(definsn toy vec "0110 a:3 ........."
  (let ((x (aref (toy-regs cpu) a))) (setf (aref (toy-vec cpu) 0) (logior x (ash x 64)))))
"""
wide_old = wide(OLD) + TWO + VEC
wide_new = wide(NEW) + TWO.replace('(aref (toy-regs cpu) b)', '(aref (toy-regs cpu) (logand b 7))') + VEC.replace('(logior x (ash x 64))', '(logior (ash x 64) x)')
top = both(('(ash (aref (toy-regs cpu) a) 32)', '(logxor #x8000000000000000 (ash (aref (toy-regs cpu) a) 32))'),
           ('(ash (aref (toy-regs cpu) (logand b 7)) 32)', '(logxor #x8000000000000000 (ash (aref (toy-regs cpu) (logand b 7)) 32))'))
halves = both(('(logior (ash x 64) x)', '(logxor (logior (ash x 64) x) #x80000000000000008000000000000000)'))
CASES += [
    ('registers of 64 and 128 bits', wide_old, wide_new, [], 0, [' 0 differ', 'PASS']),
    ('the top bit of two registers', wide_old, top(wide_new), [], 1, ['differ', 'TWO 0', 'TWO 1']),
    ('a bit of both halves', wide_old, halves(wide_new), [], 1, ['differ', 'VEC 0']),
]

# in parts: LOW never comes near TOY-SAT's bounds, which MAC meets; TOY/LIM's edge in NEVER is met by nobody
LOW = """(definsn toy low "0111 a:3 ........."
  (setf (toy-acc cpu) (wrap 32 (toy-sat cpu (logand 255 (aref (toy-regs cpu) a))))))
"""
PARTS = [('parts', OLD + LOW, NEW + LOW, 4), ('parts of what has an edge that nothing meets', never, never_new, 3)]


def join_cases(sweep, tmp):
    """what --join makes of the parts' output, as CASES"""
    out = []
    for name, old, new, n in PARTS:
        there = [sweep(f'{name} {i}', old, new, ['--only', f'{i}/{n}']) for i in range(1, n + 1)]
        for i, (code, text) in enumerate(there, 1):
            if code or f'part {i}/{n} ran' not in text or 'PASS' in text:
                out.append(f'{name}, part {i}/{n}: exit {code}\n{text}')
        texts = [t for _, t in there]
        joins = [(name, texts, 0, ['4 instructions', 'PASS'])] if n == 4 else [(name, texts, 1, ['NO PASS: TOY/LIM 0', 'FAIL'])]
        if n == 4:
            if 'open: TOY-SAT' not in ''.join(texts):
                out.append(f'{name}: no part has an open edge of TOY-SAT')
            other = sweep('another text', old, new.replace('(min #x12345678 x)', '(min x #x12345678)'), ['--only', f'2/{n}'])[1]
            joins += [
                ('a part missing', texts[:1] + texts[2:], 2, ['part 2/4 is missing', 'NO VERDICT']),
                ('a part twice', texts + texts[:1], 2, ['part 1/4 is there 2 times', 'NO VERDICT']),
                ('a part of another text', [texts[0], other, *texts[2:]], 2, ['part 2/4 is missing', 'NO VERDICT']),
                ('a part that failed', [t.replace('"bad": 0', '"bad": 1') if k == 2 else t for k, t in enumerate(texts)], 1, ['part 3/4 FAILED', 'FAIL']),
                ('no part', ['nothing'], 2, ['no part in']),
            ]
        for what, parts, code, says in joins:
            f = tmp / 'joined.txt'
            f.write_text('\n'.join(reversed(parts)), encoding='utf-8')
            r = subprocess.run([sys.executable, str(HERE / 'body-sweep.py'), '--join', str(f)], capture_output=True, text=True, timeout=60)
            text = r.stdout + r.stderr
            missing = [s for s in says if s not in text]
            if r.returncode != code or missing:
                out.append(f'joined, {what}: exit {r.returncode}, not {code}; missing {missing}\n{text}')
    return out, sum(6 if n == 4 else 1 for *_, n in PARTS)


def main() -> int:
    ctil = Path(sys.argv[1]).resolve()
    spec = importlib.util.spec_from_file_location('body_sweep', HERE / 'body-sweep.py')
    tool = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(tool)
    with tempfile.TemporaryDirectory(prefix='test-body-sweep-') as tmp:
        tmp = Path(tmp)
        core = [f for f in tool.isa_files(tool.ROOT, 'ixp', 'sms', tmp) if '/src/core/' in f]

        def sweep(folder, old, new, options):
            there = tmp / folder
            (there / 'was').mkdir(parents=True)
            (there / 'toy.lisp').write_text(new, encoding='utf-8')
            (there / 'was/toy.lisp').write_text(old, encoding='utf-8')
            r = subprocess.run([sys.executable, str(HERE / 'body-sweep.py'), 'toy', '--ctil', str(ctil), '--jobs', '1', '--count', '300',
                                '--was', str(there / 'was/toy.lisp'), *options, '--lisp', *core, str(there / 'toy.lisp')],
                               capture_output=True, text=True, timeout=900)
            return r.returncode, r.stdout + r.stderr

        def run(k):
            name, old, new, options, code, says = CASES[k]
            got, out = sweep(str(k), old, new, options)
            missing = [s for s in says if s not in out]
            return None if got == code and not missing else f'{name}: exit {got}, not {code}; missing {missing}\n{out}'

        with concurrent.futures.ThreadPoolExecutor(int(sys.argv[2]) if len(sys.argv) > 2 else 4) as pool:
            wrong = [w for w in pool.map(run, range(len(CASES))) if w]
        joined, n = join_cases(sweep, tmp)
        wrong += joined
    print('\n'.join(wrong) if wrong else f'OK, {len(CASES) + n} cases')
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
