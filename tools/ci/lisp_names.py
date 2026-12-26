#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""lisp_names.py: what a Lisp file defines and uses, read as text, and which names a machine's files use that none of them defines.

Nothing is loaded or expanded, so an answer can be wrong: a macro may define a name that no text shows. It only points at a machine, and
check-changed-names.py asks ctil before anybody is told."""

import collections
import pathlib
import re

VERSION = '1'  # of what summary returns: a kept summary of another version is not read
CALLABLE = {'DEFUN', 'DEFMACRO', 'DEFHOST', 'DEFINE-ENTRY', 'DEFGENERIC', 'DEFSEMANTICS'}
CL = set((pathlib.Path(__file__).resolve().parent / 'common-lisp-names.txt').read_text().split())
BINDS = {
    'LET',
    'LET*',
    'SYMBOL-MACROLET',
    'DO',
    'DO*',
    'PROG',
    'DOLIST',
    'DOTIMES',
    'LAMBDA',
    'DESTRUCTURING-BIND',
    'MULTIPLE-VALUE-BIND',
    'WITH-SLOTS',
}
LISTS2 = {'DEFUN', 'DEFMACRO', 'DEFHOST', 'DEFINE-ENTRY', 'DEFTYPE', 'DEFGENERIC', 'DEFMETHOD', 'DEFINE-MODIFY-MACRO'}
KINDS = {'DEFUN': 1, 'DEFMACRO': 2, 'DEFVAR': 3, 'DEFPARAMETER': 3, 'DEFCONSTANT': 3}
TOPS = {'PROGN', 'EVAL-WHEN'}
TOK = re.compile(
    r"""(?P<ws>[\s]+|;[^\n]*)|(?P<block>\#\|)|(?P<str>"(?:[^"\\]|\\.)*")|(?P<chr>\#\\(?:[^\s()"';]+|.))
 |(?P<feat>\#[+-])|(?P<fn>\#')|(?P<open>\#?\()|(?P<close>\))|(?P<q>')|(?P<bq>`)|(?P<un>,@|,)|(?P<atom>(?:\|[^|]*\||\\.|[^\s()"';`,|])+)|(?P<bad>.)""",
    re.X | re.S,
)
SPECIAL = re.compile(r'^(\*.+\*|\+.+\+)$')
DEF = re.compile(r'^DEF(?!AULT|ER|LATE|ICIT|LT)')


class Frame:
    __slots__ = ('head', 'n', 'quoted', 'deffer', 'items', 'keep', 'data', 'binders')

    def __init__(s, quoted, keep):
        s.head = None
        s.n = 0
        s.data = False
        s.binders = False
        s.quoted = quoted
        s.deffer = False
        s.keep = keep
        s.items = [] if keep else None


def norm(a):
    return a.replace('|', '').replace('\\', '').upper()


def summary(text):
    """what a file defines, uses and says of packages"""
    pkg = 'CL-USER'
    defs = {}
    uses = {}
    packs = []
    exports = []
    err = None
    structs = []
    plain = set()
    notin = set()
    kinds = {}
    st = []
    pos = 0
    quote = False
    unq = False
    fn = False
    skip = None
    feat = None
    L = len(text)

    def use(a):
        if a not in uses:
            uses[a] = pkg

    while pos < L:
        m = TOK.match(text, pos)
        k = m.lastgroup
        at = pos
        pos = m.end()
        if k == 'ws':
            continue
        if k == 'block':
            d = 1
            for b in re.compile(r'\|\#|\#\|').finditer(text, pos):
                d += 1 if b[0] == '#|' else -1
                if d == 0:
                    pos = b.end()
                    break
            else:
                err = 'unterminated comment'
                break
            continue
        if k == 'bad':
            err = f'line {text.count(chr(10), 0, at) + 1}: {m[0]!r}'
            break
        if feat is not None and k == 'atom':
            keep = {'+': norm(m[0]) in (':CTIL', 'CTIL'), '-': norm(m[0]) not in (':CTIL', 'CTIL')}[feat]
            feat = None
            if not keep:
                skip = len(st)
            continue
        if feat is not None and k == 'open':  # (or ..), (and ..): keep what follows
            d = 1
            while d and pos < L:
                x = TOK.match(text, pos)
                pos = x.end()
                d += {'open': 1, 'close': -1}.get(x.lastgroup, 0)
            feat = None
            continue
        if k == 'feat':
            feat = m[0][1]
            continue
        if skip is not None:
            if k in ('q', 'bq', 'un', 'fn'):
                continue
            if k == 'open':
                d = 1
                while d and pos < L:
                    x = TOK.match(text, pos)
                    pos = x.end()
                    d += {'open': 1, 'close': -1}.get(x.lastgroup, 0)
            skip = None
            continue
        if k == 'q':
            quote = True
            continue
        if k in ('bq', 'un'):
            unq = True
            continue
        if k == 'fn':
            fn = True
            continue
        top = st[-1] if st else None
        if k == 'open':
            qd = (quote or (top.quoted if top else False)) and not unq or m[0] == '#('
            f = Frame(qd, bool(top and top.keep))
            if top:
                if top.keep:
                    top.items.append(f)
                if top.deffer and top.n == 1:
                    f.deffer = 'name'
                h, n = top.head, top.n
                if h in BINDS and n == 1 or h in LISTS2 and n == 2 or h == 'DEFINE-ENTRY' and n == 3:
                    f.binders = True
                    f.data = True
                elif h in ('FLET', 'LABELS', 'MACROLET') and n == 1:
                    f.data = True
                    f.binders = 'fn'
                elif top.binders == 'fn':
                    f.data = True
                    f.head = 'LAMBDA-'  # (name (args) body...)
                elif top.binders is True:
                    f.data = True  # (var init)
                elif h == 'LAMBDA-' and n == 1:
                    f.data = f.binders = True
                elif h in ('CASE', 'ECASE', 'CCASE', 'TYPECASE', 'ETYPECASE') and n >= 2:
                    f.data, f.binders = True, 'keys'
                elif top.binders == 'keys' and n == 0:
                    f.quoted = True  # ((key key) body...)
                elif h in ('DECLARE', 'DECLAIM', 'QUOTE') or h == 'DEFSTRUCT' and n >= 1 or h == 'DEFPACKAGE':
                    f.quoted = True
                top.n += 1
            st.append(f)
        elif k == 'close':
            if not st:
                err = f'line {text.count(chr(10), 0, at) + 1}: unmatched )'
                break
            f = st.pop()
            if f.keep and not (st and st[-1].keep):
                (packs if f.head == 'DEFPACKAGE' else exports if f.head in ('EXPORT', 'USE-PACKAGE', 'IMPORT', 'SHADOW') else structs).append(
                    (pkg, tree(f))
                )
        else:
            a = norm(m[0]) if k == 'atom' else m[0]
            if top is None:
                pass
            else:
                if top.keep:
                    top.items.append(a)
                if k == 'atom' and not re.match(r'^[-+.\d#]', a) or (k == 'atom' and SPECIAL.match(a)):
                    if top.n == 0:
                        if top.deffer == 'name':
                            defs.setdefault(a, pkg)
                        elif (
                            SPECIAL.match(a)
                            and not unq
                            and any(x.deffer and x.head not in ('DEFUN', 'DEFMACRO', 'DEFHOST', 'DEFINE-ENTRY') for x in st)
                        ):
                            defs.setdefault(a, pkg)
                        elif top.data or unq:
                            pass
                        elif top.quoted and a == 'NOTINLINE':
                            top.head = a
                        elif not top.quoted and not quote and not a.startswith(':'):
                            top.head = a
                            if a in ('DEFPACKAGE', 'EXPORT', 'USE-PACKAGE', 'IMPORT', 'SHADOW', 'DEFSTRUCT', 'DEFINE-STATE'):
                                top.keep = True
                                top.items = [a]
                            if DEF.match(a.rpartition(':')[2]):
                                top.deffer = True
                            use(a)
                    elif top.head == 'NOTINLINE':
                        notin.add((a, pkg))
                    elif top.n == 1 and top.deffer is True and not a.startswith(':') and not quote:
                        defs.setdefault(a, pkg)
                        if top.head in CALLABLE:
                            plain.add(a)
                        if top.head in KINDS and not top.quoted and all(x.head in TOPS for x in st[:-1]):
                            kinds[a] = KINDS[top.head]
                    elif top.n == 1 and top.head == 'IN-PACKAGE':
                        pkg = a.lstrip(':#')
                    elif fn and not a.startswith(':'):
                        use(a)
                    elif SPECIAL.match(a.rpartition(':')[2]) and a[0] != ':':
                        use(a)
                elif top.n == 1 and top.head == 'IN-PACKAGE':
                    pkg = a.strip('"').lstrip(':#').upper()
                if top.head == 'IN-PACKAGE' and top.n == 1 and k == 'atom':
                    pkg = a.lstrip(':#')
                top.n += 1
        quote = unq = fn = False
    if not err and st:
        err = 'unterminated list'
    return dict(defs=defs, uses=uses, packs=packs, exports=exports, structs=structs, err=err, notin=notin, kinds=kinds, plain=plain)


def tree(f):
    return [tree(x) if isinstance(x, Frame) else x for x in f.items]


def w(x):
    return x.strip('"').lstrip(':#').upper() if isinstance(x, str) else ''


def findings(files, sums, cases):
    """{(kind, name, file): mask of cases}"""
    mask = collections.Counter()
    out = {}
    for i, (_, fs, why) in enumerate(cases):
        if why:
            out['resolve', why.splitlines()[0] if why else '', ''] = out.get(('resolve', why.splitlines()[0], ''), 0) | 1 << i
        for f in fs:
            mask[f] |= 1 << i
    S = {f: sums[s] for f, s in files.items()}
    P = collections.defaultdict(lambda: dict(use=[], imp={}, exp=set(), files=set()))
    nick = {}

    def P_(n):
        return P[nick.get(n, n)]

    for f, s in S.items():
        for _, t in s['packs']:
            n = w(t[1]) if len(t) > 1 else ''
            p = P[n]
            p['files'].add(f)
            for o in t[2:]:
                if not isinstance(o, list) or not o:
                    continue
                if o[0] == ':USE':
                    p['use'] += [w(x) for x in o[1:]]
                elif o[0] == ':EXPORT':
                    p['exp'] |= {w(x) for x in o[1:]}
                elif o[0] == ':NICKNAMES':
                    nick.update({w(x): n for x in o[1:]})
                elif o[0] in (':IMPORT-FROM', ':SHADOWING-IMPORT-FROM') and len(o) > 1:
                    for x in o[2:]:
                        p['imp'][w(x)] = w(o[1])
                elif o[0] == ':SHADOW':
                    for x in o[1:]:
                        p['imp'][w(x)] = n
        for pk, t in s['exports']:
            flat = []

            def fl(x):
                for y in x:
                    fl(y) if isinstance(y, list) else flat.append(w(y))

            fl(t[1:])
            if t[0] == 'EXPORT':
                P[pk]['exp'] |= set(flat)
            elif t[0] == 'USE-PACKAGE':
                P[pk]['use'] += flat
    memo = {}

    def home(pk, n, d=0):
        pk = nick.get(pk, pk)
        k = (pk, n)
        if k in memo:
            return memo[k]
        memo[k] = k
        p = P.get(pk)
        r = k
        if p and d < 12:
            q = p['imp'].get(n)
            if q is not None:
                r = k if nick.get(q, q) == pk else home(q, n, d + 1)
            else:
                for u in p['use']:
                    v = P.get(nick.get(u, u))
                    if v and n in v['exp']:
                        r = home(u, n, d + 1)
                        break
        memo[k] = r
        return r

    def sym(a, pk):
        a = a.replace('::', ':')
        q, _, n = a.rpartition(':')
        return home(q or pk, n)

    D = collections.Counter()
    seen = collections.defaultdict(list)
    hooks = {sym(a, pk) for s in S.values() for a, pk in s['notin']}
    for f, s in S.items():
        for a, pk in s['defs'].items():
            if '-' not in a and a not in s['plain'] and not SPECIAL.match(a):
                continue  # a field or a kind, not a function
            D[sym(a, pk)] |= mask[f]
            if a in s['kinds']:
                seen[sym(a, pk), s['kinds'][a]].append(f)
        for pk, t in s['structs']:
            if len(t) < 2:
                continue
            h = t[1]
            n = h[0] if isinstance(h, list) and h else h
            if not isinstance(n, str):
                continue
            pre = n + '-'
            if isinstance(h, list):
                for o in h[1:]:
                    if isinstance(o, list) and o and o[0] == ':CONC-NAME':
                        pre = o[1] if len(o) > 1 and isinstance(o[1], str) and o[1] != 'NIL' else ''
            for x in [f'MAKE-{n}', f'{n}-P', f'COPY-{n}'] + [
                pre + (y[0] if isinstance(y, list) and y and isinstance(y[0], str) else y)
                for y in t[2:]
                if isinstance(y, str) or (y and isinstance(y[0], str))
            ]:
                D[sym(x, pk)] |= mask[f]
    names_anywhere = {n for _, n in D}
    for f, s in S.items():
        mf = mask[f]
        if s['err'] and mf:
            out['read', s['err'], f] = mf
        if not mf:
            continue
        pks = set()
        for a, pk in s['uses'].items():
            k = sym(a, pk)
            d = D.get(k)
            if k[1] in CL:
                continue
            q = a.replace('::', ':').rpartition(':')[0]
            for x in {q, pk} - {''}:
                pks.add(nick.get(x, x))
            if d is None:
                if SPECIAL.match(k[1]) and k[1] in names_anywhere:
                    out['nowhere', '::'.join(k), f] = mf
                continue
            miss = mf & ~d
            if miss:
                out['undefined', '::'.join(k), f] = miss
        for x in pks:
            p = P.get(x)
            if p and p['files']:
                d = 0
                for g in p['files']:
                    d |= mask[g]
                if mf & ~d:
                    out['package', x, f] = mf & ~d
    for (k, kind), fs in seen.items():
        if len(fs) > 1 and k not in hooks:
            fs = sorted(fs)
            for i, f in enumerate(fs):
                for g in fs[i + 1 :]:
                    if mask[f] & mask[g]:
                        out['twice', '::'.join(k), f'{f} {g}'] = mask[f] & mask[g]
    return out
