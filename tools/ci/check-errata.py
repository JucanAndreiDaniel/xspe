#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Validate DEFERRATA rows across src/ and keep docs/errata.md's table in sync (#4286).

Checks:
  1. Every DEFERRATA row in src/ has valid structure, closed :blame/:worst/:source/:effect enums,
     :issue on :blame :ours, and :lifts on :refuse / :ours / :untried rows.
  2. Every model named in a row's :model / :models exists as a declared model in src/isa/.
  3. Something in src/ reads every row (by row name, refusal :scope, price :key, substitute :from/:to,
     wait :kind, or flush :kind).
  4. The Markdown table between <!-- errata --> and <!-- /errata --> in docs/errata.md matches the
     exact table derived from the rows (pass --write to regenerate it).

Usage:
    python3 tools/ci/check-errata.py [--root DIR] [--write]
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

BLAMES = frozenset({':chip', ':driver', ':firmware', ':ours', ':unknown', ':untried'})
WORSTS = frozenset({':slow', ':wrong-result', ':lost-channel', ':hung-card', ':hung-desktop', ':unknown'})
ALLOWED_KEYS = frozenset({
    ':model', ':models', ':steppings', ':revisions', ':driver', ':firmware', ':kernel',
    ':blame', ':issue', ':worst', ':what', ':source', ':test', ':needs-card', ':lifts', ':effect',
})

MARKER_START = '<!-- errata -->'
MARKER_END = '<!-- /errata -->'

MODEL_DEF_RE = re.compile(
    r'\(\s*(?:defmodel|defcostmodel|defi915-model|define-[a-z0-9-]+-model|register-[a-z0-9-]+-cost)\s+'
    r"'?([A-Za-z0-9_.*+\-/<>=!?$]+)",
    re.IGNORECASE,
)


class Sym(str):
    pass


class Str(str):
    pass


def tokenize_lisp(text):
    tokens = []
    i = 0
    n = len(text)
    line = 1
    while i < n:
        ch = text[i]
        if ch in ' \t\r':
            i += 1
        elif ch == '\n':
            line += 1
            i += 1
        elif ch == ';':
            while i < n and text[i] != '\n':
                i += 1
        elif ch == '#' and i + 1 < n and text[i + 1] == '|':
            depth = 1
            i += 2
            while i < n and depth > 0:
                if text[i] == '\n':
                    line += 1
                    i += 1
                elif text[i] == '#' and i + 1 < n and text[i + 1] == '|':
                    depth += 1
                    i += 2
                elif text[i] == '|' and i + 1 < n and text[i + 1] == '#':
                    depth -= 1
                    i += 2
                else:
                    i += 1
        elif ch == '(':
            tokens.append(('(', line))
            i += 1
        elif ch == ')':
            tokens.append((')', line))
            i += 1
        elif ch == '"':
            start_line = line
            i += 1
            buf = []
            while i < n and text[i] != '"':
                if text[i] == '\\' and i + 1 < n:
                    i += 1
                    buf.append(text[i])
                    if text[i] == '\n':
                        line += 1
                    i += 1
                else:
                    if text[i] == '\n':
                        line += 1
                    buf.append(text[i])
                    i += 1
            if i < n:
                i += 1
            tokens.append((Str(''.join(buf)), start_line))
        elif ch in "'`,":
            if ch == ',' and i + 1 < n and text[i + 1] == '@':
                i += 2
            else:
                i += 1
        elif ch == '#' and i + 1 < n and text[i + 1] in ("'", '\\', 'x', 'X', 'b', 'B', 'o', 'O', ':'):
            start_line = line
            if text[i + 1] == '\\':
                i += 2
                while i < n and text[i] not in ' \t\r\n()";':
                    i += 1
                tokens.append((Sym('#char'), start_line))
            elif text[i + 1] == "'":
                i += 2
            else:
                j = i + 2
                while j < n and text[j] not in ' \t\r\n()";':
                    j += 1
                tok = text[i:j]
                if text[i + 1] in 'xX':
                    try:
                        tokens.append((int(tok[2:], 16), start_line))
                    except ValueError:
                        tokens.append((Sym(tok.lower()), start_line))
                else:
                    tokens.append((Sym(tok.lower()), start_line))
                i = j
        else:
            start_line = line
            j = i
            while j < n and text[j] not in ' \t\r\n()";':
                j += 1
            tok = text[i:j]
            i = j
            if re.fullmatch(r'[+-]?\d+', tok):
                tokens.append((int(tok), start_line))
            elif re.fullmatch(r'[+-]?\d+\.\d+', tok):
                tokens.append((float(tok), start_line))
            else:
                tokens.append((Sym(tok.lower()), start_line))
    return tokens


