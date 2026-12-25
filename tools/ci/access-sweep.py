#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""access-sweep.py MACHINE - are a machine's bus or a device's registers decoded as before?

For somebody who turns a hand-written decode (a tag BY HAND) into a table (DEFBUSMAP, DEFDEVICE). Every read, write and
peek function of the files as they were at --base (default origin/main) is called, and the function of the same name in
the working tree, over the addresses, under many settings of the machine's variables. No kit, no C, no configured build:
ctil's evaluator, one run a side, seconds.

    tools/ci/access-sweep.py odyssey2 --ctil PATH
    tools/ci/access-sweep.py st --ctil PATH --file src/sys/st/mem.lisp --bits 24

What is compared is the decode, not what stands behind it. Guest memory is a pattern without a period, another one for the
wide memory, and a write to it is an event (address, byte), a wide one a byte at a time. A function that the old file calls
and another file defines (a device, a cycle counter) is an event with its arguments, and answers with a number made of them
and of the settings, as wide as its body or the size that it is asked for says, and often what a variable is or a number of a
condition. So is one that only the new file calls: an event that the old side has not. One that only reads (the state of a
chip's interrupt line, a port's latch), that only reaches the memory, or that is a formula of its arguments runs as it is,
and what it reads is varied with the rest; what a macro of another file names in the code that it leaves too. For each
access: the result, the events, their order, and what became of the variables and the *cpu*'s fields that the old file names.
So the same decode with the devices called in the same way passes, whatever they do. A function that takes a structure
(declared with its type) gets one made by its constructor: its slots are varied and its arrays filled, those of the
structures in it where the texts name them. What only one side has (a slot that is two now) cannot be compared: no pass,
until --fixed names it.

A machine is swept as a build that interprets its CPU has it. Where a file of it asks for that ((build-case (:interp nil) ...)),
all of it is done once more as a build with the recompiler has it. The lines of code that such a build watches
(DEFINE-CODE-WATCH) are all marked before each access, and each line that the access queued is an event.

Which addresses: under the first settings all of them up to 16 bits; above, and under the other settings, every number in
the old and the new text with its neighbours, each member of a row (:count), places between them, and steps over the whole
space. Some lie past the address's width, for the mask. Which settings: each scalar variable that the old or new text names
takes its first value, random numbers of its declared type, 0, 1, all ones and powers of two, from a fixed seed, then each
number that a condition compares something with, in the variables and in the value that is written. The arrays hold a
pattern, another one under the next setting, so that a wrong index is seen and a register in one that a write clears; one of
more than 32768 elements the same before each function, and a table that the text writes out and nobody stores into its own
contents. Last come settings in which two variables or elements of arrays change before each access, to a number of a condition, to
what another variable is, to any: for a decision that asks several things at once. The old side is the machine as it was at --base,
src/core and the list of its files too.

Where the old side stops with an error (an index past its array, a division by 0), there is nothing to compare: the tool
looks for what it cannot have there, a variable, an array's elements, a device's answer or an argument, and for the limit
under which it runs, and says so: "taken as given: *bank* is below 8; the old side does not run else". Read them: each is a
value that the machine must never have. A function for which nothing helps, or that does not end, is left out by its name.

What a reader of the result has to believe is an option, and the output repeats it:

    --stored '*ctrl*=19'      only the bits 19h of *ctrl* are ever set: a register that a write masks. The random settings
                              keep to them, and an access that sets another bit is a difference. See who else sets it
    --among '*size*=0,40000'  *size* is ever one of these: what the loader or the board can make. See who sets it
    --among 'dma-read.a=B0..DE/2' the argument a of dma-read is B0h, B2h ... DEh. See its callers
    --among '*a*,*b*=1:2,3:4' two that go together: 1 and 2, or 3 and 4
                              Both take a slot or an array by its name (via-ier, *keys*), the parameter P of the function F
                              as F.P (ahci-read.off=FFF), and what the device function F answers as 'F()'. One element of an
                              array is 'keys[17]', its index in hex; two that go together are variables or slots
    --within 'i2c-write.v=mask' the argument v has only bits that the argument mask has: a value cut to its lanes. See the
                              callers. 'v=mask' says it of each function that has both
    --only 'fetch16=code-p'   fetch16 is compared where (code-p address) holds: nobody calls it elsewhere. See its callers
    --among 'phys-read.size=1,2,4' the sizes of an access: 1, 2 and 4, and 8 where the function or a caller of it names that
    --window 8000:40          each address (in steps of 4, or :STEP) from 8000h to 803Fh too: registers whose addresses no text
                              has whole
    --aligned                 a wide access comes with an address that is aligned to it, and a function that has a size gets
                              a value of that size. See the callers
    --fixed 'mapper-regs'     this variable or slot keeps its first value, or this function is left out: what is behind it is
                              not seen

Exit code 0: no difference, and everything that the decode asks for was varied or is named by --fixed. 1: a difference, the
first ones shown, each with the address, the settings and both sides; or something was not varied (NO PASS). 2: could not
run. A function that the new files no longer have is named and not compared: see that nobody calls it (check-machines.py
--names). An array of up to 64 elements that the old text names is compared after each access, a larger one after each
251, and one of more than 32768 elements once after each function.
"""

import argparse
import concurrent.futures
import functools
import importlib.util
import os
import random
import re
import subprocess
import sys
import tarfile
import tempfile
import time
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import sweep_hash
import sweep_side

ROOT = Path(__file__).resolve().parents[2]
# what the sweep of a machine takes as given, as its options (see --stored and --only above)
GIVEN = {
    'vb': ['--stored', '*tmr-ctrl*=19', '--stored', '*wcr*=3', '--stored', '*pad-scr*=B1'],  # src/sys/vb/hw.lisp's writes
}
# the same for a shared chip's variables: the bits that its own file ever stores
GIVEN_CHIPS = {
    '*ay-addr*': 0x0F,  # src/dev/audio/ay8910/ay8910.lisp, AY-WRITE-ADDR
}
# the recompiler's two questions, compared by what it makes of them (REC-FETCH, src/rec/z80.lisp): the byte where code may
# lie, else FF, an RST and so never the start of a block. Where one side says "no code" and the other reads FF it is the same
REC_FETCH = {'z80-rec-code-p': '(if (isa.z80::z80-rec-code-p a) (isa.z80::z80-rec-peek8 a) #xFF)'}
REC_FETCH['z80-rec-peek8'] = REC_FETCH['z80-rec-code-p']
# the variables of a watch of code lines (DEFINE-CODE-WATCH, src/core/mem.lisp, and machines with their own): the marks, the
# queue, its length, its overflow, and how many marks an entry of the queue takes away. The PS3's queue is of pages of 16
WATCH = {'*code-lines*': ('*code-lines*', '*code-dirty*', '*code-ndirty*', '*code-overflow*', 1),
         '*hw-code-lines*': ('*hw-code-lines*', '*hw-dirty-pgs*', '*hw-dirty-pgn*', '*hw-dirty-pg-ovf*', 16)}
WATCHING = {'code-line-check', 'code-range-check', 'code-mark'}  # DEFINE-CODE-WATCH's: what they queue is the event
FULL = 3  # so many settings see every address: the first values and two random ones
WALKS, STEPS = 4, 4096  # so many settings change a variable or an array's element before each of so many accesses
TRIES = 40  # so many limits are looked for
# the evaluator's errors that name the number and what it had to be
REFUSED = re.compile(r'(\d+),? (?:is )?not of (?:declared )?type (?:U|\(UNSIGNED-BYTE )(\d+)|index (\d+) out of range for vector of length (\d+)')
BASELINE = 'src/dev/dev/dev.lisp'
ACCESS = re.compile(r'read|write|peek|poke|fetch|code-p|rom-p|load|store|-(?:in|out)(?:8|16|32)?$', re.I)
DEFUN = re.compile(r'^\s*\(defun\s+([^\s()]+)\s+\(([^()]*(?:\([^()]*\)[^()]*)*)\)', re.M | re.I)
PLACE_RE = r'\((?:[^()]|\([^()]*\))*\)'
VAR_RE = re.compile(r'(?<![\w.:-])(?:[\w.-]+::?)?\*[^\s()\'`,"]+\*')
VALUE_NAMES = {'v', 'val', 'value', 'data', 'x', 'w', 'b', 'byte', 'lines'}
ADDRESS_NAMES = {'a', 'addr', 'address', 'ea', 'pa', 'va', 'off', 'offset', 'o', 'port', 'p', 'reg', 'r'}
SIZE_NAMES = {'bytes', 'size', 'n', 'len', 'width', 'bits'}  # in bytes, or in bits (IN_BITS)


def git(*args, cwd):
    r = subprocess.run(['git', *args], cwd=cwd, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def machine_files(root: Path, machine: str, mode: str, work: Path, tree=None):
    """the machine's Lisp files in the order they load, of the source tree TREE, or ROOT's own"""
    work.mkdir(parents=True, exist_ok=True)
    spec = importlib.util.spec_from_file_location('check_machines', root / 'tools/ci/check-machines.py')
    cm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cm)
    script = work / 'resolve.cmake'
    script.write_text(cm.RESOLVE_CMAKE, encoding='utf-8')
    _, files, why = cm.resolve(tree or root, 'cmake', work, script, machine, f'sw+{mode}' if mode else 'sw', 120)
    if why:
        sys.exit(f'access-sweep: {why}')
    # a list may name a file from the machine's folder (../../isa/vu/window.lisp)
    files = [os.path.normpath(f) for f in files]
    return [g for f in files for g in ([f] if Path(f).name not in ('main.lisp', 'show.lisp') else own_numbers(f, work))]


def own_numbers(main: str, work: Path):
    """main.lisp runs the machine and is not loaded. Where it is in a package of another file, which may name its variables: a file with those
    that begin as a number, and their types"""
    text = without_comments(Path(main).read_text(encoding='utf-8'))
    package = re.search(r'^\(in-package\s+[^\s()]+\)', text, re.M | re.I)
    numbers = re.findall(r'^\((?:defvar|defparameter)\s+(\*[^\s()]+\*)\s+(\d+|#x[0-9a-f]+)\)', text, re.M | re.I)
    if not package or re.search(r'^\(defpackage\b', text, re.M | re.I) or not numbers:
        return []
    typed = {v: t for t, names in re.findall(r'\(type\s+([^\s()]+|\([^()]+\))\s+([^()]+)\)', text, re.I) for v in names.split()}
    out = work / f'numbers-of-{Path(main).name}'
    out.write_text('\n'.join([package[0]] + [(f'(declaim (type {typed[v]} {v}))\n' if v in typed else '') + f'(defparameter {v} {n})'
                                             for v, n in numbers]) + '\n', encoding='utf-8')
    return [str(out)]


def loading_mode(root: Path, machine: str, mode: str, file: str, work: Path):
    """the other mode of the machine that loads FILE, or None"""
    for m in other_modes(root, machine, mode)[1]:
        if str(root / file) in machine_files(root, machine, m, work / 'other-mode' / m):
            return m
    return None


def tree_of(root: Path, revision: str, out: Path):
    """the sources of REVISION that a machine's list of files is made from, unpacked at OUT"""
    p = subprocess.Popen(['git', '-C', str(root), 'archive', '--format=tar', revision], stdout=subprocess.PIPE)
    with tarfile.open(fileobj=p.stdout, mode='r|') as tar:
        for m in tar:
            if m.isfile() and Path(m.name).suffix in ('.lisp', '.cmake', '.txt', '.in'):
                tar.extract(m, out, filter='data')
    if p.wait():
        sys.exit(f'access-sweep: git archive {revision} does not run')
    return out


def other_modes(root: Path, machine: str, mode: str):
    """(the mode swept, the machine's others): the first of its XSPE_MACHINE_MODES where MODE names none"""
    here = root / 'src/sys' / machine / 'machine.cmake'
    text = here.read_text(encoding='utf-8') if here.is_file() else ''
    modes = ' '.join(re.findall(r'^\s*(?:set\(|list\(APPEND )XSPE_MACHINE_MODES ([a-z ]+)\)', text, re.M)).split() or ['hle']
    return mode or modes[0], [m for m in modes if m != (mode or modes[0])]


def recompiled(sides, work: Path):
    """the lists of files SIDES as a build with the recompiler has them, or None where no file asks whether there is one: the
    build's words (gen/build.lisp) without :INTERP, which is all that differs"""
    texts = {f: Path(f).read_text(encoding='utf-8') for files in sides for f in files}
    builds = [f for f, t in texts.items() if Path(f).name == 'build.lisp' and ':interp' in t]
    if not builds or not any(re.search(r'\(:interp\b|\(build-has\s+:interp\b', without_comments(t)) for t in texts.values()):
        return None
    made = {}
    for k, f in enumerate(builds):
        out = work / 'recompiled' / str(k) / 'build.lisp'
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(re.sub(r'\s*:interp\b', '', texts[f]), encoding='utf-8')
        made[f] = str(out)
    return [[made.get(f, f) for f in files] for files in sides]


def watches(texts):
    """(package, the names of WATCH) of each watch of code lines that TEXTS define, a package once"""
    out = {}
    for text in texts:
        package = 'cl-user'
        for m in re.finditer(r'\(in-package\s+[:#]*([^\s()]+)\)|\((define-code-watch)\b|'
                             r'\(def(?:parameter|var|global)\s+(\*[\w-]*code-lines\*)', text, re.I):
            if m.group(1):
                package = m.group(1).lower()
            elif (m.group(3) or '*code-lines*').lower() in WATCH:
                out[package] = WATCH[(m.group(3) or '*code-lines*').lower()]
    return list(out.items())


def other_state(old, new):
    """the lines of an access on both sides, of the state only what differs"""
    (a, state_a), (b, state_b) = (line.split(' state ', 1) for line in (old, new))
    # name and value: a slot's name is (accessor *global*) or (dev::dev-irq (slot *global*))
    pairs = [re.findall(r'(' + PLACE_RE + r'|\S+) (\S+)', s) for s in (state_a, state_b)]
    if len(pairs[0]) != len(pairs[1]):
        return old, new
    apart = [k for k, (x, y) in enumerate(zip(*pairs)) if x != y]
    return tuple(line + (' state ' + ' '.join(f'{n} {v}' for n, v in (p[k] for k in apart)) if apart else '') for line, p in zip((a, b), pairs))


def other_element(old, new, told):
    """the first element that differs in the lines of an array on both sides, and not one of TOLD again; it joins them"""
    (name, *a), (other, *b) = (re.findall(PLACE_RE + r'|\S+', line)[1:] for line in (old, new))
    k = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y and (name, k) not in told), None)
    if name != other or len(a) != len(b) or k is None:
        return None
    told.update((name, j) for j, (x, y) in enumerate(zip(a, b)) if x != y)
    return f'{name}[{k}] is {a[k]} (old), {b[k]} (new)'


def without_comments(text: str) -> str:
    text = re.sub(r'#\|.*?\|#', ' ', text, flags=re.S)
    text = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    return re.sub(r';[^\n]*', '', text)


def bare(name: str) -> str:
    return name.rsplit(':', 1)[-1].lower()


class Range(int):
    """the bits of a type that has other bounds than 0 and all ones: LO and HI"""
    def __new__(cls, lo, hi):
        self = super().__new__(cls, max(1, (hi - lo).bit_length()))
        self.lo, self.hi = lo, hi
        return self


def type_bits(t: str):
    """the bits of a declared scalar type, None for anything else"""
    t = t.lower()
    m = re.fullmatch(r'(?:[\w.-]+::?)?u(\d+)', t) or re.fullmatch(r'\(unsigned-byte (\d+)\)', t)
    s = re.fullmatch(r'(?:[\w.-]+::?)?s(\d+)', t) or re.fullmatch(r'\(signed-byte (\d+)\)', t)
    r = re.fullmatch(r'\(integer (-?\d+) (-?\d+)\)', t)
    if s or r:
        return Range(-1 << int(s.group(1)) - 1, (1 << int(s.group(1)) - 1) - 1) if s else Range(int(r.group(1)), int(r.group(2)))
    return 1 if t == 'bit' else int(m.group(1)) if m else None


def element_bits(t: str):
    """the bits of an array type's elements, None for anything else"""
    m = re.match(r'\((?:simple-)?(?:array|vector)\s+(\([^()]*\)|[^\s()]+)', t, re.I)
    return type_bits(m.group(1)) if m else None


def fitted(form: str, bits):
    """the Lisp FORM, a number of BITS bits, inside its type"""
    return f'(sweep-fit {form} {bits.lo} {bits.hi})' if isinstance(bits, Range) else form


def declared_types(texts, elements):
    """variable -> bits, from every (declaim (type T *a* *b*)) of the machine's files; an array's go into ELEMENTS"""
    out = {}
    for text in texts:
        for m in re.finditer(r'\(type\s+(\((?:[^()]|\([^()]*\))*\)|[^\s()]+)((?:\s+\*[^\s()]+\*)+)\s*\)', text):
            bits = type_bits(m.group(1))
            for v in m.group(2).split():
                out[v.lower()] = bits
                if element_bits(m.group(1)):
                    elements[v.lower()] = element_bits(m.group(1))
    return out


# ---- a function that only reads -----------------------------------------------------------------------------------------

TOKEN = re.compile(r'\s*(#\\\S+|#\'|#\(|,@|[\'`,()]|""|[^\s()\'`,"]+)')
PURE = set('''and or not null if when unless = /= < > <= >= + - * 1+ 1- min max abs logand logior logxor lognot logandc1 logandc2
    logbitp logtest ash ldb byte dpb mod rem floor truncate wrap sext aref svref zerop plusp minusp eq eql values progn block
    return-from return'''.split())
MEMORY = {'mem-read', 'mem-write', 'wmem-read', 'wmem-write'}


def as_text(form) -> str:
    """what READ-FORM read, as text again"""
    return form if isinstance(form, str) else '(' + ' '.join(map(as_text, form)) + ')'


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
        return ['quote' if token in ("'", "#'") else 'macro', form], at
    return token, at


def typed_slots(form):
    """each (name first :type T) somewhere in FORM"""
    if isinstance(form, list):
        if len(form) > 3 and isinstance(form[0], str) and ':type' in [x.lower() for x in form[2:] if isinstance(x, str)]:
            yield form
        else:
            for x in form:
                yield from typed_slots(x)


