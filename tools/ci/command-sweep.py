#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""command-sweep.py MACHINE --set NAME --feed FORM - does a unit take its commands as before?

For somebody who turns a hand-written command decode (a tag BY HAND) into a command set (DEFCOMMANDS, src/core/commands.lisp).
The files as they were at --base and as they are in the working tree get the same words or bytes, one after the other, in the
same states, and after each one the answers, the calls and the unit's whole state are compared. No kit, no C, no configured
build: ctil's evaluator, one run a side. access-sweep.py does the same for registers.

    tools/ci/command-sweep.py ps1 --ctil PATH --file src/sys/ps1/card.lisp --set card \\
        --feed '(card-answer (logand seq 1) (+ k 1) item)' --cut

FORM feeds one item: ITEM is the word or byte, K its number since the unit was last selected (from 0), SEQ the number of the
sequence. Its answer, a number, a list of numbers or an array, is compared. It has the same text on both sides. --cut: the
sequences are cut and begun again, as a chip select does it (K is 0 again; a FORM after --cut is run there); without it a
sequence is one stream.

The sequences: a first item of every value of the bits that the new set decodes (all bytes, where they are bytes), each
--repeat times with other operands, then --length items (default: four more than the longest command of a fixed length
takes), then another command that exists. The state is compared after each item, so a transfer cut at any length is in it, and
what comes after the cut too. Operands and items are random numbers, small ones, single bits, all ones and the texts' numbers.
A command whose count varies is fed to its end (at most FILL items): --open FORM, the same on both sides, says while one still waits for
items, '(> (vif-left *v*) 0)'; one that no sequence brings to its end is no pass. --long HEX:N: this first item and N that follow it,
for a count above that. --right FORM: one item in eight is what FORM gives at that moment, where a right transfer needs one that
chance does not find: a checksum, a key. --part I/N: share I of N of the sequences, where one run of all takes too long; the
result is that of all the shares together.

The state: every variable that the old or new file names, and every slot of the structures among them and of --let's (--let
'*v*=(make-vif)' makes one). Before each sequence the scalars and the arrays of up to 2048 elements get values, of one of 64
settings; larger arrays hold a pattern from the start and are compared at the end. After each item the scalars and the first 64
elements of each small array are compared, the rest of them after the sequence: what a later item writes over there is not seen,
unless the feed answers it. Guest memory is a pattern and a write to it an event. What stands at a place is a mix of its whole
address and of which memory or array it is: a sector read from the wrong place, or out of the wrong medium, is another one. A
function of another file of the machine is an event with its arguments and answers with a number made of them, unless it only
reads; so is a hook (declaimed notinline, in whatever file of the machine), which a build defines again: what stands there may do
nothing, and a call of it that is lost is a fault all the same.

Then the old text's own numbers are changed, one after the other, each in two ways, and the sweep has to see each of these
planted faults (--no-plant: not now). One that it does not see is printed with its line: a number that the sweep never uses is
no pass. --unseen TEXT takes the lines that have TEXT in them as given: say why in the commit.

What a reader of the result has to believe is an option, and the output repeats it:

    --start FORM              run after the state was set, before each sequence: '(setf (vif-left *v*) 0)', no command is open
    --stored '*mode*=3'       only the bits 3 of *mode* are ever set; --among '*size*=0,40000' it is ever one of these; both
                              in hexadecimal: 7f for a position up to 127
    --fixed NAME              this variable or slot gets no values: it keeps what the start, the feed and the decode give it, and is
                              compared all the same, unless only one of the two texts has it, or it has over a million elements:
                              then the output says so, and the feed has to answer what it stands for. NO PASS says which ones the decode asks for
    --apart NAME              --fixed, and not compared: it holds another thing in the two texts, such as the words of a command that
                              is not whole yet. Say why in the commit
    --event NAME              this function of the file itself is an event, too: what its arguments become is another matter

The output names the new set's commands that ran, each of its body or of its rows at least once. One that no sequence brought to
run is no pass: "no difference" says nothing about it. Neither is a branch of the old decode that no sequence took (COND, WHEN,
UNLESS, IF, CASE), printed with its line: one run with --no-plant shows what the feed does not reach, before the many of the planted
faults. --unseen TEXT takes the lines that have TEXT in them as given here too.

Exit code 0: no difference, all of the state varied that the decode asks for, every command run, every planted fault found. 1: not
so. 2: could not run.
"""

import argparse
import concurrent.futures
import importlib.util
import os
import random
import re
import subprocess
import sys
import tempfile
import time
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('access_sweep', Path(__file__).with_name('access-sweep.py'))
acc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(acc)
bare = acc.bare

SETTINGS = 64
FILL = 1100  # so many items more, at most, for a command that is still open
SMALL = 2048  # an array of so many elements is set and compared with each sequence
HEAD = 64  # and so many of its first ones after each item too

LISP = r"""
(defparameter *cs-first* nil)
(defparameter *cs-open* nil) ; the sequences whose command was still open after all the items
(defun cs-value (i memory bits)
  "what stands at I of MEMORY: a mix of all the bits of I and of which memory it is, so that what is read from another block, or
from the right block of another medium, is another number"
  (let ((h (sweep-at memory i)))
    (ldb (byte bits 0) (case (ldb (byte 3 50) h)
                         (0 (ldb (byte 3 40) h))
                         (1 (if (logbitp 41 h) -1 (ash 1 (mod (ldb (byte 8 42) h) bits))))
                         (2 (aref *sweep-numbers* (mod (ldb (byte 16 32) h) (length *sweep-numbers*))))
                         (t (if (> bits 32) (sweep-mix h 1) h))))))
