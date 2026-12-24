#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""tools/ci/command-sweep.py CTIL on a toy card and a toy stream (test ci_command_sweep): a hand-written decode and its command
set pass, each fault in the set is found, and what the sweep does not reach in the old text is no pass. Prints OK, or each case
that differs."""
import concurrent.futures
import subprocess
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True  # the source tree stays as it is
HERE = Path(__file__).resolve().parent
SOURCE = HERE.parents[1]
CORE = 'package types bits rules float dioph dtree fmode undef refusal host native console mem isa regs devreg commands'.split()

CHIP = """(defpackage :toy (:use :cl :core))
(in-package :toy)
(defstruct (chip (:conc-name chip-)) (mode 0 :type u8) (left 0 :type u32) (at 0 :type u32) (word 0 :type u32) (sum 0 :type u32) (wide 0 :type u64))
(defparameter *chip* (make-chip))
(defdevice port :size 8 :width 8)
(defdevreg port level 0 :var *level*)
(defun chip-kick (x) (setf (chip-sum *chip*) x) 0)
(declaim (notinline chip-wrote))
(defmacro def-chip-hook (name) `(defun ,name (x) (declare (ignore x)) nil))
(def-chip-hook chip-wrote)
(defmacro def-chip (name) `(progn (defdevice ,name :size 4) (defdevreg ,name ,'id 0)))
"""
HEAD = """(in-package :toy)
(declaim (type u8 *cmd* *addr*) (type u32 *mode*) (type (simple-array u8 (16)) *kept*)
         (type (simple-array (signed-byte 16) (8)) *tone*) (type s32 *bias*)
         (type (simple-array u8 (16384)) *disc* *card*) (type (simple-array u8 (512)) *page*))
(defparameter *cmd* 0)
(defparameter *addr* 0)
(defparameter *mode* 0)
(defparameter *name* "toy")
(defparameter *kept* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *tone* (make-array 8 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *bias* 0)
(defparameter *disc* (make-array 16384 :element-type 'u8 :initial-element 0))
(defparameter *card* (make-array 16384 :element-type 'u8 :initial-element 0))
(defparameter *page* (make-array 512 :element-type 'u8 :initial-element 0))
"""
OLD = HEAD + """
(defun toy-byte (step b)
  (declare (type u32 step) (type u8 b))
  (cond ((= step 0) (setq *cmd* b) (if (= *mode* 3) #x80 0))
        (t (case *cmd*
             (#x10 (case step
                     (1 (setq *addr* b) (chip-wrote step) #x5A)
                     (2 (if (= b (logxor *addr* #xC3)) #x47 #x4E))
                     (t #xFF)))
             (#x20 (if (< step 4) (progn (setf (aref *kept* step) b) 2) (chip-kick step)))
             (#x40 (setf (aref *tone* 2) (sext 8 b)) (if (< *bias* 0) *level* (logand (aref *tone* (logand step 7)) #xFF)))
             (t #xFF)))))
(defun toy-take (c w)
  (declare (type chip c) (type u32 w))
  (if (= (chip-left c) 0)
      (progn (setf (chip-word c) w (chip-at c) 0)
             (case (logand (ash w -8) 15)
               (1 (setf (chip-sum c) (logand w #xFF) (chip-wide c) (ash (logand w #xFF) 32)))
               (2 (setf (chip-left c) (logand w 3)))
               (4 (setf (chip-sum c) (aref *disc* (logand (ash w -12) #x3FFF))))
               (5 (setf (chip-sum c) (aref *page* (logand (ash w -12) 511))))
               (6 (setf (chip-sum c) (core::host-mem-read8 (logand w #xFFFFF000))))))
      (setf (chip-sum c) (logxor (chip-sum c) (if (= (chip-mode c) 2) (wrap 32 (+ w 1)) w)) (chip-at c) (+ (chip-at c) 1) (chip-left c) (- (chip-left c) 1)))
  nil)
"""
NEW = HEAD + """
(defcommands toy-card :width 8 :item b :answers u32 :unknown (#xFF))
(definsn toy-card check "00010000" (:then ((setq *addr* b) (chip-wrote 1) #x5A) ((if (= b (logxor *addr* #xC3)) #x47 #x4E))))
(definsn toy-card keep  "00100000" (:then (:times 3 (setf (aref *kept* (+ i 1)) b) 2) (:times t (chip-kick (+ i 4)))))
(definsn toy-card tone  "01000000"
  (:then (:times t (setf (aref *tone* 2) (sext 8 b)) (if (< *bias* 0) *level* (logand (aref *tone* (logand (+ i 1) 7)) #xFF)))))
(define-commands toy-card :item toy-item)
(defun toy-byte (step b)
  (declare (type u32 step) (type u8 b))
  (cond ((= step 0) (setq *cmd* b) (if (= *mode* 3) #x80 0))
        (t (toy-item *cmd* (- step 1) b))))
(defcommands toy-words :width 32 :state (chip c) :item w :word (chip-word c) :left (chip-left c) :at (chip-at c))
(definsn toy-words set "-------------------- 0001 value:8" (setf (chip-sum c) value (chip-wide c) (ash value 32)))
(definsn toy-words mix "-------------------- 0010 ------ n:2"
  (:then (:times n (setf (chip-sum c) (logxor (chip-sum c) (if (= (chip-mode c) 2) (wrap 32 (+ w 1)) w))))))
(definsn toy-words disc "------ at:14 0100 --------" (setf (chip-sum c) (aref *disc* at)))
(definsn toy-words page "----------- at:9 0101 --------" (setf (chip-sum c) (aref *page* at)))
(definsn toy-words load "page:20 0110 --------" (setf (chip-sum c) (core::host-mem-read8 (ash page 12))))
(define-commands toy-words :take toy-take)
"""
CARD = ['--set', 'toy-card', '--feed', '(toy-byte k item)', '--cut', '--right', '(logxor *addr* #xC3)']
WORDS = ['--set', 'toy-words', '--feed', '(toy-take *chip* item)', '--start', '(setf (chip-left *chip*) (logand (chip-left *chip*) 3))',
         '--start', '(setf (chip-word *chip*) (logior #x200 (chip-left *chip*)) (chip-at *chip*) 0)', '--open', '(> (chip-left *chip*) 0)']
TWICE = [('             (t #xFF)))))\n(defun toy-take', '             (t (if (> step 5000) 1 #xFF))))))\n(defun toy-take')]
LATE = [('(defun toy-byte (step b)', '(defparameter *late* 0)\n(defun toy-byte (step b)'),
        ('  (cond ((= step 0) (setq *cmd* b)', '  (setq *late* (+ *late* 1))\n  (cond ((= step 0) (setq *cmd* b)'),
        (TWICE[0][0], TWICE[0][1].replace('> step 5000', '> *late* 200'))]
RARE = [('(= b (logxor *addr* #xC3))', '(= (* 3 b) (+ *addr* 100))')]
WIDE = [('(= b (logxor *addr* #xC3))', '(= b (aref *tone* *addr*))')]

# name, options, changes of the old text, of the new, exit code, a piece of the output (an error's with code 2)
CASES = [
    ('a card as before', CARD, [], [], 0, 'no difference'),
    ('its faults planted', CARD, [], [], 0, 'faults planted in toy-byte'),
    ('a stream as before', WORDS, [], [], 0, 'faults planted in toy-take'),
    ('another code', CARD, [], [('"00010000"', '"00010001"')], 1, 'sequences differ'),
    ('a code of too few bits', CARD, [], [('"00100000"', '"001-0000"')], 1, 'sequences differ'),
    ('a byte more', CARD, [], [(':times 3', ':times 4')], 1, 'sequences differ'),
    ('another answer to a right sum alone', CARD, [], [('#x47 #x4E', '#x46 #x4E')], 1, 'sequences differ'),
    ('another place', CARD, [], [('(+ i 1)) b)', '(+ i 2)) b)')], 1, 'sequences differ'),
    ('an answer in one mode alone', [*CARD, '--among', '*mode*=0,1,2,3'], [], [('(= *mode* 3) #x80 0', '(= *mode* 3) #x81 0')], 1, 'sequences differ'),
    ('a place in a signed table', CARD, [], [('(logand (+ i 1) 7)', '(logand (+ i 2) 7)')], 1, 'sequences differ'),
    ('a signed value that is kept', CARD, [], [('(setf (aref *tone* 2) (sext 8 b))', '(setf (aref *tone* 2) b)')], 1, 'sequences differ'),
    ('a sign', CARD, [], [('(< *bias* 0)', '(< *bias* 1)')], 1, 'sequences differ'),
    ('a sector 256 bytes on', WORDS, [], [('(aref *disc* at)', '(aref *disc* (logand (+ at 256) #x3FFF))')], 1, 'sequences differ'),
    ('a sector one block on', WORDS, [], [('(aref *disc* at)', '(aref *disc* (logxor at 2048))')], 1, 'sequences differ'),
    ('a sector half the disc on', WORDS, [], [('(aref *disc* at)', '(aref *disc* (logxor at 8192))')], 1, 'sequences differ'),
    ('the right sector of the wrong medium', WORDS, [], [('(aref *disc* at)', '(aref *card* at)')], 1, 'sequences differ'),
    ('a byte of a page 256 on', WORDS, [], [('(aref *page* at)', '(aref *page* (logxor at 256))')], 1, 'sequences differ'),
    ('the right byte of another memory', WORDS, [], [('(aref *page* at)', '(aref *disc* at)')], 1, 'sequences differ'),
    ('guest memory one page on', WORDS, [], [('(ash page 12)', '(ash (logxor page 1) 12)')], 1, 'sequences differ'),
    ('guest memory 2 MiB on', WORDS, [], [('(ash page 12)', '(ash (logxor page 512) 12)')], 1, 'sequences differ'),
    ('guest memory 2 GiB on', WORDS, [], [('(ash page 12)', '(ash (logxor page #x80000) 12)')], 1, 'sequences differ'),
    ("a register's variable", CARD, [], [('*level* (logand', '(logand *level* 127) (logand')], 1, 'sequences differ'),
    ("a function's argument", CARD, [], [('(chip-kick (+ i 4))', '(chip-kick (+ i 5))')], 1, 'events (CHIP-KICK'),
    ('the argument of a hook that does nothing', CARD, [], [('(chip-wrote 1)', '(chip-wrote 2)')], 1, 'events (CHIP-WROTE'),
    ('a mode of the unit', WORDS, [], [('(= (chip-mode c) 2)', '(= (chip-mode c) 1)')], 1, 'sequences differ'),
    ('a field of too many bits', WORDS, [], [('value:8"', 'value:8" (:doc "x")'), ('------ n:2', '----- n:3')], 1,
     'sequences differ'),
    ('the end of a long command', [*WORDS, '--repeat', '160'], [('(logand w 3)', '(logand w 255)')],
     [('------ n:2', 'n:8'), ('(= (chip-mode c) 2)', '(= (chip-mode c) (if (> i 100) 3 2))')], 1, 'sequences differ'),
    ('a long command as before', WORDS, [('(logand w 3)', '(logand w 255)')], [('------ n:2', 'n:8')], 0, 'still open after'),
    ('counts that vary, and no word of it', WORDS[:-2], [], [], 2, ''),
    ('the high half of 64 bits', WORDS, [], [('(ash value 32)', '(ash value 33)')], 1, 'sequences differ'),
    ('a sum that chance does not find', [*CARD[:-2], '--repeat', '1'], RARE, RARE, 1, 'NO PASS: not seen: toy-byte'),
    ('the same, given its right byte', [*CARD[:-1], '(floor (+ *addr* 100) 3)'], RARE, RARE, 0, 'one item in eight: --right'),
    ('a number that nothing reaches', CARD, TWICE, [], 1, '5000 -> 5001 in (t (if (> step 5000) 1 #xFF))'),
    ('a branch that nothing takes', CARD, TWICE, [], 1, 'NO PASS: no sequence took: toy-byte: (t (if (> step 5000) 1 #xFF))'),
    ('the same, taken as given', [*CARD, '--unseen', '(> step 5000)'], TWICE, [], 0, 'taken as given: --unseen (> step 5000)'),
    ('a variable that is no number', CARD, [('(if (= *mode* 3)', '(if (and *name* (= *mode* 3))')], [], 1, 'asked for and not varied'),
    ('faults not planted', [*CARD, '--no-plant'], [], [], 1, 'no faults planted'),
    ('an answer inside a list', ['--set', 'toy-card', '--feed', '(list k (toy-byte k item))', *CARD[4:]], [], [('#x47 #x4E', '#x46 #x4E')], 1,
     'sequences differ'),
    ('an answer that is a structure', ['--set', 'toy-card', '--feed', '(progn (toy-byte k item) *chip*)', *CARD[4:]], [], [], 1,
     'NO PASS: --feed answers a structure'),
    ('a command that no sequence runs', ['--set', 'toy-card', '--feed', '(toy-byte k (if (and (= k 0) (= item #x40)) 0 item))', *CARD[4:]], [], [], 1,
     'NO PASS: no sequence ran: TONE'),
    ('the branches that were taken', [*CARD, '--no-plant'], [], [], 1, '17 branches in the old decode: 17 taken'),
    ('the commands that ran', [*CARD, '--no-plant'], [], [], 1, 'commands that ran: CHECK KEEP TONE'),
    ('a state that --start forgets', [*CARD, '--fixed', '*late*'], LATE, [], 1, 'alone it does not differ. Something comes from'),
    ('an array, at the item that stores in it', CARD, [], [('(+ i 1)) b)', '(+ i 1)) (logxor b 1))')], 1, 'events state *kept*'),
    ('what --fixed names is compared', [*CARD, '--fixed', '*kept*'], [], [('(+ i 1)) b)', '(+ i 1)) (logxor b 1))')], 1, 'events state *kept*'),
    ('what --apart names is not', [*CARD, '--no-plant', '--apart', '*kept*'], [], [('(+ i 1)) b)', '(+ i 1)) (logxor b 1))')], 1, 'no difference'),
    ('an array alone, past its first 64', CARD, [('(chip-kick step)', '(progn (setf (aref *page* 100) 1) (chip-kick step))')],
     [('(chip-kick (+ i 4))', '(progn (setf (aref *page* 100) 2) (chip-kick (+ i 4)))')], 1, 'an array differs after it'),
    ('a mask that lets too much in', [*CARD, '--stored', '*addr*=127'], WIDE, WIDE, 2, '--stored *addr*=127 is hexadecimal: 0 to 295'),
    ('a set that is not there', ['--set', 'toy-none', *CARD[2:]], [], [], 2, ''),
]


def changed(text, changes, name):
    for a, b in changes:
        assert text.count(a) == 1, (name, a)
        text = text.replace(a, b)
    return text


def sweep(ctil, case):
    """the case on a toy of its own: what is wrong with its result, or None"""
    name, options, before, after, code, piece = case
    with tempfile.TemporaryDirectory(prefix='test-command-sweep-') as tmp:
        root = Path(tmp).resolve()
        for f, text in {'src/toy/chip.lisp': CHIP, 'src/toy/unit.lisp': changed(NEW, after, name), 'was.lisp': changed(OLD, before, name),
                        'tools/ctil/lisp/prelude.lisp': (SOURCE / 'tools/ctil/lisp/prelude.lisp').read_text(encoding='utf-8')}.items():
            (root / f).parent.mkdir(parents=True, exist_ok=True)
            (root / f).write_text(text, encoding='utf-8')
        r = subprocess.run([sys.executable, str(HERE / 'command-sweep.py'), 'toy', '--ctil', ctil, '--root', str(root), '--jobs', '2',
                            '--file', 'src/toy/unit.lisp', '--was', str(root / 'was.lisp'), *options, '--lisp',
                            *(str(SOURCE / f'src/core/{f}.lisp') for f in CORE), str(root / 'src/toy/chip.lisp'), str(root / 'src/toy/unit.lisp')],
                           capture_output=True, text=True)
    if r.returncode != code or piece not in (r.stderr if code == 2 else r.stdout):
        return f'{name}: exit {r.returncode}, wanted {code} and "{piece}":\n{r.stdout[:1500]}{r.stderr[-1500:]}'
    return None


def main():
    """CTIL [WORDS]: every case, or those that have WORDS in their name"""
    words = ' '.join(sys.argv[2:])
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        wrong = [w for w in pool.map(lambda case: sweep(sys.argv[1], case), [c for c in CASES if words in c[0]]) if w]
    print('\n'.join(wrong) or 'OK')
    return 1 if wrong else 0


if __name__ == '__main__':
    sys.exit(main())