class Readers:
    """which functions of the machine's files only read: they run as they are, and what they read is varied"""

    def __init__(self, texts):
        self.functions, self.slots, self.structs, self.params, self.events = {}, {}, {}, {}, set()
        for text in texts:
            package = re.search(r'\(in-package\s+[:#]*([^\s()]+)\)', text)
            package = package.group(1).lower() if package else 'cl-user'
            for m in DEFUN.finditer(text):
                form, _ = read_form(text, text.index('(defun', m.start()))
                self.functions[bare(m.group(1))] = (package, form[3:])
                self.params[bare(m.group(1))] = m.group(2)
            for m in re.finditer(r'\(defstruct\b', text):
                form, _ = read_form(text, m.start())
                name, options = (form[1][0], form[1][1:]) if isinstance(form[1], list) else (form[1], [])
                options = {str(o[0] if isinstance(o, list) else o).lower(): o[1:] if isinstance(o, list) else [] for o in options}
                prefix = options.get(':conc-name', [f'{name}-'])
                prefix = '' if not prefix or str(prefix[0]).lower() == 'nil' else prefix[0]
                own, slots = [], form[2:]
                macro = re.match(r'\(defmacro\s+([^\s()]+)', text[text.rfind('\n(', 0, m.start()) + 1:m.start()])
                if macro:  # a structure that a macro leaves, a CPU's state: the slots in its lists, and those that its uses give
                    slots = [*typed_slots(slots), *(slot for t in texts for u in re.finditer(r'^\(' + re.escape(macro.group(1)) + r'(?=[\s)])', t, re.M)
                                                    for slot in read_form(t, u.start())[0][1:])]
                for slot in slots:
                    if isinstance(slot, list):
                        kind = [str(x).lower() for x in slot[2:]]
                        t = slot[2:][kind.index(':type') + 1] if ':type' in kind else ''
                        own.append((slot[0], as_text(t)))
                        self.slots[bare(prefix + slot[0])] = (package, type_bits(own[-1][1]))
                make = (options.get(':constructor') or [f'make-{name}'])[0]
                self.structs[bare(name)] = (package, prefix, f'{package}::{make}',
                                            bare(options[':include'][0]) if options.get(':include') else None, own)

    def places(self, name, instance, wanted, deep=1):
        """the slots of the structure NAME at INSTANCE, its included structure's too: ({place: bits}, {array: its elements' bits}).
        Of a structure in it, those whose accessors are in WANTED"""
        package, prefix = self.structs[name][:2]
        scalars, arrays = {}, {}
        for of in reversed(self.above(name)):
            for slot, kind in self.structs[of][4]:
                # by the accessor of NAME, or where a function has taken that name by the one of the structure that has the slot itself
                taken = of != name and bare(prefix + slot) in self.functions
                reader = f'{self.structs[of][0]}::{self.structs[of][1]}{slot}' if taken else f'{package}::{prefix}{slot}'
                self.place(f'({reader} {instance})', kind, wanted, deep, scalars, arrays)
        return scalars, arrays

    def place(self, place, kind, wanted, deep, scalars, arrays):
        """the slot PLACE of the type KIND into SCALARS or ARRAYS, or the slots of the structure that it holds"""
        if type_bits(kind):
            scalars[place] = type_bits(kind)
        elif element_bits(kind):
            arrays[place] = element_bits(kind)
        elif bare(kind) in self.structs and deep:
            is_dev = 'dev' in self.above(bare(kind))
            for more, out in zip(self.places(bare(kind), place, wanted, deep - 1), (scalars, arrays)):
                out.update((p, b) for p, b in more.items() if is_dev or bare(p[1:].split()[0]) in wanted)

    def has_dev(self, name, seen=()):
        """whether the structure NAME includes DEV or holds one in a slot"""
        if not name or name in seen or name not in self.structs:
            return False
        if 'dev' in self.above(name):
            return True
        return any(self.has_dev(bare(kind), (*seen, name)) for of in self.above(name) for _, kind in self.structs[of][4])

    def answers(self, name, types, elements, seen=()):
        """the bits of the number that the function NAME answers, as the place or the form that its last form is says it; 0 where nothing does"""
        name = bare(name)
        if name in seen or name not in self.functions:
            return 0

        def of(form):
            if isinstance(form, str):
                return max([n.bit_length() for n in numbers(f' {form} ')] + [int(types.get(form.lower()) or 0)])
            if not form or not isinstance(form[0], str):
                return 0
            head, rest = bare(form[0]), form[1:]
            if head in ('if', 'or', 'and', 'logior', 'logxor', 'max'):
                return max([of(x) for x in rest[head == 'if':]] or [0])
            if head in ('cond', 'case', 'ecase'):
                return max([of(c[-1]) for c in rest[head != 'cond':] if isinstance(c, list) and c] or [0])
            if head == 'logand':
                return min([b for b in map(of, rest) if b] or [0])
            if head == 'the' and rest:
                return int(type_bits(as_text(rest[0])) or 0)
            if head in ('wrap', 'bswap', 'mem-read', 'wmem-read') and rest and str(rest[0]).isdigit():
                return int(rest[0])
            if head == 'ldb' and rest and isinstance(rest[0], list) and len(rest[0]) == 3 and str(rest[0][1]).isdigit():
                return int(rest[0][1])
            if head == 'aref' and rest and isinstance(rest[0], str):
                return int(elements.get(rest[0].lower()) or 0)
            if head in ('let', 'let*', 'progn', 'when', 'unless', 'return-from', 'locally'):
                return of(rest[-1]) if rest else 0
            if head in self.slots:
                return int(self.slots[head][1] or 0)
            return self.answers(head, types, elements, (*seen, name))
        body = self.functions[name][1]
        return min(64, of(body[-1])) if body else 0

    def above(self, name):
        """the structure NAME and those that it includes"""
        out = []
        while name in self.structs and name not in out:
            out.append(name)
            name = self.structs[name][3]
        return out

    def reads(self, name, seen=()):
        """what NAME reads: ({(package, *v*)}, {accessor}, does it reach the guest's memory); None when it does more than that.
        A write to the memory is no more: the sweep sees it"""
        name = bare(name)
        if name in seen or name not in self.functions:
            return None
        package, body = self.functions[name]
        variables, slots, memory = set(), set(), []

        def pure(form):
            if isinstance(form, str):
                if re.fullmatch(r'\*[^\s]+\*', bare(form)) and len(form) > 2:
                    variables.add((package, form.lower()))
                return True
            if not form:
                return True
            head = form[0].lower() if isinstance(form[0], str) else None
            if head in ('declare', 'quote'):
                return True
            if head in ('let', 'let*'):
                return all(pure(b[1]) for b in form[1] if isinstance(b, list) and len(b) > 1) and all(map(pure, form[2:]))
            if head == 'cond':
                return all(pure(f) for clause in form[1:] for f in clause)
            if head in ('case', 'ecase'):
                return pure(form[1]) and all(pure(f) for clause in form[2:] for f in clause[1:])
            if head == 'the':
                return pure(form[2])
            if head is None or not all(map(pure, form[1:])):
                return False
            if head in PURE or bare(head) in MEMORY:
                memory.extend([head] if bare(head) in MEMORY else [])
                return True
            if bare(head) in self.slots:
                slots.add(bare(head))
                return True
            if bare(head) in self.events:
                return True
            inner = self.reads(head, (*seen, name))
            if inner is None:
                return False
            variables.update(inner[0])
            slots.update(inner[1])
            memory.extend([head] if inner[2] else [])
            return True
        return (variables, slots, bool(memory)) if all(map(pure, body)) else None


@functools.lru_cache(maxsize=None)
def definitions(text):
    """(the functions of TEXT by name, its tables)"""
    functions, tables = {}, []
    for m in re.finditer(r'\((?:defun|defbusmap|defdevreg)\b', text):
        form = read_form(text, m.start())[0]
        if form[0].lower() != 'defun':
            tables.append(form)
        elif isinstance(form[1], str):  # not (defun (setf NAME))
            functions[bare(form[1])] = form
    return functions, tables


def condition_words(text, names, slots):
    """state words (variables and slot accesses) read by conditions (:when, if, when, unless, cond, case, ecase)
    reachable from the functions NAMES (and tables) in TEXT"""
    vars_found, slots_found = set(), set()
    forms, tables = definitions(text)
    seen = set(map(bare, names))
    todo = [forms[n] for n in seen if n in forms] + list(tables)

    def collect(form):
        if isinstance(form, str):
            if re.fullmatch(r'(?:[\w.-]+::?)?\*[^\s()\'`,"]+\*', form) and len(bare(form)) > 2:
                vars_found.add((bare(form), form.lower()))
            return
        if not isinstance(form, list) or not form:
            return
        head = form[0].lower() if isinstance(form[0], str) else None
        if head in ('declare', 'quote'):
            return
        if head and bare(head) in slots and len(form) == 2 and isinstance(form[1], str):
            of = form[1].lower()
            if re.fullmatch(r'(?:[\w.-]+::?)?\*.+\*', of):
                slots_found.add((bare(head), f'({form[0].lower()} {of})'))
        for x in form:
            collect(x)

    def walk(form):
        if not isinstance(form, list) or not form:
            return
        head = form[0].lower() if isinstance(form[0], str) else None
        if head in ('declare', 'quote'):
            return
        if head in ('if', 'when', 'unless', 'case', 'ecase') and len(form) > 1:
            collect(form[1])
        elif head == 'cond':
            for clause in form[1:]:
                if isinstance(clause, list) and clause:
                    collect(clause[0])
        for i, x in enumerate(form):
            if isinstance(x, str):
                if x.lower() == ':when' and i + 1 < len(form):
                    collect(form[i + 1])
                elif bare(x) in forms and bare(x) not in seen:
                    seen.add(bare(x))
                    todo.append(forms[bare(x)])
            walk(x)

    while todo:
        walk(todo.pop()[2:])
    return vars_found, slots_found


def raised_counters(text, names):
    """quantities in NAMES that TEXT increments monotonically without wrapping, e.g. (setq *c* (+ *c* 1)) or (setf (slot x) (+ (slot x) 1))"""
    known = set(names)
    found = set()

    def place_q(form):
        if isinstance(form, str) and re.fullmatch(r'(?:[\w.-]+::?)?\*.+\*', form):
            return bare(form)
        if isinstance(form, list) and len(form) == 2 and isinstance(form[0], str):
            return bare(form[0])
        return None

    def same_place(a, b):
        return as_text(a).lower() == as_text(b).lower()

    def walk(form):
        if not isinstance(form, list) or not form:
            return
        head = bare(form[0]) if isinstance(form[0], str) else ''
        if head in ('incf',):
            q = place_q(form[1]) if len(form) > 1 else None
            if q in known:
                found.add(q)
        elif head in ('setq', 'setf'):
            for i in range(1, len(form) - 1, 2):
                lhs, rhs = form[i], form[i + 1]
                q = place_q(lhs)
                if q in known and isinstance(rhs, list) and len(rhs) >= 2 and isinstance(rhs[0], str):
                    rh = bare(rhs[0])
                    if (rh == '1+' and same_place(lhs, rhs[1])) or (rh == '+' and any(same_place(lhs, arg) for arg in rhs[1:])):
                        found.add(q)
        for x in form:
            walk(x)

    at, n = 0, len(text)
    while at < n:
        form, nxt = read_form(text, at)
        if form is None or nxt <= at:
            break
        walk(form)
        at = nxt
    return found


def addr_beyond_size(fn, text, limit, wide, own_forms):
    """address constants >= LIMIT and < (1 << WIDE) compared with FN's address parameter in TEXT / OWN_FORMS"""
    if fn.at is None or limit >= (1 << wide):
        return []
    param = fn.params[fn.at][0]
    found, seen = set(), set()

    def walk(form, addr_names):
        if not isinstance(form, list) or not form:
            return
        head = bare(form[0]) if isinstance(form[0], str) else ''
        if head in ('declare', 'quote'):
            return
        if head in ('=', '/=', '<', '>', '<=', '>=', 'eql', '-'):
            if any(isinstance(x, str) and x.lower() in addr_names for x in form[1:]):
                for x in form[1:]:
                    if isinstance(x, str):
                        found.update(n for n in numbers(f' {x} ') if limit <= n < (1 << wide))
        elif head in ('case', 'ecase') and len(form) > 1 and isinstance(form[1], str) and form[1].lower() in addr_names:
            for c in form[2:]:
                if isinstance(c, list) and c:
                    for x in (c[0] if isinstance(c[0], list) else [c[0]]):
                        if isinstance(x, str):
                            found.update(n for n in numbers(f' {x} ') if limit <= n < (1 << wide))
        elif head in ('defbusmap', 'defdevreg'):
            for x in form[1:]:
                if isinstance(x, str):
                    found.update(n for n in numbers(f' {x} ') if limit <= n < (1 << wide))
        elif head in own_forms and head not in seen:
            seen.add(head)
            if any(isinstance(x, str) and x.lower() in addr_names for x in form[1:]):
                walk(own_forms[head][2:], addr_names | ADDRESS_NAMES)
        for x in form:
            walk(x, addr_names)

    form = own_forms.get(bare(fn.name))
    if form:
        walk(form[2:], {param})
    # also check device register :place forms in TEXT when FN calls the device
    for m in re.finditer(r'\(defdevreg\b', text, re.I):
        dform = read_form(text, m.start())[0]
        if isinstance(dform, list) and ':place' in [x.lower() for x in dform if isinstance(x, str)]:
            idx = [x.lower() if isinstance(x, str) else '' for x in dform].index(':place')
            if idx + 1 < len(dform):
                found.update(n for n in numbers(as_text(dform[idx + 1])) if limit <= n < (1 << wide))
    return sorted(found)


def top_level_forms(raw: str):
    """yield each top-level '(...)' slice of RAW, skipping comments and strings"""
    i, n = 0, len(raw)
    while i < n:
        c = raw[i]
        if c in ' \t\r\n':
            i += 1
        elif c == ';':
            i = raw.find('\n', i)
            if i < 0:
                break
        elif c == '#' and i + 1 < n and raw[i + 1] == '|':
            depth, i = 1, i + 2
            while i < n and depth:
                if raw[i:i + 2] == '#|':
                    depth, i = depth + 1, i + 2
                elif raw[i:i + 2] == '|#':
                    depth, i = depth - 1, i + 2
                else:
                    i += 1
        elif c == '(':
            start, depth, i = i, 1, i + 1
            while i < n and depth:
                ch = raw[i]
                if ch == ';':
                    j = raw.find('\n', i)
                    i = n if j < 0 else j + 1
                elif ch == '#' and i + 1 < n and raw[i + 1] == '|':
                    d2, i = 1, i + 2
                    while i < n and d2:
                        if raw[i:i + 2] == '#|':
                            d2, i = d2 + 1, i + 2
                        elif raw[i:i + 2] == '|#':
                            d2, i = d2 - 1, i + 2
                        else:
                            i += 1
                elif ch == '"':
                    i += 1
                    while i < n:
                        if raw[i] == '\\':
                            i += 2
                        elif raw[i] == '"':
                            i += 1
                            break
                        else:
                            i += 1
                elif ch == '#' and i + 1 < n and raw[i + 1] == '\\':
                    i += 3
                elif ch == '(':
                    depth, i = depth + 1, i + 1
                elif ch == ')':
                    depth, i = depth - 1, i + 1
                else:
                    i += 1
            yield raw[start:i]
        else:
            i += 1


PLAIN_TOP = {'in-package', 'defpackage', 'defun', 'defmacro', 'defvar', 'defparameter', 'defconstant',
             'declaim', 'defstruct', 'deftype', 'defdevice', 'defdevreg', 'defhid-pad', 'defreg',
             'define-q35-ports', 'define-q35-reset', 'define-q35-mmio', 'define-q35-pci', 'define-q35-timer'}


def has_top_macros(text):
    """whether TEXT has any top-level form that could expand into DEFUNs (defbusmap, define-device-access, user macros)"""
    at, n = 0, len(text)
    while at < n:
        form, nxt = read_form(text, at)
        if form is None or nxt <= at:
            break
        if isinstance(form, list) and form and isinstance(form[0], str) and bare(form[0]) not in PLAIN_TOP:
            return True
        at = nxt
    return False


def expand_file_defuns(side, paths, work, tag, timeout):
    """expand top-level macro forms of PATHS inside the loaded SIDE -> text of generated (defun ...) forms"""
    stmts = []
    for p in paths:
        raw = Path(p).read_text(encoding='utf-8')
        for form_str in top_level_forms(raw):
            m = re.match(r'\(\s*([^\s()]+)', form_str)
            if not m:
                continue
            head = bare(m.group(1))
            if head == 'in-package':
                stmts.append(form_str)
            elif head not in PLAIN_TOP:
                stmts.append(f"(cl-user::sweep-expand-defuns '{form_str})")
    if not stmts:
        return '', '', 0
    prog = """(in-package :cl-user)
(defun sweep-expand-defuns (form)
  (when (consp form)
    (let ((h (car form)))
      (cond ((eq h 'defun) (format t "~S~%" form))
            ((eq h 'progn) (dolist (x (cdr form)) (sweep-expand-defuns x)))
            ((eq h 'eval-when) (dolist (x (cddr form)) (sweep-expand-defuns x)))
            ((and (symbolp h) (macro-function h)
                  (not (member h '(defun defmacro defvar defparameter defconstant declaim defstruct deftype in-package defpackage defdevice defdevreg))))
             (sweep-expand-defuns (macroexpand-1 form)))))))
""" + '\n'.join(stmts) + '\n'
    out, why, code = side.run(prog, work / f'{tag}-expand.lisp', timeout)
    if code:
        return None, why, code
    # normalize symbol case to lowercase (outside string literals) so DEFUN/Function/regexes match hand-written Lisp
    lowered = re.sub(r'"(?:[^"\\]|\\.)*"|[^"]+', lambda m: m.group(0) if m.group(0).startswith('"') else m.group(0).lower(), out)
    return lowered, '', 0


