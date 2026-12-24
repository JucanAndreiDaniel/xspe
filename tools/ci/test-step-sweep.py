#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/step-sweep.py CTIL on a toy chip (test ci_step_sweep): the same stepping written another way passes, each
planted fault is found, and what the sweep did not see both ways or could not vary is no pass. Prints OK, or each case
that differs."""
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
HERE = Path(__file__).resolve().parent

CORE = """(defpackage :core (:use :cl) (:export #:u8 #:u16 #:u32 #:s32 #:u64 #:mem-write #:defsoundchip #:defvoices #:defdevreg))
(in-package :core)
(defmacro defsoundchip (name &rest facts) (list 'quote (cons name facts)))
(defmacro defvoices (name (counter period) &rest forms)
  (list 'defun name '() (list 'if (list '> counter 1) (list 'setq counter (list '- counter 1)) (cons 'progn (cons (list 'setq counter period) forms))) nil))
(defmacro defdevreg (device name offset &key var keep)
  (list 'progn (list 'declaim (list 'type '(unsigned-byte 8) var)) (list 'defparameter var 0)))
(deftype u8 () '(unsigned-byte 8))
(deftype u16 () '(unsigned-byte 16))
(deftype u32 () '(unsigned-byte 32))
(deftype u64 () '(unsigned-byte 64))
(deftype s32 () '(signed-byte 32))
(defun host-mem-write8 (a v) (list a v))
(defun mem-write (n a v) (when (= n 8) (host-mem-write8 a v)))
(defpackage :lib (:use :cl :core))
(in-package :lib)
(defparameter *stage-top* #x60000000)
(defun host-audio-block (p e c l) (list p e c l))
(defun host-audio-period (n) n)
"""
BOARD = """(defpackage :board (:use :cl :core) (:export #:*crystal* #:*ring* #:board-irq #:*box* #:box #:make-box #:box-gain #:box-hold #:box-mode
                                              #:board-raise #:buzz-reset #:buzz-clocks #:buzz-level))
(in-package :board)
(declaim (type u8 *crystal*) (type (simple-array u8 (4)) *ring*))
(defparameter *crystal* 0)
(defparameter *ring* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *lines* 0)
(defstruct (box (:conc-name box-))
  (gain 0 :type u8) (hold (make-array 2 :element-type 'u16 :initial-element 0) :type (simple-array u16 (2))))
(defparameter *box* (make-box))
(defun box-mode (b) (box-gain b))
(defun board-irq (n) (setq *lines* (logior *lines* n)) nil)
(defun board-raise (n) (board-irq n))
(defparameter *buzz* 0)
(defun buzz-reset () (setq *buzz* 0) nil)
(defun buzz-step () (setq *buzz* (- 1 *buzz*)) nil)
(defun buzz-level () *buzz*)
(defun buzz-clocks (n) (dotimes (i n) (buzz-step)) nil)
(defsoundchip buzz :divider 1 :reset (buzz-reset) :step (buzz-step) :out ((buzz-level)))
"""
CHIP = """(defpackage :toy (:use :cl :core :board))
(in-package :toy)
(declaim (type u16 *period* *count*) (type u8 *flip* *quiet*) (type u64 *time*) (type (simple-array u8 (4)) *volume*))
(defparameter *period* 1)
(defparameter *count* 1)
(defparameter *flip* 0)
(defparameter *quiet* 0)
(defparameter *time* 0)
(defparameter *volume* (make-array 4 :element-type 'u8 :initial-element 0))
(defun toy-write (reg v)
  (declare (type u8 reg v))
  (case reg
    (0 (setq *period* (max 1 v)))
    (1 (setf (aref *volume* 0) v))
    (2 (setf (aref *volume* 1) v))
    (t (setq *quiet* (logand v 1))))
  nil)
(defun toy-step ()
  (setq *time* (+ *time* #x100000000))
  (if (> *count* 1)
      (setq *count* (- *count* 1))
      (progn (setq *count* *period* *flip* (logxor *flip* 1))
             (when (= *flip* 1) (board-irq 4))))
  (when (= *quiet* 1) (return-from toy-step nil))
  (mem-write 8 *count* (aref *ring* (logand *count* 3)))
  nil)
(defun toy-sample ()
  (let ((s (* (aref *volume* 0) (if (= *flip* 1) 256 -256))))
    (declare (type s32 s))
    (max -30000 (min 30000 (if (= *crystal* 9) (ash s -1) s)))))
"""
# the same with its state in a struct of the board's, handed in
HELD = """(defpackage :toy (:use :cl :core :board))
(in-package :toy)
(defun toy-step (b)
  (declare (type box b))
  (if (> (box-gain b) 7)
      (setf (box-gain b) (- (box-gain b) 1))
      (setf (aref (box-hold b) 1) (logand (+ (aref (box-hold b) 1) (box-gain b)) #xFFFF)))
  nil)
"""
# a machine that steps the board's chip, whose step has no export
LOUD = """(defpackage :toy (:use :cl :core :board))
(in-package :toy)
(defun toy-step ()
  (buzz-clocks 1)
  (mem-write 8 0 (buzz-level))
  nil)
"""
# a sample player with a ROM and a RAM, which a reset clears
PLAYER = """(defpackage :toy (:use :cl :core :board))
(in-package :toy)
(declaim (type (simple-array u8 (65536)) *rom* *ram*) (type u16 *at*))
(defparameter *rom* (make-array 65536 :element-type 'u8 :initial-element 0))
(defparameter *ram* (make-array 65536 :element-type 'u8 :initial-element 0))
(defparameter *at* 0)
(defun toy-reset () (fill *rom* 0) (fill *ram* 0) (setq *at* 0) nil)
(defun toy-seek (to) (declare (type u16 to)) (setq *at* to) nil)
(defun toy-step ()
  (setq *at* (logand (+ *at* 1) #xFFFF))
  (setf (aref *ram* (logxor *at* 5)) (logand (+ *at* 9) 255))
  (mem-write 8 (+ #x100000 *at*) (aref *rom* *at*))
  nil)
"""
# a step that a declaration makes, in the old text too
VOICES = """(defpackage :toy (:use :cl :core :board))
(in-package :toy)
(declaim (type u16 *count*))
(defparameter *count* 1)
(defvoices toy-step (*count* 5) (mem-write 8 0 (logand *crystal* 7)))
"""
# a chip that the file declares itself, whose step only its declaration makes
OWN = VOICES.replace('(defvoices toy-step', '(defun toy-step () (if (> *count* 1) (setq *count* (- *count* 1))'
                     ' (progn (setq *count* 5) (mem-write 8 0 (logand *crystal* 7)))) nil)\n#+(or)(defvoices toy-step')
DECLARED = [('(defun toy-step ()', '(defvoices own-step (*count* 5) (mem-write 8 0 (logand *crystal* 7)))\n'
             '(defsoundchip own :divider 1 :step (own-step))\n(defun toy-step () (own-step))\n#+(or)(defun toy-step ()')]
# its volumes declared by a macro of its own
TABLE = CHIP.replace(' (type (simple-array u8 (4)) *volume*))', ')').replace(
    "(defparameter *volume* (make-array 4 :element-type 'u8 :initial-element 0))",
    """(defmacro toy-table (type n &rest names)
  `(progn (declaim (type (simple-array ,type (,n)) ,@names))
          ,@(mapcar (lambda (x) `(defparameter ,x (make-array ,n :element-type ',type :initial-element 0))) names)))
(toy-table u8 4 *volume*)""")
# a condition with a name for its number
STILL = CHIP.replace('(= *quiet* 1)', '(= *quiet* +still+)').replace('(defun toy-write', '(defconstant +still+ 1)\n(defun toy-write')
GIVEN = ['--among', 'reg=0,1,2,3', '--shake', '*volume*[0-1]=0,1,ff']

# name, the old text, what is replaced in the new text, options, exit code, a piece of the output
CASES = [
    ('the same text', CHIP, [], ['--every'], 0, 'no difference'),
    ('the same another way', CHIP, [
        ('(if (> *count* 1)\n      (setq *count* (- *count* 1))\n      (progn (setq *count* *period* *flip* (logxor *flip* 1))\n'
         '             (when (= *flip* 1) (board-irq 4))))',
         '(cond ((<= *count* 1) (setq *count* *period*) (setq *flip* (- 1 *flip*)) (unless (= *flip* 0) (board-irq 4)))\n'
         '        (t (setq *count* (- *count* 1))))')], [], 0, 'no difference'),
    ('a clock late', CHIP, [('(> *count* 1)', '(> *count* 0)')], [], 1, 'DIFFERENT'),
    ('a level half as loud', CHIP, [('256 -256', '128 -128')], [], 1, 'DIFFERENT'),
    ('a level the wrong way round', CHIP, [('256 -256', '-256 256')], [], 1, 'DIFFERENT'),
    ('a clamp a little lower', CHIP, [('(min 30000', '(min 29999')], [], 1, 'DIFFERENT'),
    ('what the rest of the machine is told', CHIP, [('(board-irq 4)', '(board-irq 5)')], [], 1, 'DIFFERENT'),
    ('a write to memory', CHIP, [('(mem-write 8 *count*', '(mem-write 8 (+ *count* 1)')], [], 1, 'DIFFERENT'),
    ('an input of the board', CHIP, [('(= *crystal* 9)', '(= *crystal* 10)')], [], 1, 'DIFFERENT'),
    ('the upper half of a time', CHIP, [('#x100000000', '#x200000000')], [], 1, 'DIFFERENT'),
    ('an early return', CHIP, [('(return-from toy-step nil)', 'nil')], [], 1, 'DIFFERENT'),
    ('a condition that only goes one way', CHIP, [('(= *quiet* 1)', '(/= *quiet* 0)')], ['--among', 'v=0,2,4,fe'], 1, 'NO PASS'),
    ('the same, and said so', CHIP, [], ['--every', '--among', 'v=0,2,4,fe', '--never', '(= *quiet* 1)', '--never', '(max 1 v)',
                                         '--shake', '*volume*[0]=0,ff'], 0, 'no difference'),
    ('the same condition in a function that did not change', CHIP, [('(if (= *flip* 1) 256 -256)', '(if (/= *flip* 1) -256 256)')],
     ['--among', 'v=0,2,4,fe'], 0, '1 conditions of those were not seen both ways, which is no fault: (= *QUIET* 1)'),
    ('the same words, by a constant that changed', STILL, [('+still+ 1)\n', '+still+ 3)\n')], ['--among', 'v=0,2,4,fe'], 1, 'NO PASS'),
    ('a table that a macro declares', TABLE, [], ['--every'], 0, 'varied: *crystal* *ring* *volume*'),
    ('a fault behind it', TABLE, [('(setf (aref *volume* 1) v)', '(setf (aref *volume* 2) v)')], [], 1, 'DIFFERENT'),
    ('what another file does through a function', CHIP.replace('(board-irq 4)', '(board-raise 4)'), [('(board-raise 4)', '(board-raise 5)')], [], 1,
     'DIFFERENT'),
    ('a chip whose step is not exported', LOUD, [('(buzz-clocks 1)', '(board::buzz-step)')], [], 0, 'they step a chip, and run as written: buzz-clocks'),
    ('that chip stepped twice', LOUD, [('(buzz-clocks 1)', '(buzz-clocks 2)')], [], 1, 'DIFFERENT'),
    ('a chip that nobody steps', LOUD.replace('(buzz-clocks 1)', '(buzz-reset)'), [], [], 1, 'so the chip is not heard'),
    ('a declaration that was there before', VOICES, [], [], 0, '1 of 1 conditions seen both ways'),
    ('a fault in it', VOICES, [('*count* 5', '*count* 6')], [], 1, 'DIFFERENT'),
    ('its own chip, declared', OWN, DECLARED, [], 0, 'no difference'),
    ('its own chip, a step more', OWN, [(DECLARED[0][0], DECLARED[0][1].replace('*count* 5', '*count* 6'))], [], 1, 'DIFFERENT'),
    ('a memory', PLAYER, [], ['--every'], 0, 'no difference'),
    ('a memory read 256 further on', PLAYER, [('(aref *rom* *at*)', '(aref *rom* (logand (+ *at* 256) #xFFFF))')], [], 1, 'DIFFERENT'),
    ('in another bank', PLAYER, [('(aref *rom* *at*)', '(aref *rom* (logxor *at* #x8000))')], [], 1, 'DIFFERENT'),
    ('in the right place of another memory', PLAYER, [('(aref *rom* *at*)', '(aref *ram* *at*)')], [], 1, 'DIFFERENT'),
    ('a write to an array in another bank', PLAYER, [('(logxor *at* 5)', '(logxor *at* #x8005)')], [], 1, 'DIFFERENT'),
    ('a write to memory 2048 further on', PLAYER, [('#x100000', '#x100800')], [], 1, 'DIFFERENT'),
    ('in another bank of it', PLAYER, [('#x100000', '#x180000')], [], 1, 'DIFFERENT'),
    ('a struct handed in', HELD, [], ['--every', '--object', 'b=(make-box)'], 0, 'no difference'),
    ('a slot of it', HELD, [('(- (box-gain b) 1)', '(- (box-gain b) 2)')], ['--object', 'b=(make-box)'], 1, 'DIFFERENT'),
    ('an element of an array in it', HELD, [('(setf (aref (box-hold b) 1)', '(setf (aref (box-hold b) 0)')],
     ['--object', 'b=(make-box)'], 1, 'DIFFERENT'),
    ('a struct only handed to readers', CHIP.replace('(= *crystal* 9)', '(= (box-mode *box*) 9)'), [], [], 0, 'only handed to those: *box*'),
    ('a struct read here', CHIP.replace('(= *crystal* 9)', '(= (box-gain *box*) 9)'), [], [], 1, '*box* is read and not varied'),
]


KNOB = """(in-package :board)
(defdevreg toy knob 0 :var *knob* :keep 3)
(defun knob-step () (if (= *knob* 2) 1 0))
"""
CASES += [
    ('the variable of a register', KNOB, [], ['--every', '--shake', '*knob*'], 0, 'no difference'),
    ('a fault behind it', KNOB, [('(= *knob* 2)', '(= *knob* 3)')], ['--shake', '*knob*'], 1, 'DIFFERENT'),
]

def main():
    ctil = Path(sys.argv[1])
    bad = 0
    with tempfile.TemporaryDirectory(prefix='test-step-sweep-') as tmp:
        work = Path(tmp)
        (work / 'src/core').mkdir(parents=True)  # what lies there runs, the board is made up
        (work / 'src/core/core.lisp').write_text(CORE, encoding='utf-8')
        (work / 'board.lisp').write_text(BOARD, encoding='utf-8')
        for name, old, changes, options, code, piece in CASES:
            new = old
            for a, b in changes:
                assert new.count(a) == 1, (name, a, new.count(a))
                new = new.replace(a, b)
            (work / 'old.lisp').write_text(old, encoding='utf-8')
            (work / 'toy.lisp').write_text(new, encoding='utf-8')
            r = subprocess.run([sys.executable, str(HERE / 'step-sweep.py'), 'toy', '--ctil', str(ctil), '--root', tmp, '--file', 'toy.lisp',
                                '--was', str(work / 'old.lisp'), '--rows', '600', '--clocks', '40',
                                *(GIVEN if '*volume*' in old else []), *options,
                                '--lisp', *(str(work / f) for f in ('src/core/core.lisp', 'board.lisp', 'toy.lisp'))],
                               capture_output=True, text=True)
            if r.returncode != code or piece not in r.stdout:
                bad += 1
                print(f'{name}: exit {r.returncode}, not {code}, or not "{piece}":\n{r.stdout[-1500:]}{r.stderr[-1500:]}')
    print('OK' if not bad else f'{bad} of {len(CASES)} cases differ')
    return bad != 0


if __name__ == '__main__':
    sys.exit(main())