def parse_forms(text):
    tokens = tokenize_lisp(text)
    forms = []
    pos = 0
    n = len(tokens)

    def read_one():
        nonlocal pos
        tok, ln = tokens[pos]
        pos += 1
        if tok == '(':
            lst = []
            while pos < n and tokens[pos][0] != ')':
                lst.append(read_one()[0])
            if pos < n:
                pos += 1
            return lst, ln
        return tok, ln

    while pos < n:
        if tokens[pos][0] == ')':
            pos += 1
            continue
        forms.append(read_one())
    return forms


def walk_forms(form, line, out):
    if isinstance(form, list) and form:
        head = form[0]
        if isinstance(head, Sym) and head.split(':')[-1] == 'deferrata':
            out.append((line, form))
        for item in form:
            if isinstance(item, list):
                walk_forms(item, line, out)


def plist_to_dict(items):
    if len(items) % 2 != 0:
        return None
    d = {}
    for i in range(0, len(items), 2):
        k, v = items[i], items[i + 1]
        if not (isinstance(k, Sym) and k.startswith(':')):
            return None
        d[str(k)] = v
    return d


def is_nonempty_str(x):
    return isinstance(x, Str) and len(x) > 0


def is_sym_name(x):
    return isinstance(x, Sym) and x != 'nil' and not x.startswith(':')


def strip_pkg(sym):
    return str(sym).split(':')[-1].lower()


def collect_declared_models(root):
    models = set()
    isa_dir = root / 'src' / 'isa'
    if not isa_dir.exists():
        return models
    for path in isa_dir.rglob('*.lisp'):
        text = path.read_text(encoding='utf-8', errors='replace')
        # strip line comments before matching
        lines = []
        for raw in text.splitlines():
            in_str = False
            esc = False
            cut = len(raw)
            for idx, ch in enumerate(raw):
                if esc:
                    esc = False
                elif ch == '\\' and in_str:
                    esc = True
                elif ch == '"':
                    in_str = not in_str
                elif ch == ';' and not in_str:
                    cut = idx
                    break
            lines.append(raw[:cut])
        clean = '\n'.join(lines)
        for m in MODEL_DEF_RE.finditer(clean):
            name = m.group(1).lower()
            if not name.startswith((':', '&', ',')):
                models.add(name)
    return models