def asked_by(text, names, slots):
    """what the functions NAMES of TEXT, its tables and the functions of TEXT that they call ask for: the struct slots
    {(accessor as written, *global* or None)}, the variables, and the numbers that anything but an address is compared with.
    A local name is followed: (let ((cpu *cpu*)) (m6502-por cpu)) asks *cpu*. None: the structure comes from somewhere else"""
    asked, variables, against, seen = set(), set(), set(), set(map(bare, names))
    forms, tables = definitions(text)
    todo = list(tables)

    def walk(form, known):
        if isinstance(form, str) and re.fullmatch(r'\*.+\*', bare(form)):
            variables.add(bare(form))
        if not isinstance(form, list) or not form:
            return
        head = form[0].lower() if isinstance(form[0], str) else None
        if head in ('declare', 'quote'):
            return
        if head in ('=', '/=', '<', '>', '<=', '>=', 'eql', 'logtest') and not any(
                isinstance(x, str) and x.lower() in ADDRESS_NAMES for x in form[1:]):
            against.update(n for x in form[1:] if isinstance(x, str) for n in numbers(f' {x} '))
        if head in ('case', 'ecase'):
            against.update(n for c in form[2:] if isinstance(c, list) and c for x in (c[0] if isinstance(c[0], list) else [c[0]])
                           if isinstance(x, str) for n in numbers(f' {x} '))
        if head in ('let', 'let*') and len(form) > 1 and isinstance(form[1], list):
            inner = dict(known)
            for b in form[1]:
                if isinstance(b, list) and len(b) == 2:
                    walk(b[1], inner if head == 'let*' else known)
                    v = b[1].lower() if isinstance(b[1], str) else ''
                    inner[str(b[0]).lower()] = v if re.fullmatch(r'\*.+\*', v) else inner.get(v) if v else None
            for f in form[2:]:
                walk(f, inner)
            return
        for word in form:  # its own functions, called or named (a table's :read)
            if isinstance(word, str) and bare(word) in forms and bare(word) not in seen:
                seen.add(bare(word))
                todo.append(forms[bare(word)])
        if head and bare(head) in slots and len(form) == 2:
            of = form[1].lower() if isinstance(form[1], str) else ''
            asked.add((form[0], of if re.fullmatch(r'\*.+\*', of) else known.get(of)))
        for f in form:
            walk(f, known)
    todo += [forms[n] for n in seen if n in forms]
    while todo:
        walk(todo.pop()[2:], {})
    return asked, variables, against


def array_length(name: str, texts):
    for text in texts:
        for pattern in (r'\(type\s+\((?:simple-)?array\s+(?:\([^()]*\)|[^\s()]+)\s+\((#x[0-9a-f]+|\d+)\)\)[^()]*' + re.escape(name),
                        r'\(def(?:parameter|var|global)\s+' + re.escape(name) + r'\s+\(make-array\s+\(?(#x[0-9a-f]+|\d+)'):
            m = re.search(pattern, text, re.I)
            if m:
                return int(m.group(1).replace('#x', '0x').replace('#X', '0x'), 0)
    return None


def macro_templates(text: str):
    """the macros of TEXT, [(name, (package, the code that it leaves))]: what stands behind the first backquote or quote"""
    packages = [(m.start(), m.group(1).lower()) for m in re.finditer(r'\(in-package\s+[:#]*([^\s()]+)\)', text)]
    return [(bare(m.group(1)), (([name for at, name in packages if at < m.start()] or ['cl-user'])[-1],
                                re.split(r"[`']", re.sub(r'"(?:[^"\\]|\\.)*"', '""', text[m.end():].split('\n(', 1)[0]) + '`', maxsplit=1)[1]))
            for m in re.finditer(r'^[ \t]*\(defmacro\s+([^\s()]+)', text, re.M)]


def constant_table(name: str, texts):
    """is the array NAME written out where it is defined, and stored into nowhere?"""
    written_out = re.compile(r'\(def(?:parameter|var|constant|global)\s+' + re.escape(name) + r'\s+(?:#\(|\((?:coerce|make-array)\s(?:[^()]|'
                             r"\([^()]*\))*?(?:(?<!:element-type )'\(|\(list\s|:initial-contents))", re.I)
    if not any(written_out.search(t) for t in texts):
        return False
    stored = re.compile(r'\((?:setf|setq|incf|decf|fill|replace|psetf|rotatef|swapf)\s')
    return not any(name.lower() in t[m.start():read_form(t, m.start())[1]].lower() for t in texts if name.lower() in t.lower()
                   for m in stored.finditer(t))


def numbers(text: str):
    found = {int(h, 16) for h in re.findall(r'#x([0-9a-f]+)\b', text, re.I)}
    return found | {int(d) for d in re.findall(r'(?<![\w#.*+-])(\d+)(?![\w.*-])', text)}


def rows(text: str):
    """the address of each member of a row, and the one after the last: a line of a DEFBUSMAP or a register of a DEFDEVREG with :count"""
    found = set()
    for m in re.finditer(r'\((?:[^\s()]*:)?(?:defbusmap|defdevreg)\s', text, re.I):
        forms = [read_form(text, m.start())[0]]
        while forms:
            form = forms.pop()
            if not isinstance(form, list):
                continue
            forms += form
            if ':count' not in form:
                continue
            head = [t for t in form[:next(i for i, t in enumerate(form) if isinstance(t, str) and t[0] == ':')] if isinstance(t, str)]
            head = [n for t in head for n in numbers(f' {t} ')]  # base and size of a line, the offset of a register
            counts, strides = (sum((sorted(numbers(f' {t} ')) for t in (x if isinstance(x, list) else [x])), []) for x in (
                form[form.index(':count') + 1], form[form.index(':stride') + 1] if ':stride' in form else []))
            if not head or not counts:
                continue
            for unit in [0] if len(strides) == len(counts) else head[1:2] or [1, 2, 4]:  # not said: the size, or a register's width
                members = {head[0]}
                for n, step in zip(counts, strides or [unit]):
                    members = {a + k * step for a in members for k in range(min(n, 4096) + 1)}
                found |= members
    return found


def addresses(bits: int, wide: int, old: str, new: str, rnd: random.Random):
    """(many, few): the addresses of the first settings and of the others, for BITS of address in a parameter of WIDE"""
    space = 1 << bits
    edges = numbers(old) | numbers(new)
    edges |= {int(b, 16) + int(s, 16) for b, s in re.findall(r'#x([0-9a-f]+)\s+#x([0-9a-f]+)', new, re.I)}
    edges = sorted(e for e in edges | {0, space} if e <= space)
    members = rows(old) | rows(new)
    near = {e + d for e in edges for d in range(-9, 10)} | {a + d for a in members for d in range(-1, 5)}
    between = {rnd.randrange(lo, hi) for lo, hi in zip(edges, edges[1:]) for _ in range(6)}
    steps = set(range(0, space, max(1, space >> 11)))
    above = sorted(rnd.randrange(space, 1 << wide) for _ in range(256)) if wide > bits else []
    many = range(space) if bits <= 16 else sorted(a for a in near | between | steps if 0 <= a < space)
    few = {e + d for e in edges for d in (-1, 0, 1)} | members | between | {rnd.randrange(space) for _ in range(128)}
    return list(many) + above, sorted(a for a in few if 0 <= a < space) + above[::16]


def setting_value(rnd: random.Random, bits: int, k: int):
    ones = (1 << bits) - 1
    kind = {FULL + 1: 0, FULL + 2: 1}.get(k, rnd.randrange(6)) if k >= FULL else rnd.choice((3, 4, 4))
    v = [0, ones, 1, rnd.getrandbits(bits), min(ones, (1 << rnd.randrange(bits)) * rnd.choice((1, 1, 3))) & ones,
         rnd.randrange(min(ones, 15) + 1)][kind]
    return v if not isinstance(bits, Range) or bits.lo <= v <= bits.hi else bits.lo + (v - bits.lo) % (bits.hi - bits.lo + 1)


