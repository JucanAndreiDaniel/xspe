#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""step-sweep.py MACHINE - does what a machine steps (its sound's voices, clocks and mix) go as before?

For somebody who turns hand-written stepping (a tag BY HAND) into a declaration (DEFINE-MACHINE-SOUND, DEFSOUNDCHIP,
DEFVOICE). The file as it was at --base (default origin/main) and the one in the working tree get the same long row of
calls: every function of the old file, with random arguments, and between them its inputs changed. No kit, no C, no
configured build: ctil's evaluator, one run a side, seconds.

    tools/ci/step-sweep.py sg1000 --ctil PATH                                      (src/sys/sg1000/audio.lisp)
    tools/ci/step-sweep.py sg1000 --ctil PATH --file src/dev/audio/sn76489/sn76489.lisp

Compared after each call: its result (of a function that gives one), every word written to memory and every block handed
to the host (so each frame of sound, both sides, bit for bit), the calls into other files that change something, and each
variable that both sides name.

What stands behind the file is made up, the same on both sides, over the other files as they are now (one that lost a name
which the old file asks for is as it was, and that is said). A chip's step counts, its levels are numbers made of how
often it was stepped (silence, both ends of 16 bits and past them among them, and rows in which all are silent): so a step
too many, too few or too late is heard. A function of the chip's file that steps it so and so often runs as written, over the
step that counts; a chip that the file has and nobody steps is no pass. Another file's function that only reads answers a
number that changes between the calls, and so does guest memory; one that changes something, itself or through another, is
an event that both sides must have in the same order with the same arguments.

