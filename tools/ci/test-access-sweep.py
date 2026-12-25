#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/access-sweep.py CTIL on a toy machine (test ci_access_sweep): the same decode written another way passes, and
each planted fault is found, also behind a state that only a chip's or the CPU's fields bring about. What the sweep cannot
vary is no pass. Prints each case that differs."""
import argparse
import concurrent.futures
import importlib.util
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
HERE = Path(__file__).resolve().parent
PRELUDE = HERE.parents[1] / 'tools/ctil/lisp/prelude.lisp'

CORE = """(defpackage :core (:use :cl) (:export #:u8 #:u16 #:u32 #:mem-read #:mem-write #:wmem-read #:wmem-write #:build-case #:defbusmap
                                          #:host-write-string #:host-write-buf #:host-write-dec #:host-write-udec #:host-write-hex
                                          #:host-write-bytes #:host-write-char #:host-newline #:host-fresh-line))
(in-package :core)
(deftype u8 () '(unsigned-byte 8))
(deftype u16 () '(unsigned-byte 16))
(deftype u32 () '(unsigned-byte 32))
(defun host-mem-read8 (a) a)
(defun host-mem-read16 (a) a)
(defun host-mem-write8 (a v) (list a v))
(defun mem-read (n a) (if (= n 8) (host-mem-read8 a) (host-mem-read16 a)))
(defun mem-write (n a v) (when (= n 8) (host-mem-write8 a v)))
(defun host-wmem-read8 (a) (logand a 0))
(defun host-wmem-write8 (a v) (list a v))
(defun wmem-read (n a) (when (= n 8) (host-wmem-read8 a)))
(defun wmem-write (n a v) (when (= n 8) (host-wmem-write8 a v)))
(defun host-write-string (s) (princ s) nil)
(defun host-write-buf (s n) (princ (subseq s 0 (min n (length s)))) nil)
(defun host-write-dec (x) (princ x) nil)
(defun host-write-udec (x) (princ x) nil)
(defun host-write-hex (x d) (princ (list x d)) nil)
(defun host-write-bytes (ea len) (dotimes (i len) (princ (host-mem-read8 (+ ea i)))) nil)
(defun host-write-char (c) (princ c) nil)
(defun host-newline () (terpri) nil)
(defun host-fresh-line () (fresh-line) nil)
(defparameter *features* '(:hle :interp))
(defmacro defbusmap (&rest lines) (list 'quote (length lines)))
(defmacro build-case (&rest clauses)
  (cons 'progn (cdr (find-if (lambda (c) (or (eq (car c) t) (member (car c) *features*))) clauses))))
"""
# the build's words, as cmake writes them, and the watch of code lines that DEFINE-CODE-WATCH makes
BUILD = """(in-package :core)
(setq *features* '(:hle :interp))
"""
WATCH = """(in-package :toy)
(defparameter *code-lines* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *code-dirty* (make-array 4 :element-type 'u32 :initial-element 0))
(defparameter *code-ndirty* 0)
(defparameter *code-overflow* 0)
(defun code-line-check (p)
  (let ((ln (logand (ash p -8) 15)))
    (when (/= (aref *code-lines* ln) 0)
      (setf (aref *code-lines* ln) 0)
      (if (< *code-ndirty* 4)
          (setf (aref *code-dirty* *code-ndirty*) ln *code-ndirty* (+ *code-ndirty* 1))
          (setq *code-overflow* 1)))))
(declaim (type u8 *rung*))
(defparameter *rung* 0)
(defun chip-ring (v) (setq *rung* v) nil)
(defmacro toy-ring (v) `(chip-ring ,v))
(defmacro toy-store (a v) `(progn (build-case (:interp nil) (t (code-line-check ,a))) (mem-write 8 ,a ,v)))
(declaim (type (simple-array u32 (64)) *toy-io*))
(defparameter *toy-io* (make-array 64 :element-type 'u32 :initial-element 0))
(defmacro toy-io (n) `(aref *toy-io* (logand ,n 63)))
(defmacro toy-dma (n) `(toy-io (+ ,n 8)))
(declaim (type u32 *place* *border*))
(defparameter *place* 0)
(defparameter *border* 0)
(defun chip-where (c) (setf (chip-flags c) 0) (the (unsigned-byte 32) *place*))
(defun chip-take (a size) (chip-kick *chip*) (if (= size 4) (logxor a *place*) (logand a #xFF)))
(defmacro define-core-state (&rest slots)
  "a CPU's state, some of it only in some builds"
  `(defstruct (core-state (:conc-name core-)) ,@slots ,@(when (< 1 2) '((line 0 :type u8)))))
(define-core-state
  (pc 0 :type u32)
  (exc 0 :type u8))
(defparameter *core-a* (make-core-state))
"""
DEV = """(defpackage :dev (:use :cl :core) (:export #:dev #:dev-regs #:dev-store))
(in-package :dev)
(defstruct (dev (:conc-name dev-))
  (regs (make-array 64 :element-type 'u32 :initial-element 0) :type (simple-array u32 (64))))
(defun dev-store (d off v)
  (declare (type dev d) (type u16 off) (type u32 v))
  (setf (aref (dev-regs d) (logand (ash off -2) 63)) v)
  nil)
"""
OTHER_PKG = """(defpackage :other (:use :cl :core))
(in-package :other)
(declaim (type u32 *gate*))
(defparameter *gate* #x20)
"""
CHIP = """(defpackage :toy (:use :cl :core))
(in-package :toy)
(defstruct (chip (:conc-name chip-))
  (enable 0 :type u8) (flags 0 :type u8) (port 0 :type u8)
  (regs (make-array 4 :element-type 'u8 :initial-element 0) :type (simple-array u8 (4))))
(defstruct (cpu (:conc-name cpu-)) (irq 0 :type u8) (out 0 :type u8) (dir 0 :type u8))
(defparameter *chip* (make-chip))
(defparameter *cpu* (make-cpu))
(defun chip-irq-p (c) (if (/= (logand (chip-enable c) (chip-flags c)) 0) 1 0))
(defun chip-out (c) (chip-port c))
(defun chip-read (c r) (setf (chip-flags c) 0) r)
(defun chip-kick (c) (setf (chip-flags c) 0) nil)
(defun chip-poll (c) (chip-kick c) 1)
(defun chip-busy-p (r) (chip-kick *chip*) (= r 1))
(declaim (notinline chip-place))
(defun chip-place (r) (logand r 3))
(declaim (type (simple-array u8 (1)) *pair*))
(defparameter *pair* (make-array 1 :element-type 'u8 :initial-element 5))
(defun toy-low-p (a) (< a #xD00))
"""
BUS = """(in-package :toy)
(declaim (type u8 *latch* *column* *ctrl*) (type (simple-array u8 (10)) *keys*) (type (simple-array u8 (16384)) *video*))
(defparameter *latch* 0)
(defparameter *column* 0)
(defparameter *ctrl* 0)
(defparameter *loose* 0)
(defparameter *keys* (make-array 10 :element-type 'u8 :initial-element 0))
(defparameter *video* (make-array 16384 :element-type 'u8 :initial-element 0))
(defun toy-bank () (let* ((cpu *cpu*) (out (cpu-out cpu))) (logand out (cpu-dir cpu) 3)))
;;; BY HAND (#1): the decode
(defun io-write8 (a v)
  (declare (type u16 a) (type u8 v))
  (setf (aref *keys* (mod a 10)) v)
  nil)
(defun toy-read8 (a)
  (declare (type u16 a))
  (cond ((< a #x400) (mem-read 8 a))
        ((< a #x600) (if (= (chip-irq-p *chip*) 1) #x11 #x22))
        ((< a #x800) (chip-read *chip* (logand a 3)))
        ((< a #xA00) (if (= (chip-out *chip*) #x5A) (mem-read 8 (+ a #x20000)) #xFF))
        ((< a #xC00) (if (= (toy-bank) 3) (mem-read 8 (+ a #x10000)) #xFF))
        ((< a #xD00) (aref *keys* *column*))
        (t *latch*)))
(defun toy-read16 (a)
  (declare (type u16 a))
  (if (< a #x3FF) (logior (ash (toy-read8 a) 8) (toy-read8 (+ a 1))) #xFFFF))
(defun toy-write8 (a v)
  (declare (type u16 a) (type u8 v))
  (cond ((= a #x003) (when (= v 2) (chip-kick *chip*)))
        ((= a #x007) (when (logbitp 6 v) (chip-kick *chip*)))
        ((< a #x400) (setf (aref *video* (* a 8)) v))
        ((>= a #xE00) (toy-store a v))
        ((= a #x500) (when (= v #x39) (chip-kick *chip*)))
        ((= a #x501) (setq *ctrl* (logand v #x19)))
        ((= a #x502) (setf (aref *keys* 3) v)))
  nil)
"""
GONE = BUS[BUS.index('(defun io-write8'):BUS.index('(defun toy-read8')]

TO_LOAD = """(defun toy-load (width a)
  (declare (type u8 width) (type u16 a))
  (case width (8 (toy-read8 a)) (16 (logand *latch* 3)) (t (logand (* a 257) #xFFFF))))
"""
TO_PORT = "(defun toy-port-write (v) (declare (type u8 v)) (setf (aref *keys* 3) (if (= v #x40) 1 0)) nil)\n"

TO_CHIP = """(defun toy-chip-read (c r)
  (declare (type chip c) (type u8 r))
  (if (logbitp 2 r) (aref (chip-regs c) (logand r 3)) (logand (chip-port c) #x7F)))
(defun toy-chip-write (c r v)
  (declare (type chip c) (type u8 r v))
  (setf (aref (chip-regs c) (logand r 3)) (logand v #x1F))
  nil)
"""
TO_NOW = "(declaim (type u8 *now*))\n(defparameter *now* 0)\n"
TO_ROW = """(defun toy-row-write (row a v)
  (declare (type u8 row v) (type u16 a))
  (setf (aref *keys* (+ (* row 4) (logand a 1))) (if (< row 2) v 7))
  nil)
"""

TO_BYTE = """(defun toy-wide-write (a v)
  (declare (type u16 a) (type u32 v))
  (when (logbitp 0 a) (setf (chip-port *chip*) v))
  nil)
"""
TO_FAR = "(defun toy-far-read (a) (declare (type u16 a)) (aref *keys* (- a #xE00)))\n"

TO_LIST = """(defun toy-list-read (a) (declare (type u8 a)) (list a (aref *keys* 1)))
(defun toy-name-read (a) (declare (type u8 a)) (chip-read *chip* 'left) a)
(defun toy-text-read (a) (declare (type u8 a)) (if (= a 1) "left" "none"))
(defun toy-made-read (a) (declare (type u8 a)) (chip-read (make-chip) a))
"""
# decisions that ask three things at once, an array's element for a number, and two variables for being the same
TO_ASK = """(declaim (type u8 *pos* *reg* *chosen*) (type u32 *pc* *guard*) (type (simple-array u8 (8)) *power*))
(defparameter *pos* 0)
(defparameter *reg* 0)
(defparameter *chosen* 0)
(defparameter *pc* 0)
(defparameter *guard* 5)
(defparameter *power* (make-array 8 :element-type 'u8 :initial-element 0))
(defun toy-power-write (a v) (declare (type u8 a v))
  (when (and (= *pos* 1) (logbitp 7 *chosen*) (= (logand *reg* #x87) 3)) (setf (aref *power* 3) (logand (+ a v) 3))) nil)
(defun toy-bank-read (a) (declare (type u8 a)) (if (= (logand (aref *power* 2) #x87) #x82) (mem-read 8 a) 0))
(defun toy-guard-read (a) (declare (type u8 a)) (if (>= *pc* *guard*) (mem-read 8 a) 0))
"""
# a read of each kind of memory, right and at a place that only looks right where a memory's contents repeat, or where two are alike
MEMORIES = {'guest': '(mem-read 8 (+ a #x20000 {}))', 'wide': '(wmem-read 8 (+ a #x740000000 {}))', 'bytes': '(aref *rom* (+ a {}))',
            'halves': '(aref *halves* (+ a {}))', 'bits': '(aref *marks* (+ a {}))'}
OTHER = {'guest': '(wmem-read 8 (+ a #x20000))', 'wide': '(mem-read 8 (logand (+ a #x740000000) #xFFFFFFFF))', 'bytes': '(aref *ram* a)',
         'halves': '(aref *halves2* a)', 'bits': '(aref *flags* a)', 'row': '(aref *acks* (logand a 3))'}
STEPS = {'256': 256, 'bank': 0x2000, '64k': 0x10000, '2m': 0x200000}


def places(wrong):
    """a read function for each memory and step, and one for each memory beside another; WRONG: by that step away, or out of the other one"""
    sizes = {'rom': ('u8', 0x210000), 'ram': ('u8', 256), 'halves': ('u16', 0x210000), 'halves2': ('u16', 256),
             'marks': ('(unsigned-byte 1)', 0x210000), 'flags': ('(unsigned-byte 1)', 256), 'messages': ('u32', 4), 'acks': ('u32', 4)}
    out = [f"(declaim (type (simple-array {t} ({n})) *{v}*))\n(defparameter *{v}* (make-array {n} :element-type '{t} :initial-element 0))\n"
           for v, (t, n) in sizes.items()]
    reads = {f'toy-{m}-{s}-read': form.format(by if wrong else 0) for m, form in MEMORIES.items() for s, by in STEPS.items()}
    reads |= {f'toy-{m}-other-read': form if wrong else MEMORIES[m].format(0) if m in MEMORIES else '(aref *messages* (logand a 3))'
              for m, form in OTHER.items()}
    stores = {f'toy-wide-{s}-write': f'(wmem-write 8 (+ a #x740000000 {by if wrong else 0}) v)' for s, by in STEPS.items()}
    return ''.join(out + [f'(defun {f} (a) (declare (type u8 a)) {form})\n' for f, form in reads.items()]
                   + [f'(defun {f} (a v) (declare (type u8 a v)) {form} nil)\n' for f, form in stores.items()]), sorted([*reads, *stores])


TO_CLEAR = """(declaim (type (simple-array u32 (4)) *raised*))
(defparameter *raised* (make-array 4 :element-type 'u32 :initial-element 0))
(defun toy-ack-write (off v)
  (declare (type u16 off) (type u32 v))
  (setf (aref *raised* (logand off 3)) (logand (aref *raised* (logand off 3)) (lognot v) #xFFFFFFFF))
  nil)
"""
TO_BIG = """(declaim (type (simple-array u8 (65536)) *big*))
(defparameter *big* (make-array 65536 :element-type 'u8 :initial-element 0))
(defun toy-big-write (off v)
  (declare (type u16 off) (type u8 v))
  (setf (aref *big* (logand (* off 8) #xFFFF)) v)
  nil)
"""
TO_DEV = """(defstruct (toy-dev (:include dev::dev)) (kicks 0 :type u8))
(defun toy-dev-write (d off v)
  (declare (type toy-dev d) (type u16 off) (type u32 v))
  (dev::dev-store d off v)
  nil)
"""
# a value that its callers cut to its lanes, and a register of a row that lacks bits
TO_CUT = """(defun toy-cut-write (off v mask)
  (declare (type u8 off) (type u32 v mask))
  (let ((k (logand off 3))) (setf (aref *acks* k) (logior (logand (aref *acks* k) (lognot mask)) v)))
  nil)
"""
TO_WORD = "(defun toy-word-read (off) (declare (type u8 off)) (let ((k (logand off 3))) (aref *acks* k)))\n"
ACKS = "(declaim (type (simple-array u32 (4)) *acks*))\n(defparameter *acks* (make-array 4 :element-type 'u32 :initial-element 0))\n"
# a function that has taken the name of an inherited slot's accessor
TO_NAME = TO_DEV + """(defun toy-dev-regs (d off) (declare (type toy-dev d) (type u16 off)) (aref (dev::dev-regs d) (logand (ash off -2) 63)))
"""
TO_SCU = """(defparameter *toy-scu* (dev::make-dev))
(defun toy-scu-write (off v)
  (declare (type u16 off) (type u32 v))
  (dev::dev-store *toy-scu* off v)
  nil)
"""
TO_REGS = '(setf (aref (dev::dev-regs d) (logand (ash off -2) 63)) (logand v MASK))'
TO_WIDE = """(defun toy-wide-write (off v size)
  (declare (type u16 off) (type (unsigned-byte 64) v) (type u8 size))
  (when (and (= off #x518) (= size 8)) (chip-read *chip* (logand v #xFFFFFFF0)))
  nil)
"""
TO_PHYS = """(defun toy-phys-read (pa size)
  (declare (type u16 pa) (type u8 size))
  (case size (1 (mem-read 8 pa)) (8 (logior (ash pa 32) 7)) (t (logand pa (- size)))))
"""
TO_PORT_IN = """(defun toy-port-in (port size)
  (declare (type u16 port) (type u8 size))
  (if (and (= port #x304) (= size 2)) 7 (if (= port #x305) 9 #xFF)))
"""
TO_LANES = """(defun toy-lane-write (off v mask)
  (declare (type u16 off v mask))
  (when (/= 0 (logand mask #xFF)) (setf (aref *keys* (logand off 7)) (logand v #xFF)))
  (when (/= 0 (logand mask #xFF00)) (chip-kick *chip*))
  nil)
"""
TO_PORTS = """(defbusmap toy-ports (:bits 24) (port #xF01084 4 :count 7 :stride 4096))
(defun toy-ports-read (a)
  (declare (type u32 a))
  (let ((at (- (logand a #xFFFFFF) #xF01084)))
    (if (and (>= at 0) (< (floor at 4096) 7) (< (mod at 4096) 4)) (floor at 4096) #xFF)))
"""
TO_TAKE = """(defun toy-take-read (a size) (declare (type u16 a) (type u8 size)) (chip-take a size))
"""
TO_TICK = """(defun toy-tick ()
  (when (logbitp 5 (toy-dma 0)) (mem-write 8 (logand (toy-dma 1) #xFFFF) (aref *keys* 2)))
  nil)
"""
TO_TABLE = """(declaim (type (simple-array u8 (4)) *toy-place*))
(defparameter *toy-place* (make-array 4 :element-type 'u8 :initial-contents '(3 1 0 2)))
(defun toy-table-read (r) (declare (type u16 r)) (aref *keys* (aref *toy-place* (logand r 3))))
"""
TO_SAY = """(declaim (type u32 *debug-n* *sent*))
(defparameter *debug-n* 0)
(defparameter *sent* 0)
(defparameter *const-flag* 7)
"""
TO_WRAP = """(defstruct (toy-wrap (:conc-name tw-)) (d (dev::make-dev) :type dev::dev) (mode 0 :type u8))
(defun toy-wrap-write (w off v)
  (declare (type toy-wrap w) (type u16 off) (type u32 v))
  (dev::dev-store (tw-d w) off v)
  nil)
"""
TO_WRAP_REGS = '(setf (aref (dev::dev-regs (tw-d w)) (logand (ash off -2) 63)) (logand v MASK))'
TO_MACRO = """(defmacro define-toy-gen (name mask)
  `(defun ,name (a) (declare (type u16 a)) (logand a ,mask)))
(define-toy-gen toy-gen-read #xFF)
"""
TO_BEYOND = """(defmacro defdevice (&rest forms) (list 'quote (length forms)))
(defdevice toy-small :size #x100)
(defun toy-beyond-read (a) (declare (type u32 a)) (if (= a #x10004) 7 (logand a #xFF)))
"""
TO_REDEF = """(defun chip-place (r) (declare (type u16 r)) (logand r #xF))
"""

# name, what is replaced in the old text, in the new text, options, exit code, a piece of the output
CASES = [
    ('the same text', [], [], [], 0, 'no difference'),
    ('a wide access in one piece', [], [('(logior (ash (toy-read8 a) 8) (toy-read8 (+ a 1)))', '(mem-read 16 a)')], [], 0, 'no difference'),
    ('a wide access the wrong way round', [],
     [('(logior (ash (toy-read8 a) 8) (toy-read8 (+ a 1)))', '(logior (toy-read8 a) (ash (toy-read8 (+ a 1)) 8))')], [], 1, 'in toy-read16'),
    ('a reader asked twice', [], [('(if (= (chip-out *chip*) #x5A)', '(if (and (= (chip-out *chip*) #x5A) (= (chip-out *chip*) #x5A))')],
     [], 0, 'no difference'),
    ('a chip read twice', [], [('(chip-read *chip* (logand a 3))', '(progn (chip-read *chip* 0) (chip-read *chip* (logand a 3)))')],
     [], 1, 'in toy-read8'),
    ('a line that two fields of a chip raise', [], [('(if (= (chip-irq-p *chip*) 1) #x11 #x22)', '#x22')], [], 1, 'in toy-read8'),
    ('a slot register behind a reader', [], [('(chip-out *chip*) #x5A', '(chip-out *chip*) #x5B')], [], 1, 'in toy-read8'),
    ('a bank in fields of the CPU under a local name', [], [('(= (toy-bank) 3)', '(= (toy-bank) 9)')], [], 1, 'in toy-read8'),
    ('an index over its whole range', [], [('(aref *keys* *column*)', '(aref *keys* (min *column* 8))')], [], 1, '*column* is below 10'),
    ('a value written that the text names', [], [('(= v #x39)', '(= v #x3A)')], [], 1, 'in toy-write8'),
    ('a small value written', [], [('(= v 2)', '(= v 4)')], [], 1, 'in toy-write8'),
    ('a small value written, that no text names', [], [('(when (= v 2) (chip-kick *chip*))', '(when (= (logand v 63) 34) (chip-kick *chip*))')],
     [], 1, 'in toy-write8'),
    ('a single bit written', [], [('(logbitp 6 v)', '(logbitp 5 v)')], [], 1, 'in toy-write8'),
    ('an address after the size', [('(defun toy-read16 (a)', '(defun toy-read16 (bytes a)')],
     [('(defun toy-read16 (a)', '(defun toy-read16 (bytes a)'), ('(ash (toy-read8 a) 8)', '(ash (toy-read8 a) 7)')], [], 1, 'in toy-read16'),
    ('a function with one answer', [('(defun toy-write8', '(defun toy-peek8 (a) (declare (type u16 a)) (logand a 0))\n(defun toy-write8')],
     [('(defun toy-write8', '(defun toy-peek8 (a) (declare (type u16 a)) (logand a 0))\n(defun toy-write8')], [], 1,
     'NO PASS: the same answer for every address'),
    ('a function that is gone stored something', [], [(GONE, '')], [], 0, 'gone: io-write8'),
    ('a byte stored elsewhere', [], [('(aref *keys* 3)', '(aref *keys* 4)')], [], 1, 'in toy-write8'),
    ('a byte stored elsewhere in an array of 16384', [], [('(* a 8)', '(* a 9)')], [], 1, 'in toy-write8'),
    ('a byte stored elsewhere in a large array', [('(defun toy-write8', TO_BIG + '(defun toy-write8')],
     [('(defun toy-write8', TO_BIG.replace('(* off 8)', '(* off 9)') + '(defun toy-write8')], [], 1, 'a large array differs'),
    ('an array in a chip', [('(t *latch*)', '(t (aref (chip-regs *chip*) 0))')], [('(t *latch*)', '(t (aref (chip-regs *chip*) 0))')],
     [], 1, 'NO PASS: asked for and not varied (--fixed NAME takes one as given): chip-regs'),
    ('an array in a chip, taken as given', [('(t *latch*)', '(t (aref (chip-regs *chip*) 0))')],
     [('(t *latch*)', '(t (aref (chip-regs *chip*) 0))')], ['--fixed', 'chip-regs'], 0, 'chip-regs keeps its first value'),
    ('a variable of no declared type', [('(t *latch*)', '(t *loose*)')], [('(t *latch*)', '(t *loose*)')], [], 1,
     'given): *loose*'),
    ('bits that are ever stored', [('(t *latch*)', '(t (logand *ctrl* #x19))')], [('(t *latch*)', '(t *ctrl*)')],
     ['--stored', '*ctrl*=19'], 0, 'no difference'),
    ('bits that are not stored as said', [], [], ['--stored', '*ctrl*=11'], 1, 'not so: toy-write8'),
    ('one of a few values', [('(t *latch*)', '(t (if (= *column* 7) 1 2))')], [('(t *latch*)', '(t (if (> *column* 3) 1 2))')],
     ['--among', '*column*=0,3,7'], 0, '*column* is ever one of 0 3 7'),
    ('one of a few values, and not the same for them', [('(t *latch*)', '(t (if (= *column* 7) 1 2))')],
     [('(t *latch*)', '(t (if (> *column* 2) 1 2))')], ['--among', '*column*=0,3,7'], 1, 'in toy-read8'),
    ('a line of code that only a build with the recompiler watches', [], [('(toy-store a v)', '(mem-write 8 a v)')], [], 1,
     'queued by toy-write8 (old), nothing (new)'),
    ('a line of code watched as before', [], [('((>= a #xE00) (toy-store a v))', '((> a #xDFF) (toy-store a v))')], [], 0,
     'queued by toy-write8'),
    ('a formula of the address is no event', [('(chip-read *chip* (logand a 3))', '(chip-read *chip* (chip-place a))')], [], [], 0,
     'no difference'),
    ("a mask on a device's answer", [('(chip-read *chip* (logand a 3))', '(logand (chip-read *chip* 0) #x7E)')],
     [('(chip-read *chip* (logand a 3))', '(logand (chip-read *chip* 0) #x7F)')], [], 1, 'in toy-read8'),
    ('a predicate of a device both ways', [('(t *latch*)', '(t (if (chip-busy-p 0) 1 2))')], [('(t *latch*)', '(t (chip-busy-p 0) 1)')],
     [], 1, 'in toy-read8'),
    ('a size in bits', [('(defun toy-write8', TO_LOAD + '(defun toy-write8')],
     [('(defun toy-write8', TO_LOAD.replace('*latch* 3', '*latch* 7') + '(defun toy-write8')], [], 1, 'in toy-load'),
    ('a register that takes a byte alone', [('(defun toy-write8', TO_PORT + '(defun toy-write8')],
     [('(defun toy-write8', TO_PORT.replace('#x40', '#x41') + '(defun toy-write8')], [], 1, 'in toy-port-write'),
    ('an old side that runs for aligned addresses alone', [('(defun toy-write8', TO_LOAD.replace('#xFFFF)', '(aref *pair* (logand a 1)))')
                                                           + '(defun toy-write8')],
     [('(defun toy-write8', TO_LOAD.replace('#xFFFF)', '(aref *pair* 0))') + '(defun toy-write8')], ['--fn', 'toy-load'], 0,
     'of that size; the old side does not run else'),
    ('a chip as the first argument', [('(defun toy-write8', TO_CHIP + '(defun toy-write8')],
     [('(defun toy-write8', TO_CHIP.replace('#x7F', '#x3F') + '(defun toy-write8')], [], 1, 'in toy-chip-read'),
    ("an array of a chip that is the argument", [('(defun toy-write8', TO_CHIP + '(defun toy-write8')],
     [('(defun toy-write8', TO_CHIP.replace('(logand v #x1F)', '(logand v #x3F)') + '(defun toy-write8')], [], 1, 'in toy-chip-write'),
    ('a variable that only the new side has', [], [('(defun toy-write8', TO_NOW + '(defun toy-write8'), ('(setq *ctrl* (', '(setq *now* v *ctrl* (')],
     [], 1, 'given): *now*'),
    ('a value that the old side stops on', [('(t *latch*)', '(t (aref *keys* (* *latch* 2)))')],
     [('(t *latch*)', '(t (if (= *latch* 4) 0 (aref *keys* (* *latch* 2))))')], [], 1, '*latch* is below 5; the old side does not run else'),
    ('a value that the old side stops on, and the same else', [('(t *latch*)', '(t (mod a *latch*))')], [('(t *latch*)', '(t (rem a *latch*))')],
     [], 0, '*latch* is never 0; the old side does not run else'),
    ('an argument that the old side stops on', [('(defun toy-write8', TO_ROW + '(defun toy-write8')],
     [('(defun toy-write8', TO_ROW + '(defun toy-write8')], [], 0, 'row of toy-row-write is below 3'),
    ('an argument that the old side takes as a byte alone', [('(defun toy-write8', TO_BYTE + '(defun toy-write8')],
     [('(defun toy-write8', TO_BYTE + '(defun toy-write8')], [], 0, 'v of toy-wide-write is below 256'),
    ('an address that the old side stops on', [('(defun toy-write8', TO_FAR + '(defun toy-write8')],
     [('(defun toy-write8', TO_FAR + '(defun toy-write8')], [], 1, "--among 'toy-far-read.a=LOW..HIGH/STEP' where its callers"),
    ('answers and arguments that are no numbers', [('(defun toy-write8', TO_LIST + '(defun toy-write8')],
     [('(defun toy-write8', TO_LIST.replace('*keys* 1', '*keys* 2').replace('left', 'right') + '(defun toy-write8')], [], 1,
     'blocks differ, in toy-list-read toy-name-read toy-text-read\n'),
    ('a structure that no variable holds', [('(defun toy-write8', TO_LIST + '(defun toy-write8')],
     [('(defun toy-write8', TO_LIST + '(defun toy-write8')], [], 0, 'is given or passed on by toy-made-read'),
    ('decisions that ask several things', [('(defun toy-write8', TO_ASK + '(defun toy-write8')],
     [('(defun toy-write8', TO_ASK.replace('(+ a v) 3', '(+ a v) 1').replace('(aref *power* 2)', '(aref *power* 0)').replace('>=', '>')
       + '(defun toy-write8')], [], 1, 'blocks differ, in toy-bank-read toy-guard-read toy-power-write'),
    ('reads and stores at their places', [('(defun toy-write8', places(False)[0] + '(defun toy-write8')],
     [('(defun toy-write8', places(False)[0] + '(defun toy-write8')], ['--settings', '6'], 0, 'no difference in'),
    ('reads and stores away by a step, or in another memory', [('(defun toy-write8', places(False)[0] + '(defun toy-write8')],
     [('(defun toy-write8', places(True)[0] + '(defun toy-write8')], ['--settings', '6'], 1,
     'blocks differ, in ' + ' '.join(places(True)[1])),
    ('an argument compared with a number', [('(defun toy-write8', TO_ROW + '(defun toy-write8')],
     [('(defun toy-write8', TO_ROW.replace('(< row 2)', '(< row 1)') + '(defun toy-write8')], [], 1, 'in toy-row-write'),
    ('a register that only a macro of another file names', [('(when (= v 2) (chip-kick *chip*))', '(when (logbitp 5 (toy-dma 3)) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))', '(when (logbitp 6 (toy-dma 3)) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ('a store into it', [('(setf (aref *keys* 3) v)', '(setf (toy-dma 3) v)')], [('(setf (aref *keys* 3) v)', '(setf (toy-dma 3) (logand v #x7F))')],
     [], 1, 'in toy-write8'),
    ('a function without arguments', [('(defun toy-write8', TO_TICK + '(defun toy-write8')],
     [('(defun toy-write8', TO_TICK.replace('(toy-dma 1)', '(logxor (toy-dma 1) 1)') + '(defun toy-write8')], ['--fn', 'toy-tick'], 1, 'in toy-tick'),
    ('a function without arguments, the same', [('(defun toy-write8', TO_TICK + '(defun toy-write8')],
     [('(defun toy-write8', TO_TICK.replace('(when (logbitp 5 (toy-dma 0))', '(when (/= 0 (logand (toy-dma 0) #x20))') + '(defun toy-write8')],
     ['--fn', 'toy-tick'], 0, 'no difference'),
    ("a slot of a structure that a macro leaves", [('(when (= v 2) (chip-kick *chip*))', '(when (>= (core-pc *core-a*) *border*) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))', '(when (> (core-pc *core-a*) *border*) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ("a slot that the macro itself has", [('(when (= v 2) (chip-kick *chip*))', '(when (logbitp 3 (core-line *core-a*)) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))', '(when (logbitp 4 (core-line *core-a*)) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ("a called function's answer against a variable", [('(when (= v 2) (chip-kick *chip*))', '(when (>= (chip-where *chip*) *border*) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))', '(when (> (chip-where *chip*) *border*) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ("a called function's answer against a number", [('(when (= v 2) (chip-kick *chip*))', '(when (>= (chip-where *chip*) #x40000) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))', '(when (> (chip-where *chip*) #x40000) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ("the top byte of a word that a called function answers", [('(defun toy-write8', TO_TAKE + '(defun toy-write8')],
     [('(defun toy-write8', TO_TAKE.replace('(chip-take a size)', '(logand (chip-take a size) #xFFFFFF)') + '(defun toy-write8')], [], 1, 'in toy-take-read'),
    ("a byte that a called function answers, cut to its width", [('(defun toy-write8', TO_TAKE + '(defun toy-write8')],
     [('(defun toy-write8', TO_TAKE.replace('(chip-take a size)', '(ldb (byte (* 8 size) 0) (chip-take a size))') + '(defun toy-write8')],
     ['--among', 'toy-take-read.size=1,2,4'], 0, 'no difference'),
    ('a device that only the new text calls', [], [('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (chip-kick *chip*) (chip-ring v))')], [], 1,
     'in toy-write8'),
    ('a device that only a macro of the new text calls', [], [('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (chip-kick *chip*) (toy-ring v))')], [], 1,
     'in toy-write8'),
    ('a variable that only a macro of the new text asks', [],
     [('(when (= v 2) (chip-kick *chip*))', '(when (and (= v 2) (= 0 (logand (toy-dma 3) 32))) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ('what a macro of another file calls', [('(setf (aref *keys* 3) v)', '(toy-ring v)')], [('(setf (aref *keys* 3) v)', '(toy-ring 0)')],
     [], 1, 'in toy-write8'),
    ('two that go together', [('(t *latch*)', '(t (if (= *latch* 3) *column* 0))')], [('(t *latch*)', '(t (if (= *latch* 3) 7 0))')],
     ['--among', '*latch*,*column*=1:2,3:7'], 0, '*column* is ever one of 2 7'),
    ('a register in an array that a write clears', [('(defun toy-write8', TO_CLEAR + '(defun toy-write8')],
     [('(defun toy-write8', TO_CLEAR.replace('#xFFFFFFFF)', '#x7FFFFFFF)') + '(defun toy-write8')], [], 1, 'in toy-ack-write'),
    *((f'a port that answers {n} bytes in place of 2', [('(defun toy-write8', TO_PORT_IN + '(defun toy-write8')],
       [('(defun toy-write8', TO_PORT_IN.replace('(= size 2)', f'(= size {n})') + '(defun toy-write8')], [], 1, 'in toy-port-in') for n in (1, 4)),
    ('a value that the new side has narrower', [('(defun toy-write8', TO_PORT.replace('(type u8 v)', '(type u32 v)') + '(defun toy-write8')],
     [('(defun toy-write8', TO_PORT + '(defun toy-write8')], ['--fn', 'toy-port-write'], 1, "--stored 'toy-port-write.v=FF' where every caller"),
    ('lanes of 16 bits', [('(defun toy-write8', TO_LANES + '(defun toy-write8')],
     [('(defun toy-write8', TO_LANES.replace('mask #xFF00)', 'mask #xFFFF)') + '(defun toy-write8')], [], 1, 'in toy-lane-write'),
    ('the last of a row of ports', [('(defun toy-write8', TO_PORTS + '(defun toy-write8')],
     [('(defun toy-write8', TO_PORTS.replace(' 7)', ' 6)') + '(defun toy-write8')], ['--bits', '24'], 1, 'in toy-ports-read'),
    ("the baseline device's store in place of its function", [('(defun toy-write8', TO_DEV + '(defun toy-write8')],
     [('(defun toy-write8', TO_DEV.replace('(dev::dev-store d off v)', TO_REGS.replace('MASK', '#xFFFFFFFF')) + '(defun toy-write8')],
     ['--fn', 'toy-dev-write'], 0,
     'no difference'),
    ('a value within its lanes', [('(defun toy-write8', ACKS + TO_CUT + '(defun toy-write8')],
     [('(defun toy-write8', ACKS + TO_CUT.replace(' v)))', ' (logand v mask))))') + '(defun toy-write8')], ['--within', 'v=mask'], 0,
     'v of toy-cut-write has only bits that its mask has'),
    ('a value within its lanes and another fault', [('(defun toy-write8', ACKS + TO_CUT + '(defun toy-write8')],
     [('(defun toy-write8', ACKS + TO_CUT.replace('(lognot mask)', '(lognot (logand mask 255))') + '(defun toy-write8')],
     ['--within', 'toy-cut-write.v=mask'], 1, 'in toy-cut-write'),
    ('two arguments as a pair', [], [], ['--among', 'toy-write8.a,toy-write8.v=1:2,3:4'], 2, 'only these are kept together'),
    ('a bit that one word of a row lacks', [('(defun toy-write8', ACKS + TO_WORD + '(defun toy-write8')],
     [('(defun toy-write8', ACKS + TO_WORD.replace('(aref *acks* k)', '(logand (aref *acks* k) (if (= k 2) 15 #xFFFFFFFF))') + '(defun toy-write8')],
     ['--stored', '*acks*[2]=F'], 0, 'only the bits F of *acks*[2] are ever set'),
    ('a bit that another word of a row lacks', [('(defun toy-write8', ACKS + TO_WORD + '(defun toy-write8')],
     [('(defun toy-write8', ACKS + TO_WORD.replace('(aref *acks* k)', '(logand (aref *acks* k) (if (= k 1) 15 #xFFFFFFFF))') + '(defun toy-write8')],
     ['--stored', '*acks*[2]=F'], 1, 'in toy-word-read'),
    ('a word of a row that holds more than said', [('(defun toy-write8', ACKS + TO_CUT + '(defun toy-write8')],
     [('(defun toy-write8', ACKS + TO_CUT + '(defun toy-write8')], ['--stored', '*acks*[2]=F'], 1, 'leaves another value in *acks*[2]'),
    ("a function by the name of an inherited slot's accessor", [('(defun toy-write8', TO_NAME + '(defun toy-write8')],
     [('(defun toy-write8', TO_NAME.replace('(ash off -2) 63', '(ash off -2) 31') + '(defun toy-write8')], ['--fn', 'toy-dev-regs'], 1, 'in toy-dev-regs'),
    ("a bit that the baseline device's store has and its register lacks", [('(defun toy-write8', TO_DEV + '(defun toy-write8')],
     [('(defun toy-write8', TO_DEV.replace('(dev::dev-store d off v)', TO_REGS.replace('MASK', '#x7FFFFFFF')) + '(defun toy-write8')],
     ['--fn', 'toy-dev-write'], 1,
     'in toy-dev-write'),
    ("a bit that a baseline device in a variable has and its register lacks", [('(defun toy-write8', TO_SCU + '(defun toy-write8')],
     [('(defun toy-write8', TO_SCU.replace('(dev::dev-store *toy-scu* off v)', TO_REGS.replace('MASK', '#x7FFFFFFF').replace(' d)', ' *toy-scu*)'))
       + '(defun toy-write8')], ['--fn', 'toy-scu-write'], 1, 'in toy-scu-write'),
    ("a baseline device in a variable, its store in place of its function", [('(defun toy-write8', TO_SCU + '(defun toy-write8')],
     [('(defun toy-write8', TO_SCU.replace('(dev::dev-store *toy-scu* off v)', TO_REGS.replace('MASK', '#xFFFFFFFF').replace(' d)', ' *toy-scu*)'))
       + '(defun toy-write8')], ['--fn', 'toy-scu-write'], 0, 'no difference'),
    ("a bit of an 8-byte register's mask", [('(defun toy-write8', TO_WIDE + '(defun toy-write8')],
     [('(defun toy-write8', TO_WIDE.replace('FFFFFFF0', 'F7FFFFF0') + '(defun toy-write8')], [], 1, 'in toy-wide-write'),
    ('an access of 8 bytes', [('(defun toy-write8', TO_PHYS + '(defun toy-write8')],
     [('(defun toy-write8', TO_PHYS.replace('(ash pa 32)', '(ash pa 31)') + '(defun toy-write8')],
     [], 1, 'in toy-phys-read'),
    ('an access of 8 bytes that nobody makes', [('(defun toy-write8', TO_PHYS + '(defun toy-write8')],
     [('(defun toy-write8', TO_PHYS.replace('(ash pa 32)', '(ash pa 31)') + '(defun toy-write8')],
     ['--among', 'toy-phys-read.size=1,2,4'], 0, 'size of toy-phys-read is ever one of 1 2 4'),
    ('a table that is written out', [('(defun toy-write8', TO_TABLE + '(defun toy-write8')],
     [('(defun toy-write8', TO_TABLE.replace('(3 1 0 2)', '(3 1 2 0)') + '(defun toy-write8')], [], 1, 'in toy-table-read'),
    ('a mask on what an array gives', [], [('(aref *keys* *column*)', '(logand (aref *keys* *column*) #xFB)')], [], 1, 'in toy-read8'),
    ('an array that holds four bits', [('((= a #x502) (setf (aref *keys* 3) v))', '((= a #x502) (setf (aref *keys* 3) (logand v 15)))')],
     [('((= a #x502) (setf (aref *keys* 3) v))', '((= a #x502) (setf (aref *keys* 3) (logand v 15)))'),
      ('(aref *keys* *column*)', '(logand (aref *keys* *column*) 15)')], ['--stored', '*keys*=F', '--fn', 'toy-read8', '--fn', 'toy-write8'], 0,
     'only the bits F of *keys* are ever set'),
    ('an array that holds more than said', [], [], ['--stored', '*keys*=F'], 1, 'not so: '),
    ('a range of addresses', [], [('((< a #x400) (mem-read 8 a))', '((< a #x3FE) (mem-read 8 a))')], ['--among', 'toy-read8.a=0..FFC/4',
     '--among', 'toy-read16.a=0..300', '--among', 'toy-write8.a=400..FFF'], 0, 'a of toy-read8 is ever from 0 to FFC, in steps of 4'),
    ('the new side stops where the old one runs', [], [('(t *latch*)', '(t (aref *keys* (+ *latch* 9)))')], [], 1,
     'the new side does not run, the old one does'),
    ('a write that hangs', [('(when (= v #x39) (chip-kick *chip*))', '(when (= v #x39) (do () ((= v 0))))')], [], ['--timeout', '10'], 1,
     'arguments 500 39: it writes nothing for 10 s'),
    ('the top bit of two calls', [('(when (= v 2) (chip-kick *chip*))', '(progn (chip-read *chip* v) (chip-read *chip* (+ v 1)))')],
     [('(when (= v 2) (chip-kick *chip*))',
       '(progn (chip-read *chip* (logxor v #x80000000)) (chip-read *chip* (logxor (+ v 1) #x80000000)))')], [], 1, 'in toy-write8'),
    ("a call's bits above 64", [('(when (= v 2) (chip-kick *chip*))', '(chip-read *chip* (ash v 80))')],
     [('(when (= v 2) (chip-kick *chip*))', '(chip-read *chip* (ash v 81))')], [], 1, 'in toy-write8'),
    ("the high half of a call's 64 bits", [('(when (= v 2) (chip-kick *chip*))', '(chip-read *chip* (ash v 40))')],
     [('(when (= v 2) (chip-kick *chip*))', '(chip-read *chip* (ash v 41))')], [], 1, 'in toy-write8'),
    ('a function called in one place alone', [], [('(t *latch*)', '(t 0)')], ['--only', 'toy-read8=toy::toy-low-p'], 0, 'no difference'),
    ('a lost message', [('(when (= v 2) (chip-kick *chip*))',
                         '(when (= v 2) (host-write-string "toy: ") (host-write-dec *column*) (host-newline) (chip-kick *chip*))')],
     [], [], 1, 'in toy-write8'),
    ('a wrong number in a message', [('(when (= v 2) (chip-kick *chip*))',
                                      '(when (= v 2) (host-write-string "toy: ") (host-write-dec *column*) (host-newline) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))',
       '(when (= v 2) (host-write-string "toy: ") (host-write-dec *latch*) (host-newline) (chip-kick *chip*))')], [], 1, 'in toy-write8'),
    ('a reworded message', [('(when (= v 2) (chip-kick *chip*))',
                             '(when (= v 2) (host-write-string "old: ") (host-write-dec *column*) (host-newline) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))',
       '(when (= v 2) (host-write-string "new: ") (host-write-dec *column*) (host-newline) (chip-kick *chip*))')], [], 0, 'strings differ in toy-write8'),
    ('a text of a swept length', [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
                                  ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (host-write-bytes a *debug-n*) (chip-kick *chip*))')],
     [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
      ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (host-write-bytes a *debug-n*) (chip-kick *chip*))')], [], 0, 'no difference'),
    ('a text of a swept length, differing', [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
                                             ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (host-write-bytes a *debug-n*) (chip-kick *chip*))')],
     [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
      ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (host-write-bytes a (logand (+ *debug-n* 1) #xFFFFFFFF)) (chip-kick *chip*))')],
     [], 1, 'in toy-write8'),
    ('a noisy hang', [('(when (= v #x39) (chip-kick *chip*))',
                       '(when (= v #x39) (loop (princ "stuck") (terpri) (finish-output)))')],
     [], ['--timeout', '6'], 1, 'arguments 500 39: reaches no new setting in 6 s'),
    ('addresses beyond :size without a map', [('(defun toy-write8', TO_BEYOND + '(defun toy-write8')],
     [('(defun toy-write8', TO_BEYOND + '(defun toy-write8')], ['--no-bits', '--fn', 'toy-beyond-read'], 1,
     'NO PASS: toy-beyond-read takes addresses beyond :size (#x100)'),
    ('an undefined function on the old side', [('(t *latch*)', '(t (no-such-helper a))')], [], [], 2, 'the old side does not define'),
    ('a counter raised monotonically', [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
                                        ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (setq *sent* (+ *sent* 1)) (chip-kick *chip*))')],
     [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
      ('(when (= v 2) (chip-kick *chip*))', '(when (= v 2) (setq *sent* (+ *sent* 1)) (chip-kick *chip*))')], [], 0, 'no difference'),
    ('a dev in a slot, its store matches', [('(defun toy-write8', TO_WRAP + '(defun toy-write8')],
     [('(defun toy-write8', TO_WRAP.replace('(dev::dev-store (tw-d w) off v)', TO_WRAP_REGS.replace('MASK', '#xFFFFFFFF')) + '(defun toy-write8')],
     ['--fn', 'toy-wrap-write'], 0, 'no difference'),
    ('a dev in a slot, its register lacks a bit', [('(defun toy-write8', TO_WRAP + '(defun toy-write8')],
     [('(defun toy-write8', TO_WRAP.replace('(dev::dev-store (tw-d w) off v)', TO_WRAP_REGS.replace('MASK', '#x7FFFFFFF')) + '(defun toy-write8')],
     ['--fn', 'toy-wrap-write'], 1, 'in toy-wrap-write'),
    ('a polling loop over a repeated device call', [('(when (= v 2) (chip-kick *chip*))',
                                                     '(when (= v 2) (loop (when (= (chip-poll *chip*) 0) (return))) (chip-kick *chip*))')],
     [('(when (= v 2) (chip-kick *chip*))',
       '(when (= v 2) (loop (when (= (chip-poll *chip*) 0) (return))) (chip-kick *chip*))')], [], 0, 'no difference'),
    ('--fn finds a macro-generated function', [('(defun toy-write8', TO_MACRO + '(defun toy-write8')],
     [('(defun toy-write8', TO_MACRO.replace('#xFF)', '#x7F)') + '(defun toy-write8')], ['--fn', 'toy-gen-read'], 1, 'in toy-gen-read'),
    ('a function defined here as well as elsewhere', [('(defun toy-write8', TO_REDEF + '(defun toy-write8'),
                                                      ('(chip-read *chip* (logand a 3))', '(chip-read *chip* (chip-place a))')],
     [('(defun toy-write8', TO_REDEF.replace('#xF', '#x7') + '(defun toy-write8'),
      ('(chip-read *chip* (logand a 3))', '(chip-read *chip* (chip-place a))')], [], 1,
     'defined here as well as elsewhere, run as it is: chip-place'),
    ('--fixed holds the value', [('(t *latch*)', '(t (if (= *latch* 0) 1 2))')], [('(t *latch*)', '(t 1)')],
     ['--fixed', '*latch*'], 0, 'no difference'),
    ('a condition word with a bit set at start', [('(t *latch*)', '(t (if (logbitp 5 other::*gate*) 1 2))')],
     [('(t *latch*)', '(t 1)')], [], 1, 'in toy-read8'),
    ('a condition word that keeps one value is named', [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
                                                        ('(t *latch*)', '(t (if (= *const-flag* 7) *latch* 0))')],
     [('(defun toy-write8', TO_SAY + '(defun toy-write8'),
      ('(t *latch*)', '(t (if (= *const-flag* 7) *latch* 0))')], ['--fixed', '*const-flag*'], 0, 'taken as given: *const-flag* kept the single value 7'),
]


def changed(text, changes, name):
    for a, b in changes:
        assert text.count(a) == 1, (name, a)
        text = text.replace(a, b)
    return text


def sweep(ctil, case):
    """the case on a toy machine of its own: what is wrong with its result, or None"""
    name, before, after, options, code, piece = case
    with tempfile.TemporaryDirectory(prefix='test-access-sweep-') as tmp:
        root = Path(tmp).resolve()
        files = {'src/core/core.lisp': CORE, 'gen/build.lisp': BUILD, 'src/dev/dev/dev.lisp': DEV,
                 'src/toy/other.lisp': OTHER_PKG, 'src/toy/chip.lisp': CHIP, 'src/toy/watch.lisp': WATCH,
                 'src/toy/bus.lisp': changed(BUS, after, name)}
        for f, text in {**files, 'was.lisp': changed(BUS, before, name), 'tools/ctil/lisp/prelude.lisp': PRELUDE.read_text(encoding='utf-8')}.items():
            (root / f).parent.mkdir(parents=True, exist_ok=True)
            (root / f).write_text(text, encoding='utf-8')
        opts = [o for o in options if o != '--no-bits']
        bits_arg = [] if '--no-bits' in options else ['--bits', '12']
        r = subprocess.run([sys.executable, str(HERE / 'access-sweep.py'), 'toy', f'--ctil={ctil}', '--root', str(root), *bits_arg,
                            '--file', 'src/toy/bus.lisp', '--was', str(root / 'was.lisp'), *opts, '--lisp', *files],  # from the root
                           capture_output=True, text=True)
    if r.returncode != code or piece not in r.stdout + r.stderr:
        return f'{name}: exit {r.returncode}, wanted {code} and "{piece}":\n{r.stdout[:1500]}{r.stderr[-1500:]}'
    return None


def on_the_tree(ctil):
    """what the sweep makes of the machines' own lists of files: what is wrong, a line each"""
    out = []
    # the sound processor beside the switch's CPUs runs in the mode where the firmware does
    r = subprocess.run([sys.executable, str(HERE / 'access-sweep.py'), 'nx', f'--ctil={ctil}', '--file', 'src/sys/nx/adsp/adsp.lisp'], capture_output=True, text=True)
    if r.returncode != 2 or '--mode lle loads it' not in r.stderr:
        out.append(f'a file of another mode: exit {r.returncode}, wanted 2 and the mode:\n{r.stdout[-500:]}{r.stderr[-500:]}')
    # a machine with several modes, whose files ask whether there is a recompiler: the same text twice, both ways
    clock = 'src/sys/nds/rtc.lisp'
    r = subprocess.run([sys.executable, str(HERE / 'access-sweep.py'), 'nds', f'--ctil={ctil}', '--file', clock, '--was', clock, '--fn', 'rtc-lower',
                        '--settings', '1'], capture_output=True, text=True, cwd=HERE.parents[1])
    if r.returncode or r.stdout.count('no difference in') != 2 or 'not as mle or lle' not in r.stdout:
        out.append(f'a machine with modes and a recompiler: exit {r.returncode}, wanted 0 and no difference twice:\n{r.stdout[-500:]}{r.stderr[-500:]}')
    spec = importlib.util.spec_from_file_location('access_sweep', HERE / 'access-sweep.py')
    tool = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(tool)
    with tempfile.TemporaryDirectory(prefix='test-access-sweep-') as tmp:
        main = Path(tmp) / 'main.lisp'
        main.write_text('(in-package :toy)\n(declaim (type u64 *time* *n*) (type cpu *cpu*))\n(defvar *cpu* (make-cpu))\n(defparameter *time* 0) ; ns\n'
                        '(defparameter *free* #x10)\n(defun run () *time*)\n', encoding='utf-8')
        made = [Path(f).read_text(encoding='utf-8') for f in tool.own_numbers(str(main), Path(tmp))]
        if made != ['(in-package :toy)\n(declaim (type u64 *time*))\n(defparameter *time* 0)\n(defparameter *free* #x10)\n']:
            out.append(f'the numbers of a main.lisp: {made}')
        main.write_text('(defpackage :toy (:use :cl))\n(in-package :toy)\n(defparameter *time* 0)\n', encoding='utf-8')
        if tool.own_numbers(str(main), Path(tmp)):
            out.append('the numbers of a main.lisp with a package of its own, which no device names')
    return out


def main():
    ap = argparse.ArgumentParser(description='every case, or those that have one of WORDS in their name; each one to stderr as it ends')
    ap.add_argument('ctil')
    ap.add_argument('--jobs', type=int, default=4, help='cases at a time')
    ap.add_argument('words', nargs='*')
    args = ap.parse_args()
    cases = [c for c in CASES if not args.words or any(w in c[0] for w in args.words)]
    if not cases:
        print(f'no case has one of {args.words} in its name')
        return 2
    with concurrent.futures.ThreadPoolExecutor(max(1, args.jobs)) as pool:
        wrong = []
        for nth, (case, w) in enumerate(zip(cases, pool.map(lambda case: sweep(args.ctil, case), cases)), 1):
            print(f'{nth} of {len(cases)}, {case[0]}: {"WRONG" if w else "right"}', file=sys.stderr, flush=True)
            wrong += [w] * bool(w)
    if not args.words:
        wrong += on_the_tree(args.ctil)
    print('\n'.join([*wrong, f'{len(cases)} cases, {len(wrong)} wrong']))
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