LISP = sweep_hash.LISP + r"""
(defparameter *sweep-sum* 0)
(defparameter *sweep-order* 0)
(defparameter *sweep-events* nil)
(defparameter *sweep-show* nil)
(defparameter *sweep-odd* nil) ; SWEEP-NUM met what it does not tell from another
(defparameter *sweep-objects* nil) ; (structure or array, the number of the variable that holds it) ...
(defun sweep-text (kind s) (let ((h (sweep-mix 5 kind))) (dotimes (i (length s) h) (setq h (sweep-mix h (char-code (char s i)))))))
(defun sweep-num (x)
  ;; the number of a value: a list by its elements, a symbol, a string and a letter by the letters, a structure and an array by the variable
  ;; that holds it. One that none holds, and a function, are the same as any other: *SWEEP-ODD*. But for integers none is a register's
  (cond ((integerp x) (if (< x 0) (logand x #xFFFFFFFFFFFFFFFF) x))
        ((null x) (sweep-mix 4 0))
        ((eq x t) (sweep-mix 4 1))
        ((floatp x) (sweep-mix 3 (%float-bits x)))
        ((characterp x) (sweep-mix 4 (+ 256 (char-code x))))
        ((symbolp x) (sweep-text 1 (symbol-name x)))
        ((stringp x) (sweep-text 2 x))
        ((consp x) (let ((h (sweep-mix 4 3)))
                     (loop (if (consp x)
                               (setq h (sweep-mix h (sweep-num (car x))) x (cdr x))
                               (return (sweep-mix h (sweep-num x)))))))
        (t (let ((held (assoc x *sweep-objects* :test #'eq)))
             (if held (second held) (progn (setq *sweep-odd* t) (sweep-mix 4 2)))))))
(defun sweep-said (x)
  (cond ((integerp x) (format nil "~X" (sweep-num x)))
        ((or (symbolp x) (floatp x) (characterp x) (stringp x)) (substitute #\_ #\Space (format nil "~A" x)))
        ((consp x) (let ((s "(") (more ""))
                     (loop (if (consp x)
                               (setq s (format nil "~A~A~A" s more (sweep-said (car x))) more "," x (cdr x))
                               (return (format nil "~A~A)" s (if x (format nil ".~A" (sweep-said x)) "")))))))
        (t "-")))
(defun sweep-event (x)
  (setq *sweep-sum* (logand (+ *sweep-sum* x) #xFFFFFFFFFFFFFFFF) *sweep-order* (sweep-mix *sweep-order* x)))
(defun sweep-load (n a space memory little)
  ;; bytes of the guest's memory: 8 of them are what stands at one word's address. SPACE is the address's bits
  (let* ((v 0) (at (ldb (byte (- space 3) 3) a)) (word (sweep-at memory at)) (room (- 64 n (* 8 (logand a 7)))))
    (if (and (>= room 0) (or (not little) (= n 8)))
        (ldb (byte n room) word)
        (dotimes (i (ash n -3) v)
          (let* ((b (ldb (byte space 0) (+ a i))) (w (ash b -3)))
            (unless (= w at) (setq at w word (sweep-at memory w)))
            (let ((x (ldb (byte 8 (- 56 (* 8 (logand b 7)))) word)))
              (setq v (if little (logior v (ash x (* 8 i))) (logior (ash v 8) x)))))))))
(defun sweep-store (n a v space memory little)
  (dotimes (i (ash n -3))
    (let ((b (logand (ash v (* -8 (if little i (- (ash n -3) 1 i)))) #xFF)) (at (ldb (byte space 0) (+ a i))))
      (when *sweep-show* (push (list (if (= space 32) "mem" "wmem") at b) *sweep-events*))
      (sweep-event (sweep-mix (sweep-mix memory at) b))))
  nil)
(defparameter *sweep-turn* 0) ; the setting: a device answers something else in each, all ones in one of four
(defparameter *sweep-calls* nil) ; ((call-key . count) ...) within one access: repeated identical calls answer nothing after a few
(defparameter *sweep-text-gap* nil) ; T after host-write-string until a number, byte text or newline: rewording keeps the same hash
(defparameter *sweep-strings* nil) ; distinct strings printed during the current function (capped at 64)
(defun sweep-sized (n in-bits other)
  (case (if (integerp n) (if in-bits n (* 8 n)) 0) (8 #xFF) (16 #xFFFF) (32 #xFFFFFFFF) (64 #xFFFFFFFFFFFFFFFF) (t other)))
(defun sweep-note-string (s)
  (unless *sweep-text-gap*
    (setq *sweep-text-gap* t)
    (sweep-event (sweep-mix 81 1)))
  (when (and (stringp s) (< (length *sweep-strings*) 64) (not (member s *sweep-strings* :test #'string=)))
    (push s *sweep-strings*))
  nil)
(defun sweep-out (tag &rest args)
  (setq *sweep-text-gap* nil)
  (let ((h tag))
    (dolist (a args) (setq h (sweep-mix h (sweep-num a))))
    (when *sweep-show* (push (cons (case tag (82 "write-dec") (83 "write-udec") (84 "write-hex")
                                         (85 "write-bytes") (86 "write-char") (87 "newline") (t "fresh-line"))
                                   (mapcar #'sweep-said args)) *sweep-events*))
    (sweep-event h))
  nil)
(dolist (pkg '(:core :lib))
  (when (find-package pkg)
    (flet ((hook (name fn)
             (let ((sym (find-symbol name pkg)))
               (when (and sym (fboundp sym)) (setf (symbol-function sym) fn)))))
      (hook "HOST-WRITE-STRING" (lambda (s) (sweep-note-string s)))
      (hook "HOST-WRITE-BUF" (lambda (s n) (sweep-note-string (if (and (stringp s) (integerp n)) (subseq s 0 (min n (length s))) s))))
      (hook "HOST-WRITE-DEC" (lambda (x) (sweep-out 82 x)))
      (hook "HOST-WRITE-UDEC" (lambda (x) (sweep-out 83 x)))
      (hook "HOST-WRITE-HEX" (lambda (x d) (sweep-out 84 x d)))
      (hook "HOST-WRITE-BYTES" (lambda (ea len) (sweep-out 85 ea len)))
      (hook "HOST-WRITE-CHAR" (lambda (c) (sweep-out 86 c)))
      (hook "HOST-NEWLINE" (lambda () (sweep-out 87)))
      (hook "HOST-FRESH-LINE" (lambda () (sweep-out 88))))))
(defun sweep-call (index name args answer)
  ;; the event, and an answer made of the arguments and the setting. In the two settings of a condition's number that number, half of the time
  ;; and always; in the last settings half of the time what a variable is now, or a number of a condition: (>= (chip-place) *border*).
  ;; Repeated calls with identical arguments within one access answer 0/nil after 3 times so polling loops terminate on both sides alike
  (let ((h index) (g *sweep-turn*))
    (dolist (a args) (setq h (sweep-mix h (sweep-num a))))
    (when *sweep-show* (push (cons name (mapcar #'sweep-said args)) *sweep-events*))
    (sweep-event h)
    (let ((seen (assoc h *sweep-calls*)))
      (if seen (setf (cdr seen) (1+ (cdr seen))) (push (setq seen (cons h 1)) *sweep-calls*))
      (when (> (cdr seen) 3)
        (return-from sweep-call
          (cond ((<= (cdr seen) 5) (if (eq answer :truth) nil 0))
                ((= (cdr seen) 6) (if (eq answer :truth) t (min 1 answer)))
                (t (if (eq answer :truth) t answer))))))
    (unless (= g 0) (setq h (sweep-mix h g)))
    (cond ((eq answer :truth) (logbitp 7 h))
          ((and (logbitp 60 h) (>= *sweep-setting* *sweep-walks*)) (sweep-walk-number (sweep-mix h 3) (integer-length answer)))
          ((and (< (1- *sweep-ordinary*) *sweep-setting* *sweep-walks*) (or (logbitp 60 h) (oddp (- *sweep-setting* *sweep-ordinary*)))
                (<= (aref *sweep-asked* (floor (- *sweep-setting* *sweep-ordinary*) 2)) answer))
           (aref *sweep-asked* (floor (- *sweep-setting* *sweep-ordinary*) 2)))
          ((= (mod g 4) 1) answer)
          (t (logand (ash h -5) answer)))))
(let ((one (find-symbol "MEM-WIDE-P" :core))) ; the flat memory, and the wide one: a build may have both as one
  (dolist (m (list '("HOST-MEM" 32 77 nil) (list "HOST-WMEM" 64 (if (and one (fboundp one) (funcall one)) 77 79) t)))
    (dolist (n '(8 16 32 64 128))
      (let ((n n) (space (second m)) (memory (sweep-memory (third m))) (little (fourth m))
            (rd (find-symbol (format nil "~A-READ~D" (first m) n) :core)) (wr (find-symbol (format nil "~A-WRITE~D" (first m) n) :core)))
        (when (and rd (fboundp rd)) (setf (symbol-function rd) (lambda (a) (sweep-load n a space memory little))))
        (when (and wr (fboundp wr)) (setf (symbol-function wr) (lambda (a v) (sweep-store n a v space memory little))))))))
(defparameter *sweep-set* nil) ; the variables' values of the setting, NIL for the first one
(defparameter *sweep-was* nil) ; what they were when the access began
(defparameter *sweep-changers* #())
(defparameter *sweep-near* #()) ; the changers of what the function asks for
(defparameter *sweep-against* #()) ; the numbers that the function compares with
(defun sweep-walk-number (h bits)
  ;; what a variable, an element or a written value is next: of 8 times 2 a number of the function's conditions or one beside it, 1 one of
  ;; the texts, 1 what another variable is now, mostly one that the function asks for, then a small one, a single bit, 0 or all ones, any
  (let ((x (ash h -8)) (n (length *sweep-set*)) (asked (length *sweep-against*)) (near (length *sweep-near*)))
    (ldb (byte bits 0)
         (case (logand h 7)
           ((0 1) (if (> asked 0) (+ (aref *sweep-against* (mod x asked)) (case (logand (ash h -48) 7) (0 1) (1 -1) (t 0))) x))
           (2 (aref *sweep-numbers* (mod x (length *sweep-numbers*))))
           (3 (let* ((k (if (and (> near 0) (/= 0 (logand (ash h -56) 3))) (aref *sweep-near* (mod x near)) n))
                     (v (when (> n 0) (aref *sweep-set* (if (< k n) k (mod x n))))))
                (if (integerp v) v (logand x 7))))
           (4 (logand x 7))
           (5 (ash 1 (mod x bits)))
           (6 (- (logand x 1)))
           (t (sweep-mix h 1))))))
(defun sweep-walk (h)
  ;; before an access of the last settings: two of the variables and of the arrays' elements get another value, 7 times of 8 one that the
  ;; function asks for, and the devices' answers too. So a decision that asks several things at once is reached
  (setq *sweep-turn* (logand (ash h -6) 4095))
  (let ((n (length *sweep-changers*)) (near (length *sweep-near*)))
    (dotimes (k (if (= n 0) 0 2))
      (let* ((g (sweep-mix h k)) (at (ash g -32)))
        (funcall (aref *sweep-changers* (if (= 0 (logand g 7)) (mod at n) (aref *sweep-near* (mod at near)))) (sweep-mix g 1))))))
(defun sweep-walk-places (many few n setting)
  (let ((v (make-array n)))
    (dotimes (i n v)
      (let* ((h (sweep-mix setting i)) (l (if (and (logbitp 0 h) (> (length few) 0)) few many)))
        (setf (aref v i) (aref l (mod (ash h -1) (length l))))))))
(defun sweep-value (i setting bits)
  ;; one setting in four writes small numbers and one single bits, each address another one of them each time; else a number
  ;; of the texts one time in four, or a random one. After the ordinary settings two for each number of a condition, whose second
  ;; writes that number to every address
  (let ((asked (- setting *sweep-ordinary*)))
    (cond ((>= setting *sweep-walks*) (sweep-walk-number (sweep-mix setting i) bits))
          ((and (>= asked 0) (= (mod asked 2) 1) (< (aref *sweep-asked* (floor asked 2)) (ash 1 bits)))
           (aref *sweep-asked* (floor asked 2)))
          (t (sweep-any-value i setting bits)))))
(defun sweep-any-value (i setting bits)
  (let ((h (* (+ i 1 (* setting 977)) 11400714819323198485)) (turn (+ i (floor setting 4))))
    (ldb (byte bits 0) (case (if (< setting *sweep-full*) 9 (mod setting 4))
                         (0 (mod turn 8))
                         (1 (ash 1 (mod turn bits)))
                         (t (if (= 0 (ldb (byte 2 40) h))
                                (aref *sweep-numbers* (mod (ldb (byte 16 42) h) (length *sweep-numbers*)))
                                h))))))
(defun sweep-fit (v lo hi) (if (<= lo v hi) v (+ lo (mod (- v lo) (+ 1 (- hi lo))))))
(defparameter *sweep-patterns* (make-array 8 :initial-element nil))
(defun sweep-array (x which)
  ;; all of an array. Up to 64 elements (a chip's registers) are looked at after each access, up to 32768 after each block, more after
  ;; the function
  (let ((h 5) (n (length x)) (was (when (and (eq which t) (> (length x) 32768)) (assoc x (aref *sweep-patterns* 0) :test #'eq))))
    (when (and was (equalp x (cdr was))) (return-from sweep-array 9)) ; nothing was stored in it
    (when (eq which (sweep-size n))
      (do ((i 0 (+ i 4))) ((>= i n)) ; four elements at once where they are small
        (flet ((at (k) (if (< (+ i k) n) (sweep-num (aref x (+ i k))) 0)))
          (let ((a (at 0)) (b (at 1)) (c (at 2)) (d (at 3)))
            (setq h (if (< (logior a b c d) 65536)
                        (sweep-mix h (logior a (ash b 16) (ash c 32) (ash d 48)))
                        (sweep-mix (sweep-mix (sweep-mix (sweep-mix h a) b) c) d)))))))
    h))
(defparameter *sweep-held* nil) ; a copy of each array, as it was at the last look
(defparameter *sweep-stored* nil) ; an array changed in this setting
(defun sweep-size (n) (cond ((<= n 64) :small) ((<= n 32768) nil) (t t)))
(defun sweep-places (x was f)
  ;; F of each index where X is not WAS. What is the same is passed over 1024 elements at a time
  (let ((n (length x)))
    (do ((lo 0 (+ lo 1024))) ((>= lo n))
      (let ((hi (min n (+ lo 1024))))
        (unless (and (> n 64) (equalp (subseq x lo hi) (subseq was lo hi)))
          (do ((i lo (+ i 1))) ((>= i hi))
            (unless (eql (aref x i) (aref was i)) (funcall f i))))))))
(defun sweep-changed (h i x which)
  ;; H with what was stored in the array X, the number I, since the last look: 0 stays 0 where that is nothing
  (when (eq which (sweep-size (length x)))
    (let ((was (aref *sweep-held* i)))
      (cond ((or (null was) (/= (length was) (length x))) ; another array by this name
             (setq h (sweep-mix (sweep-mix h i) (sweep-array x which)) *sweep-stored* t)
             (setf (aref *sweep-held* i) (copy-seq x)))
            ((not (equalp x was))
             (sweep-places x was (lambda (k)
                                   (setq h (sweep-mix (sweep-mix (sweep-mix h i) k) (sweep-num (aref x k))) *sweep-stored* t)
                                   (setf (aref was k) (aref x k))))))))
  h)
(defun sweep-pattern (k x name value &optional mend)
  ;; what the array X, whose name has the number NAME, holds before the setting K, as the guest's memory does. A long one has its first
  ;; 4096 elements again in each block of 4096, each time turned by another number of places. MEND brings single elements inside
  (when (and (arrayp x) (or (= k 0) (<= (length x) 32768)))
    (let ((n (length x)) (memory (sweep-memory (sweep-mix name k))))
      (if (= (mod k 4) 1)
          (fill x (funcall value -1))
          (progn
            (dotimes (i (min n 4096)) (setf (aref x i) (funcall value (sweep-at memory i))))
            (do ((at 4096 (+ at 4096))) ((>= at n))
              (let* ((turn (logand (sweep-at memory at) 4095)) (mid (- (+ at 4096) turn)))
                (replace x x :start1 at :end1 (min n mid) :start2 turn)
                (when (< mid n) (replace x x :start1 mid :end1 (min n (+ at 4096))))))))
      (when mend (funcall mend x))
      (push (cons x (copy-seq x)) (aref *sweep-patterns* k)))))
(defun sweep-fill (k)
  ;; each array gets one of 8 patterns, all ones in two of them (a mask on what is read); a large one (over 32768 elements) has the
  ;; same before each function
  (dolist (a (aref *sweep-patterns* (mod k 8)))
    (when (and (or (= k 0) (<= (length (car a)) 32768)) (not (equalp (car a) (cdr a))))
      (sweep-places (car a) (cdr a) (lambda (i) (setf (aref (car a) i) (aref (cdr a) i)))))))
(defparameter *sweep-watches* nil) ; (number of the watch, its marks, queue, length, overflow, marks of an entry)
(defparameter *sweep-queued* nil)
(defun sweep-watch (i package names marks)
  (let ((vars (mapcar (lambda (n) (find-symbol (string-upcase n) package)) names)))
    (when (and (every #'identity vars) (every #'boundp vars))
      (push (append (list i) vars (list marks)) *sweep-watches*)
      (sweep-mark (first *sweep-watches*)))))
(defun sweep-mark (w)
  (fill (symbol-value (second w)) 1)
  (setf (symbol-value (fourth w)) 0 (symbol-value (fifth w)) 0))
(defun sweep-queue (name)
  ;; the lines of code that the access queued, in their own order: which of two bytes was looked at first is no difference
  (dolist (w *sweep-watches*)
    (let ((n (symbol-value (fourth w))) (over (symbol-value (fifth w))) (lines nil))
      (unless (and (= n 0) (= over 0))
        (dotimes (i n) (push (aref (symbol-value (third w)) i) lines))
        (when (/= over 0) (push -1 lines))
        (unless (member name *sweep-queued* :test #'string=)
          (push name *sweep-queued*)
          (format t "queued ~A~%" name))
        (dolist (l (sort lines #'<))
          (when *sweep-show* (push (list "code-line" (first w) (sweep-num l)) *sweep-events*))
          (sweep-event (sweep-mix (sweep-mix 78 (first w)) (sweep-num l)))
          (unless (or (< l 0) (/= over 0))
            (dotimes (k (sixth w)) (setf (aref (symbol-value (second w)) (+ (* l (sixth w)) k)) 1))))
        (if (/= over 0) (sweep-mark w) (setf (symbol-value (fourth w)) 0))))))
(defparameter *sweep-odds* nil) ; the functions of which something was not told from another
(defparameter *sweep-same* t) ; every access gave the same as the first of its setting
(defparameter *sweep-filled* nil)
(defparameter *sweep-broken* nil)
(defun sweep-kept (name &optional large)
  ;; what is outside of what is taken as given; an array of more than 64 elements is looked at once, after the setting (LARGE)
  (dolist (b (sweep-outside large))
    (unless (member b *sweep-broken* :test #'string=)
      (push b *sweep-broken*)
      (format t "broken ~A ~A~%" name b))))
(defparameter *sweep-try* nil) ; the setting whose accesses are written out before they are made
(defparameter *sweep-setting* 0)
(defun sweep-dump-array (name x which)
  (when (and (arrayp x) (eq which (if (<= (length x) 64) :small nil)) (<= (length x) 32768))
    (format t "arr ~A" name)
    (dotimes (i (length x)) (format t " ~A" (sweep-said (aref x i))))
    (terpri)))
(defun sweep-tried (args)
  (when (eql *sweep-try* *sweep-setting*) (format t "try~{ ~A~}~%" (mapcar #'sweep-said args)) (finish-output))
  args)
(defparameter *sweep-cfirst* nil)
(defparameter *sweep-cmoved* nil)
(defun sweep-note-cond (vals)
  (when (> (length vals) 0)
    (if (null *sweep-cfirst*)
        (setq *sweep-cfirst* (copy-seq vals) *sweep-cmoved* (make-array (length vals) :initial-element nil))
        (dotimes (i (length vals))
          (unless (or (aref *sweep-cmoved* i) (eql (aref vals i) (aref *sweep-cfirst* i)))
            (setf (aref *sweep-cmoved* i) t))))))
(defun sweep-run (name fn setting set state arrays count at)
  ;; AT gives the arguments of access I. STATE and ARRAYS say what is not as it was, 0 for nothing: most accesses change nothing. What
  ;; became of the variables is put back before the next access
  (funcall set)
  (sweep-fill setting)
  (sweep-note-cond (sweep-cond-vals))
  (sweep-kept name)
  (let ((h (if (= setting 0) (sweep-mix (funcall arrays :small :whole) (funcall arrays nil :whole)) 0)) (o 0) (block 0) (first nil))
    (setq h (sweep-mix h (funcall state :whole)) *sweep-stored* nil)
    (funcall arrays :small :hold)
    (funcall arrays nil :hold)
    (dotimes (i count)
      (when (>= setting *sweep-walks*)
        (sweep-walk (sweep-mix (- setting) i))
        (sweep-note-cond (sweep-cond-vals)))
      (setq *sweep-sum* 0 *sweep-order* 0 *sweep-events* nil *sweep-odd* nil *sweep-calls* nil *sweep-text-gap* nil)
      (let* ((args (sweep-tried (funcall at i))) (result (apply fn args)) (r (sweep-num result)) (odd *sweep-odd*)
             (s (progn (sweep-queue name) (funcall state))) (c (funcall arrays :small)) (all r))
        (when (and odd (not (member name *sweep-odds* :test #'string=)))
          (push name *sweep-odds*)
          (format t "odd ~A~%" name))
        (when *sweep-show*
          (when (= block (third *sweep-show*))
            (format t "at ~A ~D ~D~{ ~A~} = ~A events~{ ~A~} state ~{ ~A~}~%" name setting block (mapcar #'sweep-said args) (sweep-said result)
                    (reverse *sweep-events*) (funcall state :show))
            (sweep-dump :small)))
        (unless (and (= *sweep-order* 0) (= *sweep-sum* 0) (= s 0) (= c 0))
          (sweep-kept name)
          (setq all (sweep-mix (sweep-mix r *sweep-sum*) s) h (sweep-mix (sweep-mix h all) c) o (sweep-mix o *sweep-order*))
          (unless (= s 0) (funcall set)))
        (setq h (sweep-mix h r))
        (if first (unless (= first all) (setq *sweep-same* nil)) (setq first all)))
      (when (or (= (mod i 251) 250) (= i (1- count)))
        (setq h (sweep-mix h (funcall arrays)))
        (if *sweep-show*
            (when (= block (third *sweep-show*)) (sweep-dump nil))
            (format t "h ~A ~D ~D ~X ~X~%" name setting block h o))
        (setq block (1+ block) h 0 o 0)))
    (sweep-kept name t)
    (when *sweep-stored* (setq *sweep-same* nil))))
"""


class Function:
    """a function of the old text: its parameters (name, bits), which of them is the address, which are structures"""
    def __init__(self, name, params, body, structs):
        self.name, self.body = name, body
        self.params, self.at, self.instances, self.eights = [], None, {}, False
        self.within = {}  # an argument -> the one that has all its bits (--within)
        types = {}
        for m in re.finditer(r'\(type\s+(\([^()]*\)|[^\s()]+)((?:\s+[^\s()]+)+)\s*\)', body[:900]):
            for v in m.group(2).split():
                types.setdefault(v.lower(), m.group(1))
        for p in re.findall(r'\(([^\s()]+)[^()]*\)|([^\s()]+)', params):
            p = (p[0] or p[1]).lower()
            if p.startswith('&'):
                break
            if bare(types.get(p, '')) in structs:
                self.instances[len(self.params)] = bare(types[p])
            self.params.append((p, type_bits(types.get(p, ''))))
        # a size in bits: by its name, or because the body asks whether it is 8, 16 or 32
        self.in_bits = {p for p, _ in self.params if p in ('width', 'bits') or p in SIZE_NAMES and re.search(
            r'\((?:=|eql)\s+' + re.escape(p) + r'\s+(?:8|16|32)\)|\((?:e?case)\s+' + re.escape(p) + r'\s+\(\(?(?:8|16|32)\b', body)}
        # the address: the first parameter that has its name. Without one the first that is no value, no size and no structure, or
        # at least no structure: GUESSED, since a name says little (an index, a channel, the one byte of a port)
        rest = [k for k in range(len(self.params)) if k not in self.instances]
        for names in ([k for k in rest if self.params[k][0] in ADDRESS_NAMES], [k for k in rest if self.params[k][0] not in VALUE_NAMES | SIZE_NAMES],
                      rest):
            if names and self.at is None:
                self.at = names[0]
        # a command chip takes a byte and no address: each value of it
        self.guessed = not rest or self.params[self.at][0] not in ADDRESS_NAMES and any(self.params[k][0] not in VALUE_NAMES for k in rest)

    def has_eights(self, texts):
        """is an access of 8 bytes ever made: the value has 64 bits, the body asks for that size, or a caller names it?"""
        at = next((k for k, (p, _) in enumerate(self.params) if p in SIZE_NAMES), None)
        if at is None:
            return False
        size, eight = self.params[at][0], '64' if self.params[at][0] in self.in_bits else '8'
        word = r'\s+(?:[^\s()]+|\((?:[^()]|\([^()]*\))*\))'
        cases = [read_form(self.body, m.start())[0][2:] for m in re.finditer(rf'\(e?case\s+{re.escape(size)}\s', self.body)]
        return (any(bits == 64 for p, bits in self.params if p in VALUE_NAMES)
                or bool(re.search(rf'\((?:=|eql|<=)\s+{re.escape(size)}\s+{eight}\)', self.body))
                or any(eight in (c[0] if isinstance(c[0], list) else c[:1]) for clauses in cases for c in clauses if isinstance(c, list) and c)
                or any(re.search(rf'\((?:[^\s()]*:)?{re.escape(self.name)}(?:{word}){{{at}}}\s+{eight}[\s)]', t, re.I) for t in texts))

    def arguments(self, address_expr, width, aligned, given):
        """a Lisp list of the arguments of access I at address A, WIDTH the bits in the function's name or None"""
        out, width_hint, values = [], width or 32, 0
        # an address has another size under the next setting, and each size meets each of SWEEP-VALUE's four kinds
        turn = '(+ i setting (floor setting 4))'
        size = next((p for k, (p, _) in enumerate(self.params) if k != self.at and p in SIZE_NAMES), None)
        known = given.get(f'{bare(self.name)}.{size}')
        sizes = f'(ash {8 if size in self.in_bits else 1} (mod {turn} {4 if self.eights else 3}))'
        if known:
            sizes = limited(turn, known)
        in_bytes = f'(ash {sizes} -3)' if size in self.in_bits else sizes
        sized = aligned and size
        if sized:
            address_expr = f'(logand {address_expr} (- {in_bytes}))'
        elif aligned and width:
            address_expr = f'(logand {address_expr} {-(width // 8)})'
        for k, (p, bits) in enumerate(self.params):
            if k in self.instances:
                out.append(f'*sweep-a-{self.instances[k]}*')
            elif k == self.at:
                out.append(fitted(f'(logand {address_expr} {(1 << (bits or 32)) - 1})', bits))
            elif p in SIZE_NAMES:
                out.append(sizes)
            elif 'mask' in p:
                lanes = [m for m in (0xFF, 0xFFFF, 0xFFFFFFFF, 0xFF00, 0xFF0000, 0xFFFF0000, 0xFF000000, 0) if m >> (bits or 32) == 0]
                out.append(f'(aref #({" ".join(map(str, lanes))}) (mod {turn} {len(lanes)}))')
            elif p in VALUE_NAMES or bits is None or bits >= 8:
                value = f'(sweep-value {f"(+ i {37 * values})" if values else "i"} setting {bits or width_hint})'
                values += 1
                out.append(fitted(f'(ldb (byte (* 8 {in_bytes}) 0) {value})' if sized and p in VALUE_NAMES else value, bits))
            else:
                out.append(fitted(f'(mod i {min(1 << bits, 4)})', bits))
        by_name = {p: x if p == size else limited(x, given.get(f'{bare(self.name)}.{p}')) for x, (p, _) in zip(out, self.params)}
        return '(list ' + ' '.join(f'(logand {x} {by_name[self.within[p]]})' if p in self.within else x for p, x in by_name.items()) + ')'