(defparameter *cs-patterns* nil) ; (an array's NAME . what it holds under each setting), each made once
(defun cs-pattern (name) (or (cdr (assoc name *cs-patterns*)) (cdar (push (cons name (make-array 65 :initial-element nil)) *cs-patterns*))))
(defun cs-fill (x name setting bits &optional lo hi)  ; LO and HI: the bounds of a type that has a sign
  (let ((was (cs-pattern name)) (memory (sweep-memory (sweep-mix name setting))))
    (cond ((aref was setting) (replace x (aref was setting)))
          (t (dotimes (i (length x)) (setf (aref x i) (let ((v (cs-value i memory bits))) (if lo (sweep-fit v lo hi) v))))
             (setf (aref was setting) (copy-seq x))))))
(defun cs-load (bits a)
  "for a --feed that puts something of its own at some addresses: what stands at A of the guest's memory, BITS wide"
  (sweep-load bits a 32 (sweep-memory 77) nil))
(defun cs-store (bits a v) (sweep-store bits a v 32 (sweep-memory 77) nil))
(defun cs-hash-large (x name) (if (equalp x (aref (cs-pattern name) 64)) 9 (cs-hash x))) ; 9: nothing was stored in it
(defun cs-hash (x &optional (n (length x))) (let ((h 5)) (dotimes (i (min n (length x))) (setq h (sweep-mix h (sweep-num (aref x i))))) h))
(defparameter *cs-odd* nil) ; the feed answered something that is not compared
(defun cs-answer (x)
  (setq *sweep-odd* nil)
  (let ((n (if (and (arrayp x) (not (stringp x))) (cs-hash x) (sweep-num x))))
    (when *sweep-odd* (setq *cs-odd* t))
    n))
(defun cs-sequence (seq items)
  ;; -> the hash of all that the sequence gave
  (setq *sweep-turn* (mod seq 64))
  (cs-put (mod seq 64))
  (let ((h seq) (k 0))
    (dotimes (n (length items))
      (let ((item (aref items n)))
        (setq *sweep-sum* 0 *sweep-order* 0 *sweep-events* nil *sweep-calls* nil *sweep-text-gap* nil)
        (if (= item -2) (setq item (cs-right)))
        (when (= item -3)                               ; to the command's end; the state is compared there
          (let ((more (sweep-memory seq)))
            (dotimes (j *cs-fill*)
              (unless (cs-open) (return))
              (setq h (sweep-mix h (cs-answer (cs-feed (cs-value j more *cs-width*) k seq))) k (+ k 1))))
          (when (cs-open) (push seq *cs-open*))
          (setq h (sweep-mix (sweep-mix (sweep-mix h *sweep-sum*) *sweep-order*) (cs-state)))
          (when *sweep-show*
            (format t "at ~D: to the command's end, number ~D events~{ ~A~} state~{ ~A~}~%" n k (reverse *sweep-events*) (cs-state t))))
        (if (< item 0)
            (unless (= item -3) (cs-cut) (setq k 0))
            (let* ((r (cs-answer (cs-feed item k seq))) (s (cs-state)))
              (when *sweep-show*
                (format t "at ~D: item ~X, number ~D = ~X events~{ ~A~} state~{ ~A~}~%" n item k r (reverse *sweep-events*) (cs-state t)))
              (setq h (sweep-mix (sweep-mix (sweep-mix (sweep-mix h r) *sweep-sum*) *sweep-order*) s) k (+ k 1))))))
    (sweep-mix h (cs-small))))
"""


def structures(texts):
    """name -> [(accessor, bits or None, elements' bits or None)] of every (defstruct NAME ...) of TEXTS"""
    out = {}
    for text in texts:
        package = re.search(r'\(in-package\s+[:#]*([^\s()]+)\)', text)
        package = package.group(1).lower() if package else 'cl-user'
        for m in re.finditer(r'\(defstruct\b', text):
            form, _ = acc.read_form(text, m.start())
            name, prefix, slots = form[1], None, []
            if isinstance(name, list):
                for o in name[1:]:
                    if isinstance(o, list) and o[0].lower() == ':conc-name':
                        prefix = str(o[1]) if len(o) > 1 else ''
                    elif isinstance(o, list) and o[0].lower() == ':include':
                        slots += out.get(bare(o[1]), [])
                name = name[0]
            prefix = f'{name}-' if prefix is None else '' if prefix.lower() == 'nil' else prefix
            for slot in form[2:]:
                if not isinstance(slot, list):
                    continue
                kind = [x.lower() if isinstance(x, str) else x for x in slot[2:]]
                t = slot[2:][kind.index(':type') + 1] if ':type' in kind else ''
                element = None
                if isinstance(t, list) and str(t[0]).lower() in ('simple-array', 'array'):
                    element = acc.type_bits(t[1] if isinstance(t[1], str) else f"({' '.join(map(str, t[1]))})") or 0
                bits = None if element is not None else acc.type_bits(t if isinstance(t, str) else f"({' '.join(map(str, t))})")
                slots.append((f'{package}::{prefix}{slot[0]}'.lower(), bits, element))
            out[bare(name)] = slots
    return out


def made_by_forms(texts, types, elements):
    """the variables that a DEFDEVREG (its :VAR, or *DEVICE-NAME*) and DEFINE-EVENT-SLOTS (the clock) declare, into TYPES and ELEMENTS"""
    devices = {}
    forms = [acc.read_form(t, m.start())[0] for t in texts for m in re.finditer(r'\((?:defdevice|defdevreg|define-event-slots)\s', t)]
    # one that a macro writes, (defdevice ,name ...), has no name yet
    forms = [f for f in forms if isinstance(f[1], str) or f[0].lower() == 'define-event-slots']
    for form in forms:
        if form[0].lower() == 'defdevice':
            devices[bare(form[1])] = dict(zip([str(x).lower() for x in form[2::2]], form[3::2]))
    for form in forms:
        if form[0].lower() == 'define-event-slots':
            types.update({'*now*': 64, '*next-event*': 64})
        if form[0].lower() != 'defdevreg' or bare(form[1]) not in devices:
            continue
        device, options = devices[bare(form[1])], dict(zip([str(x).lower() for x in form[4::2]], form[5::2]))
        if ':state' in device or ':place' in options:
            continue
        name = str(options.get(':var', f'*{bare(form[1])}-{form[2]}*')).lower()
        width = int(options.get(':width', device.get(':width', 32)))
        if isinstance(form[3], list) and ':count' in [str(x).lower() for x in form[3]]:
            elements.setdefault(name, width)
        else:
            types.setdefault(name, width)


def crc(name):
    return zlib.crc32(name.encode())


def bounds(bits):
    return f'{bits} {bits.lo} {bits.hi}' if isinstance(bits, acc.Range) else f'{bits}'


def program(package, numbers, stubs, lets, scalars, small, large, kept, settings, start, feed, cut, right, still, width):
    lines = [f'(in-package {package})', f'(defparameter *sweep-numbers* #({" ".join(map(str, numbers))}))',
             # access-sweep's settings: none here asks for the numbers of the conditions, none is a walk
             '(defparameter *sweep-full* 0)', '(defparameter *sweep-asked* #())', '(defparameter *sweep-ordinary* 1)',
             '(defparameter *sweep-walks* 1)', f'(defparameter *cs-fill* {FILL})', f'(defparameter *cs-width* {width})', acc.LISP, LISP]
    lines += [f'(defparameter {v} {form})' for v, form in lets]
    for i, (name, answer) in enumerate(stubs):
        lines.append(f"(when (fboundp '{name}) (setf (symbol-function '{name}) "
                     f"(lambda (&rest args) (sweep-call {i + 100} '{bare(name)} args {answer}))))")
    lines.append('(defparameter *cs-settings* (vector ' + ' '.join(
        '#(' + ' '.join(map(str, s)) + ')' for s in settings) + '))')
    names = list(scalars)
    parts = range(0, len(names), 12)
    for lo in parts:
        lines.append(f'(defun cs-put-{lo} (s) ' + ' '.join(
            f'(setf {n} {acc.fitted(f"(aref s {lo + j})", scalars[n])})' for j, n in enumerate(names[lo:lo + 12])) + ' nil)')
    lines.append('(defun cs-put (setting) (let ((s (aref *cs-settings* setting))) ' + ' '.join(f'(cs-put-{lo} s)' for lo in parts)
                 + ' ' + ' '.join(f'(cs-fill {a} {crc(a)} setting {bounds(b)})' for a, b in small)
                 + ' ' + ' '.join(start) + ' s))')
    digest = '7'
    for n in scalars:
        digest = f'(sweep-mix {digest} (sweep-num {n}))'
    looked = [(f'(sweep-num {n})', n) for n, row in kept if not row]
    looked += [(f'(cs-hash {a} {HEAD})', a) for a in [*(a for a, _ in small), *(n for n, row in kept if row)]]
    for form, _ in looked:
        digest = f'(sweep-mix {digest} {form})'
    lines.append('(defun cs-state (&optional show) (if show (list ' + ' '.join(f'"{n}" (sweep-num {n})' for n in scalars)
                 + ''.join(f' "{n}" {form}' for form, n in looked) + f') {digest}))')
    lines.append('(defun cs-small () (let ((h 0)) ' + ' '.join(f'(setq h (sweep-mix h (cs-hash {a} {SMALL})))' for a in
                 [*(a for a, _ in small), *(n for n, row in kept if row)]) + ' h))')
    lines.append('(defun cs-large () (let ((h 0)) ' + ' '.join(f'(setq h (sweep-mix h (cs-hash-large {a} {crc(a)})))' for a, _ in large)
                 + ' ' + ' '.join(f'(setq h (sweep-mix h (cs-hash {a})))' for a, row in kept if row) + ' h))')
    lines.append('(defun cs-fill-large () ' + ' '.join(f'(cs-fill {a} {crc(a)} {SETTINGS} {bounds(b)})' for a, b in large) + ' nil)')
    lines.append(f'(defun cs-feed (item k seq) (declare (ignorable item k seq)) {feed})')
    lines.append(f'(defun cs-cut () {cut or "nil"} nil)')
    lines.append(f'(defun cs-right () {right})')
    lines.append(f'(defun cs-open () {still or "nil"})')
    return '\n'.join(lines) + '\n'


def sequences_text(seqs):
    out = ['(defparameter *cs-seqs* (make-array %d))' % len(seqs)]
    out += [f'(setf (aref *cs-seqs* {i}) #({" ".join(map(str, s))}))' for i, s in enumerate(seqs)]
    return '\n'.join(out) + '\n'


# read right after src/core/commands.lisp: each body and each row of the set's commands says that it ran. The form does not know it
RAN = """(in-package :core)
(defparameter *cs-took* (make-array 0 :initial-element 0))
(defun cs-took (n) (setf (aref *cs-took* n) 1) nil)
(defparameter *cs-ran* nil)
(defun cs-ran (name) (pushnew name *cs-ran*) nil)
(setf (symbol-function 'define-command)
  (let ((was #'define-command)) (lambda (set name encoding options body)
    (if (string/= (symbol-name set) (string-upcase "SET"))
        (funcall was set name encoding options body)
        (let ((ran `(cs-ran ',name)))
          (funcall was set name encoding
                   (mapcar (lambda (o)
                             (if (eq (first o) :then)
                                 (cons :then (mapcar (lambda (row)
                                                       (cond ((atom row) (list ran row))
                                                             ((eq (first row) :times) (list* :times (second row) ran (cddr row)))
                                                             ((keywordp (first row)) row)
                                                             (t (cons ran row))))
                                                     (rest o)))
                                 o))
                           options)
                   (cons ran (or body (if (getf (command-set set) :answers) '(0) '(nil))))))))))
"""

ALL = """(cs-fill-large)
(dotimes (i (length *cs-seqs*)) (format t "h ~D ~X~%" i (cs-sequence i (aref *cs-seqs* i))))
(format t "large ~X~%" (cs-large))
(dolist (i *cs-open*) (format t "open ~D~%" i))
(when *cs-odd* (format t "odd~%"))
(dolist (c core::*cs-ran*) (format t "ran ~A~%" c))
(dotimes (i (length core::*cs-took*)) (when (= (aref core::*cs-took* i) 1) (format t "took ~D~%" i)))
"""

# a planted fault: found at the first sequence that gives something else than HASHES, or by the large arrays at the end
TRY = """(defun cs-try (n)
  (format t "try ~D~%" n)
  (finish-output)
  (cs-fill-large)
  (let ((at nil))
    (dotimes (i (length *cs-seqs*))
      (unless (= (cs-sequence i (aref *cs-seqs* i)) (aref *cs-hashes* i)) (setq at i) (return)))
    (unless (or at (= (cs-large) *cs-large*)) (setq at -1))
    (if at (format t "found ~D ~D~%" n at) (format t "unseen ~D~%" n))))
"""


class Generator:
    """the sequences, from the new set's encodings"""

    def __init__(self, width, commands, numbers, rnd, right):
        self.width, self.commands, self.rnd, self.right = width, commands, rnd, right
        self.numbers = [n for n in numbers if n < 1 << width] or [0]
        self.decoded = 0
        for c in commands:
            self.decoded |= c['mask']

    def item(self):
        rnd, ones = self.rnd, (1 << self.width) - 1
        kind = rnd.randrange(8)
        return (rnd.randrange(8) if kind == 0 else 1 << rnd.randrange(self.width) if kind == 1 else ones if kind == 2 else
                rnd.choice(self.numbers) if kind == 3 else rnd.getrandbits(self.width)) & ones

    def follows(self):
        return -2 if self.right and self.rnd.randrange(8) == 0 else self.item()

    def operands(self, word, fields):
        """WORD with other values in the bits that no command decodes, a field at a time"""
        free = ~self.decoded & ((1 << self.width) - 1)
        out = word & self.decoded | (self.item() & free)
        for lsb, bits in fields:
            value = self.item() if self.rnd.randrange(3) else self.rnd.choice((0, 1, 2, (1 << bits) - 1))
            part = ((value & (1 << bits) - 1) << lsb) & free
            out = out & ~((((1 << bits) - 1) << lsb) & free) | part
        return out

    def of(self, word):
        return [c for c in self.commands if word & c['mask'] == c['match']]

    def first_items(self):
        bits = [b for b in range(self.width) if self.decoded >> b & 1]
        if self.width <= 8:
            return list(range(1 << self.width))
        if len(bits) <= 12:
            return [sum(1 << b for j, b in enumerate(bits) if v >> j & 1) for v in range(1 << len(bits))]
        out = {c['match'] for c in self.commands}
        out |= {c['match'] ^ 1 << b for c in self.commands for b in bits}
        return sorted(out | {self.rnd.getrandbits(self.width) & self.decoded for _ in range(512)})

    def known(self):
        c = self.rnd.choice(self.commands)
        return self.operands(c['match'] | (self.rnd.getrandbits(self.width) & self.decoded & ~c['mask']), c['fields'])

    def make(self, repeat, length, cut, long, still):
        seqs = []
        for word in self.first_items():
            fields = [f for c in self.of(word) for f in c['fields']]
            for k in range(repeat if fields or self.of(word) else 1 + repeat // 3):
                s = [self.operands(word, fields)] + [self.follows() for _ in range(length)] + ([-3] if still else [])
                if cut:
                    at = self.rnd.randrange(1, length + 1)
                    s += [-1, self.known()] + [self.follows() for _ in range(at)] + [-1, self.known(), self.item(), self.item()]
                else:
                    s += [self.known() if self.rnd.randrange(3) == 0 else self.item() for _ in range(8)]
                seqs.append(s)
        self.rnd.shuffle(seqs)
        for text in long:
            word, count = text.split(':')
            seqs.append([int(word, 16)] + [self.rnd.getrandbits(self.width) for _ in range(int(count))] + ([-3] if still else []) + ([-1] if cut else []) + [self.known()])
        return seqs


NUMBER = re.compile(r'#x[0-9a-f]+\b|(?<![\w#.*+/:-])\d+(?![\w.*/-])', re.I)


def planted(old, new):
    """(the function's name, its line's text, what became what, the function with one number changed) for every number of OLD's functions that
    NEW does not have as they are"""
    same = {re.sub(r'\s+', ' ', f) for f in functions(new).values()}
    out = []
    for name, text in functions(old).items():
        if re.sub(r'\s+', ' ', text) in same:
            continue
        # what is no code: comments, strings, declarations
        dead = [m.span() for m in re.finditer(r';[^\n]*|"(?:[^"\\]|\\.)*"|#\\\S', text)]
        for m in re.finditer(r'\((?:declare|the)\b', text):
            depth, at = 0, m.start()
            while True:
                depth += {'(': 1, ')': -1}.get(text[at], 0)
                at += 1
                if depth == 0:
                    break
            dead.append((m.start(), at) if m.group(0) == '(declare' else (m.start(), m.end()))
        for m in NUMBER.finditer(text):
            # a wrap's width is the type of what it gives, no decode; the evaluator has no carry to lose
            if any(a <= m.start() < b for a, b in dead) or re.search(r'\((?:wrap|bswap)\s+$', text[:m.start()]):
                continue
            hexed = m.group(0).lower().startswith('#x')
            n = int(m.group(0)[2:], 16) if hexed else int(m.group(0))
            line = text[text.rfind('\n', 0, m.start()) + 1:(text + '\n').find('\n', m.end())].strip()
            for other in dict.fromkeys([n ^ 1, n ^ (1 << n.bit_length() - 1) if n > 3 else n + 2]):
                written = f'#x{other:X}' if hexed else str(other)
                out.append((name, line, f'{m.group(0)} -> {written}', text[:m.start()] + written + text[m.end():]))
    return out


TOKEN = re.compile(r';[^\n]*|#\|.*?\|#|\s+|(?P<open>[\'`,@#]*\()|(?P<close>\))|(?P<atom>[\'`,@#]*(?:"(?:[^"\\]|\\.)*"|#\\(?:\w+|.)|[^\s()";]+))', re.S)


def read(text):
    """the first form of TEXT: [where it begins, where it ends, its parts], an atom's parts its text"""
    stack = [[0, 0, []]]
    for m in TOKEN.finditer(text):
        if m.group('open'):
            stack.append([m.start(), 0, []])
        elif m.group('close'):
            form = stack.pop()
            form[1] = m.end()
            stack[-1][2].append(form)
            if len(stack) == 1:
                return form
        elif m.group('atom'):
            stack[-1][2].append([m.start(), m.end(), m.group('atom')])
    raise ValueError(f'a form that does not end: {text[:60]}')


def branches(old, new, among, first):
    """(OLD with a mark, numbered from FIRST, in every branch of its functions that NEW does not have as they are and that AMONG has,
    (the function's name, its line's text) of each)"""
    def code(text):
        return ' '.join(acc.without_comments(text).split())

    same = {code(f) for f in functions(new).values()}
    marks = []

    def line(text, at):
        return text[text.rfind('\n', 0, at) + 1:(text + '\n').find('\n', at)].strip()

    for name, text in functions(old).items():
        if code(text) in same or bare(name) not in among:
            continue
        put = []

        def mark(at, before='', after=''):
            put.append((at, f'{before} (core::cs-took {first + len(marks)}){after}'))
            marks.append((name, line(text, at)))

        def walk(form):
            start, _, parts = form
            if isinstance(parts, str) or text[start] != '(':
                return
            head = parts[0][2].lower() if parts and isinstance(parts[0][2], str) else ''
            if head in ('when', 'unless') and len(parts) > 2:
                mark(parts[1][1])
            elif head == 'if' and len(parts) > 2:
                for part in parts[2:4]:
                    mark(part[0], '(progn', ' ')
                    put.append((part[1], ')'))
            elif head in ('cond', 'case', 'ecase'):
                for clause in parts[1 if head == 'cond' else 2:]:
                    if len(clause[2]) > 1:
                        mark(clause[2][0][1])
                    for part in clause[2][0 if head == 'cond' else 1:]:
                        walk(part)
                parts = parts[:1 if head == 'cond' else 2]
            for part in parts:
                walk(part)

        walk(read(text))
        marked = text
        for at, x in sorted(put, key=lambda p: (p[0], p[1] != ')'), reverse=True):  # where one ends and one begins, the end first
            marked = marked[:at] + x + marked[at:]
        old = old.replace(text, marked, 1)
    return old, marks


def functions(text):
    """name -> its (defun ...) as written"""
    out = {}
    for m in re.finditer(r'^\(defun\s+([^\s()]+)', text, re.M):
        end = re.search(r'\n(?=\(|;;; -)|\Z', text[m.start():]).start()
        out[m.group(1)] = text[m.start():m.start() + end]
    return out


def reached(text, names):
    """the functions of TEXT that NAMES call, NAMES too"""
    defs = {bare(n): t for n, t in functions(text).items()}
    todo, seen = [n for n in map(bare, names) if n in defs], set()
    while todo:
        n = todo.pop()
        if n in seen:
            continue
        seen.add(n)
        todo += [w for w in {bare(w) for w in re.findall(r"[(']([^\s()'`,#\"]+)", acc.without_comments(defs[n]))} if w in defs]
    return seen


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('machine')
    ap.add_argument('--mode', default='', help="one of the machine's XSPE_MACHINE_MODES (default: its first)")
    ap.add_argument('--set', required=True, help='the command set of the new text')
    ap.add_argument('--feed', required=True, metavar='FORM')
    ap.add_argument('--ctil', required=True, type=Path)
    ap.add_argument('--root', type=Path, default=ROOT)
    ap.add_argument('--base', default='origin/main', help='the revision with the hand-written decode')
    ap.add_argument('--file', action='append', default=[], help='a file with the decode (default: the changed ones with BY HAND)')
    ap.add_argument('--cut', nargs='?', const='nil', metavar='FORM')
    ap.add_argument('--length', type=int)
    ap.add_argument('--repeat', type=int, default=6)
    ap.add_argument('--part', metavar='I/N', help='of the N shares of the sequences the one I, from 1')
    ap.add_argument('--long', action='append', default=[], metavar='HEX:N')
    ap.add_argument('--let', action='append', default=[], metavar='VAR=FORM')
    ap.add_argument('--right', metavar='FORM')
    ap.add_argument('--start', action='append', default=[], metavar='FORM')
    ap.add_argument('--stored', action='append', default=[], metavar='NAME=HEX')
    ap.add_argument('--among', action='append', default=[], metavar='NAME=HEX,HEX')
    ap.add_argument('--fixed', action='append', default=[], metavar='NAME')
    ap.add_argument('--apart', action='append', default=[], metavar='NAME')
    ap.add_argument('--event', action='append', default=[], metavar='NAME')
    ap.add_argument('--open', metavar='FORM')
    ap.add_argument('--unseen', action='append', default=[], metavar='TEXT')
    ap.add_argument('--no-plant', action='store_true')
    ap.add_argument('--jobs', type=int, default=max(2, (os.cpu_count() or 2) // 2), help='the runs of planted faults side by side')
    ap.add_argument('--timeout', type=int, default=900)
    ap.add_argument('--keep', type=Path, help='a folder for the programs')
    ap.add_argument('--was', type=Path, help='the old version of the one --file, in place of the one at --base')
    ap.add_argument('--lisp', type=Path, nargs='+', help="these files, in the order they load, in place of MACHINE's")
    args = ap.parse_args()
    if args.was and len(args.file) != 1:
        ap.error(f'--was is the old version of one --file, and there are {len(args.file)}')
    root = args.root.resolve()
    if not args.ctil.is_file():
        print(f'command-sweep: no ctil at {args.ctil}', file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix='command-sweep-') as tmp:
        work = args.keep.resolve() if args.keep else Path(tmp)
        work.mkdir(parents=True, exist_ok=True)
        return sweep(args, root, work)


def evaluate(args, root, files, path):
    return subprocess.run([str(args.ctil), '--eval', '-P', str(root / 'tools/ctil/lisp/prelude.lisp'), *map(str, files), str(path)],
                          capture_output=True, text=True, timeout=args.timeout)


def sweep(args, root, work) -> int:
    files = list(args.lisp or acc.machine_files(root, args.machine, args.mode, work))
    base = (acc.git('merge-base', args.base, 'HEAD', cwd=root) or args.base).strip()
    changed = (acc.git('diff', '--name-only', base, '--', 'src', cwd=root) or '').split()
    inside = {str(Path(f).resolve().relative_to(root)): f for f in files if Path(f).resolve().is_relative_to(root)}
    old_text = {}
    for f in args.file if args.was else dict.fromkeys(changed + args.file):
        if f in inside and not f.startswith('src/core/'):
            text = args.was.read_text(encoding='utf-8') if args.was else acc.git('show', f'{base}:{f}', cwd=root)
            if text is not None:
                old_text[f] = text
    decoded = args.file or [f for f, t in old_text.items() if 'BY HAND (' in t]
    if not decoded or any(f not in old_text for f in decoded):
        print(f'command-sweep: no changed file of {args.machine} with a BY HAND tag at {base[:9]} '
              f'(changed: {" ".join(old_text) or "none"}; --file {args.file})', file=sys.stderr)
        return 2
    old_raw = '\n'.join(old_text[f] for f in decoded)
    new_raw = '\n'.join(Path(inside[f]).read_text(encoding='utf-8') for f in decoded)
    old, new = acc.without_comments(old_raw), acc.without_comments(new_raw)
    both = f'{old}\n{new}'
    package = re.search(r'\(in-package\s+([^\s()]+)\)', old).group(1)
    texts = {f: acc.without_comments(Path(p).read_text(encoding='utf-8'))
             for f, p in inside.items() if not f.startswith(('src/core/', 'src/lib/'))}
    lets = [x.split('=', 1) for x in args.let]
    heads = [h for h in re.findall(r'\(([^\s()]+)', args.feed)]
    in_old = reached(old_raw, heads)

    # the functions of the other files: events, but for those that only read. A hook is one whatever it does, and whoever makes it
    own = {bare(n) for n in functions(old_raw)} | {bare(n) for n in functions(new_raw)}
    hooks = [h for names in re.findall(r'\(notinline([^()]*)\)', old) for h in names.split() if bare(h) in own and h not in heads]
    told = {bare(h) for t in texts.values() for names in re.findall(r'\(notinline([^()]*)\)', t) for h in names.split()}
    forced = {bare(e) for e in [*args.event, *hooks]} | told - own - {bare(h) for h in heads}
    elsewhere = {bare(m.group(1)) for f, t in texts.items() if f not in decoded for m in acc.DEFUN.finditer(t)}
    readers = acc.Readers(texts.values())
    named = {v.lower(): v for v in sorted(set(re.findall(r'(?<![\w:])\*[^\s()\'`,"]+\*', both)))}
    stubs, live, seen = [], [], set()
    for h in dict.fromkeys(re.findall(r'\(([^\s()\'`,#"]+)', both)) | dict.fromkeys([*args.event, *hooks]):
        b = bare(h)
        if b in seen or not (b in forced or b in elsewhere and b not in own):
            continue
        seen.add(b)
        reads = None if b in forced else readers.reads(b)
        if reads is not None:
            live.append(b)
            for where, v in reads[0]:
                named.setdefault(bare(v), f'{where}::{bare(v)}')
            continue
        m = re.search(r'(16|32|64)$', b)
        stubs.append((h, ':truth' if b.endswith('-p') else '#x' + f'{(1 << int(m.group(1))) - 1:X}' if m else '#xFF'))

    # the state: the scalars, the arrays, the slots of the structures
    elements = {}
    types = acc.declared_types([*texts.values(), old, new], elements)
    made_by_forms([*texts.values(), old, new], types, elements)
    shapes = structures(texts.values())
    apart = {bare(f) for f in args.apart}
    fixed = {bare(f) for f in args.fixed} | apart
    kept, alone = [], []  # what --fixed names: (it, is it an array), and the names that cannot be compared

    def keep(key, form, row):
        if key in apart:
            return
        there = [re.search(r'(?<![\w*-])' + re.escape(key) + r'(?![\w*-])', acc.without_comments(t).lower()) for t in (old_raw, new_raw)]
        if all(there) or not any(there):
            kept.append((form, row))
        else:
            alone.append(key)

    scalars, arrays, structs = {}, [], []
    makers = {v.lower(): f for v, f in lets}
    for t in texts.values():
        for v, name in re.findall(r'\(def(?:parameter|var|global)\s+(\*[^\s()]+\*)\s+\((?:[^\s()]*:)?(make-[^\s()]+)', t):
            makers.setdefault(v.lower(), f'({name})')
    for key, v in {**named, **{v.lower(): v for v, _ in lets}, **{bare(v): v for v in re.findall(r'(?:[\w.-]+::?)?\*[^\s()]+\*', args.feed)}}.items():
        if key in fixed:
            keep(key, v, key in elements)
            continue
        maker = re.match(r'\((?:[^\s()]*:)?make-([^\s()]+)', makers.get(bare(key), ''))
        if types.get(key):
            scalars[v] = types[key]
        elif maker and maker.group(1).lower() in shapes:
            structs.append(v)
            for slot, bits, element in shapes[maker.group(1).lower()]:
                if bare(slot) in fixed:
                    if bits or element is not None:
                        keep(bare(slot), f'({slot} {v})', element is not None)
                    continue
                if element is not None:
                    arrays.append((f'({slot} {v})', element))
                elif bits:
                    scalars[f'({slot} {v})'] = bits
        elif key in elements:
            arrays.append((v, elements[key]))
    given = {}
    for x in args.stored:
        name, mask = x.split('=', 1)
        given[bare(name)] = ('bits', int(mask, 16))
    for x in args.among:
        name, values = x.split('=', 1)
        given[bare(name)] = ('among', tuple(int(v, 16) for v in values.split(',')))
    names_of = {n: bare(n[1:].split()[0]) if n.startswith('(') else bare(n) for n in scalars}
    unknown = [g for g in given if g not in names_of.values()]
    if unknown:
        print(f'command-sweep: {" ".join(unknown)} is no variable or slot of this sweep', file=sys.stderr)
        return 2

    # what the decode asks for and nothing varies
    asked = set()
    for text, start in ((old, heads), (new, heads)):
        slots, variables, against = acc.asked_by(text, start, readers.slots)
        asked |= {bare(a) for a, _ in slots} | {v for v in variables}
    varied = {*names_of.values(), *(bare(a[0][1:].split()[0]) if a[0].startswith('(') else bare(a[0]) for a in arrays), *map(bare, structs)}
    constant = {bare(v) for t in texts.values() for v in re.findall(r'\(define-run-variables([^()]*)\)', t) for v in v.split()}
    lost = sorted(asked - varied - fixed)

    # the lengths of the arrays, and the new set's encodings, from the new side
    numbers = sorted(n for n in acc.numbers(both) if n < 1 << 64) or [0]
    rnd = random.Random(zlib.crc32(f'{args.machine} {args.set}'.encode()))
    probe = work / 'probe.lisp'
    probe.write_text(f"""(in-package {package})
{chr(10).join(f'(defparameter {v} {form})' for v, form in lets)}
(format t "width ~D~%" (getf (core::command-set '{args.set}) :width))
(dolist (i (core::isa-insn-list '{args.set}))
  (format t "command ~A ~D ~D ~A~{{ ~D ~D~}}~%" (core::insn-name i) (core::insn-mask i) (core::insn-match i)
          (let ((k (getf (core::insn-props i) :takes)))
            (cond ((integerp k) k) (k "form")
                  (t (let ((n 0)) (dolist (r (core::command-rows i) n) (let ((c (core::constant-count (first r)))) (if c (setq n (+ n c)) (return (if (eq (first r) t) n "form")))))))))
          (loop for f in (core::insn-fields i) append (list (second f) (third f)))))
{chr(10).join(f'(format t "array ~D {a}~%" (length {a}))' for a in [*(a for a, _ in arrays), *(n for n, row in kept if row)])}
""", encoding='utf-8')
    r = evaluate(args, root, files, probe)
    if r.returncode:
        print(f'command-sweep: the new side does not load:\n{(r.stderr or r.stdout)[-2000:]}', file=sys.stderr)
        return 2
    width, commands, lengths = 32, [], {}
    for line in r.stdout.splitlines():
        w = line.split()
        if line.startswith('width '):
            width = int(w[1])
        elif line.startswith('command '):
            commands.append({'name': w[1], 'mask': int(w[2]), 'match': int(w[3]), 'takes': int(w[4]) if w[4].isdigit() else None,
                             'fields': [(int(a), int(b)) for a, b in zip(w[5::2], w[6::2])]})
        elif line.startswith('array '):
            lengths[line.split(' ', 2)[2]] = int(w[1])
    vary = [c for c in commands if c['takes'] is None]
    if vary and not args.open:
        print(f'command-sweep: the count of {" ".join(c["name"] for c in vary)} varies: --open FORM says while a command still waits for items',
              file=sys.stderr)
        return 2
    small = [(a, b) for a, b in arrays if b and lengths[a] <= SMALL]
    large = [(a, b) for a, b in arrays if b and SMALL < lengths[a] <= 1 << 20]
    huge = [a for a, b in arrays if (a, b) not in small and (a, b) not in large]
    alone += [f'{n} ({lengths[n]} elements)' for n, row in kept if row and lengths[n] > 1 << 20]
    kept = [(n, row) for n, row in kept if not (row and lengths[n] > 1 << 20)]
    length = args.length or max([c['takes'] for c in commands if c['takes'] is not None] + [4]) + 4
    gen = Generator(width, commands, numbers, rnd, args.right)
    seqs = gen.make(args.repeat, length, args.cut, args.long, args.open)
    if args.part:
        part, parts = map(int, args.part.split('/'))
        seqs = seqs[part - 1::parts]
    settings = []
    for k in range(SETTINGS):
        def value(name, bits):
            kind = rnd.randrange(8)
            x = (0 if kind == 0 else (1 << bits) - 1 if kind == 1 else rnd.randrange(8) if kind == 2 else
                 rnd.choice(numbers) if kind in (3, 4) else rnd.getrandbits(bits)) & (1 << bits) - 1
            return acc.within(x, given.get(names_of[name]))
        settings.append([value(n, b) for n, b in scalars.items()])
    text = program(package, numbers, stubs, lets, scalars, small, large, kept, settings, args.start, args.feed,
                   None if args.cut in (None, 'nil') else args.cut, f'(ldb (byte {width} 0) {args.right or 0})', args.open, width) + sequences_text(seqs)

    form = next((i for i, f in enumerate(files) if Path(f).as_posix().endswith('src/core/commands.lisp')), None)
    if form is None:
        print('command-sweep: src/core/commands.lisp is not among the files', file=sys.stderr)
        return 2
    ran_file = work / 'ran.lisp'
    marked, marks = {}, []
    for f in decoded:
        marked[f], of_file = branches(old_text[f], new_raw, in_old, len(marks))
        marks += of_file
    ran_file.write_text(RAN.replace('"SET"', f'"{args.set}"').replace('(make-array 0 ', f'(make-array {len(marks)} '), encoding='utf-8')
    files.insert(form + 1, ran_file)
    old_files = []
    for f in files:
        rel = str(Path(f).resolve().relative_to(root)) if Path(f).resolve().is_relative_to(root) else None
        if rel in old_text:
            p = work / 'old' / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(marked.get(rel, old_text[rel]), encoding='utf-8')
            old_files.append(p)
        else:
            old_files.append(f)
    sides = {'old': old_files, 'new': files}

    def run(tail, tag):
        def one(which):
            path = work / f'{tag}-{which}.lisp'
            path.write_text(text + tail, encoding='utf-8')
            return evaluate(args, root, sides[which], path)
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            return list(pool.map(one, ('old', 'new')))

    results = run(ALL, 'sweep')
    for which, r in zip(sides, results):
        if r.returncode:
            print(f'command-sweep: the {which} side does not run (a value that the unit never has? --start, --stored, --among):\n'
                  f'{(r.stderr or r.stdout)[-2000:]}', file=sys.stderr)
            for x in args.stored:
                name, mask = x.split('=', 1)
                print(f'  --stored {name}={mask} is hexadecimal: 0 to {int(mask, 16)}', file=sys.stderr)
            for x in args.among:
                name, values = x.split('=', 1)
                print(f'  --among {name}={values} is hexadecimal: {", ".join(str(int(v, 16)) for v in values.split(","))}', file=sys.stderr)
            return 2
    hashes = [[line.split()[-1] for line in r.stdout.splitlines() if re.match(r'(h|large) ', line)] for r in results]
    firsts = {s[0] & gen.decoded for s in seqs}
    print(f'{args.machine}: {" ".join(decoded)}, {args.set}: {len(commands)} commands; {f"share {args.part}: " if args.part else ""}{len(seqs)} sequences of {len(firsts)} first items, '
          f'{sum(len(s) for s in seqs)} items; {len(scalars)} variables and slots, {len(arrays)} arrays, {len(stubs)} functions as events')
    print(f'  events: {" ".join(bare(s) for s, _ in stubs) or "none"}' + (f'; run as they are: {" ".join(live)}' if live else ''))
    for option in ('right', 'open', 'start', 'stored', 'among', 'fixed', 'apart', 'unseen'):
        given_so = getattr(args, option) or []
        for x in [given_so] if isinstance(given_so, str) else given_so:
            print(f'  {dict(right="one item in eight", open="a command waits for items while").get(option, "taken as given")}: --{option} {x}')
    if alone:
        print(f'  not compared, only one of the two texts has it or it is too long; the feed has to answer it: {" ".join(alone)}')
    code = 0
    still = {int(line.split()[1]) for line in results[1].stdout.splitlines() if line.startswith('open ')}
    ended = {c['name'] for i, s in enumerate(seqs) if i not in still for c in gen.of(s[0])}
    ran = {line.split()[1] for line in results[1].stdout.splitlines() if line.startswith('ran ')}
    print(f'  commands that ran: {" ".join(c["name"] for c in commands if c["name"] in ran) or "none"}')
    if [c for c in commands if c['name'] not in ran]:
        print(f'  NO PASS: no sequence ran: {" ".join(c["name"] for c in commands if c["name"] not in ran)}')
        code = 1
    took = {int(line.split()[1]) for line in results[0].stdout.splitlines() if line.startswith('took ')}
    missed = [m for i, m in enumerate(marks) if i not in took]
    print(f'  {len(marks)} branches in the old decode: {len(took)} taken')
    for name, line in dict.fromkeys(m for m in missed if not any(u in m[1] for u in args.unseen)):
        print(f'  NO PASS: no sequence took: {name}: {line}')
        code = 1
    if vary:
        print(f'  {len(seqs) - len(still)} sequences to the end of their command, {len(still)} still open after {FILL} items more')
    if [c for c in vary if c['name'] not in ended]:
        print(f'  NO PASS: never came to the last item (--long HEX:N): {" ".join(c["name"] for c in vary if c["name"] not in ended)}')
        code = 1
    if lost:
        print(f'  NO PASS: asked for and not varied (--fixed NAME takes one as given): {" ".join(lost)}')
        code = 1
    if any(line == 'odd' for r in results for line in r.stdout.splitlines()):
        print('  NO PASS: --feed answers a structure or a function, which is not compared: end it with what is to be compared, or with nil')
        code = 1
    if huge:
        print(f'  NO PASS: arrays that are not compared (--fixed NAME takes one as given): {" ".join(huge)}')
        code = 1
    if len(hashes[0]) != len(seqs) + 1 or len(hashes[1]) != len(seqs) + 1:
        print(f'command-sweep: {len(hashes[0])} and {len(hashes[1])} results of {len(seqs) + 1}', file=sys.stderr)
        return 2
    bad = [i for i, (a, b) in enumerate(zip(*hashes)) if a != b]
    if bad:
        print(f'  {len(bad)} of {len(seqs)} sequences differ')
        shown = set()
        for i in bad:
            if i == len(seqs):
                print('  a large array differs at the end')
            elif seqs[i][0] & gen.decoded not in shown and len(shown) < 3:
                shown.add(seqs[i][0] & gen.decoded)
                a, b = (x.stdout.splitlines() for x in run(
                    f'(cs-fill-large)\n(setq *sweep-show* t)\n(format t "alone ~X~%" (cs-sequence {i} (aref *cs-seqs* {i})))\n', 'show'))
                alone = a[-1:] != b[-1:]
                a, b = ([x for x in side if x.startswith('at ')] for side in (a, b))
                k = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), None)
                print(f'  sequence {i}, first item {seqs[i][0]:X}:' + ('' if k is not None else ' an array differs after it' if alone else
                      ' alone it does not differ. Something comes from the sequences before it that --start does not set and that is not compared'
                      + (f': {" ".join(args.fixed)}?' if args.fixed else '')))
                if k is not None:
                    print('    old {}\n    new {}'.format(*acc.other_state(a[k], b[k])))
        return 1
    print('  no difference')
    if args.no_plant:
        print('  no faults planted (--no-plant)')
        return 1
    return max(code, plant(args, root, work, text, old_files, hashes[0], [
        (*p, re.search(r'\(in-package\s+([^\s()]+)\)', old_text[f]).group(1))
        for f in decoded for p in planted(old_text[f], new_raw) if bare(p[0]) in in_old]))


def plant(args, root, work, text, files, hashes, faults) -> int:
    if not faults:
        print('  NO PASS: no number of the old text is in what --feed calls, so nothing was planted')
        return 1
    cs_package = re.match(r'\(in-package\s+[#:]*([^\s()]+)\)', text).group(1)
    names = list(dict.fromkeys((f[4], f[0]) for f in faults))
    head = (text + f'(defparameter *cs-hashes* #({" ".join("#x" + h for h in hashes[:-1])}))\n(defparameter *cs-large* #x{hashes[-1]})\n' + TRY
            + ''.join(f"(in-package {p})\n(defparameter *cs-was-{i}* (symbol-function '{f}))\n" for i, (p, f) in enumerate(names)))
    state = {}

    def tried(n):
        # a name has one definition: the function with the fault gets another, and the old name's place
        name, _, _, body, package = faults[n]
        body = re.sub(r'(\((?:defun|return-from)\s+)' + re.escape(name) + r'(?=[\s()])', rf'\g<1>cs-fault-{n}', body)
        was = names.index((package, name))
        return (f"(in-package {package})\n{body}\n(setf (symbol-function '{name}) (symbol-function 'cs-fault-{n}))\n"
                f"({cs_package}::cs-try {n})\n(setf (symbol-function '{name}) *cs-was-{was}*)\n")

    def share(which):
        """the faults WHICH in one run; one that the evaluator dies of, or that takes too long, is found, and another run goes on after it"""
        todo = list(which)
        while todo:
            path = work / f'plant-{which[0]}.lisp'
            path.write_text(head + ''.join(tried(n) for n in todo), encoding='utf-8')
            p = subprocess.Popen([str(args.ctil), '--eval', '-P', str(root / 'tools/ctil/lisp/prelude.lisp'), *map(str, files), str(path)],
                                 stdout=(work / f'plant-{which[0]}.out').open('w'), stderr=(work / f'plant-{which[0]}.err').open('w'))
            size, since = -1, time.monotonic()
            while p.poll() is None:
                time.sleep(0.2)
                now = (work / f'plant-{which[0]}.out').stat().st_size
                if now != size:
                    size, since = now, time.monotonic()
                elif time.monotonic() - since > args.timeout / 4:
                    p.kill()
                    p.wait()
            last = None
            for line in (work / f'plant-{which[0]}.out').read_text(encoding='utf-8', errors='replace').splitlines():
                w = line.split()
                if len(w) >= 2 and w[0] in ('try', 'found', 'unseen') and w[1].isdigit():
                    last = int(w[1])
                    state[last] = w[0]
            if last is None:
                return 'the run of the planted faults gave nothing: ' + (work / f'plant-{which[0]}.err').read_text(errors='replace')[-600:]
            if state[last] == 'try':
                state[last] = 'died'
            todo = [n for n in todo if n not in state]
        return None

    jobs = max(1, min(args.jobs, len(faults)))
    with concurrent.futures.ThreadPoolExecutor(jobs) as pool:
        for why in pool.map(share, [range(j, len(faults), jobs) for j in range(jobs)]):
            if why:
                print(f'command-sweep: {why}', file=sys.stderr)
                return 2
    unseen = [n for n in range(len(faults)) if state[n] == 'unseen']
    left = [n for n in unseen if not any(u in faults[n][1] for u in args.unseen)]
    print(f'  {len(faults)} faults planted in {" ".join(dict.fromkeys(f[0] for f in faults))}: {len(faults) - len(unseen)} found'
          + (f' ({sum(s == "died" for s in state.values())} of them by a run that ended)' if 'died' in state.values() else '')
          + (f', {len(unseen) - len(left)} taken as given' if len(unseen) > len(left) else ''))
    for n in left:
        print(f'  NO PASS: not seen: {faults[n][0]}: {faults[n][2]} in {faults[n][1]}')
    return 1 if left else 0


if __name__ == '__main__':
    sys.exit(main())