What memory holds is a mix of the whole address, never a few bits of it that come round again, or a voice that reads the
wrong bank would pass. So is an array of more than 4096 elements filled (a chip's own ROM and RAM), each with other numbers,
and again after a reset that clears it; a write counts with its whole address, or with the array and the whole index.

Which inputs: each scalar that the file reads and another file declares. One that the file declares itself moves by the
file's own functions; --shake '*dur*' lets the sweep set it as well (a counter that takes too long to run out), as it does
*AUDIO-ON*, which only tests set. Of an array one element is set at a time, or all of a part, --shake '*regs*[60-7f]=0,40'
(hex: the elements, or one, and the values if not any). They take random numbers of their type, 0, 1, all ones, and each number that a condition compares with, and its neighbours.

What passes: no difference, AND every condition of the old functions and of those that the declaration makes was seen
both true and false, every clause of a CASE was taken, and each side of a MIN and a MAX. A condition that was not is named,
and there is NO PASS. Not asked for are those of a function that both files have word for word, if no macro, constant, table
or struct that it names changed (--every asks for them too): what it calls is compared by itself.
What was not seen both ways there is said, and is no fault.

What a reader of the result has to believe instead is an option, and the output repeats it. The options that a file always
takes stand in step-sweep.txt, which lists every run there is:

    --among '*region*=0,1'     *region* is ever one of these (hex). See who sets it. Also a parameter, by its name: ch=0,1
    --real tiasound            this chip, or file of functions, is not made up: for one whose levels or answers have a
                               range that the file relies on
    --never '(= p 0)'          the condition with this text never goes the other way here, for the reason that you give in
                               the pull request
    --object 'd=(make-djis2)'  the parameter d, or the variable *d*, is this struct (or array, by MAKE-ARRAY), made once a
                               side. All that it holds is compared after each call. A struct of another file is varied as
                               that file's variables are, one of this file by --shake 'd.ctrl' or 'd.pos[0-3]=0,1'
    --steps 'spu-sample'       this function advances, as those do that are called *-step, *-tick, *-advance ...: each call of
                               the row ends in one of them
    --made 'ym2610-adpcma-read' a function of the file that is made up as another file's: a ROM that a machine defines
    --void 'msm-step'          this function's result is not compared: nobody reads it
    --block '+mix-stage+'      memory that the host gives, at another address on each side: a write counts by its place in it

Exit code 0: pass. 1: a difference, the first ones shown with the calls before it; or NO PASS. 2: could not run.
"""

import argparse
import concurrent.futures
import importlib.util
import random
import re
import shlex
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RUNS = Path(__file__).with_suffix('.txt')
ADVANCES = re.compile(r'advance|step|tick|line|clock|catch-up|render|sample-event|(?:^|-)run$', re.I)
DECLARES = ('define-machine-sound', 'define-sound-out', 'defvoice', 'defsoundchip', 'deffm')  # the forms that make functions
ACTS = re.compile(r'\((?:setf|setq|incf|decf|push|pop|fill|replace|mem-write|say|(?:host|aud|sound)-[\w-]+)(?=[\s)])', re.I)
RESETS = re.compile(r'reset|power-on', re.I)
TOKEN = re.compile(r'\s*(#\\\S+|#\'|#\(|,@|[\'`,()]|"(?:[^"\\]|\\.)*"|[^\s()\'`,"]+)')


def git(*args, cwd):
    r = subprocess.run(['git', *args], cwd=cwd, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def machine_files(root: Path, machine: str, gpu: str, work: Path):
    spec = importlib.util.spec_from_file_location('check_machines', root / 'tools/ci/check-machines.py')
    cm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cm)
    script = work / 'resolve.cmake'
    script.write_text(cm.RESOLVE_CMAKE, encoding='utf-8')
    _, files, why = cm.resolve(root, 'cmake', work, script, machine, gpu, 120)
    if why:
        sys.exit(f'step-sweep: {why}')
    return [f for f in files if Path(f).name not in ('main.lisp', 'show.lisp')]


def without_comments(text: str) -> str:
    out, i = [], 0
    for m in re.finditer(r'#\\\S|"(?:[^"\\]|\\.)*"|;[^\n]*|#\|.*?\|#', text, flags=re.S):
        if m.group(0)[0] == ';' or m.group(0).startswith('#|'):
            out.append(text[i:m.start()])
            i = m.end()
    return ''.join(out) + text[i:]


def runs(text):
    """what step-sweep.txt lists: {file: its options}"""
    out, options = {}, []
    for line in text.splitlines():
        if line.startswith(' '):
            options += shlex.split(line)
        elif line and not line.startswith('#'):
            machine, *file = line.split()
            out[file[1] if file else f'src/sys/{machine}/audio.lisp'] = options = []
    return out


def bare(name: str) -> str:
    return name.rsplit(':', 1)[-1].lower()


def read_form(text: str, at: int):
    """(form, end): the form of TEXT at AT, lists as lists, atoms as strings"""
    m = TOKEN.match(text, at)
    if not m:
        return None, len(text)
    token, at = m.group(1), m.end()
    if token in ('(', '#('):
        out = []
        while (m := TOKEN.match(text, at)) and m.group(1) != ')':
            form, at = read_form(text, at)
            out.append(form)
        return out, m.end() if m else len(text)
    if token in ("'", '`', ',', ',@', "#'"):
        form, at = read_form(text, at)
        return ['quote', form], at
    return token, at


def top_forms(text: str):
    """each form of TEXT that begins at the start of a line: (form, its text)"""
    text = without_comments(text)
    for m in re.finditer(r'^\(', text, re.M):
        form, end = read_form(text, m.start())
        yield form, text[m.start():end]


def read_forms(text):
    """(form, its text) one after the other, wherever they begin"""
    at = 0
    while (m := TOKEN.match(text, at)):
        form, end = read_form(text, at)
        yield form, text[m.start(1):end]
        at = end


def flat(forms):
    """the forms at the top level when those of a PROGN or an EVAL-WHEN count one by one"""
    for form, src in forms:
        head = bare(form[0]) if isinstance(form, list) and form and isinstance(form[0], str) else ''
        if head in ('progn', 'eval-when'):
            inner = src[src.index(head if head in src else head.upper()) + len(head):-1]
            yield from flat(list(read_forms(inner))[1 if head == 'eval-when' else 0:])
        elif head:
            yield form, src


def atoms(form):
    if isinstance(form, list):
        for f in form:
            yield from atoms(f)
    elif form is not None:
        yield form


def structs_of(text: str, package, into):
    """INTO {name: (package, accessors' prefix, [(slot, type)], the struct it includes)} for each struct that TEXT declares"""
    for form, _ in top_forms(text):
        head = bare(form[0]) if isinstance(form[0], str) else ''
        if head == 'in-package':
            package = form[1]
        elif head == 'defaudbank':  # what every bank of voices has (src/core/audio), then its own
            array = lambda t: ['simple-array', t, [form[2]]]
            slots = [(n, array(t)) for n, t in (('addr', 'u32'), ('repeat', 'u32'), ('counter', 'u32'), ('envctr', 'u32'), ('env', 's32'),
                                                ('out', 's32'), ('phase', 'u8'))]
            slots += [(bare(e[0]), array(e[1])) if len(e) == 2 else (bare(e[0]), slot_type(e)) for e in form[4:]]
            into[bare(form[1])] = (package, bare(form[3]), slots, None)
        elif head == 'defstruct':
            name, options = (form[1], []) if isinstance(form[1], str) else (form[1][0], form[1][1:])
            options = {bare(o[0]): o[1] if len(o) > 1 else '' for o in options if isinstance(o, list) and o}
            slots = [(bare(e[0]), slot_type(e)) for e in form[2:] if isinstance(e, list)]
            into[bare(name)] = (package, bare(options.get('conc-name', name + '-')), slots, bare(options['include']) if 'include' in options else None)


def slot_type(slot):
    return next((v for k, v in zip(slot, slot[1:]) if isinstance(k, str) and k.lower() == ':type'), None)


def places_in(name, at, kind, structs):
    """what an object holds, structs in it gone into: (its name NAME.SLOT, the form that reads it, its type)"""
    if isinstance(kind, str) and bare(kind) in structs:
        package, conc, slots, include = structs[bare(kind)]
        out = places_in(name, at, include, structs) if include in structs else []
        for slot, t in slots:
            out += places_in(f'{name}.{slot}', f'({package.lstrip("#").lstrip(":")}::{conc}{slot} {at})', t, structs)
        return out
    return [(name, at, kind)] if kind is not None else []


def handed_only(name, into, forms):
    """every place of FORMS that says NAME gives it to one of the functions INTO, which are made up"""
    def look(form, head):
        if isinstance(form, str):
            return bare(form) != name or head in into
        if not isinstance(form, list) or not form:
            return True
        h = bare(form[0]) if isinstance(form[0], str) else ''
        return all(look(f, h) for f in form)
    return all(look(f, '') for f in forms)


def type_of(form):
    """(bits, signed) of a declared scalar type, None for anything else"""
    if isinstance(form, list):
        head = str(form[0]).lower() if form else ''
        return (int(form[1]), head == 'signed-byte') if head in ('unsigned-byte', 'signed-byte') and len(form) == 2 else None
    m = re.fullmatch(r'([us])(\d+)', bare(form))
    return (1, False) if bare(form) == 'bit' else (int(m.group(2)), m.group(1) == 's') if m else None


def number(token):
    if not isinstance(token, str):
        return None
    if m := re.fullmatch(r'#x([0-9a-f]+)', token, re.I):
        return int(m.group(1), 16)
    return int(token) if re.fullmatch(r'-?\d+', token) else None


def compared(form, into, constants):
    """the numbers that a condition anywhere in FORM compares something with, by themselves or as one of CONSTANTS"""
    if not isinstance(form, list) or not form:
        return

    def value(token):
        n = number(token)
        return constants.get(bare(token)) if n is None and isinstance(token, str) else n

    head = bare(form[0]) if isinstance(form[0], str) else ''
    if head in ('=', '/=', '<', '>', '<=', '>=', 'eql', 'max', 'min'):
        into.update(n for x in form[1:] if (n := value(x)) is not None)
    elif head in ('logbitp', 'logtest') and value(form[1]) is not None:
        into.add(1 << value(form[1]) if head == 'logbitp' else value(form[1]))
    elif head in ('case', 'ecase'):
        into.update(n for c in form[2:] if isinstance(c, list) and c for x in atoms(c[0]) if (n := value(x)) is not None)
    for f in form:
        compared(f, into, constants)


class Text:
    """what a file declares: functions {name: (parameters, form, text)}, variables {name: type or None}, chips, forms"""

    def __init__(self, text):
        self.package, self.functions, self.variables, self.declared, self.chips, self.forms, self.constants = None, {}, {}, set(), [], [], {}
        self.macros, self.exports = set(), set()
        self.made = {}  # the functions that its declarations make, as FUNCTIONS
        self.sources = {}  # {name: (what defines it, form, text without its spaces)}
        self.take(top_forms(text))

    def names(self):
        """what others may ask of the file: what it defines, itself or by a declaration of a sound chip, and what its package exports"""
        makes = ('defsoundchip', 'defvoice')
        return self.sources.keys() | self.exports | {bare(a) for form, _ in self.forms if isinstance(form[0], str) and bare(form[0]) in makes for a in atoms(form)}

    def makes(self):
        """what the file defines by name, chips and voices too"""
        return self.sources.keys() | {bare(f[1]) for f, _ in self.forms if len(f) > 1 and all(isinstance(x, str) for x in f[:2]) and bare(f[0]).startswith('def')}

    def take(self, forms):
        for form, src in forms:
            head = bare(form[0]) if isinstance(form[0], str) else ''
            for f in definitions(form):
                self.sources[bare(f[1] if isinstance(f[1], str) else f[1][0])] = (bare(f[0]), f, re.sub(r'\s+', ' ', src))
            if head == 'in-package':
                self.package = form[1]
            elif head == 'defpackage':
                self.exports |= {bare(a) for a in atoms(form)}
            elif head == 'defun' and isinstance(form[1], str):
                self.functions[bare(form[1])] = (form[2], form, src)
            elif head == 'defsoundchip':
                self.chips.append(dict(zip([k.lower() for k in form[2::2]], form[3::2])) | {'name': bare(form[1])})
            elif head in ('defparameter', 'defvar', 'defglobal'):
                self.declared.add(bare(form[1]))
            elif head == 'defdevreg' and len(form) > 4 and isinstance(form[3], str):  # one register, not a row of them
                o = {k.lower(): v for k, v in zip(form[4::2], form[5::2]) if isinstance(k, str)}
                if ':var' in o and number(o.get(':keep')):  # its variable is as wide as the bits that a write keeps
                    self.declared.add(bare(o[':var']))
                    self.variables[bare(o[':var'])] = ['unsigned-byte', str(number(o[':keep']).bit_length())]
            elif head == 'defmacro':
                self.macros.add(bare(form[1]))
            elif head == 'defconstant':
                self.constants[bare(form[1])] = number(form[2])
            if head not in ('defun', 'in-package', 'defpackage', 'declaim', 'defparameter', 'defvar', 'defconstant', 'defmacro'):
                self.forms.append((form, src))
            if head == 'declaim':
                for d in form[1:]:
                    if isinstance(d, list) and bare(d[0]) == 'type':
                        self.variables.update((bare(v), d[1]) for v in d[2:])


def definitions(form):
    """the forms in FORM, a top form, that define a name: itself, or those in a PROGN or an EVAL-WHEN"""
    if not isinstance(form, list) or len(form) < 2 or not isinstance(form[0], str):
        return []
    if bare(form[0]) in ('progn', 'eval-when'):
        return [d for f in form[1:] for d in definitions(f)]
    named = isinstance(form[1], str) or isinstance(form[1], list) and form[1] and isinstance(form[1][0], str)
    return [form] if bare(form[0]).startswith('def') and named else []


def as_they_were(old, new, elsewhere):
    """the functions of OLD that NEW has word for word, and that name nothing by which the same words mean something else now:
    a macro, a constant, a table or a struct that changed, or a name of ELSEWHERE, the other files that changed. What they
    call is compared by itself, so their own conditions ask for no proof"""
    changed = {n for n, (_, _, src) in old.sources.items() if n not in new.sources or new.sources[n][2] != src} | (new.sources.keys() - old.sources.keys())
    kind = {n: head for t in (new, old) for n, (head, _, _) in t.sources.items()}
    functions = {n for n in changed if kind[n] == 'defun'}
    retyped = {v for v, t in old.variables.items() if new.variables.get(v, t) != t}
    moved = (changed - functions) | retyped | elsewhere
    while more := {n for n, (head, form, _) in old.sources.items() if head != 'defun' and n not in moved
                   and any(bare(a) in moved or bare(a) in functions for a in atoms(form))}:
        moved |= more
    slots = tuple(p for t in (old, new) for n, (head, form, _) in t.sources.items() if head == 'defstruct' and n in moved
                  for p in [next((bare(o[1]) for o in form[1][1:] if isinstance(o, list) and bare(o[0]) == 'conc-name'), f'{n}-')
                            if isinstance(form[1], list) else f'{n}-'])
    return {n for n in old.functions if n in old.sources and n not in changed
            and not any(bare(a) in moved or bare(a).startswith(slots) for a in atoms(old.functions[n][1]))}


LISP = r"""
(defparameter *sweep-epoch* 0)
(defparameter *sweep-events* 0)
(defparameter *sweep-shown* nil)
(defparameter *sweep-show* nil)
(defparameter *sweep-chips* (make-array 64 :initial-element 0))
(defparameter *sweep-numbers* #(0))
(defun sweep-mix (h x) (logand (logxor (* (+ h 1) 2654435769) x (ash h -7)) #xFFFFFFFF))
(defun sweep-stir (h)
  "H again, so that what was mixed in last reaches every bit: two addresses side by side give two numbers without a tie"
  (let* ((a (sweep-mix h 0)) (b (sweep-mix (logxor a (ash a -15)) 0))) (logxor b (ash b -16))))
(defun sweep-num (x)
  (cond ((integerp x)                                   ; the upper half of 64 bits counts too
         (let ((high (logand (ash x -32) #xFFFFFFFF)) (low (logand x #xFFFFFFFF))) (if (= high 0) low (sweep-mix high low))))
        ((null x) 1) ((eq x t) 2) ((floatp x) (sweep-num (truncate (* x 1048576)))) (t 3)))
(defun sweep-event (&rest what)
  (when *sweep-show* (push what *sweep-shown*))
  (dolist (x what) (setq *sweep-events* (sweep-mix *sweep-events* (sweep-num x)))))
(defun sweep-level (h)
  "a chip's level made of H: silence, both ends of 16 bits and past them, small ones, any; in some rows all are silent"
  (setq h (sweep-stir h))
  (if (= (logand (sweep-stir (sweep-mix *sweep-epoch* 7)) 15) 0)
      0
      (case (logand h 15)
        (0 0) (1 32767) (2 -32768) (3 (* 3 (logand (ash h -4) #x7FFF))) (4 (* -3 (logand (ash h -4) #x7FFF))) (5 1) (6 -1)
        (t (- (logand (ash h -8) #xFFFF) 32768)))))
(defun sweep-answer (h)
  "what a function answers that only reads: a number that something is compared with, 0, 1, or a byte"
  (setq h (sweep-stir h))
  (case (logand h 7)
    (0 0) (1 1) ((2 3) (aref *sweep-numbers* (mod (ash h -3) (length *sweep-numbers*)))) (t (logand (ash h -9) 255))))
(defun sweep-part (h x)
  "the elements of X mixed into H; of a long one every so manyth, others after each call"
  (let ((by (+ 1 (ash (- (length x) 1) -12))))
    (do ((i (mod *sweep-epoch* by) (+ i by))) ((>= i (length x)) h) (setq h (sweep-mix h (sweep-num (aref x i)))))))
(defun sweep-place (i n)
  "where the number I sets an array of N elements: anywhere in a long one"
  (mod (if (> n 4096) (sweep-stir (sweep-mix *sweep-epoch* i)) i) n))
(defun sweep-fill (x k bits signed)
  "a long array X, a memory: at each index a mix of all its bits and of K, which array it is, so that what is read from another
bank, or from the right place of another memory, is another number"
  (when (> (length x) 4096)
    (let* ((bits (min bits 16)) (per (if (= bits 16) 2 4)) (most (ash 1 bits)) (h 0))
      (dotimes (i (length x))
        (if (= (mod i per) 0)
            (setq h (sweep-stir (sweep-mix (sweep-mix *sweep-epoch* k) i)))
            (setq h (ash h (if (= per 2) -16 -8))))
        (let ((v (logand h (- most 1))))
          (setf (aref x i) (if (and signed (>= v (ash most -1))) (- v most) v)))))))
(defparameter *sweep-stage* lib::*stage-top*)
(defparameter *sweep-blocks* nil)                       ; where else a side has a block for the host (--block)
(defun sweep-spot (a)
  "the address A of a write, whole; in a block for the host, which each side has elsewhere, the place in it"
  (dolist (b *sweep-blocks*) (when (and (>= a b) (< a (+ b 2048))) (return-from sweep-spot (- a b))))
  (if (and (>= a *sweep-stage*) (< a lib::*stage-top*)) (logand a 2047) a))
(defun sweep-args (h args) (dolist (a args) (setq h (sweep-mix h (sweep-num a)))) h)
(dolist (n '(8 16 32 64))
  (let ((n n) (rd (find-symbol (format nil "HOST-MEM-READ~D" n) :core))
        (wr (find-symbol (format nil "HOST-MEM-WRITE~D" n) :core)))
    (when (and rd (fboundp rd))
      (setf (symbol-function rd) (lambda (a) (let ((h (sweep-stir (sweep-mix (sweep-mix *sweep-epoch* n) (sweep-num a)))))
                                          (logand (logior h (ash (sweep-stir (+ h 1)) 32)) (1- (ash 1 n)))))))
    (when (and wr (fboundp wr))
      (setf (symbol-function wr) (lambda (a v) (sweep-event 'mem n (sweep-spot a) v))))))
(setf (symbol-function 'lib::host-audio-block) (lambda (port ea channels level) (sweep-event 'block port channels level)))
(setf (symbol-function 'lib::host-audio-period) (lambda (n) (sweep-event 'period n)))

;;; ---- which conditions were seen
(defparameter *sweep-seen* (make-array 4096 :initial-element 0))
(defparameter *sweep-asked* 0)                          ; the conditions before this one stand in functions that did not change
(defparameter *sweep-texts* nil)
(defparameter *sweep-count* 0)
(defun sweep-text (form)
  (push form *sweep-texts*)
  (setq *sweep-count* (1+ *sweep-count*))
  (1- *sweep-count*))
(defun sweep-saw (n v)
  (setf (aref *sweep-seen* n) (logior (aref *sweep-seen* n) (if v 1 2)))
  v)
(defun sweep-edge (n op a b)
  (when (= a b) (setf (aref *sweep-seen* n) (logior (aref *sweep-seen* n) 8)))
  (sweep-saw n (funcall op a b)))
(defun sweep-took (n) (setf (aref *sweep-seen* n) 3) nil)
(defun sweep-most (n a b) (sweep-saw n (> a b)) (max a b))
(defun sweep-least (n a b) (sweep-saw n (< a b)) (min a b))
(defun sweep-named-p (x name) (and (symbolp x) (string= (symbol-name x) name)))
(defun sweep-see (form)
  (cond ((or (eq form t) (null form)) form)
        ((and (consp form) (member (car form) '(and or not))) (sweep-walk form))
        ((and (consp form) (member (car form) '(< > <= >=)) (= (length form) 3))
         (setf (aref *sweep-seen* *sweep-count*) 4)
         (list 'sweep-edge (sweep-text form) (list 'quote (car form)) (sweep-walk (cadr form)) (sweep-walk (caddr form))))
        (t (list 'sweep-saw (sweep-text form) (sweep-walk form)))))
(defun sweep-binding (b) (if (and (consp b) (consp (cdr b))) (list (car b) (sweep-walk (cadr b))) b))
(defun sweep-list (forms) (mapcar #'sweep-walk forms))
(defun sweep-clause (key c whole)
  (cons (car c) (cons (list 'sweep-took (sweep-text (list 'case key (car c)))) (sweep-list (cdr c)))))
(defun sweep-loop (rest)
  (let ((out nil) (test nil))
    (dolist (x rest (reverse out))
      (push (cond (test (sweep-see x)) (t (sweep-walk x))) out)
      (setq test (or (sweep-named-p x "WHILE") (sweep-named-p x "UNTIL"))))))
(defun sweep-pairs (rest)
  (let ((out nil) (value nil))
    (dolist (x rest (reverse out)) (push (if value (sweep-walk x) x) out) (setq value (not value)))))
(defun sweep-walk (form)
  "FORM with each condition in it watched"
  (if (atom form)
      form
      (let ((head (car form)))
        (case head
          ((quote declare function) form)
          (the (list 'the (cadr form) (sweep-walk (caddr form))))
          (not (list 'not (sweep-see (cadr form))))
          ((and or) (cons head (mapcar #'sweep-see (cdr form))))
          ((if when unless) (cons head (cons (sweep-see (cadr form)) (sweep-list (cddr form)))))
          (cond (cons head (mapcar (lambda (c) (cons (sweep-see (car c)) (sweep-list (cdr c)))) (cdr form))))
          ((case ecase) (cons head (cons (sweep-walk (cadr form)) (mapcar (lambda (c) (sweep-clause (cadr form) c form)) (cddr form)))))
          ((let let*) (cons head (cons (mapcar #'sweep-binding (cadr form)) (sweep-list (cddr form)))))
          (dotimes (cons head (cons (list (car (cadr form)) (sweep-walk (cadr (cadr form)))) (sweep-list (cddr form)))))
          ((setq setf) (cons head (sweep-pairs (cdr form))))
          ((max min)
           (if (= (length form) 3)
               (list (if (eq head 'max) 'sweep-most 'sweep-least) (sweep-text form) (sweep-walk (cadr form)) (sweep-walk (caddr form)))
               (sweep-walk (list head (cadr form) (cons head (cddr form))))))
          (loop (cons head (sweep-loop (cdr form))))
          (progn (cons head (sweep-list (cdr form))))
          (t (if (and (symbolp head) (macro-function head))
                 (sweep-walk (macroexpand-1 form))
                 (cons head (sweep-list (cdr form)))))))))
(defun sweep-define (form)
  "FORM's functions again, watched"
  (cond ((atom form) nil)
        ((member (car form) '(progn eval-when)) (dolist (f (cdr form)) (sweep-define f)))
        ((and (eq (car form) 'defun) (symbolp (cadr form)))
         (let ((body (cdddr form)) (kept nil))
           (loop while (and body (or (stringp (car body)) (and (consp (car body)) (eq (caar body) 'declare))) (cdr body))
                 do (push (car body) kept) (setq body (cdr body)))
           (eval (list 'setf (list 'symbol-function (list 'quote (cadr form)))
                       (append (list 'lambda (caddr form)) (reverse kept) (list (cons 'block (cons (cadr form) (sweep-list body)))))))))
        ((and (symbolp (car form)) (macro-function (car form)) (not (member (car form) '(defmacro defconstant defparameter defvar declaim))))
         (sweep-define (macroexpand-1 form)))
        (t nil)))
"""


def program(package, unchanged, forms, stubs, setters, calls, rows, numbers, common, show, void=(), objects=(), hands=(), fills=(), blocks=()):
    out = [f'(in-package {package})', LISP, f'(setq *sweep-numbers* #({" ".join(map(str, numbers))}))']
    out += [f"(sweep-define '{f})" for f in unchanged] + ['(setq *sweep-asked* *sweep-count*)'] + [f"(sweep-define '{f})" for f in forms]
    out += [f'(setq {holds} {form})' if '::' in holds else f'(defparameter {holds} {form})' for _, holds, form in objects]
    out.append(f'(defparameter *sweep-made* (make-array {len(stubs) + 1} :initial-element 0))')
    for k, (name, kind, chip) in enumerate(stubs):
        count = f'(aref *sweep-chips* {chip})'
        body = {
            'reset': f"(sweep-event {k} 'reset) (setf {count} 0) nil",
            'step': f'(setf {count} (sweep-mix {count} (sweep-args {chip} args))) nil',
            'level': f'(sweep-level (sweep-args (sweep-mix {k} {count}) args))',
            'byte': f'(logand (sweep-stir (sweep-args (sweep-mix *sweep-epoch* {k}) args)) 255)',
            'read': f'(sweep-answer (sweep-args (sweep-mix *sweep-epoch* {k}) args))',
            'event': f'(apply #\'sweep-event {k} args) (sweep-answer (sweep-args {k} args))',
        }[kind]
        out.append(f"(if (fboundp '{name}) (setf (symbol-function '{name}) (lambda (&rest args) (incf (aref *sweep-made* {k})) {body})) (setf (aref *sweep-made* {k}) nil))")
    out.append('(defparameter *sweep-set* (vector ' + ' '.join(f'(lambda (i v) {s})' for s in setters) + '))')
    out.append('(defparameter *sweep-call* (vector ' + ' '.join(f"(lambda (&rest args) (apply '{c} args) nil)" if c in void else hands[c] if c in hands else f"(symbol-function '{c})" for c in calls) + '))')
    out.append('(defun sweep-state (&optional show) (let ((h 5)) ' + ' '.join(
        f'(let ((x {v})) (if (arrayp x) (setq h (sweep-part h x)) '
        f'(setq h (sweep-mix h (sweep-num x)))) (when show (format t "at {v} ~S~%" (if (arrayp x) (list h) x))))' for v in common) + ' h))')
    out.append('(defun sweep-fills () ' + ' '.join(f'(sweep-fill {at} {k} {bits} {"t" if signed else "nil"})' for k, (at, bits, signed) in enumerate(fills)) + ' nil)')
    out += [f"(when (boundp '{b}) (push (symbol-value '{b}) *sweep-blocks*))" for b in blocks]
    out.append(f'(defparameter *sweep-only* {show})')
    out.append(r"""
(defun sweep-row (n row)
  (setq *sweep-epoch* n *sweep-events* 0 *sweep-shown* nil *sweep-show* (= n *sweep-only*))
  (let ((r 0))
    (dolist (op row)
      (cond ((integerp (car op))
             (dotimes (i (car op)) (setq r (sweep-mix r (sweep-num (apply (aref *sweep-call* (cadr op)) (cddr op)))))))
            ((cdr op) (funcall (aref *sweep-set* (cadr op)) (caddr op) (cadddr op)))
            (t (sweep-fills))))
    (format t "r ~D ~X ~X ~X~%" n r *sweep-events* (sweep-state *sweep-show*))
    (when *sweep-show* (format t "at events~{ ~S~}~%" (reverse *sweep-shown*)))))""")
    out.append("(let ((n 0)) (dolist (row '(" + '\n'.join(rows) + ')) (sweep-row n row) (setq n (1+ n))))')
    out.append('(format t "m~{ ~A~}~%" (coerce *sweep-made* (quote list)))')  # how often each was called, NIL: there is none
    out.append(r'(let ((n *sweep-count*)) (dolist (x *sweep-texts*) (setq n (1- n)) (format t "~A ~D ~S~%" (if (< n *sweep-asked*) "u" "c") (aref *sweep-seen* n) x)))')
    return '\n'.join(out) + '\n'


def run(ctil, root, files, text, path: Path, timeout):
    path.write_text(text, encoding='utf-8')
    r = subprocess.run([str(ctil), '--eval', '-P', str(ROOT / 'tools/ctil/lisp/prelude.lisp'), *files, str(path)],
                       capture_output=True, text=True, timeout=timeout)
    return r.stdout, r.stderr.strip(), r.returncode


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('machine')
    ap.add_argument('--ctil', required=True, type=Path)
    ap.add_argument('--root', type=Path, default=ROOT)
    ap.add_argument('--base', default='origin/main', help='the revision with the hand-written stepping')
    ap.add_argument('--file', help="the file that steps (default: the machine's audio.lisp)")
    ap.add_argument('--rows', type=int, default=4000, help='calls in the row')
    ap.add_argument('--clocks', type=int, default=3000, help='the most that one call advances by (two calls: 200 times that)')
    ap.add_argument('--shake', action='append', default=[], metavar='VAR[=HEX,HEX]', help="the file's own variable, set by the sweep too")
    ap.add_argument('--among', action='append', default=[], metavar='VAR=HEX,HEX', help='the only values that a variable, or a parameter, ever has')
    ap.add_argument('--never', action='append', default=[], metavar='TEXT', help='a condition that goes one way alone')
    ap.add_argument('--not', dest='skip', action='append', default=[], metavar='FN', help='a function not called by the row (others call it)')
    ap.add_argument('--every', action='store_true', help='ask for the conditions of the functions that did not change too')
    ap.add_argument('--block', action='append', default=[], metavar='NAME', help="the constant address of a side's block of 2048 bytes for the host")
    ap.add_argument('--real', action='append', default=[], metavar='CHIP', help='a chip, or a file by its name, that runs as written')
    ap.add_argument('--steps', action='append', default=[], metavar='FN', help='a function that takes a clock on, if its name does not say so')
    ap.add_argument('--made', action='append', default=[], metavar='FN', help="a function of the file that is made up: a ROM's read that a machine defines")
    ap.add_argument('--void', action='append', default=[], metavar='FN', help='a function whose result nobody reads')
    ap.add_argument('--object', action='append', default=[], metavar='NAME=FORM', help='the struct or array that a parameter or variable is')
    ap.add_argument('--gpu', default='sw', help="the machine's files for this GPU, as check-machines.py names it")
    ap.add_argument('--keep', type=Path, help='a folder for the two programs')
    ap.add_argument('--timeout', type=int, default=600)
    ap.add_argument('--lisp', type=Path, nargs='+', help="these files, in the order they load, in place of MACHINE's")
    ap.add_argument('--also', type=Path, nargs='+', default=[], help="files loaded after MACHINE's: a chip that no machine has")
    ap.add_argument('--was', type=Path, help='the old version of --file, in place of the one at --base')
    argv = sys.argv[1:]
    first = ap.parse_known_args(argv)[0]
    file = first.file or f'src/sys/{first.machine}/audio.lisp'
    args = ap.parse_args([*argv, *runs(RUNS.read_text(encoding='utf-8')).get(file, [])] if not first.lisp else argv)
    root = args.root.resolve()
    if not args.ctil.is_file():
        print(f'step-sweep: no ctil at {args.ctil}', file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix='step-sweep-') as tmp:
        work = args.keep.resolve() if args.keep else Path(tmp)
        work.mkdir(parents=True, exist_ok=True)
        files = [Path(f).resolve() for f in [*(args.lisp or machine_files(root, args.machine, args.gpu, work)), *args.also]]
        here = (root / file).resolve()
        if args.file and not args.lisp and here not in files:  # a chip that no machine has: after the machine's files
            files += [p for p in (here.parent / 'package.lisp', here) if p.is_file()]
        base = (git('merge-base', args.base, 'HEAD', cwd=root) or args.base).strip()
        changed = set((git('diff', '--name-only', base, '--', 'src', cwd=root) or '').split())
        new_side, old_side, texts, structs = [], [], {}, {}
        old, elsewhere = None, set()
        before = args.was.read_text(encoding='utf-8') if args.was else git('show', f'{base}:{file}', cwd=root)
        # both sides stand on the other files as they are now: their own change has its own run, and an old chip has no step that is made up.
        # As it was for the old side is a file that lost a name which that side asks for, or that asks for one which only the new side has
        words = lambda text: {bare(a) for form, _ in top_forms(text) for a in atoms(form)}
        there = {} if args.lisp else {str(f.relative_to(root)): f.read_text(encoding='utf-8') for f in files if f.is_relative_to(root)}
        others = {rel: (git('show', f'{base}:{rel}', cwd=root), now) for rel, now in there.items() if rel in changed and rel != file}
        others = {rel: (was, now, Text(was), Text(now)) for rel, (was, now) in others.items() if was is not None and was != now}
        asked, only_new, back = words(before or ''), Text(there.get(file, '')).makes() - Text(before or '').names(), {}
        while True:
            for rel, (was, now, old_text, new_text) in others.items():
                why = old_text.names() & asked - new_text.names() or only_new & words(now)
                if rel not in back and why:
                    print(f'step-sweep: {rel} is as it was for the old side, for {" ".join(sorted(why))}')
                    back[rel] = was
                    asked |= words(was)
                    only_new |= new_text.makes() - old_text.names()
                    break
            else:
                break
        for f in files:
            rel = str(f.relative_to(root)) if f.is_relative_to(root) else str(f)
            here = rel == file or str(f) == str(Path(file).resolve())
            now = f.read_text(encoding='utf-8')
            was = before if here else back.get(rel, now)
            new_side.append(str(f))
            structs_of(now, None, structs)
            if was is not None and was != now:
                p = work / 'old' / rel.lstrip('/')
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(was, encoding='utf-8')
                old_side.append(str(p))
                if not here:
                    elsewhere |= Text(was).sources.keys() | Text(now).sources.keys()
            elif was is not None:
                old_side.append(str(f))
            if here:
                old, new = Text(was or ''), Text(now)
                own_structs = {}
                structs_of(now, None, own_structs)
            elif not rel.startswith(('src/core/', 'src/lib/')):
                texts[rel] = Text(now)
        if old is None:
            print(f'step-sweep: {args.machine} does not load {file}', file=sys.stderr)
            return 2
        if not args.was and git('diff', '--quiet', base, '--', file, cwd=root) is not None:
            print(f'step-sweep: {file} is as it was at {base[:9]}; compared is only what stands behind it')

        steps = {bare(x) for x in args.steps}
        # what the file declares through macros of the machine's own files
        macros = {m for t in [*texts.values(), old, new] for m in t.macros}
        for t, side in ((old, old_side), (new, new_side)):
            mine = [s for f, s in t.forms if isinstance(f[0], str) and bare(f[0]) in macros]
            if mine:
                o, e, c = run(args.ctil, root, side, '\n'.join([f'(in-package {t.package})', *[f"(format t \"~S~%\" (macroexpand-1 '{s}))" for s in mine]]) + '\n',
                              work / 'expand.lisp', args.timeout)
                if c:
                    print(f'step-sweep: a macro of {file} does not expand:\n{e[-2000:]}', file=sys.stderr)
                    return 2
                t.take(flat(read_forms(o)))
        # an old text that is declared already: what its declarations make is called too
        was_declared = [s for f, s in old.forms if isinstance(f[0], str) and bare(f[0]).startswith(DECLARES)]
        if was_declared:
            o, e, c = run(args.ctil, root, old_side, '\n'.join([f'(in-package {old.package})', *[f"(format t \"~S~%\" (macroexpand-1 '{s}))" for s in was_declared]]) + '\n',
                          work / 'made.lisp', args.timeout)
            if c:
                print(f'step-sweep: a declaration of {file} does not expand:\n{e[-2000:]}', file=sys.stderr)
                return 2
            old.made = {bare(f[1]): (f[2] if isinstance(f[2], list) else [], f, s) for f, s in flat(read_forms(o)) if bare(f[0]) == 'defun'}  # ~S writes () as NIL
        ours = [f for f in [*old.functions, *old.made] if f not in [bare(x) for x in args.skip]]
        made = {bare(a) for form, _ in new.forms for a in atoms(form)}  # a declaration names, or begins, the functions it makes
        makes = lambda f: f in new.functions or f in made or any(re.sub(r'-(advance|power-on|reset|step)$', '', f) == m for m in made)
        # which of the old functions the new side has is known when it runs: a name that is not there ends the run, so ask
        chips = {}
        for t in [*texts.values(), new]:
            for c in t.chips:
                chips[c['name']] = c | {'package': t.package.lstrip('#').lstrip(':')}
        real = {bare(x) for x in args.real}
        for x in real - set(chips) - {Path(t).stem for t in texts}:
            print(f'step-sweep: --real {x}: {args.machine} has no such chip or file', file=sys.stderr)
            return 2
        stubs, seen, ran = [], set(old.functions) | set(old.made) | set(new.functions), set()
        for rel, t in texts.items():
            if Path(rel).stem in real or any(c['name'] in real for c in t.chips):
                seen |= set(t.functions)  # it runs: no function of its file is made up, and no variable set
                ran |= t.declared
        own = {c['name'] for c in new.chips}
        for number_of, c in enumerate(chips.values()):
            if c['name'] in own or any(bare(a) in seen for k in (':reset', ':step', ':out') for a in atoms(c.get(k))):
                continue  # this file's own chip: it runs
            for key, kind in ((':reset', 'reset'), (':step', 'step'), (':out', 'level')):
                forms = c.get(key, []) if key == ':out' else [c[key]] if key in c else []
                # a level that is a sum: its terms are what is made up, not +
                for form in [g for f in forms for g in (f[1:] if f[0] == '+' else [f]) if isinstance(g, list)]:
                    f = f'{c["package"]}::{bare(form[0])}'  # a chip need not export its step
                    if any(n == f for n, _, _ in stubs):
                        continue
                    stubs.append((f, kind, number_of))
                    seen.add(bare(form[0]))
        for f in map(bare, args.made):
            if f not in old.functions:
                print(f'step-sweep: --made {f}: no function of {file}', file=sys.stderr)
                return 2
            stubs.append((f'{old.package.lstrip(":").lstrip("#:")}::{f}', 'byte', 0))
        used = [f[1] for f in old.functions.values()] + [f[1] for f in new.functions.values()] + [f for f, _ in new.forms]
        named = {bare(a): a for f in used for a in atoms(f)}
        where = {}
        for t in texts.values():
            for f, (_, form, src) in t.functions.items():
                where.setdefault(f, (t.package, form, src))
        calls_of = {f: {bare(a) for a in atoms(form)} for f, (_, form, _) in where.items()}
        def leading(to):  # TO and the functions that call one of them, whatever lies between
            to = set(to)
            while more := {f for f, c in calls_of.items() if f not in to and c & to}:
                to |= more
            return to
        # a function of a chip's file that steps the chip so and so often runs as written, over the step that is made up
        over = set()
        for t in texts.values():
            steps_of = {bare(c[':step'][0]) for c in t.chips if ':step' in c} & seen
            over |= {f for f in leading(steps_of) - steps_of if f in t.functions and f in named and f not in seen}
        seen |= over
        acting = leading(f for f, (_, _, src) in where.items() if ACTS.search(src))
        for name in sorted(named):
            if name in where and name not in seen:
                stubs.append((f'{where[name][0].lstrip("#").lstrip(":")}::{name}', 'event' if name in acting else 'read', 0))
                seen.add(name)

        # the variables: this file's own, and what it reads of others
        types, declared = {}, set()
        for t in [*texts.values(), old, new]:
            types.update(t.variables)
            declared |= t.declared
        home = {v: t.package for t in [*texts.values(), old, new] for v in t.declared}
        variables = sorted(v for v in named if re.fullmatch(r'\*.+\*', v) and v in declared)
        objects, inside = [], []  # (name, the variable that holds it, FORM); (NAME.SLOT, the form that reads it, its type, whether it is another file's)
        for name, form in (x.split('=', 1) for x in args.object):
            name = bare(name)
            holds = f'{home[name].lstrip("#").lstrip(":")}::{name}' if name in home else f'*sweep-object-{name}*'
            made_by = read_form(form, 0)[0]
            kind = bare(made_by[0])
            what = kind.removeprefix('make-')
            if kind == 'make-array':
                element = dict(zip([k.lower() for k in made_by[2::2]], made_by[3::2])).get(':element-type')
                what = ['simple-array', element[1] if isinstance(element, list) and element[0] == 'quote' else element, []]
            elif what not in structs:
                print(f'step-sweep: --object {name}: {form} makes no struct that {args.machine} declares, and no array', file=sys.stderr)
                return 2
            objects.append((name, holds, form))
            foreign = kind != 'make-array' and what not in own_structs
            inside += [(*p, foreign) for p in places_in(name, holds, what, structs)]
        types.update((n, t) for n, _, t, _ in inside)
        reads = {n: at for n, at, _, _ in inside}
        inputs = [v for v in variables if v not in old.declared and v not in new.declared and not any(v == o for o, _, _ in objects)]
        shake = [(bare(v), part, only) for v, part, only in
                 (re.fullmatch(r'([^=[]+)(?:\[(\w+(?:-\w+)?)\])?(?:=(.*))?', x).groups() for x in args.shake)]
        if '*audio-on*' in variables and not any(v == '*audio-on*' for v, _, _ in shake):  # a test's switch
            shake.append(('*audio-on*', None, '0,1'))
        among = {bare(v): [int(x, 16) for x in m.split(',')] for v, m in (x.split('=') for x in args.among)}
        given = [v for v in inputs if v not in ran and (types.get(v) is None or type_of(types[v]) is None and not isinstance(types[v], list))
                 and handed_only(v, {bare(s[0]) for s in stubs}, used)]  # its readers are made up, so it has nothing to vary
        own = [v for v in inputs if v not in ran and v not in given] + [n for n, _, _, foreign in inside if foreign]
        inputs = own + [v for v in dict.fromkeys(v for v, _, _ in shake) if v not in own]
        full = lambda v: reads[v] if v in reads else f'{home[v].lstrip("#").lstrip(":")}::{v}'
        numbers, constants = set(), {}
        for t in [*texts.values(), old, new]:
            constants.update(t.constants)
        for f in used:
            compared(f, numbers, constants)
        near = sorted({n + d for n in numbers for d in (-1, 0, 1)} | {0, 1})
        rnd = random.Random(zlib.crc32(file.encode()))

        def value(bits, signed, only):
            if only:
                return rnd.choice(only)
            k = rnd.randrange(6)
            n = rnd.choice(near) if k < 3 else rnd.getrandbits(bits) if k < 5 else rnd.choice((0, 1, (1 << bits) - 1, rnd.getrandbits(max(1, bits // 2))))
            n &= (1 << bits) - 1
            return n - (1 << bits) if signed and n >> (bits - 1) else n

        setters, how, fixed = [], [], []
        for v, part, only in [*((v, None, None) for v in own), *shake]:
            t = types.get(v)
            scalar = type_of(t) if t is not None else None
            element = type_of(t[1]) if isinstance(t, list) and bare(t[0]) in ('simple-array', 'array') else None
            if not scalar and not element:
                fixed.append(v)
                continue
            only = among.get(v) or [int(x, 16) for x in (only or '').split(',') if x]
            low, high = (int(x, 16) for x in (part.split('-') * 2)[:2]) if part else (0, 0)
            setters.append(f'(setf {full(v)} v)' if scalar else f'(dotimes (k {high - low + 1}) (setf (aref {full(v)} (+ k {low})) v))' if part
                           else f'(setf (aref {full(v)} (sweep-place i (length {full(v)}))) v)')
            how.append((*(scalar or element), only))

        parameters = {}
        for f in ours:
            ps, form, _ = old.functions.get(f) or old.made[f]
            kinds = {}
            for d in form[3:7]:
                if isinstance(d, list) and d and d[0] == 'declare':
                    for e in d[1:]:
                        if isinstance(e, list) and bare(e[0]) in ('type',):
                            kinds.update((bare(p), type_of(e[1])) for p in e[2:])
            parameters[f] = [(bare(p if isinstance(p, str) else p[0]), kinds.get(bare(p if isinstance(p, str) else p[0]))) for p in ps if p != '&optional']

        for v in [*(v for v, _, _ in shake), *among]:
            if v not in variables and v not in reads and not (v in among and any(v == p for ps in parameters.values() for p, _ in ps)):
                print(f'step-sweep: {v} is no variable or parameter that {file} names', file=sys.stderr)
                return 2

        ask = '\n'.join([f'(in-package {old.package})', *[f"(format t \"~A ~D~%\" '{f} (if (fboundp '{f}) 1 0))" for f in ours],
                         *[f"(format t \"~A ~D~%\" '{v} (if (boundp '{v}) 1 0))" for v in old.declared]])
        o, e, c = run(args.ctil, root, new_side, ask + '\n', work / 'ask.lisp', args.timeout)
        if c:
            print(f'step-sweep: the new side does not load:\n{e[-2000:]}', file=sys.stderr)
            return 2
        there = {line.split()[0].lower(): line.split()[1] == '1' for line in o.splitlines() if len(line.split()) == 2}
        calls = [f for f in ours if there.get(f)]
        gone = [f for f in ours if not there.get(f)]
        common = [full(v) for v in variables if v in inputs or v in old.declared and there.get(v)]
        common += [at for _, at, _, _ in inside]
        lost = [v for v in old.declared if not there.get(v)]
        hands = {}  # a function that takes an object: a number stands for it in the rows
        for f in calls:
            if any(p == o for p, _ in parameters[f] for o, _, _ in objects):
                places = {o: h for o, h, _ in objects}
                hands[f] = (f"(lambda ({' '.join(f'a{k}' for k in range(len(parameters[f])))}) ({f} "
                            + ' '.join(places.get(p, f'a{k}') for k, (p, _) in enumerate(parameters[f])) + '))')
        advances = [f for f in calls if bare(f) in steps or ADVANCES.search(f) and not RESETS.search(f)]
        resets = [f for f in calls if RESETS.search(f)]
        others = [f for f in calls if f not in advances and f not in resets]
        if not advances:
            print(f'step-sweep: {file} has no function on both sides that advances ({" ".join(gone)} gone)', file=sys.stderr)
            return 2

        def call(f, clocks=0):
            row, times = [], 1
            if f in advances:
                clocks = clocks or rnd.choice((1, 2, 3, rnd.randrange(1, 40), rnd.randrange(1, 300), rnd.randrange(1, args.clocks)))
            if f in advances and not parameters[f]:
                times = clocks
            for p, t in parameters[f]:
                if any(p == o for o, _, _ in objects):
                    row.append(0)
                    continue
                bits, signed = t or (8, False)
                row.append(clocks if f in advances and p not in among else value(bits, signed, among.get(p)))
            return f'({times} {calls.index(f)}{"".join(f" {a}" for a in row)})'

        # what a long array holds: a mix of the whole index and of which array it is; again after a reset, which clears it
        arrays = [(at, types.get(v)) for v, at in [*((v, full(v)) for v in variables if full(v) in common), *((n, at) for n, at, _, _ in inside)] if v not in among]
        fills = [(at, *type_of(t[1])) for at, t in arrays if isinstance(t, list) and bare(t[0]) in ('simple-array', 'array') and type_of(t[1])]
        rows = ['(' + call(f) + ')' for f in resets] + ['((fill))']
        for n in range(args.rows):
            row = []
            if setters and rnd.randrange(3) == 0:
                for _ in range(rnd.choice((1, 1, 2, 4))):
                    k = rnd.randrange(len(setters))
                    row.append(f'(set {k} {rnd.randrange(1 << 12)} {value(*how[k])})')
            # the second half is one long run, with two calls that go far: a clock a little off is heard
            if n in (args.rows * 5 // 8, args.rows * 6 // 8):
                rows.append('(' + call(rnd.choice(advances), args.clocks * 200) + ')')
            if resets and n < args.rows // 2 and rnd.randrange(300) == 0:
                row += [call(rnd.choice(resets)), '(fill)']
            row += [call(rnd.choice(others)) for _ in range(rnd.randrange(min(8, 2 * len(others) + 1)))]
            rows.append('(' + ' '.join([*row, call(rnd.choice(advances))]) + ')')

        same = set() if args.every else as_they_were(old, new, elsewhere)
        unchanged = [f[2] for n, f in old.functions.items() if n in same]
        old_forms = [f[2] for n, f in old.functions.items() if n not in same] + was_declared
        new_forms = [f[2] for n, f in new.functions.items() if n not in same] + [s for f, s in new.forms if bare(f[0]).startswith(DECLARES)]

        def both(show, tag):
            sides = ((old_side, old_forms), (new_side, new_forms))
            with concurrent.futures.ThreadPoolExecutor(2) as pool:
                futs = [pool.submit(run, args.ctil, root, s, program(old.package, unchanged, forms, stubs, setters, calls, rows, near, common, show, args.void, objects, hands, fills, args.block),
                                    work / f'{tag}-{name}.lisp', args.timeout) for (s, forms), name in zip(sides, ('old', 'new'))]
                return [f.result() for f in futs]

        results = both(-1, 'sweep')
        for (o, e, c), name in zip(results, ('old', 'new')):
            if c:
                print(f'step-sweep: the {name} side does not run:\n{e[-2000:]}\nafter {len([x for x in o.splitlines() if x.startswith("r ")])} rows', file=sys.stderr)
                return 2
        a, b = ([x for x in o.splitlines() if x.startswith('r ')] for o, _, _ in results)
        print(f'step-sweep: {file} of {args.machine}: {len(rows)} calls of {" ".join(calls)}')
        print(f'  varied: {" ".join(v for v in inputs if v not in fixed) or "nothing"}; made up: {" ".join(bare(s[0]) for s in stubs) or "nothing"}')
        if over:
            print(f'  they step a chip, and run as written: {" ".join(sorted(over))}')
        if given:
            print(f'  only handed to those: {" ".join(given)}')
        for label, what in (('gone, see that nobody calls them', gone), ('no more there, not compared', sorted(lost)),
                            ('word for word as before', sorted(same)),
                            ('given', [f'{v} {" ".join(map(hex, x))}' for v, x in among.items()]), ('believed', args.never), ('real', args.real), ('result not compared', args.void), ('made up too', args.made), ('a block for the host', args.block)):
            if what:
                print(f'  {label}: {", ".join(what)}')
        if a != b or len(a) != len(rows):
            at = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b)))
            n = sum(x != y for x, y in zip(a, b))
            print(f'  DIFFERENT in {n} of {len(rows)} rows, the first is row {at}: {rows[at]}')
            for k in range(max(0, at - 3), at):
                print(f'    before it: {rows[k]}')
            shown = [[x for x in o.splitlines() if x.startswith('at ')] for o, _, _ in both(at, 'show')]
            for x, y in zip(*shown):
                if x != y:
                    print(f'    old {x[3:900]}\n    new {y[3:900]}')
            return 1
        bad = 0
        once = sorted({x.split(' ', 2)[2].strip() for x in results[0][0].splitlines() if x.startswith('u ') and int(x.split(' ', 2)[1]) & 3 != 3})
        if once:
            print(f'  {len(once)} conditions of those were not seen both ways, which is no fault: {"; ".join(once)[:600]}')
        def plain(text):  # a macro's own names without their numbers, which change with every word added to the files
            return re.sub(r'(#:[a-z-]+)\d+', r'\1', re.sub(r'\s+', ' ', text).lower())

        never = {plain(x) for x in args.never}
        for (o, _, _), name in zip(results, ('old', 'new')):
            seen_all = {}
            for x in o.splitlines():
                if x.startswith('c '):
                    _, s, text = x.split(' ', 2)
                    seen_all[text.strip()] = seen_all.get(text.strip(), 0) | int(s)
            missed = {t: s & 3 for t, s in seen_all.items() if s & 3 != 3 and plain(t) not in never}
            for t, s in missed.items():
                print(f'  NO PASS, {name}: {("never seen", "never false", "never true")[s]}: {t}')
            for t, s in seen_all.items():
                if s & 12 == 4 and t not in missed and plain(t) not in never:
                    print(f'  {name}, never at its edge (< and <= would look the same): {t}')
            bad += len(missed)
            print(f'  {name}: {len(seen_all) - len(missed)} of {len(seen_all)} conditions seen both ways')
        # a chip whose steps nobody makes is not heard: its levels never move
        made = [next(w for w in map(str.split, o.splitlines()) if w[:1] == ['m'])[1:] for o, _, _ in results]
        for (f, kind, number_of), *n in zip(stubs, *made):
            c = list(chips.values())[number_of] if kind == 'step' else None
            for count, name in zip(n, ('old', 'new')):
                if c and (c['name'] in named or {bare(a) for k in (':reset', ':step', ':out') for a in atoms(c.get(k))} & named.keys()) and count in ('0', 'NIL'):
                    print(f'  NO PASS, {name}: {f} {"is no function there" if count == "NIL" else "was never called"}, so the chip is not heard')
                    bad += 1
        for v in fixed:
            print(f'  NO PASS: {v} is read and not varied (its type: {types.get(v)})')
        if bad or fixed:
            return 1
        print('  no difference')
        return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except subprocess.TimeoutExpired as e:
        print(f'step-sweep: no end after {e.timeout:.0f} s (--timeout; fewer --rows or --clocks)', file=sys.stderr)
        sys.exit(2)