def collect_errata(root):
    rows = []
    errors = []
    src_dir = root / 'src'
    for path in sorted(src_dir.rglob('*.lisp')):
        rel = path.relative_to(root).as_posix()
        if rel == 'src/core/errata.lisp':
            continue
        text = path.read_text(encoding='utf-8', errors='replace')
        if 'deferrata' not in text.lower():
            continue
        found = []
        for form, ln in parse_forms(text):
            # skip defmacro deferrata itself
            if isinstance(form, list) and len(form) >= 2 and isinstance(form[0], Sym) and form[0] == 'defmacro':
                continue
            walk_forms(form, ln, found)
        for ln, form in found:
            if len(form) < 2 or not is_sym_name(form[1]):
                errors.append(f'{rel}:{ln}: deferrata requires a non-keyword symbol name')
                continue
            name = strip_pkg(form[1])
            props = plist_to_dict(form[2:])
            if props is None:
                errors.append(f'{rel}:{ln}: deferrata {name}: body must be keyword-value pairs')
                continue
            unknown = set(props.keys()) - ALLOWED_KEYS
            if unknown:
                errors.append(f'{rel}:{ln}: deferrata {name}: unknown attributes {sorted(unknown)}')
            if ':model' in props and ':models' in props:
                errors.append(f'{rel}:{ln}: deferrata {name}: give :model or :models, not both')
                continue
            if ':model' in props:
                models_raw = [props[':model']]
            else:
                models_raw = props.get(':models')
            if not (isinstance(models_raw, list) and models_raw and all(is_sym_name(m) for m in models_raw)):
                errors.append(f'{rel}:{ln}: deferrata {name}: :models must be a non-empty list of model symbols')
                continue
            models = [strip_pkg(m) for m in models_raw]
            blame = str(props.get(':blame', ''))
            if blame not in BLAMES:
                errors.append(f'{rel}:{ln}: deferrata {name}: invalid :blame {blame!r}')
            issue = props.get(':issue')
            if blame == ':ours' and issue is None:
                errors.append(f'{rel}:{ln}: deferrata {name}: :blame :ours requires :issue')
            worst = str(props.get(':worst', ''))
            if worst not in WORSTS:
                errors.append(f'{rel}:{ln}: deferrata {name}: invalid :worst {worst!r}')
            what = props.get(':what')
            if not is_nonempty_str(what):
                errors.append(f'{rel}:{ln}: deferrata {name}: :what must be a non-empty string')
            source = props.get(':source')
            if not (isinstance(source, list) and source and isinstance(source[0], Sym)):
                errors.append(f'{rel}:{ln}: deferrata {name}: missing or invalid :source')
            else:
                sk = str(source[0])
                if sk == ':none' and blame != ':untried':
                    errors.append(f'{rel}:{ln}: deferrata {name}: (:none ...) source only allowed when :blame is :untried')
                elif sk == ':run':
                    rd = plist_to_dict(source[1:])
                    if rd is None or not is_nonempty_str(rd.get(':date')) or not is_nonempty_str(rd.get(':card')):
                        errors.append(f'{rel}:{ln}: deferrata {name}: (:run ...) source needs :date and :card strings')
                elif sk not in (':doc', ':driver', ':both', ':none'):
                    errors.append(f'{rel}:{ln}: deferrata {name}: unknown :source kind {sk}')
            effect = props.get(':effect')
            if not (isinstance(effect, list) and effect and isinstance(effect[0], Sym)):
                errors.append(f'{rel}:{ln}: deferrata {name}: missing or invalid :effect')
                continue
            ek = str(effect[0])
            ed = plist_to_dict(effect[1:])
            if ed is None or ek not in (':refuse', ':price', ':substitute', ':wait', ':flush'):
                errors.append(f'{rel}:{ln}: deferrata {name}: invalid :effect {effect!r}')
                continue
            lifts = props.get(':lifts')
            if (blame in (':ours', ':untried') or ek == ':refuse') and lifts is None:
                errors.append(f'{rel}:{ln}: deferrata {name}: :lifts is required for :refuse, :ours, and :untried rows')
            if lifts is not None:
                ld = plist_to_dict(lifts) if isinstance(lifts, list) else None
                if ld is None or not is_nonempty_str(ld.get(':run')) or not is_nonempty_str(ld.get(':card')):
                    errors.append(f'{rel}:{ln}: deferrata {name}: :lifts needs :run and :card strings')
            rows.append({
                'file': rel, 'line': ln, 'name': name, 'models': models, 'props': props,
                'blame': blame, 'issue': issue, 'worst': worst, 'what': str(what) if isinstance(what, Str) else '',
                'source': source, 'test': props.get(':test'), 'needs_card': props.get(':needs-card') not in (None, Sym('nil')),
                'lifts': plist_to_dict(lifts) if isinstance(lifts, list) else None,
                'effect_kind': ek, 'effect': ed,
            })
    # duplicate row names
    seen = {}
    for r in rows:
        if r['name'] in seen:
            prev = seen[r['name']]
            errors.append(f"{r['file']}:{r['line']}: duplicate deferrata {r['name']} (also at {prev['file']}:{prev['line']})")
        else:
            seen[r['name']] = r
    return rows, errors


