#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check-lock-allows.py - ratchet for (lock-allow ...) entries in src/ (#5210).

Every (lock-allow LOCK CLASS FN :issue N :owner WHO) entry in src/ records an
existing violation of a lock's :never rule so main stays green while fixes land.
This check enforces three invariants:
  1. Every (lock-allow ...) in src/ names a non-empty :issue or :owner.
  2. No file outside src/core/lock.lisp (and package exports) may reference
     *ctil-lock-allows* or wrap lock-allow inside a defmacro/macrolet.
  3. The per-file count of (lock-allow ...) entries in src/ may never exceed
     tools/ci/lock-allows-left.txt ("PATH COUNT" per line); any file not listed
     may have 0, and any count that falls must fall in lock-allows-left.txt too
     (--update).

Usage:
  check-lock-allows.py [ROOT]
  check-lock-allows.py --update [ROOT]
"""

import os
import re
import subprocess
import sys

LEFT = 'tools/ci/lock-allows-left.txt'
CALL_RE = re.compile(r'\(\s*(?:[A-Za-z0-9_.-]+::?)?lock-allow(?=\s|$|\))', re.I)
OWNER_OR_ISSUE_RE = re.compile(r':(?:issue|owner)\s+(?!nil(?:\s|\)|$)|""(?:\s|\)|$))[^\s)]+', re.I)
MUT_ALLOWS_RE = re.compile(r'(?<![A-Za-z0-9_+*/<>=!?-])\*ctil-lock-allows\*(?![A-Za-z0-9_+*/<>=!?-])', re.I)
MACRO_DEF_RE = re.compile(r'\(\s*(?:[A-Za-z0-9_.-]+::?)?(?:defmacro|macrolet)(?=\s|$|\))', re.I)
SYM_ALLOW_RE = re.compile(r'(?<![A-Za-z0-9_+*/<>=!?-])lock-allow(?![A-Za-z0-9_+*/<>=!?-])', re.I)


def strip_lisp_comments(text):
    out = []
    block_depth = 0
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if block_depth > 0:
            if ch == '#' and i + 1 < n and text[i + 1] == '|':
                block_depth += 1
                out.append('  ')
                i += 2
            elif ch == '|' and i + 1 < n and text[i + 1] == '#':
                block_depth -= 1
                out.append('  ')
                i += 2
            else:
                out.append('\n' if ch == '\n' else ' ')
                i += 1
            continue
        if ch == '#' and i + 1 < n and text[i + 1] == '|':
            block_depth = 1
            out.append('  ')
            i += 2
            continue
        if ch == '#' and i + 1 < n and text[i + 1] == '\\':
            # Character literal: preserve up to 3 chars so #\" or #\) never confuses parens/strings
            end = min(n, i + 3)
            out.append(text[i:end])
            i = end
            continue
        if ch == ';':
            while i < n and text[i] != '\n':
                i += 1
            continue
        if ch == '"':
            # String literal: replace non-empty content with "x..." (preserving newlines),
            # and empty / whitespace-only strings with "" (preserving newlines) so
            # docstrings never trigger CALL_RE while :owner "   " is rejected.
            j = i + 1
            esc = False
            raw_chars = []
            has_non_ws = False
            while j < n:
                c = text[j]
                if esc:
                    raw_chars.append(c)
                    if not c.isspace():
                        has_non_ws = True
                    esc = False
                elif c == '\\':
                    esc = True
                elif c == '"':
                    j += 1
                    break
                else:
                    raw_chars.append(c)
                    if not c.isspace():
                        has_non_ws = True
                j += 1
            seg = text[i:j]
            nls = '\n' * seg.count('\n')
            if has_non_ws:
                out.append('"x"' + nls)
            else:
                out.append('""' + nls)
            i = j
            continue
        if ch == '|':
            # Escaped symbol |...|
            j = i + 1
            esc = False
            sym_chars = []
            while j < n:
                c = text[j]
                if esc:
                    sym_chars.append(c)
                    esc = False
                elif c == '\\':
                    esc = True
                elif c == '|':
                    j += 1
                    break
                else:
                    sym_chars.append(c)
                j += 1
            sym = ''.join(sym_chars)
            nls = '\n' * text[i:j].count('\n')
            if sym.lower() in ('lock-allow', '*ctil-lock-allows*'):
                out.append(sym + nls)
            else:
                # Neutralize any embedded ", (, ), ; inside arbitrary |...| symbol names
                out.append('|' + ('_' * max(1, len(sym))) + '|' + nls)
            i = j
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def extract_form(text, start):
    depth = 0
    in_str = False
    in_pipe = False
    esc = False
    i = start
    n = len(text)
    while i < n:
        ch = text[i]
        if in_str:
            if esc:
                esc = False
            elif ch == '\\':
                esc = True
            elif ch == '"':
                in_str = False
        elif in_pipe:
            if esc:
                esc = False
            elif ch == '\\':
                esc = True
            elif ch == '|':
                in_pipe = False
        elif ch == '#' and i + 1 < n and text[i + 1] == '\\':
            i += 3
            continue
        elif ch == '"':
            in_str = True
        elif ch == '|':
            in_pipe = True
        elif ch == '(':
            depth += 1
        elif ch == ')':
            depth -= 1
            if depth == 0:
                return text[start:i + 1]
        i += 1
    return text[start:]


def list_src_lisp(root):
    try:
        out = subprocess.check_output(['git', '-C', root, 'ls-files', 'src/'], text=True)
        files = [p for p in out.splitlines() if p.endswith('.lisp')]
        if files:
            return sorted(files)
    except Exception:
        pass
    files = []
    src_dir = os.path.join(root, 'src')
    if os.path.isdir(src_dir):
        for dp, _, fns in os.walk(src_dir):
            for fn in fns:
                if fn.endswith('.lisp'):
                    files.append(os.path.relpath(os.path.join(dp, fn), root).replace(os.sep, '/'))
    return sorted(files)


def scan_tree(root):
    counts = {}
    bad = []
    for rel in list_src_lisp(root):
        full = os.path.join(root, rel)
        if not os.path.isfile(full):
            continue
        with open(full, 'r', encoding='utf-8', errors='replace') as fh:
            raw = fh.read()
        clean = strip_lisp_comments(raw)
        if rel not in ('src/core/lock.lisp', 'src/core/package.lisp'):
            for m in MUT_ALLOWS_RE.finditer(clean):
                line = clean[:m.start()].count('\n') + 1
                bad.append((rel, line, 'only src/core/lock.lisp may reference *ctil-lock-allows*'))
        if rel != 'src/core/lock.lisp':
            for m in MACRO_DEF_RE.finditer(clean):
                form = extract_form(clean, m.start())
                if SYM_ALLOW_RE.search(form):
                    line = clean[:m.start()].count('\n') + 1
                    bad.append((rel, line, 'defmacro/macrolet outside src/core/lock.lisp may not wrap lock-allow'))
        n = 0
        for m in CALL_RE.finditer(clean):
            form = extract_form(clean, m.start())
            line = clean[:m.start()].count('\n') + 1
            n += 1
            if not OWNER_OR_ISSUE_RE.search(form):
                bad.append((rel, line, 'lock-allow must name a non-empty :issue or :owner'))
        if n > 0:
            counts[rel] = n
    return counts, bad


def read_left(root):
    path = os.path.join(root, LEFT)
    left = {}
    if not os.path.isfile(path):
        return left
    with open(path, 'r', encoding='utf-8') as fh:
        for lineno, line in enumerate(fh, 1):
            s = line.strip()
            if not s or s.startswith('#'):
                continue
            parts = s.split()
            if len(parts) != 2 or not parts[1].isdigit():
                raise ValueError(f'{LEFT}:{lineno}: expected "PATH COUNT", got {line!r}')
            left[parts[0]] = int(parts[1])
    return left


def write_left(root, counts):
    path = os.path.join(root, LEFT)
    lines = [
        '# Ratchet for (lock-allow ...) entries in src/ (#5210).',
        '# Counts may only shrink; run tools/ci/check-lock-allows.py --update after removing entries.',
    ]
    for rel in sorted(counts):
        lines.append(f'{rel} {counts[rel]}')
    with open(path, 'w', encoding='utf-8', newline='\n') as fh:
        fh.write('\n'.join(lines) + '\n')


def main(argv):
    update = False
    args = [a for a in argv[1:] if a != '--update']
    if '--update' in argv[1:]:
        update = True
    root = args[0] if args else os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
    counts, bad = scan_tree(root)
    if bad:
        for rel, line, msg in bad:
            print(f'{rel}:{line}: {msg}', file=sys.stderr)
        return 1
    if update:
        write_left(root, counts)
        print(f'check-lock-allows: updated {LEFT} ({sum(counts.values())} entries in {len(counts)} files)')
        return 0
    left = read_left(root)
    errs = []
    for rel in sorted(set(counts) | set(left)):
        got = counts.get(rel, 0)
        lim = left.get(rel, 0)
        if got > lim:
            errs.append(f'{rel}: {got} lock-allow entries exceeds baseline {lim} in {LEFT} (only shrinks)')
        elif got < lim:
            errs.append(f'{rel}: {got} lock-allow entries is below baseline {lim} in {LEFT} (run --update)')
    if errs:
        for e in errs:
            print(e, file=sys.stderr)
        return 1
    print(f'check-lock-allows: {sum(counts.values())} entries left in {len(counts)} files')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
