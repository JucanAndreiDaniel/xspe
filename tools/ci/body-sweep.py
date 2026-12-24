#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""body-sweep.py ISA - do an ISA's instructions still do what they did?

For somebody who turns a DEFUN behind instructions into a DEFSEMANTICS (src/core/isa.lisp) or moves its body into the
DEFINSN. Each instruction whose code changed since --base (default origin/main), its own or that of a function that it
reaches, runs with both revisions on the same states, and all that it may change is compared: every slot of the state,
and its accesses to guest memory in their order (not the value of the instruction's own function, which nobody reads). No kit, no C, no configured build: ctil's evaluator.

    tools/ci/body-sweep.py mips --machine ps1 --ctil PATH
    tools/ci/body-sweep.py ixp --ctil PATH --insn ALU_SHF --keep /some/folder

ISA is the CMake list of its files, XSPE_<ISA> of src/files.cmake; --machine, whose build has the models wanted.

Which states: every number of the state's structure, and each element of the arrays that the code names, is at random, or
small, or a number that the code compares with, or the end of a power of two, or two halves made so; the instruction's
fields take every value of all together up to 10 bits, else each its own values in turn. Guest memory holds a number made
of the address and the state's own number.

What was compared with what: each comparison in the code (<, =, MIN, the bounds in SATURATE, a CASE's keys ...) is found
by reading it, macros expanded, and its two sides are watched. An order has to be met with a - b = -1, 0 and 1, an
equality both ways, a CASE with each key. What random states do not meet is looked for: the slope of a - b in each word
and half word of the state, and then a step that lands on the edge. Both revisions search, each for its own comparisons,
and each runs the other's cases too. Then:

  NO PASS   an edge that no instruction met, and a variable that some function sets: the states do not vary it.
  only told an edge that this instruction does not meet though another does (the bound of 44 bits where a product of 32
            goes in), with the nearest a - b on both sides.

What a reader of the result has to believe is an option, and the output repeats it:

    --with 'rtps COP2C.26=F015 COP2C.7=780B'   states with these elements (hex) are run too, and the search has an edge
                              less to find by itself
    --stored COP2D.16-19=FFFF only these bits of the elements 16 to 19 are ever set: what writes them masks them. See who
    --never 'GTE-DIVIDE 1'    comparison 1 of this function cannot be met at its edge. Say why where you use it
    --fixed '*model*'         this variable keeps its value

Exit code 0: no difference and no NO PASS. 1: a difference, the first ones shown, or NO PASS. 2: could not run.
"""

import argparse
import collections
import concurrent.futures
import importlib.util
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LISP = Path(__file__).resolve().parent / 'body-sweep.lisp'
SHOWN = 4  # so many differences are shown whole


def git(*args, cwd):
    r = subprocess.run(['git', *args], cwd=cwd, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def isa_files(root: Path, isa: str, machine: str, work: Path):
    """the core's files and those of the list XSPE_<ISA>, in the order they load"""
    spec = importlib.util.spec_from_file_location('check_machines', root / 'tools/ci/check-machines.py')
    cm = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cm)
    script = work / 'resolve.cmake'
    name = f'XSPE_{isa.upper()}'
    listed = work / 'isa.txt'
    script.write_text(cm.RESOLVE_CMAKE + f'\nfile(WRITE "{listed}" "${{XSPE_CORE}};${{{name}}}")\n', encoding='utf-8')
    _, _, why = cm.resolve(root, 'cmake', work, script, machine, 'sw', 120)
    if why:
        sys.exit(f'body-sweep: {why}')
    files = [f for f in dict.fromkeys(listed.read_text(encoding='utf-8').split(';')) if f.endswith('.lisp')]
    if not any('/isa/' in f for f in files):
        sys.exit(f'body-sweep: no list {name} (src/files.cmake) in the build of {machine}')
    return files


def lisp_symbol(isa_symbol: str, name: str) -> str:
    return name if ':' in name else f"{isa_symbol.rsplit(':', 1)[0].rstrip(':')}::{name}"


class Side:
    """one revision's files"""

    def __init__(self, name, ctil, prelude, files, work):
        self.name, self.ctil, self.prelude, self.files, self.work = name, ctil, prelude, files, work

    def run(self, what, text, timeout=1800):
        path = self.work / f'{what}-{self.name}.lisp'
        path.write_text('(in-package :body-sweep)\n' + text, encoding='utf-8')
        r = subprocess.run(
            [str(self.ctil), '--eval', '-P', str(self.prelude), *map(str, self.files), str(LISP), str(path)],
            capture_output=True, text=True, timeout=timeout)
        path.with_suffix('.out').write_text(r.stdout, encoding='utf-8')
        if r.returncode:
            raise RuntimeError(f'{self.name}, {what}: {(r.stderr or r.stdout).strip()[-600:]}')
        return r.stdout.splitlines()


def assigned(files):
    """the global variables that a function of FILES sets, or an element of them"""
    out = set()
    for f in files:
        text = re.sub(r';[^\n]*', '', Path(f).read_text(encoding='utf-8'))
        for m in re.finditer(r'\((?:setf|setq|incf|decf|push|pushnew|pop|replace|fill)\s+(?:\(\w+\s+)?[^\s()]*?(\*[^\s()]+\*)', text):
            out.add(m.group(1).upper())
    return out


def missing_keys(met):
    """the keys of a CASE that no instruction met"""
    return set.intersection(*((set() if x[4] == '-' else set(x[4].strip('()').split())) for x in met))


def met_all(op, met):
    """was each edge of a comparison met by some instruction? The bits are NOTE's"""
    bits = 0
    for x in met:
        bits |= x[1]
    if op == 'CASE':
        return not missing_keys(met)
    if op in ('=', '/=', 'EQL', 'ZEROP'):
        return bool(bits & 2 and bits & 29)
    return bits & 7 == 7


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('isa')
    ap.add_argument('--ctil', required=True, type=Path)
    ap.add_argument('--root', type=Path, default=ROOT)
    ap.add_argument('--base', default='origin/main', help='the revision before the change')
    ap.add_argument('--machine', default='sms', help='whose build says which models the files describe')
    ap.add_argument('--model', action='append', default=[], help='only this ISA of the files (ISA.MIPS::R3000A)')
    ap.add_argument('--insn', action='append', default=[], help='only this instruction')
    ap.add_argument('--count', type=int, default=600, help='states an instruction, before the search')
    ap.add_argument('--efforts', type=int, default=60, help='searches for an edge, at most')
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('--with', dest='extra', action='append', default=[], metavar="'INSN SLOT.I=HEX ...'")
    ap.add_argument('--stored', action='append', default=[], metavar='SLOT.I-J=HEX')
    ap.add_argument('--never', action='append', default=[], metavar="'FUNCTION N'")
    ap.add_argument('--fixed', action='append', default=[], metavar='VARIABLE')
    ap.add_argument('--jobs', type=int, default=min(8, os.cpu_count() or 1))
    ap.add_argument('--keep', type=Path, help='a folder for the programs and their output')
    ap.add_argument('--lisp', type=Path, nargs='+', help='these files, in the order they load, in place of the ISA\'s')
    ap.add_argument('--was', type=Path, action='append', default=[], help='an old version of the --lisp file of that name')
    args = ap.parse_args()
    root = args.root.resolve()
    if not args.ctil.is_file():
        print(f'body-sweep: no ctil at {args.ctil}', file=sys.stderr)
        return 2
    prelude = root / 'tools/ctil/lisp/prelude.lisp'

    with tempfile.TemporaryDirectory(prefix='body-sweep-') as tmp:
        work = args.keep.resolve() if args.keep else Path(tmp)
        work.mkdir(parents=True, exist_ok=True)
        new = [Path(f).resolve() for f in (args.lisp or isa_files(root, args.isa, args.machine, work))]
        old = []
        base = args.base
        if not args.lisp:
            base = (git('merge-base', args.base, 'HEAD', cwd=root) or '').strip()
            if not base:
                print(f'body-sweep: no revision {args.base}', file=sys.stderr)
                return 2
        was = {f.name: f.resolve() for f in args.was}
        for f in new:
            if args.lisp:
                old.append(was.get(f.name, f))
                continue
            rel = f.relative_to(root) if f.is_relative_to(root) else None
            text = git('show', f'{base}:{rel}', cwd=root) if rel else None
            if rel is None or text == f.read_text(encoding='utf-8'):
                old.append(f)
            elif text is not None:
                there = work / 'was' / rel
                there.parent.mkdir(parents=True, exist_ok=True)
                there.write_text(text, encoding='utf-8')
                old.append(there)
        sides = {'old': Side('old', args.ctil, prelude, old, work), 'new': Side('new', args.ctil, prelude, new, work)}
        pool = concurrent.futures.ThreadPoolExecutor(max(2, args.jobs))

        def both(what, text):
            jobs = {s: pool.submit(side.run, what, text[s] if isinstance(text, dict) else text) for s, side in sides.items()}
            return {s: j.result() for s, j in jobs.items()}

        try:
            # which instructions' code differs
            listing = both('list', '''(let ((isas nil))
  (maphash (lambda (k v) (declare (ignore v)) (push k isas)) core::*isas*)
  (dolist (k (sort isas #'string< :key #'prin1-to-string))
    (when (isa-insn-list k) (format t "isa ~S~%" k) (list-code k))))''')
            code = {s: {} for s in sides}
            for s, lines in listing.items():
                for line in lines:
                    word = line.split()
                    if word[:1] == ['isa']:
                        isa = word[1]
                    elif word[:1] == ['i']:
                        code[s][(isa, word[1])] = word[2]
            changed = [k for k, v in code['new'].items() if code['old'].get(k) not in (None, v)]
            for s, t, say in (('old', 'new', 'gone'), ('new', 'old', 'new')):
                lost = sorted(n for i, n in code[s] if (i, n) not in code[t])
                if lost:
                    print(f'{say}, not compared: {" ".join(lost)}')
            seen, todo = set(), collections.defaultdict(list)
            for isa, name in changed:
                key = (name, code['old'][(isa, name)], code['new'][(isa, name)])
                if args.model and isa.upper() not in (m.upper() for m in args.model):
                    continue
                if args.insn and name.rsplit(':', 1)[-1].lower() not in (i.lower() for i in args.insn):
                    continue
                if key not in seen:
                    seen.add(key)
                    todo[isa].append(lisp_symbol(isa, name))
            total = sum(map(len, todo.values()))
            if not total:
                print(f'body-sweep: the code of no instruction differs from {base[:9]}: nothing to compare', file=sys.stderr)
                return 2
            print(f'{total} instructions with other code than at {base[:9]}, of {", ".join(sorted(todo))}')

            extra = []
            for w in args.extra:
                name, *places = w.split()
                extra.append(f'("{name}"' + ''.join(
                    f' ({m[1]} {int(m[2] or 0)} #x{m[3]})' for m in (re.fullmatch(r'([^.=]+)(?:\.(\d+))?=([0-9A-Fa-f]+)', p) for p in places)) + ')')
            stored = []
            for w in args.stored:
                m = re.fullmatch(r'([^.=]+)(?:\.(\d+)(?:-(\d+))?)?=([0-9A-Fa-f]+)', w) or ap.error(f'--stored {w}')
                stored += [f'("{m[1]}" {i} #x{m[4]})' for i in range(int(m[2] or 0), int(m[3] or m[2] or 0) + 1)]
            setup = f"(setq *with* '({' '.join(extra)}) *stored* '({' '.join(stored)}))\n"

            # each side's cases, then the same cases on the other side, instructions shared out
            parts = []
            for isa, names in todo.items():
                n = max(1, min(len(names), args.jobs * 2))
                parts += [(isa, names[k::n]) for k in range(n)]

            made = {}  # (part, side) -> what the side's states are made of

            def part(k):
                isa, names = parts[k]
                quoted = ' '.join(names)
                found = {s: side.run(f'find{k}', f"{setup}(find-cases '{isa} '({quoted}) {args.count} {args.efforts} {args.seed})")
                         for s, side in sides.items()}
                again = {}
                for s, t in (('old', 'new'), ('new', 'old')):
                    package = isa.rsplit(':', 1)[0].rstrip(':')
                    told = {w[0]: ' '.join(w[1:]) for w in map(str.split, found[s]) if w[:1] in (['numbers'], ['varied'])}
                    slots = ' '.join(f'"{x}"' for x in told['varied'].split())
                    made[(k, s)] = f"'({told['numbers']}) '({slots})"
                    cases = '\n'.join('({}::{} #x{} {} {})'.format(package, *line[2:].rsplit(' ', 1)[0].split(' ', 3)) for line in found[s] if line.startswith('c '))
                    again[t] = sides[t].run(f'again{k}', f"{setup}(replay '{isa} '({quoted}) {made[(k, s)]} '({cases}))")
                return isa, k, found, again

            results = list(pool.map(part, range(len(parts))))
        except (RuntimeError, subprocess.TimeoutExpired) as e:
            print(f'body-sweep: {e}', file=sys.stderr)
            return 2

        cases, differ = 0, []
        edges = {s: collections.defaultdict(dict) for s in sides}  # (function, n, op, text) -> instruction -> (met, near ...)
        told = {s: collections.defaultdict(set) for s in sides}
        for isa, k, found, again in results:
            for s, t in (('old', 'new'), ('new', 'old')):
                a = [x for x in found[s] if x.startswith('c ')]
                b = [x for x in again[t] if x.startswith('c ')]
                cases += len(a)
                if len(a) != len(b):
                    print(f'body-sweep: {len(a)} cases, {len(b)} answers', file=sys.stderr)
                    return 2
                differ += [(isa, made[(k, s)], x) for x, y in zip(a, b) if x != y]
                for line in found[s] + again[t]:
                    word = line.split()
                    if word[0] in ('undefined', 'unvaried', 'other', 'pattern', 'rest'):
                        told[s if line in found[s] else t][word[0]].update(word[1:])
                    elif word[0] == 'global':
                        told[s if line in found[s] else t]['global'].add((word[1], word[2]))
                for line in found[s]:
                    if line.startswith('s '):
                        head, form = line[2:].split(' | ', 1)
                        name, fn, n, op, ok, near, below, above, keys = head.split(' ', 8)
                        edges[s][(fn, int(n), op, form)][name] = (ok == 'ok', int(near), below, above, keys)

        bad = 0
        print(f'{cases} cases, each on both: {len(differ)} differ')
        if differ:
            bad += 1
            by = collections.Counter(x.split()[1] for _, _, x in differ)
            print('  ' + ', '.join(f'{n} {k}' for n, k in by.most_common(12)))
            for isa, of, line in list({x[2].split()[1]: x for x in differ}.values())[:SHOWN]:
                name, word, seed, changes = line[2:].rsplit(' ', 1)[0].split(' ', 3)
                full = lisp_symbol(isa, name)
                shown = both('show', f"{setup}(show-cases '{isa} '({full}) {of} '(({full} #x{word} {seed} {changes})))")
                rows = {s: [x for x in v if x.startswith('  ')] for s, v in shown.items()}
                print(f'  {name} {word}, state {seed} {changes}')
                for s, t in (('old', 'new'), ('new', 'old')):
                    for x in [x for x in rows[s] if x not in rows[t]][:8]:
                        print(f'    {s} {x.strip()}')
        never = {tuple(n.upper().split()) for n in args.never}
        for s in sides:
            unmet = [(k, v) for k, v in edges[s].items() if not met_all(k[2], v.values())]
            met = len(edges[s]) - len(unmet)
            print(f'{s}: {len(edges[s])} comparisons, {met} met at every edge')
            for (fn, n, op, form), by in unmet:
                believed = (fn.upper(), str(n)) in never
                name, (_, near, below, above, keys) = next(iter(by.items()))
                near = [str(d) for d, b in ((-1, 1), (0, 2), (1, 4)) if any(x[1] & b for x in by.values())]
                keys = ' '.join(sorted(missing_keys(by.values()), key=lambda k: (len(k), k)))
                print(f'  {"taken as given (--never)" if believed else "NO PASS"}: {fn} {n} {form} met with a - b = {" ".join(near) or "none of -1 0 1"}'
                      + (f', keys missing {keys}' if op == 'CASE' else f'; in {name} else from {below} to {above}'))
                bad += not believed
            some = collections.defaultdict(list)
            for (fn, n, op, form), by in edges[s].items():
                if met_all(op, by.values()):
                    for name, x in by.items():
                        if not x[0]:
                            some[name].append(f'{fn} {n} ({x[2]} .. {x[3]})' if op != 'CASE' else f'{fn} {n} (keys {x[4]})')
            for name, l in sorted(some.items()):
                print(f'  told: {name} does not meet, though another does: {", ".join(l)}')
        for what in ('undefined', 'other', 'pattern'):
            names = told['old'][what] | told['new'][what]
            if names:
                say = {'undefined': 'called, defined nowhere here', 'other': 'slots with no integers, not compared',
                       'pattern': 'arrays that the code does not name, the same in every state, compared at the end'}[what]
                print(f'{say}: {" ".join(sorted(names))}')
        if told['old']['undefined'] | told['new']['undefined']:
            bad += 1
        for s, t in (('old', 'new'), ('new', 'old')):
            if told[s]['unvaried']:
                print(f"only the {s} code names {' '.join(sorted(told[s]['unvaried']))}: the {t} side's own states do not vary it, the {s} side's do")
        if 'changed' in told['old']['rest'] | told['new']['rest']:
            print('NO PASS: an array that the code does not name was changed')
            bad += 1
        setters = assigned(new)
        for name in sorted({n for s in sides for n, _ in told[s]['global']}):
            values = {s: {v for n, v in told[s]['global'] if n == name} for s in sides}
            if name in setters and name.lower() not in (f.lower() for f in args.fixed):
                print(f'NO PASS: {name} is set somewhere, and the states do not vary it')
                bad += 1
            elif values['old'] and values['new'] and values['old'] != values['new']:
                print(f'NO PASS: {name} holds something else')
                bad += 1
            else:
                print(f'{name}: a constant to this code, {"the same on both sides" if values["old"] == values["new"] else "read on one side only"}'
                      + (' (--fixed)' if name in setters else ''))
        for o, l in (('--with', args.extra), ('--stored', args.stored), ('--never', args.never), ('--fixed', args.fixed)):
            for x in l:
                print(f'given: {o} {x!r}')
        print('PASS' if not bad else 'FAIL')
        return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