# What may be known of a QUANTITY, by its kind and N. A quantity is a variable, a structure's slot or an array by its (accessor's)
# name, F.P the parameter P of the function F, or F() what the device function F answers. Each kind: when a Lisp form is outside,
# a number brought inside (None: the quantity's first value), a Lisp form brought inside, in words
KNOWN = {
    'bits': (lambda v, n: f'(/= 0 (logand {v} (lognot {n})))', lambda x, n: x & n, lambda form, n: f'(logand {form} {n})',
             lambda q, n: f'only the bits {n:X} of {q} are ever set'),
    'among': (lambda v, n: f"(not (member {v} '({' '.join(map(str, n))})))", lambda x, n: n[x % len(n)],
              lambda form, n: f'(aref #({" ".join(map(str, n))}) (mod {form} {len(n)}))',
              lambda q, n: f'{q} is ever one of {" ".join(f"{x:X}" for x in n)}'),
    'range': (lambda v, n: f'(not (and (<= {n[0]} {v} {n[-1]}) (= 0 (mod (- {v} {n[0]}) {n.step}))))', lambda x, n: n[x % len(n)],
              lambda form, n: f'(+ {n[0]} (* {n.step} (mod {form} {len(n)})))',
              lambda q, n: f'{q} is ever from {n[0]:X} to {n[-1]:X}' + (f', in steps of {n.step:X}' if n.step > 1 else '')),
    'below': (lambda v, n: f'(not (<= 0 {v} {n - 1}))', lambda x, n: x % n, lambda form, n: f'(mod {form} {n})',
              lambda q, n: f'{q} is below {n}'),
    'nonzero': (lambda v, n: f'(= {v} 0)', lambda x, n: x or 1, lambda form, n: f'(max 1 {form})', lambda q, n: f'{q} is never 0'),
    'first': (lambda v, n: 'nil', lambda x, n: None, lambda form, n: '0', lambda q, n: f'{q} keeps its first value')}
FIRST = ('first', None)


def as_option(q, given):
    """the option by which one takes GIVEN of the quantity Q as given from the start"""
    kind, n = given
    if kind in ('below', 'range'):
        n = range(n) if kind == 'below' else n
        return f"--among '{q}={n[0]:X}..{n[-1]:X}{f'/{n.step:X}' if n.step > 1 else ''}'"
    return {'bits': lambda: f"--stored '{q}={n:X}'", 'among': lambda: f"--among '{q}={','.join(f'{x:X}' for x in n)}'",
            'nonzero': lambda: f'({q} is never 0)', 'first': lambda: f"--fixed '{q}'"}[kind]()


def outside(v, given):
    return KNOWN[given[0]][0](v, given[1])


def within(value, given):
    return KNOWN[given[0]][1](value, given[1]) if given else value


def limited(form, given):
    return KNOWN[given[0]][2](form, given[1]) if given else form


def said(q, given):
    """what the output says of the quantity Q"""
    if q.endswith('()'):
        q = f'the answer of {q[:-2]}'
    elif '.' in q and q[0] != '*':
        q = f'{q.rsplit(".", 1)[1]} of {q.rsplit(".", 1)[0]}'
    return KNOWN[given[0]][3](q, given[1])


def quantity(v):
    """the name of a variable, of a slot (accessor instance) or of an array as a quantity"""
    if not v.startswith('('):
        return bare(v)
    parts = v[1:].split()
    if len(parts) >= 2 and parts[1].startswith('('):
        return f'{bare(parts[1][1:].rstrip(")"))}.{bare(parts[0])}'
    return bare(parts[0])


def elements_given(q, given):
    """what is known of single elements of the array Q: {index: ...}"""
    return {int(k[len(q) + 1:-1], 16): v for k, v in given.items() if k.startswith(q + '[')}


def answered(form, given, answer):
    if given == FIRST:
        return f"(progn {form} {'nil' if answer == ':truth' else 0})"
    return limited(form, given)


def made(instances):
    return [f"(defparameter {v} (if (fboundp '{make}) ({make})))" for v, make in instances.items()]