def collect_readers(root):
    """Collect every errata query site in src/**/*.lisp (outside src/core/errata.lisp)."""
    direct_names = set()
    refuse_scopes = set()
    price_keys = set()
    subst_pairs = set()
    subst_froms = set()
    wait_kinds = set()
    flush_kinds = set()

    def scan(form):
        if not (isinstance(form, list) and form):
            return
        head = strip_pkg(form[0]) if isinstance(form[0], Sym) else ''
        if head == 'deferrata':
            return
        if head in ('find-erratum', 'erratum-refusal-text', 'erratum-safe-interactive-p') and len(form) >= 2:
            if isinstance(form[1], Sym):
                direct_names.add(strip_pkg(form[1]))
        elif head == 'when-erratum-refused' and len(form) >= 2 and isinstance(form[1], list) and len(form[1]) >= 3:
            if isinstance(form[1][2], Sym) and form[1][2].startswith(':'):
                refuse_scopes.add(str(form[1][2]))
        elif head == 'erratum-refusal-row' and len(form) >= 3:
            if isinstance(form[2], Sym) and form[2].startswith(':'):
                refuse_scopes.add(str(form[2]))
        elif head in ('erratum-price', 'erratum-price-baseline', 'model-price-with-errata') and len(form) >= 3:
            if isinstance(form[2], Sym) and form[2].startswith(':'):
                price_keys.add(str(form[2]))
        elif head == 'erratum-substitute-p' and len(form) >= 3:
            if isinstance(form[2], Sym) and form[2].startswith(':'):
                f = str(form[2])
                subst_froms.add(f)
                if len(form) >= 4 and isinstance(form[3], Sym) and form[3].startswith(':'):
                    subst_pairs.add((f, str(form[3])))
        elif head == 'erratum-wait-cycles' and len(form) >= 3:
            if isinstance(form[2], Sym) and form[2].startswith(':'):
                wait_kinds.add(str(form[2]))
        elif head == 'erratum-flush-p' and len(form) >= 3:
            if isinstance(form[2], Sym) and form[2].startswith(':'):
                flush_kinds.add(str(form[2]))
        for item in form:
            if isinstance(item, list):
                scan(item)

    src_dir = root / 'src'
    for path in sorted(src_dir.rglob('*.lisp')):
        rel = path.relative_to(root).as_posix()
        if rel == 'src/core/errata.lisp':
            continue
        text = path.read_text(encoding='utf-8', errors='replace')
        if 'errat' not in text.lower():
            continue
        for form, _ in parse_forms(text):
            scan(form)

    return {
        'direct_names': direct_names,
        'refuse_scopes': refuse_scopes,
        'price_keys': price_keys,
        'subst_pairs': subst_pairs,
        'subst_froms': subst_froms,
        'wait_kinds': wait_kinds,
        'flush_kinds': flush_kinds,
    }


def row_is_read(row, readers):
    if row['name'] in readers['direct_names']:
        return True
    ek = row['effect_kind']
    ed = row['effect']
    if ek == ':refuse':
        return str(ed.get(':scope', '')) in readers['refuse_scopes']
    if ek == ':price':
        return str(ed.get(':key', '')) in readers['price_keys']
    if ek == ':substitute':
        f = str(ed.get(':from', ''))
        t = str(ed.get(':to', ''))
        return (f, t) in readers['subst_pairs'] or f in readers['subst_froms']
    if ek == ':wait':
        return str(ed.get(':kind', '')) in readers['wait_kinds']
    if ek == ':flush':
        return str(ed.get(':kind', '')) in readers['flush_kinds']
    return False


def md_escape(s):
    return s.replace('|', '\\|')


def format_run(args):
    d = plist_to_dict(args)
    out = f"run {d[':date']} on {d[':card']}"
    if ':program' in d:
        out += f" ({d[':program']})"
    return out


def format_source(src):
    sk = str(src[0])
    if sk == ':doc':
        return str(src[1])
    if sk == ':driver':
        return f"driver: {src[1]}"
    if sk == ':run':
        return format_run(src[1:])
    if sk == ':both':
        return f"{format_source(src[1])}; {format_run(src[2][1:])}"
    if sk == ':none':
        return f"none ({src[1]})"
    return str(src)


