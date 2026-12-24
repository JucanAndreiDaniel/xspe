#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""plan-compare.py NEW OLD [--kits GLOB] [--names N]: what the plan searches of a change found, against those before it.

NEW and OLD are folders of plan sets, a set a folder with a planfiles/ in it (what a run of xspe-ci's plans.yml keeps for each
kit, try-KIT-CPU). Files with other bytes are read, with shared lists, ' and QUOTE written out. What differs in an instruction
set's plans is counted by instruction, and by the conditions of its variants (in any order, one twice is one):

  cheaper, dearer   the same conditions at another price
  new               conditions, or an instruction, that only NEW has (its conditions are named when it has one variant)
  lost              an instruction, or conditions with none new beside them, that only OLD has; also a file or a set that NEW lacks
  refused           an instruction without a plan on both sides, for another reason; or one with plans, less refused than before
  not judged        everything else that differs, by name: conditions cut otherwise, another body at the same price, another
                    body that leaves cases out, an instruction with plans of which something else is refused, one that is
                    no longer searched, a tile that changed or is gone and still in use, each file that is
                    no list of an instruction set's plans

Prints a table in Markdown, each name of what is lost, dearer or not judged, and the first N of the others. Exit 0: all was
judged, and nothing is dearer or lost. 1: something is dearer or lost. 2: a file cannot be read, or there is nothing to compare.
3: nothing of that, but something is not judged: look at it by hand."""
import argparse
import collections
import fnmatch
import multiprocessing
import os
import re
import sys

sys.setrecursionlimit(1000000)
TOKEN = re.compile(r'\s*(?:(;[^\n]*)|(#\d+=)|(#\d+#)|("(?:[^"\\]|\\.)*")|([()\'])|([^\s()"\';]+))')
QUOTE, NIL = 'COMMON-LISP:QUOTE', 'COMMON-LISP:NIL'
KINDS = ('cheaper', 'dearer', 'new', 'refused', 'lost', 'not judged')
WHOLE = ('lost', 'dearer', 'not judged')     # each name is printed
WHY = ('refused', 'not judged')              # REASON<TAB>NAME, printed by reason


def read(text, made):
    """the forms of a plan file as tuples, equal ones one object (MADE keeps them); a shared tail is part of its list"""
    labels, stack, pending, at = {}, [[]], [None], 0

    def put(x):
        while True:
            if pending[-1] is not None:
                labels[pending[-1]], pending[-1] = x, None
            stack[-1].append(x)
            if stack[-1][0] is not None:
                return
            stack.pop()        # a quote has what it quotes
            pending.pop()
            x = made.setdefault((QUOTE, x), (QUOTE, x))
    while True:
        m = TOKEN.match(text, at)
        if not m:
            break
        at = m.end()
        comment, label, ref, string, mark, atom = m.groups()
        if comment:
            continue
        if label:
            pending[-1] = label[1:-1]
        elif ref:
            if ref[1:-1] not in labels:
                raise ValueError('%s stands before what it names' % ref)
            put(labels[ref[1:-1]])
        elif mark == ')':
            if len(stack) == 1:
                raise ValueError('a list ends that never began')
            t = tuple(stack.pop())
            pending.pop()
            if len(t) > 2 and t[-2] == '.' and (isinstance(t[-1], tuple) or t[-1] == NIL):
                t = t[:-2] + (t[-1] if isinstance(t[-1], tuple) else ())
            put(made.setdefault(t, t) if t else NIL)
        elif mark:
            stack.append([None] if mark == "'" else [])
            pending.append(None)
        else:
            put(string or (NIL if atom.upper() == 'NIL' else atom))
    if len(stack) != 1 or text[at:].strip():
        raise ValueError('the file ends within a list')
    return stack[0]


def words(x):
    return x if isinstance(x, str) else '(' + ' '.join(map(words, x)) + ')'


def items(x):
    if x == NIL:
        return ()
    if not isinstance(x, tuple):
        raise ValueError('no list: %s' % x[:80])
    return x


def parts(forms):
    """(plans, refusals, tiles, the rest) of a file (in-package) (let ((p '(PLANS . REFUSALS))) ...) (setq T (append 'TILES T)),
    None for another file. PLANS and REFUSALS: {(name, guest): its variants, or its reasons}"""
    try:
        (_, let, setq) = forms
        ((p, (quote, value)),), (append, (quote2, tiles), var) = let[1], setq[2]
        if (let[0], p, quote, setq[0], append, quote2) != ('let', 'p', QUOTE, 'setq', 'append', QUOTE):
            return None
    except (ValueError, TypeError, IndexError):
        return None

    def key(e):
        return e[0], e[1] if len(e) > 1 and isinstance(e[1], str) and e[1][0] != '"' else ''
    plans, refusals = {}, collections.defaultdict(list)
    value = items(value)
    for e in items(value[0]) if value else ():
        for v in e[2 if key(e)[1] else 1:]:
            if not (isinstance(v, tuple) and len(v) == 4 and isinstance(v[0], str) and v[0].isdigit()):
                raise ValueError('%s has a variant that is no (price conditions body sample): %s' % (words(e[0]), words(v)[:80]))
            plans.setdefault(key(e), []).append((int(v[0]), frozenset(items(v[1])), v[2:]))
        if key(e) not in plans:
            raise ValueError('%s has no variant' % words(e[0]))
    for e in value[1:]:
        refusals[key(items(e))].append(e[1:])
    return plans, refusals, items(tiles), (forms[0], let[2:], setq[1], var)


def reason(refusal):
    return words(refusal[-1]).strip('"')[:90]


def nodes(x):
    """each list and word within X"""
    seen, todo = set(), [x]
    while todo:
        y = todo.pop()
        if y not in seen:
            seen.add(y)
            if isinstance(y, tuple):
                todo.extend(y)
    return seen


def gaps(body):
    """whether a choice in BODY, (... :static TEST THEN ELSE), has a branch that is no plan"""
    return any(isinstance(x, tuple) and ':STATIC' in x and NIL in x[x.index(':STATIC') + 2:] for x in nodes(body))


def variants(a, b):
    """[(kind, text or reason)] between two lists of variants of one instruction, (price, conditions, body and sample)"""
    said, up, cheaper, fewer, more = [], [], False, 0, False
    new, old = (collections.defaultdict(list) for _ in 'ab')
    for side, all_of in ((new, a), (old, b)):
        for price, conditions, body in all_of:
            side[conditions].append((price, body))
    for k in new.keys() & old.keys():
        p, q = collections.Counter(new[k]) - collections.Counter(old[k]), collections.Counter(old[k]) - collections.Counter(new[k])
        if {x for x, _ in p} & {x for x, _ in q}:
            said.append(('not judged', 'another body at the same price'))
        if any(gaps(x) for _, x in p if x not in [y for _, y in q]):
            said.append(('not judged', 'another body, and one that leaves cases out'))
        p, q = sorted(x for x, _ in new[k]), sorted(x for x, _ in old[k])
        up += [(x - y, y, x) for x, y in zip(p, q) if x > y]
        cheaper = cheaper or any(x < y for x, y in zip(p, q))
        fewer, more = fewer + max(0, len(q) - len(p)), more or len(p) > len(q)
    only_new, only_old = new.keys() - old.keys(), sum(len(old[k]) for k in old.keys() - new.keys())
    if up:
        up.sort(reverse=True)
        said.append(('dearer', ' %d to %d%s' % (up[0][1], up[0][2], ', %d variants' % len(up) if len(up) > 1 else '')))
    if cheaper:
        said.append(('cheaper', ''))
    if only_new and only_old:
        said.append(('not judged', 'conditions cut otherwise'))
    elif only_new or more:
        said.append(('new', ''))
    if fewer or only_old and not only_new:
        said.append(('lost', ', %d of %d variants' % (fewer + (0 if only_new else only_old), len(b))))
    return said or [('not judged', 'the variants in another order')]


def differences(new, old):
    """{kind: [text]} between the PARTS of two files"""
    d, count = collections.defaultdict(list), collections.Counter    # refusals in another order are the same
    for i in sorted(set(new[0]) | set(old[0]) | set(new[1]) | set(old[1])):
        name = i[0].split(':')[-1].lower() + (' (%s)' % i[1].split(':')[-1].lower() if i[1] else '')
        if i in new[0] and i in old[0]:
            for kind, text in dict.fromkeys(variants(new[0][i], old[0][i])) if new[0][i] != old[0][i] else ():
                d[kind].append(text + '\t' + name if kind in WHY else name + text)
            if count(new[1].get(i)) != count(old[1].get(i)):
                more = [x for x in new[1].get(i, []) if x not in old[1].get(i, [])]
                d['not judged' if more else 'refused'].append('%s\t%s' % (
                    'refused in part: ' + reason(more[0]) if more else 'refused in part before, and not now', name))
        elif i in new[0]:
            only = new[0][i][0][1] if len(new[0][i]) == 1 else ()
            d['new'].append(name + (', only for %s' % ' '.join(sorted(map(words, only))).replace('COMMON-LISP:', '') if only else ''))
        elif i in old[0]:
            d['lost'].append(name)
        elif i not in new[1]:
            d['not judged'].append('refused before, and not searched now\t' + name)
        elif count(new[1][i]) != count(old[1].get(i)):
            d['refused'].append('%s\t%s' % (reason(new[1][i][0]), name))
    if new[2] != old[2]:
        used, tiles = nodes(tuple(v[2] for e in new[0].values() for v in e)), set(new[2])
        d['not judged'] += ['a tile changed or gone, and in use\t' + words(t[0]) for t in old[2] if t not in tiles and t[0] in used]
    if new[3] != old[3]:
        d['not judged'].append('what the file does with its plans\tthe forms around them')
    return {k: v for k, v in d.items() if v}


def compare(job):
    """(set, file, what became of it, its differences)"""
    new, old, name, file = job
    p, q = (os.path.join(x, name, 'planfiles', file) for x in (new, old))
    if not os.path.isfile(q):
        return name, file, 'only in NEW', {}
    if not os.path.isfile(p):
        return name, file, 'only in OLD', {'lost': ['the whole file']}
    made = {}
    try:
        a, b = (open(x, encoding='utf-8').read() for x in (p, q))
        if a == b:
            return name, file, 'same bytes', {}
        x, y = read(a, made), read(b, made)
        if x == y:
            return name, file, 'same plans', {}
        x, y = parts(x), parts(y)
        if y and not x:
            raise ValueError('OLD is a list of plans, and NEW is none, or is one of another form')
        d = differences(x, y) if x and y else {'not judged': ['no list of plans\tthe whole file']}
    except Exception as e:    # each: a traceback ends in 1, which says "lost", and an exit here would leave the pool waiting
        return name, file, 'unreadable', {'why': '%s: %s' % (type(e).__name__, e)}
    return name, file, 'differs' if d else 'same plans', d


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0], epilog='Exit 0, 1, 2 or 3: see the top of this file')
    ap.add_argument('new')
    ap.add_argument('old')
    ap.add_argument('--kits', default='*', help='only the sets of this name, a pattern: try-*-x86-64-v3')
    ap.add_argument('--names', type=int, default=12, help='how many names of a kind that is no loss (default 12)')
    a = ap.parse_args()
    sets = [{s for s in (os.listdir(x) if os.path.isdir(x) else ()) if fnmatch.fnmatchcase(s, a.kits)
             and os.path.isdir(os.path.join(x, s, 'planfiles'))} for x in (a.new, a.old)]
    both = sorted(sets[0] & sets[1])
    if not both:
        print('plan-compare.py: %s (%d sets) and %s (%d sets) have no set %s in common' % (a.new, len(sets[0]), a.old, len(sets[1]), a.kits), file=sys.stderr)
        return 2
    jobs = [(a.new, a.old, s, f) for s in both
            for f in sorted(set(os.listdir(os.path.join(a.new, s, 'planfiles'))) | set(os.listdir(os.path.join(a.old, s, 'planfiles'))))]
    with multiprocessing.Pool(min(8, os.cpu_count() or 1)) as pool:
        done = pool.map(compare, jobs, 1)
    broken = ['%s in %s: %s' % (f, s, d['why']) for s, f, w, d in done if w == 'unreadable']
    if broken:
        print('plan-compare.py: %d plan files cannot be read:\n  %s' % (len(broken), '\n  '.join(broken)), file=sys.stderr)
        return 2
    count = collections.Counter(w for _, _, w, _ in done)
    print('%d sets, %d plan files: %s' % (len(both), len(jobs), ', '.join('%d %s' % (n, w) for w, n in count.most_common())))
    for side, only in (('NEW', sets[0] - sets[1]), ('OLD', sets[1] - sets[0])):
        if only:
            print('\n%s: %s' % ('Sets that only NEW has' if side == 'NEW' else '**Lost**, sets that only OLD has', ' '.join(sorted(only))))
    for what in ('only in NEW', 'only in OLD'):
        files = collections.defaultdict(list)
        for s, f, w, _ in done:
            if w == what:
                files[f].append(s)
        if files:
            print('\n%s: %s' % (what[0].upper() + what[1:], ', '.join('`%s` in %d sets' % (f, len(s)) for f, s in sorted(files.items()))))
    rows, names = {}, collections.defaultdict(lambda: collections.defaultdict(set))
    for s, f, w, d in done:
        if d:
            r = rows.setdefault(f, collections.Counter())
            r['sets'] += 1
            for k in KINDS:
                r[k] += len(d.get(k, ()))
                for n in d.get(k, ()):
                    names[k][(f, n)].add(s)
    if rows:
        print('\n| plan file | sets | %s |\n|---|%s' % (' | '.join(KINDS), '---:|' * (len(KINDS) + 1)))
        for f, r in sorted(rows.items()):
            print('| `%s` | %s |' % (f, ' | '.join(str(r[k]) for k in ('sets',) + KINDS)))
        print('\nCounted: instructions, in each set for itself.')
    for k in reversed(KINDS):
        if names[k]:
            some = names[k]
            if k in WHY:
                some = collections.defaultdict(set)
                for f, n in sorted(names[k]):
                    some[f, n.split('\t')[0]] |= names[k][f, n]
                some = {(f, '%s: %s' % (why, ', '.join(n.split('\t')[1] for g, n in sorted(names[k]) if (g, n.split('\t')[0]) == (f, why)))): s
                        for (f, why), s in some.items()}
            some = sorted(some.items(), key=lambda x: (-len(x[1]), x[0]))
            print('\n**%s**' % k.capitalize())
            shown = len(some) if k in WHOLE else a.names
            for (f, n), s in some[:shown]:
                print('- `%s`: %s, in %d of %d sets' % (f, n, len(s), len(both)))
            if len(some) > shown:
                print('- and %d more' % (len(some) - shown))
    bad = [k for k in ('dearer', 'lost') if names[k] or k == 'lost' and sets[1] - sets[0]]
    end = ['Something is %s.' % ' and '.join(bad)] if bad else []
    if names['not judged']:
        end.append('Not judged, and to be looked at by hand: %d differences, named above.' % len(names['not judged']))
    print('\n' + ' '.join(end or ['Nothing is dearer or lost, and all that differs was judged.']))
    return 1 if bad else 3 if end else 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except OSError as e:    # a folder that may not be listed
        print('plan-compare.py: %s' % e, file=sys.stderr)
        sys.exit(2)