def program(package, functions, lists, settings, variables, places, arrays, stubs, watched, given, checked, only, constants, against, asks,
            aligned, instances, together, bits_of, holders, cond_places, until=None, alone=False):
    """what each side runs. UNTIL: of the one function in FUNCTIONS the settings up to this one, or this one ALONE"""
    walks = len(settings) - WALKS
    lines = [f'(in-package {package})', *made(instances), f'(defparameter *sweep-numbers* #({" ".join(map(str, constants))}))',
             f'(defparameter *sweep-asked* #({" ".join(map(str, against))}))', f'(defparameter *sweep-ordinary* {walks - 2 * len(against)})',
             f'(defparameter *sweep-walks* {walks})',
             f'(defparameter *sweep-full* {FULL})', LISP]
    for i, (token, answer) in enumerate(stubs):
        answers = answered(f"(sweep-call {i + 100} '{bare(token)} args {answer})", given.get(f'{bare(token)}()'), answer)
        lines.append(f"(when (fboundp '{token}) (setf (symbol-function '{token}) (lambda (&rest args) {answers})))")
    for k, (many, few) in enumerate(lists):
        lines.append(f'(defparameter *sweep-many-{k}* #({" ".join(map(str, many))}))')
        lines.append(f'(defparameter *sweep-few-{k}* #({" ".join(map(str, few))}))')
    for i, (where, names) in enumerate(watched):
        lines.append(f"(sweep-watch {i} :{where} '({' '.join(chr(34) + n + chr(34) for n in names[:4])}) {names[4]})")
    single = {a: elements_given(quantity(a), given) for a, _ in arrays}
    single_checked = {a: elements_given(quantity(a), checked) for a, _ in arrays}

    def mend(a):
        return ' (lambda (x) ' + ' '.join(f'(setf (aref x {i}) {limited(f"(aref x {i})", g)})' for i, g in single[a].items()) + ')' if single[a] else ''

    def element(a, k, whole, one, src=None, singles=None):
        """a form for the element K of A: WHOLE for what is known of all of them, or by its index ONE for what is known of it alone"""
        src = given if src is None else src
        singles = single if singles is None else singles
        rest = whole(src[quantity(a)]) if quantity(a) in src else whole(None)
        return f'(case {k} {" ".join(f"({i} {one(g)})" for i, g in singles[a].items())} (t {rest}))' if singles[a] else rest
    # each function begins with the same arrays, whatever the one before it stored: one side may lack that one
    lines.append(f"(dolist (k '({' '.join(map(str, sorted({0, until % 8}) if alone else range(8)))})) " + ' '.join(
        f'(sweep-pattern k {a} {zlib.crc32(a.encode())} (lambda (v) {limited(fitted(f"(ldb (byte {int(b)} 0) v)", b), given.get(quantity(a)))}){mend(a)})'
        for a, b in arrays if b and given.get(quantity(a)) != FIRST) + ' nil)')
    lines.append('(setq *sweep-objects* (remove nil (list ' + ' '.join(
        f"(when (and (boundp '{v}) {v} (not (integerp {v}))) (list {v} (sweep-mix 6 {zlib.crc32(bare(v).encode())})))" for v in holders) + ')))')
    # what is no number at the start (a structure, T or NIL) keeps its first value
    names = variables + places
    # and a number that is outside of what is taken as given is brought inside, those that go together as one
    def first(n):
        q = quantity(n)
        leader = together.get(q, q)
        group = [m for m in names if together.get(quantity(m), quantity(m)) == leader and quantity(m) in given]
        if not group or n not in group:
            return n
        lead = next((m for m in group if quantity(m) == leader), n)
        return (f'(if (and {" ".join(f"(integerp {m})" for m in group)} (or {" ".join(outside(m, given[quantity(m)]) for m in group)})) '
                f'{limited(lead, given[q])} {n})')
    lines.append('(defparameter *sweep-first* (vector ' + ' '.join(map(first, names)) + '))')
    for lo in range(0, max(1, len(names)), 12):
        part = [f'(setf {n} (or (and (integerp (aref *sweep-first* {lo + j})) (aref *sweep-set* {lo + j})) (aref *sweep-first* {lo + j})))'
                for j, n in enumerate(names[lo:lo + 12])]
        lines.append(f'(defun sweep-put-{lo // 12} () {" ".join(part)} nil)')
    # "not so" checks ONLY limits given by the user (CHECKED = stored), never limits inferred by the tool
    lines.append('(defun sweep-outside (&optional large) (append ' + ' '.join(
        f'(when (and (integerp {v}) {outside(v, checked[quantity(v)])}) (list "{quantity(v)}"))' for v in names if quantity(v) in checked)
        + ' ' + ' '.join(
        f'(when (and (arrayp {a}) (or large (<= (length {a}) 64)) (let ((k -1)) (some (lambda (v) (setq k (+ k 1)) '
        + element(a, 'k', lambda g: outside('v', g), lambda g: 'nil', checked, single_checked) + f') {a}))) (list "{quantity(a)}"))'
        for a, _ in arrays if quantity(a) in checked) + ' ' + ' '.join(
        f'(when (and (arrayp {a}) {outside(f"(aref {a} {i})", g)}) (list "{quantity(a)}[{i:x}]"))' for a in single_checked for i, g in single_checked[a].items()) + '))')
    cond_exprs = [f"(if (boundp '{expr}) {expr} :unbound)" if not expr.startswith('(') else expr for _, expr in cond_places]
    lines.append(f'(defun sweep-cond-vals () (vector {" ".join(cond_exprs)}))')
    parts = range((len(names) + 11) // 12)
    lines.append(f'(defun sweep-put () {" ".join(f"(sweep-put-{p})" for p in parts)} nil)')
    # what they are now, what is not as it was when the setting began, all of it, and in words
    lines.append(f'(setq *sweep-was* (make-array {len(names)}))')
    part = [range(lo, min(lo + 24, len(names))) for lo in range(0, len(names), 24)]
    for p, among in enumerate(part):
        lines.append(f'(defun sweep-note-{p} (was) {" ".join(f"(setf (aref was {i}) {names[i]})" for i in among)} nil)')
        lines.append(f'(defun sweep-moved-{p} (was h) '
                     + ' '.join(f'(unless (eql {names[i]} (aref was {i})) (setq h (sweep-mix (sweep-mix h {i}) (sweep-num {names[i]}))))' for i in among) + ' h)')
    moved = '0'
    for p in range(len(part)):
        moved = f'(sweep-moved-{p} *sweep-was* {moved})'
    lines.append(f"""(defun sweep-state (&optional how)
  (case how
    (:whole {' '.join(f'(sweep-note-{p} *sweep-was*)' for p in range(len(part)))}
            (let ((h 7)) (dotimes (i {len(names)}) (setq h (sweep-mix h (sweep-num (aref *sweep-was* i))))) h))
    (:show (list {' '.join(f'"{n}" (sweep-said {n})' for n in names)}))
    (t {moved})))""")
    lines.append(f'(setq *sweep-held* (make-array {len(arrays)} :initial-element nil))')
    lines.append('(defun sweep-arrays (&optional which how) (let ((h 0)) (case how '
                 + '(:whole ' + ' '.join(f'(when (arrayp {a}) (setq h (sweep-mix h (sweep-array {a} which))))' for a, _ in arrays) + ') '
                 + '(:hold ' + ' '.join(f'(when (and (arrayp {a}) (eq which (sweep-size (length {a})))) (setf (aref *sweep-held* {i}) (copy-seq {a})))'
                                        for i, (a, _) in enumerate(arrays)) + ') '
                 + '(t ' + ' '.join(f'(when (arrayp {a}) (setq h (sweep-changed h {i} {a} which)))' for i, (a, _) in enumerate(arrays)) + ')) h))')
    # what a walk changes: a variable with those that go with it, or an element of an array
    changers, changed = [], []
    for n in names:
        q = quantity(n)
        if together.get(q, q) != q or given.get(q) == FIRST:
            continue
        here = []
        changed.append({q})
        for i, m in enumerate(names):
            if together.get(quantity(m), quantity(m)) == q:
                changed[-1].add(quantity(m))
                known, b = given.get(quantity(m)), bits_of[m]
                v = limited(fitted('v', b), known)
                if known and known[0] == 'below':  # the last one often: one more would be past the end
                    v = f'(if (< (mod (ash h -40) 4) 1) {known[1] - 1} {v})'
                here.append(f'(when (integerp (aref *sweep-first* {i})) (setf {m} {v} (aref *sweep-set* {i}) {m} (aref *sweep-was* {i}) {m}))')
        changers.append(f'(lambda (h) (let ((v (sweep-walk-number h {int(bits_of[n])}))) {" ".join(here)}))')
    for i, (a, b) in enumerate(arrays):
        if b and given.get(quantity(a)) != FIRST:
            v = f"(let ((v {fitted(f'(sweep-walk-number h {int(b)})', b)})) {element(a, 'k', lambda g: limited('v', g), lambda g: limited('v', g))})"
            changed.append({quantity(a)})
            changers.append(f'(lambda (h) (let ((was (aref *sweep-held* {i}))) (when (and was (> (length was) 0)) (let ((k (mod (ash h -20) (length was)))) '
                            f'(setf (aref {a} k) {v} (aref was k) (aref {a} k))))))')
    lines.append(f'(setq *sweep-changers* (vector {" ".join(changers)}))')
    lines.append('(defun sweep-dump (which) ' + ' '.join(f'(sweep-dump-array "{a}" {a} which)' for a, _ in arrays) + ' nil)')
    lines.append('(defparameter *sweep-settings* (vector ' + ' '.join(
        'nil' if s is None else '(vector ' + ' '.join('nil' if x is None else str(x) for x in s) + ')' for s in settings) + '))')
    unasked = {i for i, c in enumerate(changed) if not any(c & asked for asked, _ in asks.values())}
    for f in functions:
        of_it = {i for i, c in enumerate(changed) if c & asks[f.name][0]}
        near = sorted(of_it | unasked) if of_it else range(len(changers))
        m = re.search(r'(8|16|32|64|128)$', f.name)
        call = f"(symbol-function '{f.name})"
        if bare(f.name) in REC_FETCH:
            call = f'(lambda (a) {REC_FETCH[bare(f.name)]})'
        elif f.name.lower() in only:
            call = f"(lambda (&rest args) (if ({only[f.name.lower()]} (first args)) (apply '{f.name} args) 0))"
        args = f.arguments('(aref at i)', int(m.group(1)) if m else None, aligned, given)
        lines.append(f"""(when (fboundp '{f.name})
  (sweep-fill 0)
  (setq *sweep-same* t *sweep-filled* (sweep-arrays t :whole) *sweep-strings* nil))
(if (fboundp '{f.name})
  (dolist (setting '({' '.join(map(str, [until] if alone else range(len(settings) if until is None else until + 1)))}))
    (when (or (null *sweep-show*) (and (string= (first *sweep-show*) "{f.name}") (= (second *sweep-show*) setting)))
      (setq *sweep-near* #({" ".join(map(str, near))}) *sweep-against* #({" ".join(map(str, asks[f.name][1]))}))
      (setq *sweep-setting* setting *sweep-turn* setting *sweep-set* (copy-seq (or (aref *sweep-settings* setting) *sweep-first*)))
      (unless *sweep-show* (format t "in {f.name} ~D~%" setting) (finish-output)) ; a side that stops or hangs says where
      (let ((at (cond ((>= setting *sweep-walks*) (sweep-walk-places *sweep-many-{f.addresses}* *sweep-few-{f.addresses}* {STEPS} setting))
                      ((< setting {FULL}) *sweep-many-{f.addresses}*)
                      (t *sweep-few-{f.addresses}*))))
        (sweep-run "{f.name}" {call} setting #'sweep-put #'sweep-state #'sweep-arrays
                   (length at) (lambda (i) {args}))))
    (when (and (null *sweep-show*) (= setting {len(settings) - 1}))
      (format t "h {f.name} ~D large ~X 0~%" setting (sweep-arrays t :whole))
      (dolist (s (reverse *sweep-strings*)) (format t "msg {f.name} ~S~%" s))
      (when (and *sweep-same* (= *sweep-filled* (sweep-arrays t :whole))) (format t "same {f.name}~%"))))
  (format t "gone {f.name}~%"))""")
    if until is None and cond_places:
        labels = ' '.join(f'"{lbl}"' for lbl, _ in cond_places)
        lines.append(f"""(when (and (null *sweep-show*) *sweep-cfirst*)
  (let ((labels #({labels})))
    (dotimes (i (length labels))
      (unless (or (aref *sweep-cmoved* i) (eq (aref *sweep-cfirst* i) :unbound))
        (format t "const ~A ~A~%" (aref labels i) (sweep-said (aref *sweep-cfirst* i)))))))""")
    return '\n'.join(lines) + '\n'


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('machine')
    ap.add_argument('--ctil', required=True, type=Path)
    ap.add_argument('--root', type=Path, default=ROOT)
    ap.add_argument('--base', default='origin/main', help='the revision with the hand-written decode')
    ap.add_argument('--file', action='append', default=[], help='an old file with a decode (default: the changed ones with BY HAND)')
    ap.add_argument('--fn', action='append', default=[], help='only this function')
    ap.add_argument('--bits', type=int, help='the width of the address (default: the largest :bits of the new text, or 32)')
    ap.add_argument('--settings', type=int, default=48)
    ap.add_argument('--any-order', action='store_true', help='the same events in another order are no difference')
    ap.add_argument('--stored', action='append', default=[], metavar='VAR=HEX', help='the bits of a variable that are ever set')
    ap.add_argument('--among', action='append', default=[], metavar='VAR=HEX,HEX',
                    help='the only values that a variable ever has; A,B=1:2,3:4 the only pairs')
    ap.add_argument('--within', action='append', default=[], metavar='FN.V=MASK', help='the argument V has only bits that the argument MASK has')
    ap.add_argument('--only', action='append', default=[], metavar='FN=PREDICATE', help='FN only where PREDICATE holds of the address')
    ap.add_argument('--fixed', action='append', default=[], metavar='NAME',
                    help='a variable or slot that the decode asks for and the sweep cannot vary: taken as given')
    ap.add_argument('--aligned', action='store_true',
                    help='an access of 2 or 4 bytes only at an address aligned to it, and with a value of its size: see the callers')
    ap.add_argument('--timeout', type=int, default=120, help='a side that writes nothing for so many seconds hangs')
    ap.add_argument('--keep', type=Path, help='a folder for the two programs')
    ap.add_argument('--mode', choices=('hle', 'mle', 'lle'), help="the machine's files in this mode (XSPE_MODE), not in its own default")
    ap.add_argument('--window', action='append', default=[], metavar='BASE:SIZE[:STEP]',
                    help='each address of a window too, in hex: for registers whose addresses no text has whole')
    ap.add_argument('--lisp', type=Path, nargs='+', help="these files, in the order they load, in place of MACHINE's")
    ap.add_argument('--was', type=Path, help='the old version of the one --file, in place of the one at --base; '
                    'the other files are as they are now on both sides')
    argv = sys.argv[1:]
    machine = ap.parse_known_args(argv)[0].machine
    args = ap.parse_args([*argv, *GIVEN.get(machine, [])] if '--lisp' not in argv else argv)
    if args.was and len(args.file) != 1:
        ap.error(f'--was is the old version of one --file, and there are {len(args.file)}')
    root = args.root.resolve()
    if not args.ctil.is_file():
        print(f'access-sweep: no ctil at {args.ctil}', file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix='access-sweep-') as tmp, \
            sweep_side.Sides(args.ctil, root / 'tools/ctil/lisp/prelude.lisp', args.timeout) as sides:
        work = args.keep.resolve() if args.keep else Path(tmp)
        work.mkdir(parents=True, exist_ok=True)
        files = [str((root / f).resolve()) for f in args.lisp or ()] or machine_files(root, args.machine, args.mode, work)
        base = (git('merge-base', args.base, 'HEAD', cwd=root) or args.base).strip()
        changed = (git('diff', '--name-only', base, '--', 'src', cwd=root) or '').split()
        inside = {str(Path(f).relative_to(root)): f for f in files if Path(f).is_relative_to(root)}
        # the old side: the machine as it was at BASE, its own src/core and list of files too; with --was or --lisp the files of the new one
        tree = None if args.was or args.lisp else tree_of(root, base, work / 'base').resolve()
        old_text = {}
        for f in args.file if args.was else dict.fromkeys(changed + args.file):
            if f in inside:
                text = (args.was.read_text(encoding='utf-8') if args.was else git('show', f'{base}:{f}', cwd=root) if not tree else
                        (tree / f).read_text(encoding='utf-8') if (tree / f).is_file() else None)
                if text is not None:
                    old_text[f] = text
        decoded = args.file or [f for f, t in old_text.items() if 'BY HAND (' in t and not f.startswith('src/core/')]
        for f in decoded:
            if not (root / f).is_file():
                print(f'access-sweep: there is no file {f}', file=sys.stderr)
                return 2
            if f not in old_text:
                m = None if f in inside or args.lisp else loading_mode(root, args.machine, args.mode, f, work)
                print(f'access-sweep: {f} ' + (f'is new since {base[:9]}' if f in inside else f'is no file that {args.machine} loads as '
                                               f'{args.mode or "its first mode"}, interpreted: '
                                               + (f'--mode {m} loads it' if m else '--lisp names the files')), file=sys.stderr)
                return 2
        if not decoded:
            print(f'access-sweep: no changed file of {args.machine} with a BY HAND tag at {base[:9]} (changed: {" ".join(old_text) or "none"}): '
                  '--file names one', file=sys.stderr)
            return 2

        olds = [without_comments(old_text[f]) for f in decoded]
        news = [without_comments(Path(inside[f]).read_text(encoding='utf-8')) for f in decoded]
        old, new = '\n'.join(olds), '\n'.join(news)
        package = re.search(r'\(in-package\s+([^\s()]+)\)', old).group(1)
        machine_texts = {f: without_comments(Path(p).read_text(encoding='utf-8'))
                         for f, p in inside.items() if not f.startswith(('src/core/', 'src/lib/'))}

        new_files = [str(f) for f in files]
        old_files = machine_files(root, args.machine, args.mode, work / 'base-list', tree) if tree else []
        old_decoded_paths = []
        for f in () if tree else files:
            rel = str(Path(f).relative_to(root)) if Path(f).is_relative_to(root) else None
            if rel in old_text:
                p = work / 'old' / rel
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(old_text[rel], encoding='utf-8')
                old_files.append(str(p))
                if rel in decoded:
                    old_decoded_paths.append(str(p))
            else:
                old_files.append(str(f))
        if tree:
            old_decoded_paths = [str(tree / f) for f in decoded]
        new_decoded_paths = [inside[f] for f in decoded]

        def loaded(files):
            """the side of FILES, which its programs run on"""
            return sides.of(files, work)

        def both(files, program_text, tag, progress=None):
            with concurrent.futures.ThreadPoolExecutor(2) as pool:
                a, b = (pool.submit(loaded(side).run, program_text, work / f'{tag}-{which}.lisp', args.timeout, progress)
                        for side, which in zip(files, ('old', 'new')))
                return a.result(), b.result()

        # expand top-level macro forms (defbusmap, define-device-access, user macros) so --fn and own-function
        # detection see every function the swept file defines
        old_exp, new_exp = '', ''
        want_exp_old, want_exp_new = has_top_macros(old), has_top_macros(new)
        if want_exp_old or want_exp_new:
            with concurrent.futures.ThreadPoolExecutor(2) as pool:
                fo = pool.submit(expand_file_defuns, loaded(old_files), old_decoded_paths, work, 'old', args.timeout) if want_exp_old else None
                fn_exp = pool.submit(expand_file_defuns, loaded(new_files), new_decoded_paths, work, 'new', args.timeout) if want_exp_new else None
                if fo:
                    res, why, ec = fo.result()
                    if ec:
                        if undef := re.search(r'undefined function\s+([^\s:()]+)', why, re.I):
                            print(f'access-sweep: the old side does not define {undef.group(1)}\n{why[-600:]}', file=sys.stderr)
                        else:
                            print(f'access-sweep: the old files do not load:\n{why[-2000:]}', file=sys.stderr)
                        return 2
                    old_exp = res or ''
                if fn_exp:
                    res, why, ec = fn_exp.result()
                    if ec:
                        print(f'access-sweep: the new files do not load:\n{why[-2000:]}', file=sys.stderr)
                        return 2
                    new_exp = res or ''
        old_with_exp = old + ('\n' + old_exp if old_exp else '')
        new_with_exp = new + ('\n' + new_exp if new_exp else '')

        readers = Readers([*olds, *([old_exp] if old_exp else []), *machine_texts.values()])  # a DEFDEVICE makes the structure that the old text has
        functions, left, seen_fn = [], [], set()
        fn_wanted = {x.lower() for x in args.fn}
        fn_wanted_bare = {bare(x) for x in args.fn}
        for src_text in (old, old_exp):
            for m in DEFUN.finditer(src_text):
                name = m.group(1)
                if bare(name) in seen_fn:
                    continue
                seen_fn.add(bare(name))
                body_end = read_form(src_text, src_text.lower().index('(defun', m.start()))[1]
                f = Function(name, m.group(2), src_text[m.end():body_end], readers.structs)
                if args.fn:
                    if f.name.lower() in fn_wanted or bare(f.name) in fn_wanted_bare:
                        functions.append(f)
                elif ACCESS.search(f.name) and f.params:
                    (left if f.guessed and not f.instances else functions).append(f)
        functions = functions or left  # a guess at what the address is, where there is nothing else
        if not functions:
            all_names = list(dict.fromkeys(m.group(1) for t in (old, old_exp) for m in DEFUN.finditer(t)))
            print(f'access-sweep: no access function in {" ".join(decoded)}, --fn NAME takes any: '
                  + ' '.join(all_names), file=sys.stderr)
            return 2

        # what the old text calls and another file of the machine defines answers from the call itself
        pkg_clean = package.lstrip(':#').lower()
        def fn_pkg(name):
            return name.split(':', 1)[0].lower() if ':' in name else pkg_clean
        def norm_body(s):
            seen_g = {}
            return re.sub(r'#:[A-Za-z0-9_+-]+', lambda m: seen_g.setdefault(m.group(0), f'#:G{len(seen_g)}'), ' '.join(s.split()))
        own, own_new = ({bare(m.group(1)): norm_body(t[m.end():read_form(t, t.lower().index('(defun', m.start()))[1]]) for m in DEFUN.finditer(t)}
                        for t in (old_with_exp, new_with_exp))
        own_pkgs = {(fn_pkg(m.group(1)), bare(m.group(1))) for t in (old_with_exp, new_with_exp) for m in DEFUN.finditer(t)}
        elsewhere, elsewhere_pkgs, macros, templates = {}, set(), {}, {}
        for f, t in [*((f, without_comments(t)) for f, t in old_text.items() if not f.startswith('src/core/')), *machine_texts.items()]:
            if f not in decoded:
                mp = re.search(r'\(in-package\s+[:#]*([^\s()]+)\)', t, re.I)
                fpkg = mp.group(1).lower() if mp else 'cl-user'
                for m in DEFUN.finditer(t):
                    b = bare(m.group(1))
                    elsewhere[b] = t[m.end():].split('\n(', 1)[0]
                    elsewhere_pkgs.add((m.group(1).split(':', 1)[0].lower() if ':' in m.group(1) else fpkg, b))
                macros.update((bare(m.group(1)), t[m.end():].split('\n(', 1)[0])
                              for m in re.finditer(r'^[ \t]*\(defmacro\s+([^\s()]+)', t, re.M))
                for name, part in macro_templates(t):
                    templates.setdefault(name, []).append(part)
        both_texts = old_with_exp + '\n' + new_with_exp
        for f in functions:
            f.eights = f.has_eights([both_texts, *machine_texts.values()])
        elements = {}
        lib_texts = [without_comments(Path(p).read_text(encoding='utf-8')) for f, p in inside.items() if f.startswith('src/lib/')]
        types = declared_types(list(machine_texts.values()) + lib_texts + olds + news, elements)
        local_defs = {bare(v) for v in re.findall(r'\(def(?:parameter|var|global)\s+(\*[^\s()]+\*)', both_texts, re.I)}
        named = {}
        for v in sorted(set(VAR_RE.findall(both_texts))):
            k = bare(v)
            if k not in named or (':' not in v and k in local_defs):
                named[k] = v.lower() if ':' not in v else v
        places = {}
        for acc, g in re.findall(r'\(([^\s()]+)\s+((?:[\w.-]+::?)?\*[^\s()]+\*)\)', both_texts):
            if bare(acc) in elsewhere or bare(acc) in own or f'*{bare(acc)}*' == bare(g):  # (let ((cpu *cpu*)) is no field
                continue
            if bare(g) == '*cpu*':
                places[f'({acc} {g})'] = None
            elif (readers.slots.get(bare(acc)) or (0, 0))[1]:
                places[f'({acc} {g})'] = readers.slots[bare(acc)][1]
        fixed = set()
        (slots_old, asked_old, against_old), (slots_new, asked_new, against_new) = (
            asked_by(t, [f.name for f in functions], readers.slots) for t in (old_with_exp, new_with_exp))
        for acc, g in sorted(slots_old | slots_new, key=str):
            slot_bits = readers.slots[bare(acc)][1]
            if not g or not slot_bits:
                fixed.add(bare(acc))
                continue
            same = [p for p in places if bare(p[1:].split()[0]) == bare(acc) and p[:-1].split()[1].lower() == g]
            for p in same or [f'({acc} {g})']:
                places[p] = slot_bits

        def called(text):
            """what TEXT calls, and the macros of other files that it uses"""
            heads, within = dict.fromkeys(re.findall(r'\(([^\s()\'`,#"]+)', text)), []
            for h in heads:
                within += [bare(h)] if bare(h) in macros and bare(h) not in own else []
            for h in within:  # what a macro of another file calls is called here; ,(f x) in it is called while it is expanded
                more = [bare(x) for x in re.findall(r'(?<![,@])\(([^\s()\'`,#"]+)', macros[h])]
                within += [x for x in dict.fromkeys(more) if x in macros and x not in within]
                heads.update((x, None) for x in more if x in elsewhere and x not in map(bare, list(heads)))
            return heads, within
        (heads, within_macros), (heads_new, within_new) = called(old_with_exp), called(new_with_exp)
        # what a macro of another file names in the code that it leaves is the text's own: (d-chcr 3) is an element of *IO*
        in_macros = set()
        for package_of, template in (part for h in dict.fromkeys(within_macros + within_new) for part in templates.get(h, ())):
            for v in re.findall(r"(?<![\w:,@'])\*[^\s()'`,\"]+\*", template):
                in_macros.add(bare(v))
                named.setdefault(bare(v), f'{package_of}::{bare(v)}')
            for acc, g in re.findall(r"(?<![,@'])\(([^\s()',]+)\s+(\*[^\s()]+\*)\)", template):
                slot_bits = (readers.slots.get(bare(acc)) or (0, 0))[1]
                if slot_bits and not any(bare(p[1:].split()[0]) == bare(acc) and bare(p[:-1].split()[1]) == bare(g) for p in places):
                    places[f'({readers.slots[bare(acc)][0]}::{bare(acc)} {package_of}::{bare(g)})'] = slot_bits
        # the functions of the baseline device (DEV-STORE and its like) touch their device alone, which is compared: they run as they are
        makers = {bare(v): bare(s) for t in [both_texts, *machine_texts.values()]
                  for v, s in re.findall(r'\(def(?:parameter|var|global)\s+(\*[^\s()]+\*)\s+\((?:[^\s()]*:)?make-([^\s()]+)', t)}
        for acc, g in re.findall(r'\(([^\s()]+)\s+((?:[\w.-]+::?)?\*[^\s()]+\*)\)', both_texts):  # a slot that no text has: it keeps its first value
            of = readers.structs.get(makers.get(bare(g), ''))
            if of and of[1] and bare(acc).startswith(of[1].lower()) and not any(bare(acc) in d for d in (readers.slots, elsewhere, own, macros)):
                fixed.add(bare(acc))
        devices = [v for k, v in named.items() if readers.has_dev(makers.get(bare(k), ''))]
        baseline = {bare(m.group(1)) for f, t in machine_texts.items() if f == BASELINE for m in DEFUN.finditer(t)
                    if (devices or any(readers.has_dev(s) for f in functions for s in f.instances.values()))
                    and re.search(r'\(type\s+dev\s', t[m.end():].split('\n(', 1)[0])} - set(own)
        redefined = sorted({b for p, b in own_pkgs & elsewhere_pkgs
                            if b in map(bare, heads) or b in map(bare, heads_new) or b in {bare(f.name) for f in functions}})
        stubs, live, seen = [], [], set()

        def answer_of(b):
            """what the device function B answers: all the bits that it may have"""
            named_bits = re.search(r'(16|32|64)$', b)
            whole = Function(b, readers.params.get(b, ''), elsewhere[b], readers.structs)
            sized = next((k for k, (p, _) in enumerate(whole.params) if p in SIZE_NAMES and p != 'len'), None)
            if b.endswith('-p'):  # a predicate gives 1 and 0 or T and NIL: its body says which
                return '1' if re.search(r'\b1\s+0\)', elsewhere[b]) else ':truth'
            answer = f'#x{(1 << (int(named_bits.group(1)) if named_bits else max(8, readers.answers(b, types, elements)))) - 1:X}'
            if sized is None or named_bits:
                return answer  # a reader of several widths answers as many bits as it is asked for
            return f"(sweep-sized (nth {sized} args) {'t' if whole.params[sized][0] in whole.in_bits else 'nil'} {answer})"

        for h in heads:
            b = bare(h)
            if b not in elsewhere or b in own or b in seen or b in WATCHING:
                continue
            seen.add(b)
            if b in baseline:
                live.append(b)
                continue
            reads = readers.reads(b)
            calls = [c.split() for c in re.findall(r'\((?:[^\s()]*:)?' + re.escape(b) + r'((?:\s+[^\s()]+)*)\s*\)', both_texts)]
            plain = len(calls) == len(re.findall(r'\((?:[^\s()]*:)?' + re.escape(b) + r'(?=[\s)])', both_texts)) and all(
                re.fullmatch(r'\*.+\*', a) for c in calls for a in c)
            # what reads nothing at all is a formula of its arguments, if it uses any: the number of a register's place
            formula = reads and not any(reads) and re.search(r'\((?:[^\s()]*:)?' + re.escape(b) + r'\s+[^\s)]', both_texts)
            if reads and (reads[2] or formula or (plain and (reads[0] or reads[1]))):
                live.append(b)
                for package_of, v in reads[0]:
                    named.setdefault(bare(v), f'{package_of}::{bare(v)}')
                for slot in reads[1]:
                    package_of, slot_bits = readers.slots[slot]
                    if not slot_bits:
                        fixed.add(slot)
                    for g in {a for c in calls for a in c} if slot_bits and not reads[2] else ():
                        if not any(bare(p[1:].split()[0]) == slot and p[:-1].split()[1] == g for p in places):
                            places[f'({package_of}::{slot} {g})'] = slot_bits
                continue
            stubs.append((h, answer_of(b)))
        # what only the new text calls. One that only reads runs as it is, and what it reads is varied; so does one that the change has written,
        # as a part of the new text. Any other is an event that the old side has not, a name without a parenthesis in a table's line too
        written = ({bare(m.group(1)) for f in changed for m in DEFUN.finditer(machine_texts.get(f, ''))}
                   - {bare(m.group(1)) for x in old_text.values() for m in DEFUN.finditer(x)})
        readers.events = {bare(h) for h, _ in stubs}
        todo = [*((h, True) for h in heads_new), *((h, False) for h in dict.fromkeys(re.findall(r'[^\s()\'`,#"]+', new)))]
        for h, head in todo:
            b = bare(h)
            if b not in elsewhere or b in own or b in own_new or b in seen or b in WATCHING or b in baseline:
                continue
            reads = readers.reads(b)
            if reads is None and b not in written:
                stubs.append((h, answer_of(b)))
            elif head:
                live.append(b)
            else:
                continue
            seen.add(b)
            if reads is None and b in written:
                todo += [(x, True) for x in called(elsewhere[b])[0]]
                named.update((bare(v), f'{readers.functions[b][0]}::{bare(v)}')
                             for v in re.findall(r'(?<![\w:])\*[^\s()\'`,"]+\*', elsewhere[b]) if bare(v) not in named)
            if reads is None:
                continue
            named.update((bare(v), f'{package_of}::{bare(v)}') for package_of, v in reads[0] if bare(v) not in named)
            fixed |= {slot for slot in reads[1] if not any(bare(p[1:].split()[0]) == slot for p in places)}
        watched = watches([*olds, *machine_texts.values()])
        for k in [k for k in named if any(bare(k) in names[:4] for _, names in watched)]:
            del named[k]
        variables = [v for k, v in named.items() if types.get(k)]
        # a structure is varied slot by slot (PLACES)
        structures = {v for v, s in makers.items() if s != 'array'}
        fixed |= (asked_old | asked_new | in_macros) - {bare(k) for k in types} - structures - {'*cpu*'} - {n for _, names in watched for n in names[:4]}
        # an array; a table that the text writes out and nobody stores into is what it is
        arrays = [(v, elements.get(k)) for k, v in named.items() if k in types and types[k] is None
                  and not constant_table(v, [both_texts, *machine_texts.values()])]
        for v in devices:  # the storage of a device in a variable, or a struct holding dev slots
            s = makers.get(bare(v), '')
            if 'dev' in readers.above(s):
                package_of, prefix, _, _, own_slots = readers.structs['dev']
                for slot, kind in own_slots:
                    if element_bits(kind):
                        arrays.append((f'({package_of}::{prefix}{slot} {v})', element_bits(kind)))
                    elif type_bits(kind):
                        places.setdefault(f'({package_of}::{prefix}{slot} {v})', type_bits(kind))
                    fixed.discard(bare(prefix + slot))
            elif s in readers.structs:
                scalars, of_arrays = readers.places(s, v, {bare(w) for w in re.findall(r'\(([^\s()\'`,#"]+)', both_texts)})
                for p, b in scalars.items():
                    places.setdefault(p, b)
                for p, b in of_arrays.items():
                    if all(a != p for a, _ in arrays):
                        arrays.append((p, b))
                for p in [*scalars, *of_arrays]:
                    parts = p[1:].split()
                    fixed.discard(bare(parts[0]))
                    if len(parts) >= 2 and parts[1].startswith('('):
                        fixed.discard(bare(parts[1][1:]))
        # the structures that the functions take, one of each: its slots are varied, its arrays filled
        instances = {}
        words = {bare(w) for w in re.findall(r'\(([^\s()\'`,#"]+)', both_texts)}
        for s in dict.fromkeys(s for f in functions for s in f.instances.values()):
            instances[f'*sweep-a-{s}*'] = readers.structs[s][2]
            scalars, of_arrays = readers.places(s, f'*sweep-a-{s}*', words)
            places.update(scalars)
            arrays += of_arrays.items()
            done = {bare(p[1:].split()[0]) for p in [*scalars, *of_arrays]}
            done |= {bare(p[1:].split()[1][1:]) for p in [*scalars, *of_arrays] if len(p[1:].split()) >= 2 and p[1:].split()[1].startswith('(')}
            own_name = readers.structs[s][1]  # a slot of an included structure goes by either's accessor
            fixed -= done | {bare(readers.structs[a][1] + slot) for a in readers.above(s) for slot, _ in readers.structs[a][4]
                             if bare(own_name + slot) in done}
        place_bits, places = list(places.values()), list(places)
        windows = [a for w in args.window for base, size, step in [[int(x, 16) for x in [*w.split(':'), '4'][:3]]]
                   for a in range(base, base + size, step)]
        # without a map: a device's window, and as much again
        sizes = [n for m in re.findall(r'\(defdevice\s[^()]*?:size\s+(\S+?)[\s)]', new) for n in numbers(f' {m} ')]
        bits = args.bits or max([int(b) for b in re.findall(r':bits\s+(\d+)', new)] or [min(32, max(sizes).bit_length()) if sizes else 32])
        rnd = random.Random(zlib.crc32(args.machine.encode()))
        # a function's own width: its parameter's type, and its map's :bits where the new text has them
        widths = {}
        for m in re.finditer(r'\(defbusmap\s+([^\s()]+)\s+\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)', new):
            own_bits = re.match(r'\(defbusmap\s+\S+\s+\((?:[^()]*\s)?:bits\s+(\d+)', m.group(0))
            widths[m.group(1).lower()] = int(own_bits.group(1)) if own_bits else 32
            for cpu, how in re.findall(r'\(([^\s()]+::?[^\s()]+)([^()]*)\)', m.group(0)):
                narrow = re.search(r':bits\s+(\d+)', how)
                widths[cpu.lower()] = int(narrow.group(1)) if narrow else widths[m.group(1).lower()]
        lists, known = [], {}
        for f in functions:
            wide = (f.params[f.at][1] or 32) if f.at is not None else 8
            stem = re.sub(r'-(read|write|peek|fetch)\d+$', '', f.name.lower())
            key = (min(wide, args.bits or widths.get(stem, bits)), wide)
            if key not in known:
                known[key] = len(lists)
                lists.append([sorted({*addrs, *(a for a in windows if a < 1 << key[1])}) for addrs in addresses(*key, old_with_exp, new_with_exp, rnd)])
            f.addresses = known[key]
        # without a map, detect functions whose address comparisons reach beyond :size
        beyond_size = {}
        if not widths and not args.bits and sizes:
            own_forms = {**definitions(old_with_exp)[0], **definitions(new_with_exp)[0]}
            win_set = set(windows)
            for f in functions:
                wide = (f.params[f.at][1] or 32) if f.at is not None else 8
                lim = 1 << min(wide, bits)
                if lim < (1 << wide):
                    extra = [a for a in addr_beyond_size(f, both_texts, lim, wide, own_forms) if a not in win_set]
                    if extra:
                        lo = min(extra) & ~0xFF
                        hi = max(extra)
                        span = max(0x100, ((hi - lo) + 0x100) & ~0xFF)
                        beyond_size[f.name] = (max(sizes), hi, wide, lo, span)
        stored = {bare(v): ('bits', int(m, 16)) for v, m in (x.split('=', 1) for x in args.stored)}
        together = {}
        for names, m in (x.split('=', 1) for x in args.among):
            names = [bare(v) for v in names.split(',')]
            a_range = re.fullmatch(r'([0-9A-Fa-f]+)\.\.([0-9A-Fa-f]+)(?:/([0-9A-Fa-f]+))?', m)
            if a_range and len(names) == 1:
                first, last, step = (int(x or '1', 16) for x in a_range.groups())
                stored[names[0]] = ('range', range(first, last + 1, step))
                continue
            rows = [tuple(int(x, 16) for x in row.split(':')) for row in m.split(',')]
            if any(len(row) != len(names) for row in rows):
                print(f'access-sweep: --among {",".join(names)}={m}: {len(names)} names want {len(names)} numbers with : between', file=sys.stderr)
                return 2
            apart = [v for v in names if v not in map(quantity, [*variables, *places])] if len(names) > 1 else []
            if apart:
                print(f'access-sweep: --among {",".join(names)}={m}: {apart[0]} is no variable or slot, and only these are kept together '
                      '(--within F.V=MASK: a value cut to its lanes)', file=sys.stderr)
                return 2
            stored.update((v, ('among', column)) for v, column in zip(names, zip(*rows)))
            together.update((v, names[0]) for v in names[1:])
        for v in variables:
            if bare(v) in GIVEN_CHIPS:
                stored.setdefault(bare(v), ('bits', GIVEN_CHIPS[bare(v)]))
        only = {f.lower(): p for f, p in (x.split('=', 1) for x in args.only)}
        known = {*map(quantity, [*variables, *places, *(a for a, _ in arrays)]), *(f'{bare(token)}()' for token, _ in stubs),
                 *(f'{bare(f.name)}.{p}' for f in functions for p, _ in f.params)}
        # --fixed holds a variable, slot, array or device answer at its first value
        fixed_by_user = set()
        for v in args.fixed:
            q = bare(v)
            if q in known and q not in stored:
                stored[q] = FIRST
                fixed_by_user.add(q)
            for k in known:
                if k.startswith(q + '.') and k not in stored:
                    stored[k] = FIRST
                    fixed_by_user.add(k)
        for x in [x.split('=', 1)[0] for x in GIVEN.get(args.machine, [])[1::2]]:  # the machine's, of whatever file
            if x not in known:
                stored.pop(x, None)
        for x, mask in (x.split('=', 1) for x in args.within):
            name, _, p = x.lower().rpartition('.')
            of = [f for f in functions if (not name or bare(f.name) == bare(name)) and {p, mask.lower()} <= {q for q, _ in f.params}]
            if not of or p == mask.lower():
                print(f'access-sweep: --within {x}={mask}: no function of this sweep has these two arguments', file=sys.stderr)
                return 2
            for f in of:
                f.within[p] = mask.lower()
        for x in [v for v in stored if v not in known and not re.fullmatch(r'(.+)\[[0-9a-f]+\]', v)
                  or '[' in v and v.split('[')[0] not in map(quantity, [a for a, _ in arrays])] + [f for f in only if f not in [g.name.lower() for g in functions]]:
            print(f'access-sweep: {x} is no variable, slot, parameter (F.P), answer (F()) or function of this sweep', file=sys.stderr)
            return 2
        # a variable that is an array's index as it stands: only where the old side does not run without its limit
        below = {}
        texts = [both_texts, *machine_texts.values()]
        for a, v in dict.fromkeys(x for t in texts for x in re.findall(r'\(aref\s+(\*[^\s()]+\*)\s+(\*[^\s()]+\*)\)', t)):
            length = array_length(a, texts) if v.lower() in named else None
            if length and types.get(v.lower()) and v.lower() not in stored and length < 1 << types[v.lower()]:
                below[v.lower()] = min(length, below.get(v.lower(), length))
        constants = sorted(n for n in numbers(both_texts) if n < 1 << 64) or [0]

        def has_check(v):
            if not v.startswith('('):
                return f"(boundp '{v})"
            parts = v[1:].split()
            if len(parts) >= 2 and parts[1].startswith('('):
                return f"(and (fboundp '{parts[0]}) (fboundp '{parts[1][1:].rstrip(')')}))"
            return f"(fboundp '{parts[0]})"

        # what only one side has (a register that DEFDEVICE makes, a slot that is two now) can be neither varied nor compared there
        kept = [set(map(str.lower, re.findall(r'\(def(?:parameter|var|global)\s+(\*[^\s()]+\*)', x))) for x in (old, new)]
        if '(defdevice' in new or instances or kept[0] != kept[1] or (tree and set(changed) & set(inside) - set(decoded)):
            names = [*variables, *places, *(v for v, _ in arrays)]
            questions = [f"(in-package {package})", *made(instances)] + [
                f'(format t "has {k} ~A~%" {has_check(v)})'
                for k, v in enumerate(names)]
            has = both((old_files, new_files), '\n'.join(questions) + '\n', 'has')
            if any(h[2] for h in has):
                print(f'access-sweep: the {"old" if has[0][2] else "new"} files do not load:\n{(has[0] if has[0][2] else has[1])[1][-2000:]}',
                      file=sys.stderr)
                return 2
            got = [{names[int(line.split()[1])] for line in h[0].splitlines() if line.startswith('has ') and line.endswith(' T')} for h in has]
            both_have = got[0] & got[1]
            fixed |= {quantity(v) for v in got[0] ^ got[1]}
            place_bits = [b for p, b in zip(places, place_bits) if p in both_have]
            places, variables = [p for p in places if p in both_have], [v for v in variables if v in both_have]
            arrays = [(v, b) for v, b in arrays if v in both_have]

        # counters monotonically incremented by the swept text keep headroom below their type's max so they
        # neither overflow on all-ones nor get a spurious limit from the tool
        counters = raised_counters(both_texts, [quantity(v) for v in [*variables, *places]])
        def sweep_bits_of(name, b):
            q = quantity(name)
            if q in counters and b and not isinstance(b, Range) and int(b) >= 16 and q not in stored:
                return Range(0, (1 << int(b)) - 1025)
            return b

        # state words read in conditions (:when, if, when, unless, cond, case): track any that stays constant
        c_vars1, c_slots1 = condition_words(old_with_exp, [f.name for f in functions], readers.slots)
        c_vars2, c_slots2 = condition_words(new_with_exp, [f.name for f in functions], readers.slots)
        c_vars, c_slots = c_vars1 | c_vars2, c_slots1 | c_slots2
        cond_places, cond_seen = [], set()
        for expr in [*variables, *places]:
            q = quantity(expr)
            if (q in {b for b, _ in c_vars} or q in {b for b, _ in c_slots}) and q not in cond_seen:
                cond_seen.add(q)
                cond_places.append((q, expr))
        for b, expr in sorted(c_vars):
            if b not in cond_seen and b not in structures and b != '*cpu*' and not any(b in w[:4] for _, w in watched):
                cond_seen.add(b)
                cond_places.append((b, expr))

        # a condition's own numbers: random ones do not meet (= port #x5A)
        against = set(against_old | against_new)
        for text in machine_texts.values():
            against |= asked_by(text, live, readers.slots)[2] if live else set()
        against = sorted(against - {0, 1})
        # the variables that may hold a structure or an array: one is known by them
        holders = sorted({v for v in named.values() if ':' not in v or v in old_with_exp and v in new_with_exp} | set(instances))
        # what each function asks for itself, by the names of QUANTITY, and the numbers that it compares with: a walk changes these most
        asked_for = {}
        for f in functions:
            found = [asked_by(t, [f.name], readers.slots) for t in (old_with_exp, new_with_exp)]
            asked_for[f.name] = ({bare(acc) for slots, _, _ in found for acc, _ in slots}.union(*(v for _, v, _ in found)),
                                 sorted(set().union(*(n for _, _, n in found))))

        def make(limits, one=None, row=None, until=None, alone=False):
            """(settings, program) with LIMITS (aligned, {quantity: what is known}); ONE function alone, up to the setting UNTIL, which is ROW,
            or that setting ALONE"""
            aligned, given = limits[0], {**stored, **limits[1]}
            rnd = random.Random(zlib.crc32(args.machine.encode()) + 1)
            settings, names = [None], [quantity(v) for v in [*variables, *places]]
            v_bits = [sweep_bits_of(v, types[bare(v)]) for v in variables]
            p_bits = [sweep_bits_of(p, b) for p, b in zip(places, place_bits)]

            def fitting(values):
                by_name = dict(zip(names, values))
                return [within(by_name.get(together.get(q), x), given.get(q)) for q, x in zip(names, values)]
            for k in range(args.settings - 1):
                settings.append(fitting([setting_value(rnd, b, k + 1) for b in v_bits]
                                        + [setting_value(rnd, b, k + 1) if b else 0 if k % 4 else rnd.randrange(2) for b in p_bits]))
            for n in against:  # all of them that number, then half of them
                for often in (1, 2):
                    def value(b):
                        if b and not rnd.randrange(often) and (b.lo <= n <= b.hi if isinstance(b, Range) else n < 1 << b):
                            return n
                        return setting_value(rnd, b, FULL + 9) if b else rnd.randrange(2)
                    settings.append(fitting([value(b) for b in v_bits] + [value(b) for b in p_bits]))
            settings += [None] * WALKS
            if row is not None:
                settings[until] = row
            return settings, program(package, [one] if one else functions, lists, settings, variables, places, arrays, stubs, watched, given, stored, only,
                                     constants, against, asked_for, aligned, instances, together,
                                     dict(zip([*variables, *places], [*v_bits, *(b or 1 for b in p_bits)])),
                                     holders, cond_places, until, alone)

        dropped, because, told, told_odd, stops = {}, {}, set(), set(), []

        def silence():
            """so long may one trial run without a new setting: as long as a round needs that ends, not the whole --timeout"""
            r = sides.slowest_round(None)
            if r is not None:
                return min(args.timeout, max(3, 4 * r))
            s = sides.slowest(None)
            return min(args.timeout, max(3, 4 * s) if s is not None else min(args.timeout, 10))

        def stop_at(files, tag, limits, out):
            """the access at which a side whose output is OUT stopped"""
            where = re.findall(r'^in (\S+) (\d+)$', out, re.M)
            if not where:
                return 'before the first access'
            f, k = next(f for f in functions if f.name == where[-1][0]), int(where[-1][1])
            text = make(limits, f, None, k)[1].replace('(defparameter *sweep-try* nil)', f'(defparameter *sweep-try* {k})')
            tried = re.findall(r'^try(.*)$', loaded(files).run(text, work / f'{tag}-stop.lisp', silence(), progress=(b'in ', b'try'))[0], re.M)
            return f'{f.name}, setting {k}, arguments{tried[-1] if tried else " unknown"}'

        def until_it_runs(files, tag, limits, result):
            """the limits with which the old side runs to its end: aligned accesses, the lengths of arrays, then what is found by trying. A
            function for which nothing helps leaves FUNCTIONS"""
            out, why, code = result
            hangs = why.startswith((sweep_side.HANGS, sweep_side.STALLS))
            quick = ((False, True),) if hangs else ((True, False), (False, True), (True, True))
            tried = None
            for more in dict.fromkeys(quick) if limits == (args.aligned, {}) else ():
                if (more[0] and args.aligned) or (more[1] and not below):
                    continue
                tried = (more[0] or args.aligned, {v: ('below', n) for v, n in below.items()} if more[1] else {})
                result = loaded(files).run(make(tried)[1], work / f'{tag}-old.lisp', args.timeout, progress=b'in ')
                if not result[2]:
                    return tried
            if tried is not None:  # the last try is the widest
                limits, (out, why, code) = tried, result
            for attempt in range(TRIES):
                if code and (undef := re.search(r'undefined function\s+([^\s:()]+)', why, re.I)):
                    dropped['<undefined>'] = f'undefined function {undef.group(1)}'
                    return limits
                where = re.findall(r'^in (\S+) (\d+)$', out, re.M)
                if not code and limits[0] and not args.aligned:  # was it the aligned accesses at all?
                    loose = (False, limits[1])
                    return limits if loaded(files).run(make(loose)[1], work / f'{tag}-old.lisp', args.timeout, progress=b'in ')[2] else loose
                if not code or not where:
                    return limits
                f, k = next(f for f in functions if f.name == where[-1][0]), int(where[-1][1])
                print(f'access-sweep: limit search ({TRIES - attempt} tries left): {f.name}, setting {k}', file=sys.stderr, flush=True)
                found = culprit(files, tag, limits, f, k, out, why)
                if found:
                    print(f'access-sweep: limit found: {said(found[0], found[1])}', file=sys.stderr, flush=True)
                    because[found[0]] = re.sub(r'\S*/', '', why.strip().splitlines()[-1])[-170:] if why.strip() else f'exit code {code}'
                    limits = (limits[0], {**limits[1], found[0]: found[1]})
                else:
                    at = f'{bare(f.name)}.{f.params[f.at][0]}' if f.at is not None else None
                    dropped[f.name] = (f'{stop_at(files, tag, limits, out)}: {why.splitlines()[0][-300:] if why else ""}'
                                       + (f"\n    --among '{at}=LOW..HIGH/STEP' where its callers pass only these: see them"
                                          if at and at not in stored else ''))
                    functions.remove(f)
                    if not functions:
                        return limits
                out, why, code = loaded(files).run(make(limits)[1], work / f'{tag}-old.lisp', args.timeout, progress=b'in ')
            return limits

        def culprit(files, tag, limits, f, k, out, why):
            """(quantity, what the old side needs to know of it) for the function F, which stops in the setting K with the output OUT and
            the error WHY; None: nothing helps"""
            given = {**stored, **limits[1]}
            row = make(limits)[0][k]
            names = [*variables, *places]
            # what may be the reason: a variable's value here, then what the arrays hold, what a device answers, the arguments
            all_bits = {}
            walks = k >= len(make(limits)[0]) - WALKS
            reasons = [('row', j) for j, x in enumerate(row or ()) if x is not None]
            if walks:
                all_bits.update((quantity(v), types[bare(v)]) for v in variables)
                all_bits.update((quantity(v), b or 1) for v, b in zip(places, place_bits))
            for a, b in arrays:
                all_bits[quantity(a)] = b
            for token, answer in stubs:
                all_bits[f'{bare(token)}()'] = 1 if answer == ':truth' else 64 if answer[0] == '(' else int(answer[2:], 16).bit_length()
            param_qs = set()
            for j, (p, b) in enumerate(f.params):
                if j not in f.instances and j != f.at and p not in SIZE_NAMES:
                    q = f'{bare(f.name)}.{p}'
                    all_bits[q] = b or 32
                    param_qs.add(q)
            if f.at is not None:
                q = f'{bare(f.name)}.{f.params[f.at][0]}'
                all_bits[q] = f.params[f.at][1] or 32
                param_qs.add(q)
            reasons += [('all', q) for q, b in all_bits.items() if b and given.get(q) != FIRST]

            def do(trials):
                """does F run, of each of TRIALS: ((settings, program), ...)?"""
                return loaded(files).runs([(text, work / f'{tag}-try-{n}.lisp') for n, (_, text) in enumerate(trials)], silence(), progress=b'in ')

            def trial(first, reason=None, limit=None):
                """F with the first value of each of the reasons FIRST, and REASON within LIMIT"""
                here, given = list(row) if row else None, dict(limits[1])
                for kind, q in first:
                    if kind == 'row':
                        here[q] = None
                    else:
                        given[q] = FIRST
                if reason and reason[0] == 'row':
                    here[reason[1]] = limit[1] - 1 if limit[0] == 'below' else within(here[reason[1]], limit)
                elif reason:
                    given[reason[1]] = limit
                return make((limits[0], given), f, here, k, alone)

            def runs(first, reason=None, limit=None):
                return do([trial(first, reason, limit)])[0]

            def least(low, high, with_n, wanted=True):
                """the least number over LOW for which the trial WITH_N of it runs, or with WANTED false does not, as with HIGH; four are asked at a time"""
                while high - low > 1:
                    tried = sorted({low + (high - low) * n // 5 for n in range(1, 5)} - {low, high}) or [low + 1]
                    high = next((n for n, yes in zip(tried, do([with_n(n) for n in tried])) if yes == wanted), high)
                    low = max([low, *(n for n in tried if n < high)])
                return high

            alone = True
            alone = not runs(())  # most stop without the settings before: that is asked faster
            m = REFUSED.search(why)
            if m:  # the error names the limit where an argument or a variable is itself the number that it refuses
                refused, top = int(m[1] or m[3]), 1 << int(m[2]) if m[2] else int(m[4])
                tried = stop_at(files, tag, limits, out).partition(' arguments ')[2].split()
                same = [('all', f'{bare(f.name)}.{p}') for j, ((p, _), x) in enumerate(zip(f.params, tried)) if j != f.at and x == f'{refused:X}']
                for reason in same + [('row', j) for j, x in enumerate(row or ()) if x == refused]:
                    if top > 1 and runs((), reason, ('below', top)):
                        return quantity(names[reason[1]]) if reason[0] == 'row' else reason[1], ('below', top)
            if f.eights:  # is it the accesses of 8 bytes?
                size = next(p for p, _ in f.params if p in SIZE_NAMES)
                less = f'{bare(f.name)}.{size}', ('among', tuple(n * (8 if size in f.in_bits else 1) for n in (1, 2, 4)))
                if less[0] not in given and runs((), ('all', less[0]), less[1]):
                    return less
            if k == 0:  # the first values: is it that one of them is 0?
                free = [quantity(v) for v in names if quantity(v) not in given]

                def without_0(n):
                    return make((limits[0], {**limits[1], **{q: ('nonzero', None) for q in free[:n]}}), f, None, k, alone)
                if free and do([without_0(len(free))])[0]:
                    return free[least(0, len(free), without_0) - 1], ('nonzero', None)
            if not reasons or not runs(reasons):
                return None
            k_reason = least(0, len(reasons), lambda n: trial(reasons[:n]))  # so many at their first value help, one less do not
            reason, rest = reasons[k_reason - 1], reasons[:k_reason - 1]
            name = quantity(names[reason[1]]) if reason[0] == 'row' else reason[1]
            if reason[0] == 'row' and row[reason[1]] == 0 and runs(rest, reason, ('nonzero', None)):
                return name, ('nonzero', None)
            wide = (place_bits[reason[1] - len(variables)] or 1 if reason[1] >= len(variables) else types[bare(names[reason[1]])]) \
                if reason[0] == 'row' else all_bits[name]
            bits = least(-1, int(wide), lambda n: trial(rest, reason, ('below', 1 << n)), False)  # below 2^BITS it does not run
            if bits == 0 and runs(rest, reason, ('nonzero', None)):
                return name, ('nonzero', None)
            if bits < 2:
                return name, FIRST
            top = (1 << bits - 1) if bits > 9 else least(1 << bits - 1, 1 << bits, lambda n: trial(rest, reason, ('below', n)), False) - 1
            # an argument for which all above it run too: one value that the old side cannot take, and no limit
            if name in param_qs and bits <= 9 and top + 1 < 1 << wide <= 1 << 62 and runs(rest, reason, ('range', range(top + 1, 1 << wide))):
                return None
            return name, ('below', top)

        def narrower(name, why):
            """where the new side's parameter has a narrower type: the option that takes the callers' word for it"""
            m = re.search(r'parameter \S+ is \d+, not of declared type (\S+?):', why)
            f = next(f for f in functions if f.name == name)
            bits = type_bits(m.group(1)) if m else None
            values = [p for p, b in f.params if p in VALUE_NAMES and bits and (b or 64) > bits]
            return ''.join(f"\n  --stored '{bare(name)}.{p}={(1 << bits) - 1:X}' where every caller passes no more: see them" for p in values)

        def compare(files, tag, limits):
            """both sides of FILES run and compared, what differs printed: (exit code, the limits that the old side needed)"""
            settings, text = make(limits)
            (o, oe, oc), (n, ne, nc) = both(files, text, tag, progress=b'in ')
            if oc and (undef := re.search(r'undefined function\s+([^\s:()]+)', oe, re.I)):
                print(f'access-sweep: the old side does not define {undef.group(1)} '
                      f'(moved from another file? --was makes only the named file old)\n{oe[-600:]}', file=sys.stderr)
                return 2, limits
            if oc:
                limits = until_it_runs(files[0], tag, limits, (o, oe, oc))
                if '<undefined>' in dropped:
                    print(f'access-sweep: the old side does not run: {dropped["<undefined>"]}', file=sys.stderr)
                    return 2, limits
                if not functions:
                    print('access-sweep: the old side does not run: ' + '\n'.join(dropped.values()), file=sys.stderr)
                    return 2, limits
                settings, text = make(limits)
                (o, oe, oc), (n, ne, nc) = both(files, text, tag, progress=b'in ')
            while nc and not oc:  # it stops where the old side runs: a difference, and the other functions are compared
                stopped = re.findall(r'^in (\S+) (\d+)$', n, re.M)
                if not stopped:
                    break
                print(f'in {stop_at(files[1], tag, limits, n)}: the new side does not run, the old one does:\n  {ne[-600:]}'
                      + narrower(stopped[-1][0], ne))
                stops.append(stopped[-1][0])
                functions[:] = [f for f in functions if f.name != stopped[-1][0]]
                if not functions:
                    return 1, limits
                settings, text = make(limits)
                (o, oe, oc), (n, ne, nc) = both(files, text, tag, progress=b'in ')
            if oc or nc:
                print(f'access-sweep: the {"old" if oc else "new"} side does not run: {stop_at(files[0 if oc else 1], tag, limits, o if oc else n)}\n'
                      f'{(oe if oc else ne)[-2000:]}' + (f'\nlimits found until here, {len(limits[1])} of {TRIES} at most; with those that are so '
                                                         f'given, it goes on: {" ".join(as_option(q, m) for q, m in limits[1].items())}'
                                                         if oc and limits[1] else ''), file=sys.stderr)
                return (2 if oc else 1), limits
            gone = [line.split()[1] for line in n.splitlines() if line.startswith('gone ')]
            lines_o = [x.split() for x in o.splitlines() if x.startswith('h ') and x.split()[1] not in gone]
            lines_n = [x.split() for x in n.splitlines() if x.startswith('h ')]
            compared = [f for f in functions if f.name not in gone]
            if tag == 'sweep':
                still = len(settings) - WALKS
                count = sum(min(FULL, still) * len(lists[f.addresses][0]) + max(0, still - FULL) * len(lists[f.addresses][1]) + WALKS * STEPS
                            for f in compared)
                print(f'{args.machine}: {len(compared)} functions of {" ".join(decoded)}, {count} accesses, {len(settings)} settings of '
                      f'{len(variables)} variables, {len(stubs)} device functions as events')
                if limits[0]:
                    print('  taken as given: a function that has a size gets addresses that are aligned to it, and values of that size'
                          + ('' if args.aligned else '; the old side does not run else'))
                for g in gone:
                    print(f'  gone: {g} (nobody may call it)')
            for q, m in limits[1].items():
                if (q, m) not in told:
                    print(f'  taken as given: {said(q, m)}' + (', the length of an array that it indexes' if m == ('below', below.get(q)) else '')
                          + '; the old side does not run else' + (f': {because[q]}' if q in because else ''))
                    told.add((q, m))
            for f, why in dropped.items():
                if f not in told:
                    print(f'  {"left out" if f.lower() in {v.lower() for v in args.fixed} else "NO PASS"}: the old side does not run {why}')
                    told.add(f)
            odd = sorted({line.split()[1] for out in (o, n) for line in out.splitlines() if line.startswith('odd ')} - told_odd)
            if odd:
                told_odd.update(odd)
                print('  not told from another: a structure, an array or a function that no variable of the texts holds, which is given or passed on '
                      f'by {" ".join(odd)}')
            queued = [sorted({line.split()[1] for line in out.splitlines() if line.startswith('queued ')}) for out in (o, n)]
            if watched:
                print(f'  lines of code watched in {" ".join(w for w, _ in watched)}; queued by '
                      + (' '.join(queued[0]) or 'nothing') + (f' (old), {" ".join(queued[1]) or "nothing"} (new)' if queued[0] != queued[1] else ''))
            broken = sorted({(side, *line.split()[1:]) for side, out in (('old', o), ('new', n)) for line in out.splitlines()
                             if line.startswith('broken ')})
            for side, f, v in broken:
                print(f'  not so: {f} ({side}) leaves another value in {v}')
            # list differing message strings (rewordings do not fail the conversion)
            msgs_o, msgs_n = {}, {}
            for dst, out in ((msgs_o, o), (msgs_n, n)):
                for line in out.splitlines():
                    if line.startswith('msg '):
                        parts = line.split(' ', 2)
                        if len(parts) == 3 and parts[1] not in gone:
                            dst.setdefault(parts[1], []).append(parts[2])
            for fn_name in sorted(set(msgs_o) | set(msgs_n)):
                if msgs_o.get(fn_name) != msgs_n.get(fn_name):
                    print(f'  strings differ in {fn_name}:')
                    for s in [x for x in msgs_o.get(fn_name, []) if x not in msgs_n.get(fn_name, [])][:6]:
                        print(f'    old: {s}')
                    for s in [x for x in msgs_n.get(fn_name, []) if x not in msgs_o.get(fn_name, [])][:6]:
                        print(f'    new: {s}')
            # state words read by conditions that kept a single value through the whole run
            consts = dict.fromkeys(line[6:] for line in n.splitlines() if line.startswith('const '))
            for item in consts:
                lbl, _, val = item.partition(' ')
                if ('const', lbl) not in told:
                    print(f'  taken as given: {lbl} kept the single value {val} through the whole run')
                    told.add(('const', lbl))
            if len(lines_o) != len(lines_n) or not lines_o:
                print(f'access-sweep: {len(lines_o)} blocks of the old side, {len(lines_n)} of the new', file=sys.stderr)
                return 2, limits
            bad = [(a, b) for a, b in zip(lines_o, lines_n) if a[:5] != b[:5] or (a != b and not args.any_order)]
            # one answer for every address under every setting: the calls do not reach the decode, or there is none
            same = [line.split()[1] for line in n.splitlines() if line.startswith('same ') and line.split()[1].lower() not in
                    {v.lower() for v in args.fixed}]
            if same:
                print(f'  NO PASS: the same answer for every address, so nothing is compared (--fixed NAME takes it so): {" ".join(same)}')
            if not bad:
                print(f'  no difference in {len(lines_o)} blocks')
                return 1 if broken or same else 0, limits
            print(f'  {len(bad)} of {len(lines_o)} blocks differ, in {" ".join(sorted({a[1] for a, _ in bad}))}')
            for name in list(dict.fromkeys(a[1] for a, _ in bad))[:4]:
                a = next(x for x, _ in bad if x[1] == name)
                if a[3] == 'large':
                    print(f'  {name}: a large array differs after it')
                    continue
                show = text.replace('(defparameter *sweep-show* nil)', f"(defparameter *sweep-show* '(\"{a[1]}\" {a[2]} {a[3]}))")
                (o, oe, oc), (n, ne, nc) = both(files, show, f'{tag}-show')
                shown = 0
                access, apart = '', set()
                for x, y in zip(*([line for line in out.splitlines() if line.startswith(('at ', 'arr '))] for out in (o, n))):
                    access = x if x.startswith('at ') else access
                    if x == y or shown == 3:
                        continue
                    if x.startswith('at ') and y.startswith('at '):
                        print('  old {}\n  new {}'.format(*other_state(x[3:], y[3:])))
                        shown += 1
                    elif (found := other_element(x, y, apart)):
                        print(f'  {found} after{" the block that ends with" if x.count(" ") > 66 else ""} {access[3:].split(" events", 1)[0]}')
                        shown += 1
                if not shown:
                    print(f'  {name}, setting {a[2]}, block {a[3]}: shown once more both sides are the same')
            return 1, limits

        code, limits = compare((old_files, new_files), 'sweep', (args.aligned, {}))
        if code == 2:
            return 2
        if beyond_size:
            for fn_name, (sz, hi, wide, lo, span) in sorted(beyond_size.items()):
                print(f'  NO PASS: {fn_name} takes addresses beyond :size (#x{sz:X}), up to #x{hi:X} '
                      f'(--bits {wide} --window {lo:X}:{span:X})')
        if left and functions != left:
            print(f'  not called by themselves, their first argument is no address (--fn NAME does): {" ".join(f.name for f in left)}')
        called = {f.name for f in functions} | set(dropped) | {bare(f) for f in stops}
        uncompared = [n for n in own if n in own_new and own[n] != own_new[n] and n not in map(bare, called)]
        if uncompared:
            print(f'  changed, and compared only where a function above calls it (--fn NAME sweeps it): {" ".join(uncompared)}')
        if redefined:
            print(f'  defined here as well as elsewhere, run as it is: {" ".join(redefined)}')
        if live:
            print(f'  run as they are, what they read varied: {" ".join(live)}')
        if places:
            print(f'  slots varied: {" ".join(places)}')
        for v in args.fixed:
            print(f'  taken as given: {v} keeps its first value, a difference behind it is not seen')
        fixed = sorted(fixed - {v.lower() for v in args.fixed})
        if fixed:
            print(f'  NO PASS: asked for and not varied (--fixed NAME takes one as given): {" ".join(fixed)}')
        if any(bare(f.name) in REC_FETCH for f in functions):
            print("  z80-rec-code-p and z80-rec-peek8 are compared by what the recompiler makes of them (REC-FETCH, src/rec/z80.lisp)")
        for v, m in stored.items():
            if v not in fixed_by_user:
                print(f'  taken as given: {said(v, m)}')
        swept, others = other_modes(root, args.machine, args.mode)
        if others and not args.lisp:
            builds = set(re.findall(r'\(build-(?:case|has|when|if)\s+\(?\s*(:[\w-]+)', both_texts, re.I)) - {':interp'}
            print(f'  swept as the {swept} build; not as {" or ".join(others)} (--mode)'
                  + (f', and the text asks for {" ".join(sorted(builds))}' if builds else ''))
        for f, p in only.items():
            print(f'  taken as given: {f} is called only where {p} holds')
        for f in functions:
            for v, mask in f.within.items():
                print(f'  taken as given: {v} of {f.name} has only bits that its {mask} has')
        with_rec = functions and recompiled((old_files, new_files), work)
        sides.close()  # each side takes some 100 MiB, and what is asked now runs on two others
        if with_rec:
            print('and once more as a build with the recompiler has it:', flush=True)
            again, limits = compare(with_rec, 'recompiled', limits)
            if again == 2:
                print('  NO PASS: a side does not run so')
            code = max(code, min(again, 1))
        kept = {q for q, m in limits[1].items() if m == FIRST} | {f.lower() for f in dropped}
        return 1 if fixed or stops or beyond_size or kept - {v.lower() for v in args.fixed} else code


if __name__ == '__main__':
    sys.exit(main())