def format_effect(ek, ed):
    if ek == ':refuse':
        return f"refuse `{ed[':scope']}`: {ed[':reason']}"
    if ek == ':price':
        out = f"price `{ed[':key']}` = {ed[':cost']}"
        if ':unit' in ed:
            out += f" {str(ed[':unit'])[1:]}"
        if ':baseline' in ed:
            out += f" (base {ed[':baseline']})"
        return out
    if ek == ':substitute':
        out = f"substitute `{ed[':from']}` -> `{ed[':to']}`"
        if ':note' in ed:
            out += f": {ed[':note']}"
        return out
    if ek == ':wait':
        out = f"wait `{ed[':kind']}` {ed[':cycles']} cycles"
        if ':note' in ed:
            out += f": {ed[':note']}"
        return out
    if ek == ':flush':
        out = f"flush `{ed[':kind']}`"
        if ':note' in ed:
            out += f": {ed[':note']}"
        return out
    return str(ed)


def format_test(row):
    parts = []
    if is_nonempty_str(row['test']):
        t = f"`{row['test']}`"
        if row['needs_card']:
            t += ' (card)'
        parts.append(t)
    lifts = row['lifts']
    if lifts:
        l = f"lifts: {lifts[':run']} on {lifts[':card']}"
        if ':issue' in lifts:
            l += f" (#{lifts[':issue']})"
        parts.append(l)
    return '; '.join(parts) if parts else '-'


def render_markdown_table(rows):
    lines = [
        '| Row | Models | Blame | Worst | What | Source | Consequence | Test / Lifts |',
        '|---|---|---|---|---|---|---|---|',
    ]
    for r in sorted(rows, key=lambda x: x['name']):
        models = ', '.join(f'`{m}`' for m in r['models'])
        blame = f"`{r['blame'][1:]}`"
        if r['issue'] is not None:
            blame += f" (#{r['issue']})"
        worst = f"`{r['worst'][1:]}`"
        lines.append(
            f"| `{r['name']}` | {models} | {blame} | {worst} | {md_escape(r['what'])} | "
            f"{md_escape(format_source(r['source']))} | {md_escape(format_effect(r['effect_kind'], r['effect']))} | "
            f"{md_escape(format_test(r))} |"
        )
    return '\n'.join(lines) + '\n'


def check_repo(root, write_docs=False):
    rows, errors = collect_errata(root)
    declared_models = collect_declared_models(root)
    readers = collect_readers(root)

    for r in rows:
        for m in r['models']:
            if m not in declared_models:
                errors.append(f"{r['file']}:{r['line']}: deferrata {r['name']}: model '{m}' is not declared in src/isa/")
        if not row_is_read(r, readers):
            errors.append(f"{r['file']}:{r['line']}: deferrata {r['name']}: no code in src/ reads this row")

    table = render_markdown_table(rows)
    doc_path = root / 'docs' / 'errata.md'
    if not doc_path.exists():
        errors.append('docs/errata.md: missing (expected derived errata table between <!-- errata --> and <!-- /errata -->)')
    else:
        doc_text = doc_path.read_text(encoding='utf-8')
        s = doc_text.find(MARKER_START)
        e = doc_text.find(MARKER_END)
        if s < 0 or e < 0 or e < s:
            errors.append(f'docs/errata.md: missing {MARKER_START} ... {MARKER_END} markers')
        else:
            inner_start = s + len(MARKER_START)
            expected_block = '\n\n' + table + '\n'
            actual_block = doc_text[inner_start:e]
            if actual_block != expected_block:
                if write_docs:
                    new_text = doc_text[:inner_start] + expected_block + doc_text[e:]
                    doc_path.write_text(new_text, encoding='utf-8')
                else:
                    errors.append(
                        'docs/errata.md: table between <!-- errata --> and <!-- /errata --> is out of date; '
                        'run python3 tools/ci/check-errata.py --write'
                    )
    return rows, errors


def main():
    ap = argparse.ArgumentParser(description='Validate DEFERRATA rows and docs/errata.md table.')
    ap.add_argument('--root', type=Path, default=ROOT, help='repository root')
    ap.add_argument('--write', action='store_true', help='update docs/errata.md table in place')
    args = ap.parse_args()
    rows, errors = check_repo(args.root.resolve(), write_docs=args.write)
    if errors:
        for err in errors:
            print(err, file=sys.stderr)
        return 1
    print(f'OK: {len(rows)} errata row(s) checked; models, readers and docs/errata.md match')
    return 0


if __name__ == '__main__':
    sys.exit(main())
