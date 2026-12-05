#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The documentation held to the checkout, each failure a line that names its file and line (test docs_check).
No machine is named here: the machines are the folders of src/sys that have a main.lisp, read when the check
runs, so a new machine is held from the commit that adds it.

- options: the options the emulator binary takes are declared once, in src/run/machine.lisp (every machine's)
  and in each machine's src/sys/<machine>/main.lisp (define-machine-options, src/run/cli.lisp). Each
  declaration file has a page: docs/run.md for the shared ones, the machine's own src/sys/<machine>/README.md
  for a machine's. The page has a table under the marker line <!-- options -->, whose header starts
  | Option | Default |. Each declared option has a row, each row's options are declared there, and each row
  says a default. A file that declares none has no such table
- settings: the platform's settings (environment variables KIT_<NAME>) are the declarations' :setting and :env
  forms. Each is one the resolutes read (CTIL_ENV("<NAME>") in tools/ctil/resolute), and each one they read is
  declared. The page of the file that declares them has a table under <!-- settings -->, whose header starts
  | Variable | Option |, with a row for each and no other, and the option that sets it
- modes: a machine's page has the marker line <!-- modes --> and under it a line with the machine's modes in
  code spans, as its src/sys/<machine>/machine.cmake sets them (XSPE_MACHINE_MODES, in its order; hle when it
  sets none)
- words: what a run says first (its time and scheduler) is said in the same words by src/run/machine.lisp and
  docs/run.md
- mentions: in docs/run.md, README.md, docs/tests.md and the machines' READMEs, an option on a line of a code
  block that runs kit, and a code span that is an option (`--name`, `--name VALUE`), is one a machine
  declares, or one of another program this script lists (OTHER_OPTIONS)
- links: each relative link of README.md, docs/ and the READMEs under src/, tools/ and tests/, in Markdown's
  [text](target) and [name]: target, HTML's src= and href=, outside code, names a file or folder that is
  there. Its anchor is a heading of the Markdown it names, as GitHub makes one, or an <a name=> or id= in
  it; on another file, #L<n> or #L<n>-L<m>, lines the file has
- indexes: a document of docs/ (the notes of docs/handoffs aside) over 100 lines with 3 or more ## and ###
  sections has an ## Index of them, and any such document's ## Index lists its sections as they are. --index
  writes them
- the front page: README.md links every document of docs/ (docs/handoffs aside)

With --kit, a built binary's --help is held to the two pages too (test kit_help_docs): each option and
setting it lists has its row in docs/run.md's tables or the machine's page's, and each shared row is in it.

    tools/ci/check-docs.py [--root DIR] [--index] [--kit BINARY --machine NAME]

The Markdown reading (links, anchors, indexes) is ScarletNX's scripts/check-docs.py's.
"""

import argparse
import bisect
import re
import subprocess
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[2]
RUN_DOC = 'docs/run.md'
SHARED = 'src/run/machine.lisp'
LINKED = ('README.md', 'docs', 'src', 'tools', 'tests')  # the documents whose links are held
MENTIONS = ('README.md', 'docs/run.md', 'docs/tests.md', 'src/sys')  # the documents whose option mentions are held
RESOLUTES = 'tools/ctil/resolute'
INDEX_LINES = 100  # a document longer than this carries an ## Index
INDEX_SECTIONS = 3  # of at least this many sections
# what a run's first line is made of (src/run/machine.lisp's say-run-mode), said the same way in docs/run.md
RUN_WORDS = (
    'time paced',
    'time deterministic',
    'guest threads on host threads',
    'guest threads on the deterministic scheduler',
)
# options of other programs the documents name, by whose they are: a `--name` in MENTIONS that no machine
# declares and that is not here is a stale or misspelt option of the binary
OTHER_OPTIONS = {
    '--build': 'cmake',
    '--target': 'cmake',
    '--test-dir': 'ctest',
    '--emit': 'ctil',
    '--enable-gpl': "FFmpeg's configure",
    '--enable-nonfree': "FFmpeg's configure",
    '--fw': 'tools/emummc',
    '--mariko': 'tools/emummc',
    '--exfat': 'tools/emummc',
    '--disassemble': 'llvm-mc',
    '--cpu-caches': 'the aether64 emulator',
}

FENCE = re.compile(r'^\s*(```|~~~)')
HEADING = re.compile(r'^(#{1,6})\s+(.*?)\s*#*\s*$')
INDEX_LINK = re.compile(r'^\s*[*-] \[.*\]\(#[^)]*\)\s*$')
CODE_SPAN = re.compile(r'(`+)(.+?)\1')
# a reference definition: its target, an optional title, and nothing else on the line (a line of prose that
# starts with [NAME]: is none)
REFERENCE = re.compile(r'^ {0,3}\[[^\]]+\]:[ \t]*(<[^>]*>|\S+)[ \t]*(?:"[^"]*"|\'[^\']*\'|\([^)]*\))?[ \t]*$', re.M)
HTML_LINK = re.compile(r'\b(?:src|href)\s*=\s*"([^"]*)"')
HTML_ANCHOR = re.compile(r'<a\s[^>]*\bname\s*=\s*"([^"]+)"|\bid\s*=\s*"([^"]+)"')
SCHEME = re.compile(r'^[A-Za-z][A-Za-z0-9+.-]*:')
LINE_ANCHOR = re.compile(r'^L(\d+)(?:-L(\d+))?$')
OPTION_FORM = re.compile(r'\(:(flag|number|setting|path)\s+"(--[a-z0-9-]+)"(?:\s+"([A-Z0-9_]+)")?')
ENV_FORM = re.compile(r'\(:env\s+"([A-Z0-9_]+)"')
ENV_READ = re.compile(r'CTIL_ENV\("([A-Z0-9_]+)"\)')
OPTION_WORD = re.compile(r'(?<![\w-])--[a-z][a-z0-9-]*')
MARKER = re.compile(r'^<!--\s*(options|settings|modes)\s*-->\s*$')
MODES_SET = re.compile(r'^\s*set\(XSPE_MACHINE_MODES\s+([a-z ]+)\)', re.M)
KIT_LINE = re.compile(r'(^|[\s/|])kit(\.elf)?\s', re.I)


class Failures(list):
    def add(self, path, line, text):
        self.append(f'{path}:{line}: {text}' if line else f'{path}: {text}')


# ---- Markdown ----
def prose_lines(text):
    """the lines of text with fenced code and inline code blanked, so neither links nor makes headings"""
    out, fenced = [], False
    for line in text.split('\n'):
        if FENCE.match(line):
            fenced = not fenced
            out.append('')
            continue
        out.append('' if fenced else CODE_SPAN.sub(lambda m: ' ' * len(m.group(0)), line))
    return out


def headings(text):
    """(line index, level, text) of each heading outside fenced code"""
    out, fenced = [], False
    for i, line in enumerate(text.split('\n')):
        if FENCE.match(line):
            fenced = not fenced
            continue
        m = None if fenced else HEADING.match(line)
        if m:
            out.append((i, len(m.group(1)), m.group(2)))
    return out


def slug(text, seen):
    """the anchor GitHub gives a heading: its text as shown (links' words, no code marks or emphasis), lowercase,
    letters, digits, - and _ kept, each space a -, numbered from -1 when an earlier heading had it"""
    text = re.sub(r'!?\[([^\]]*)\]\([^)]*\)', r'\1', text)
    text = re.sub(r'<[^>]+>', '', text)
    text = re.sub(r'[`*]', '', text)
    text = re.sub(r'(?<![A-Za-z0-9])_+|_+(?![A-Za-z0-9])', '', text)  # emphasis; a_b keeps its _
    base = re.sub(r'[^\w\- ]', '', text.lower()).replace(' ', '-')
    n = seen.get(base, 0)
    seen[base] = n + 1
    return base if n == 0 else f'{base}-{n}'


def anchors(text):
    """every anchor a Markdown document has: its headings' and its HTML names and ids"""
    seen, out = {}, set()
    for _, _, name in headings(text):
        out.add(slug(name, seen))
    for line in prose_lines(text):
        for m in HTML_ANCHOR.finditer(line):
            out.add(m.group(1) or m.group(2))
    return out


def links(text):
    """(line number, target) of each link of a Markdown document, outside code"""
    lines = prose_lines(text)
    prose = '\n'.join(lines)
    starts = [0]  # where each line starts in prose
    for line in lines[:-1]:
        starts.append(starts[-1] + len(line) + 1)

    def number(offset):
        return bisect.bisect_right(starts, offset)

    out = []
    for m in re.finditer(r'\]\(', prose):
        # the target runs to the ) that closes the (, a <target> or a "title" aside
        i, depth = m.end(), 1
        while i < len(prose) and depth:
            depth += {'(': 1, ')': -1}.get(prose[i], 0)
            i += 1
        inner = prose[m.end() : i - 1].strip()
        if inner.startswith('<'):
            target = inner[1 : inner.find('>')] if '>' in inner else inner[1:]
        else:
            target = inner.split()[0] if inner.split() else ''
        out.append((number(m.start()), target))
    for m in REFERENCE.finditer(prose):
        out.append((number(m.start()), m.group(1).strip('<>')))
    for m in HTML_LINK.finditer(prose):
        out.append((number(m.start()), m.group(1)))
    return sorted(out)


def in_order(paths):
    """paths in the code point order of their names, as on Linux: Windows compares its paths case folded"""
    return sorted(paths, key=lambda p: p.parts)


def documents(root, names):
    out = []
    for name in names:
        path = root / name
        if path.is_dir():
            out += in_order(p for p in path.rglob('*.md') if p.is_file())
        elif path.is_file():
            out.append(path)
    return out


def check_links(root, docs, failures):
    texts = {}

    def text_of(path):
        if path not in texts:
            texts[path] = path.read_text(encoding='utf-8', errors='replace')
        return texts[path]

    for doc in docs:
        name = doc.relative_to(root).as_posix()
        for line, target in links(text_of(doc)):
            if not target or SCHEME.match(target) or target.startswith('//'):
                continue
            path, _, anchor = target.partition('#')
            path = unquote(path.split('?')[0])
            if path:
                dest = (root / path.lstrip('/')) if path.startswith('/') else (doc.parent / path)
                try:
                    dest.resolve().relative_to(root.resolve())
                except ValueError:
                    failures.add(name, line, f'{target}: outside the checkout')
                    continue
                if not dest.exists():
                    failures.add(name, line, f'{target}: {path} is not there')
                    continue
            else:
                dest = doc
            if not anchor:
                continue
            if dest.is_dir():
                failures.add(name, line, f'{target}: #{anchor} on a folder, which has no anchors')
            elif dest.suffix.lower() == '.md':
                if anchor not in anchors(text_of(dest)):
                    where = 'this document' if dest == doc else dest.resolve().relative_to(root.resolve()).as_posix()
                    failures.add(name, line, f'{target}: {where} has no heading or name with the anchor #{anchor}')
            else:
                m = LINE_ANCHOR.match(anchor)
                if not m:
                    failures.add(name, line, f'{target}: #{anchor} on a file that is not Markdown takes #L<n> alone')
                    continue
                count = len(text_of(dest).splitlines())
                last = int(m.group(2) or m.group(1))
                if last > count:
                    failures.add(name, line, f'{target}: line {last} is past the end of {path} ({count} lines)')


# ---- indexes ----
def index_block(lines):
    """(start, end) of the ## Index heading and the links under it, blank lines around them taken; None for none. A
    section named Index whose text opens with anything but a link is a section, not the index"""
    for i, level, name in headings('\n'.join(lines)):
        if level == 2 and name.strip().lower() == 'index':
            first = next((line for line in lines[i + 1 :] if line.strip()), '')
            if not INDEX_LINK.match(first):
                continue
            end = i + 1
            while end < len(lines) and (not lines[end].strip() or INDEX_LINK.match(lines[end])):
                end += 1
            return i, end
    return None


def indexed(text):
    """text with its ## Index made again: the ## and ### headings after the title, ### under their ##. An index
    already there is replaced where it is, a new one goes right under the title, and a document of fewer than
    INDEX_SECTIONS sections has none"""
    lines = text.split('\n')
    block = index_block(lines)
    if block:
        at, end = block
        rest = lines[:at] + lines[end:]
    else:
        rest = lines
    heads = headings('\n'.join(rest))
    title = next((i for i, level, _ in heads if level == 1), None)
    listed = [(i, level, name) for i, level, name in heads if level in (2, 3) and title is not None and i > title]
    if title is None or len(listed) < INDEX_SECTIONS:
        return '\n'.join(rest)
    if not block:
        at = title + 1
        while at < len(rest) and not rest[at].strip():
            rest = rest[:at] + rest[at + 1 :]
    # anchors in document order, the index's own among them where it stands
    seen, entries, mine = {}, [], False
    for i, level, name in heads:
        if not mine and i >= at:
            slug('Index', seen)
            mine = True
        a = slug(name, seen)
        if (i, level, name) in listed:
            entries.append(('  ' if level == 3 else '') + f'* [{name}](#{a})')
    if not mine:
        slug('Index', seen)
    tail = rest[at:]
    while tail and not tail[0].strip():
        tail = tail[1:]
    head = rest[:at]
    while head and not head[-1].strip():
        head = head[:-1]
    return '\n'.join(head + ['', '## Index', ''] + entries + [''] + tail)


def has_index(text):
    return any(level == 2 and name.strip().lower() == 'index' for _, level, name in headings(text))


def check_indexes(root, docs, failures, write):
    for doc in docs:
        text = doc.read_text(encoding='utf-8')
        made = indexed(text)
        long = len(text.rstrip('\n').split('\n')) > INDEX_LINES
        if not (long or has_index(text)) or made == text:
            continue
        name = doc.relative_to(root).as_posix()
        if write:
            doc.write_text(made, encoding='utf-8')
            print(f'{name}: index written')
        elif has_index(text):
            failures.add(name, 0, '## Index does not list its sections as they are: run tools/ci/check-docs.py --index')
        else:
            failures.add(
                name,
                0,
                f'over {INDEX_LINES} lines with {INDEX_SECTIONS} or more sections and no ## Index: '
                'run tools/ci/check-docs.py --index',
            )


def check_front_page(root, failures):
    index = root / 'README.md'
    linked = set()
    for _, target in links(index.read_text(encoding='utf-8')):
        path = unquote(target.partition('#')[0])
        if path and not SCHEME.match(path):
            linked.add((index.parent / path).resolve())
    for doc in in_order((root / 'docs').glob('*.md')):
        if doc.resolve() not in linked:
            failures.add('README.md', 0, f'does not link {doc.relative_to(root).as_posix()}')


# ---- the declarations ----
def lisp_code(text):
    """a Lisp file's text with each ; comment blanked (a ; in a string stays), line for line"""
    out = []
    for line in text.split('\n'):
        quoted, k = False, 0
        while k < len(line):
            c = line[k]
            if c == '\\' and quoted:
                k += 1
            elif c == '"':
                quoted = not quoted
            elif c == ';' and not quoted:
                break
            k += 1
        out.append(line[:k])
    return '\n'.join(out)


class Declared:
    """what a Lisp file declares: options[name] = line, settings[NAME] = (line, the option that sets it or '')"""

    def __init__(self, path):
        self.options, self.settings = {}, {}
        if not path.is_file():
            return
        code = lisp_code(path.read_text(encoding='utf-8'))
        for m in OPTION_FORM.finditer(code):
            line = code.count('\n', 0, m.start()) + 1
            self.options.setdefault(m.group(2), line)
            if m.group(1) == 'setting':
                self.settings.setdefault(m.group(3), (line, m.group(2)))
        for m in ENV_FORM.finditer(code):
            self.settings.setdefault(m.group(1), (code.count('\n', 0, m.start()) + 1, ''))


def declarations(root):
    """{'shared': Declared, '<machine>': Declared, ...} of src/run/machine.lisp and each src/sys/*/main.lisp"""
    out = {'shared': Declared(root / SHARED)}
    for main in in_order((root / 'src/sys').glob('*/main.lisp')):
        out[main.parent.name] = Declared(main)
    return out


def declared_file(name):
    return SHARED if name == 'shared' else f'src/sys/{name}/main.lisp'


# ---- the pages' tables ----
def page(name):
    """the document that holds a declaration file's tables: docs/run.md for the shared ones, the machine's own
    README for a machine's"""
    return RUN_DOC if name == 'shared' else f'src/sys/{name}/README.md'


def cells(line):
    """the cells of a table row, a \\| in one kept"""
    parts = re.split(r'(?<!\\)\|', line.strip())
    return [p.strip().replace('\\|', '|') for p in parts[1:-1]]


def spans(cell):
    return [m.group(2).strip() for m in CODE_SPAN.finditer(cell)]


def marked(text):
    """[(kind, the marker's line, header cells, [(line, cells)])] of what follows each marker line: the table
    under <!-- options --> or <!-- settings -->, the one line under <!-- modes --> (as a header, no rows)"""
    lines, out, k = text.split('\n'), [], 0
    while k < len(lines):
        m = MARKER.match(lines[k])
        if not m:
            k += 1
            continue
        kind, at = m.group(1), k + 1
        k += 1
        while k < len(lines) and not lines[k].strip():
            k += 1
        if kind == 'modes':
            out.append((kind, at, [lines[k]] if k < len(lines) else [], []))
            continue
        rows = []
        while k < len(lines) and lines[k].lstrip().startswith('|'):
            rows.append((k + 1, cells(lines[k])))
            k += 1
        out.append((kind, at, rows[0][1] if rows else [], rows[2:]))
    return out


def check_page(root, name, decl, failures):
    """a declaration file's page against it -> ({option}, {SETTING}) as the page documents them"""
    d, file, doc = decl[name], declared_file(name), page(name)
    path = root / doc
    if not path.is_file():
        failures.add(doc, 0, f'is not there: the page of the machine {name}, with its modes and its options ({file})')
        return set(), set()
    found = {}
    for kind, at, header, rows in marked(path.read_text(encoding='utf-8')):
        if kind in found:
            failures.add(doc, at, f'a second <!-- {kind} -->: the first is at line {found[kind][0]}')
            continue
        found[kind] = (at, header, rows)
    options, settings = {}, {}
    # the options
    if 'options' in found:
        at, header, rows = found['options']
        if not d.options:
            failures.add(doc, at, f'a table under <!-- options -->, and {file} declares no option')
        elif [h.lower() for h in header[:2]] != ['option', 'default']:
            failures.add(doc, at, 'the table under <!-- options --> does not start | Option | Default |')
        else:
            for line, row in rows:
                names = [s.split()[0] for s in spans(row[0]) if s.startswith('--')]
                if not names:
                    failures.add(doc, line, 'a row with no option in its first cell (`--name`)')
                if len(row) < 2 or not row[1]:
                    failures.add(doc, line, f'{", ".join(names)}: the Default cell is empty (a flag\'s is off)')
                for n in names:
                    if n in options:
                        failures.add(doc, line, f'{n} has a row already, at line {options[n]}')
                    options[n] = line
                    if n not in d.options:
                        where = next((k for k in decl if n in decl[k].options), None)
                        hint = f'; {declared_file(where)} declares it: its row goes in {page(where)}' if where else ': no machine does'
                        failures.add(doc, line, f'{n} is not an option {file} declares{hint}')
            for n, line in sorted(d.options.items(), key=lambda kv: kv[1]):
                if n not in options:
                    failures.add(file, line, f'{n} has no row in {doc}\'s table under <!-- options -->')
    elif d.options:
        failures.add(
            doc,
            0,
            f'no table under <!-- options --> for the {len(d.options)} options {file} declares '
            f'({", ".join(sorted(d.options))})',
        )
    # the settings
    if 'settings' in found:
        at, header, rows = found['settings']
        if not d.settings:
            failures.add(doc, at, f'a table under <!-- settings -->, and {file} declares no setting')
        elif [h.lower() for h in header[:2]] != ['variable', 'option']:
            failures.add(doc, at, 'the table under <!-- settings --> does not start | Variable | Option |')
        else:
            for line, row in rows:
                names = [s[4:] for s in spans(row[0]) if s.startswith('KIT_')]
                if len(names) != 1 or len(row) < 3:
                    failures.add(doc, line, 'a settings row is | `KIT_<NAME>` | its option or nothing | what |')
                    continue
                n = names[0]
                option = next((s.split()[0] for s in spans(row[1]) if s.startswith('--')), '')
                if n in settings:
                    failures.add(doc, line, f'KIT_{n} has a row already, at line {settings[n]}')
                settings[n] = line
                if n not in d.settings:
                    where = next((k for k in decl if n in decl[k].settings), None)
                    hint = f'; {declared_file(where)} declares it: its row goes in {page(where)}' if where else ': no machine does'
                    failures.add(doc, line, f'KIT_{n} is not a setting {file} declares{hint}')
                elif d.settings[n][1] != option:
                    failures.add(
                        doc,
                        line,
                        f'KIT_{n}: the Option cell says {option or "nothing"}, and {file} declares '
                        f'{d.settings[n][1] or "no option for it"}',
                    )
            for n, (line, _) in sorted(d.settings.items(), key=lambda kv: kv[1][0]):
                if n not in settings:
                    failures.add(file, line, f'KIT_{n} has no row in {doc}\'s table under <!-- settings -->')
    elif d.settings:
        failures.add(
            doc,
            0,
            f'no table under <!-- settings --> for the {len(d.settings)} settings {file} declares '
            f'({", ".join("KIT_" + n for n in sorted(d.settings))})',
        )
    # the modes: a machine's
    if name != 'shared':
        cmake = f'src/sys/{name}/machine.cmake'
        m = MODES_SET.search((root / cmake).read_text(encoding='utf-8')) if (root / cmake).is_file() else None
        modes = m.group(1).split() if m else ['hle']
        shown = ', '.join(f'`{x}`' for x in modes)
        if 'modes' not in found:
            failures.add(doc, 0, f'no line under <!-- modes --> with the machine\'s modes, as {cmake} sets them ({shown})')
        else:
            at, header, _ = found['modes']
            said = [x for x in spans(header[0] if header else '') if x in ('hle', 'mle', 'lle')]
            if said != modes:
                failures.add(
                    doc,
                    at + 1,
                    f'the line under <!-- modes --> says {", ".join(said) or "no mode"}, and {cmake} sets '
                    f'{", ".join(modes)} (the first is the default)',
                )
    return set(options), set(settings)


def check_pages(root, decl, failures):
    """every declaration file's page -> {name: ({option}, {SETTING})}"""
    return {name: check_page(root, name, decl, failures) for name in decl}


def check_settings_read(root, decl, failures):
    """each setting the resolutes read is declared, each declared one is read, and one name has one option"""
    declared = {}  # NAME -> (file, line, option)
    for name, d in decl.items():
        for s, (line, option) in d.settings.items():
            if s in declared and declared[s][2] != option:
                failures.add(
                    declared_file(name),
                    line,
                    f'the setting {s} is set by {option or "no option"} here and by '
                    f'{declared[s][2] or "no option"} in {declared[s][0]}',
                )
            declared.setdefault(s, (declared_file(name), line, option))
    read = {}  # NAME -> (file, line)
    for path in in_order((root / RESOLUTES).rglob('*.[ch]')):
        text = path.read_text(encoding='utf-8', errors='replace')
        for m in ENV_READ.finditer(text):
            read.setdefault(m.group(1), (path.relative_to(root).as_posix(), text.count('\n', 0, m.start()) + 1))
    for s, (file, line) in sorted(read.items()):
        if s not in declared:
            failures.add(
                file,
                line,
                f'KIT_{s} is read here and no machine declares it: a (:setting "--option" "{s}" ...) or '
                f'(:env "{s}" ...) in {SHARED} or the machine\'s main.lisp puts it in --help',
            )
    for s, (file, line, _) in sorted(declared.items()):
        if s not in read:
            failures.add(file, line, f'the setting {s} is declared and no resolute reads it (CTIL_ENV("{s}"))')


def check_words(root, failures):
    code = (root / SHARED).read_text(encoding='utf-8')
    doc = (root / RUN_DOC).read_text(encoding='utf-8')
    for words in RUN_WORDS:
        if words not in code:
            failures.add(SHARED, 0, f'does not say "{words}", which a run\'s first line is made of (RUN_WORDS)')
        if words not in doc:
            failures.add(RUN_DOC, 0, f'does not say "{words}", as a run\'s first line does ({SHARED})')
    if 'run: machine ' not in doc:
        failures.add(RUN_DOC, 0, 'does not show a run\'s first line ("run: machine ...")')


def check_mentions(root, decl, failures):
    known = set()
    for d in decl.values():
        known |= set(d.options)
    for doc in documents(root, MENTIONS):
        name = doc.relative_to(root).as_posix()
        if name.startswith('src/sys/') and doc.name != 'README.md':
            continue
        text = doc.read_text(encoding='utf-8')
        # the rows of the tables under a marker are held as rows (check_page): not said twice
        held = {line for _, _, _, rows in marked(text) for line, _ in rows}
        found, block, fenced = [], [], False  # found: (line, option, the code block it is in or None)
        for k, line in enumerate(text.split('\n'), 1):
            if k in held:
                continue
            if FENCE.match(line):
                fenced = not fenced
                block = []
                continue
            if fenced:
                block.append(line)
                if KIT_LINE.search(line):
                    found += [(k, w, block) for w in OPTION_WORD.findall(line)]
            else:
                found += [
                    (k, s.split()[0], None)
                    for s in spans(line)
                    if re.fullmatch(r'--[a-z][a-z0-9-]*( \S+)?', s)
                ]
        for k, w, block in found:
            # an example of a refusal shows the option refused: the block's own text says so
            if block is not None and any(f'unknown option {w}' in other for other in block):
                continue
            if w not in known and w not in OTHER_OPTIONS:
                failures.add(
                    name, k, f'{w} is not an option any machine declares (nor another program\'s: OTHER_OPTIONS)'
                )


# ---- a built binary's --help ----
def check_kit(root, kit, machine, pages, failures):
    try:
        done = subprocess.run([kit, '--help'], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        failures.add(kit, 0, f'--help did not run: {e}')
        return
    if done.returncode != 0:
        failures.add(kit, 0, f'--help ended with status {done.returncode}: {done.stderr.strip()}')
        return
    listed = set(re.findall(r'^  (--[a-z0-9-]+)', done.stdout, re.M))
    variables = set(re.findall(r'^  KIT_([A-Z0-9_]+)', done.stdout, re.M)) | set(
        re.findall(r'\[KIT_([A-Z0-9_]+)\]$', done.stdout, re.M)
    )
    where = f'{RUN_DOC} or {page(machine)}'
    for n in sorted(listed - pages['shared'][0] - pages[machine][0]):
        failures.add(kit, 0, f'--help lists {n}, which has no row under <!-- options --> in {where}')
    for n in sorted(pages['shared'][0] - listed):
        failures.add(RUN_DOC, 0, f'{n} is in the shared table and {kit} --help does not list it')
    for s in sorted(variables - pages['shared'][1] - pages[machine][1]):
        failures.add(kit, 0, f'--help lists KIT_{s}, which has no row under <!-- settings --> in {where}')
    if not re.search(rf'^this build: machine {re.escape(machine)}, mode (hle|mle|lle) ', done.stdout, re.M):
        failures.add(kit, 0, f'--help has no line "this build: machine {machine}, mode ..."')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--root', type=Path, default=ROOT, help='the checkout (default: this script\'s)')
    ap.add_argument('--index', action='store_true', help='write each ## Index that is missing or stale')
    ap.add_argument('--kit', help='a built binary: its --help against docs/run.md')
    ap.add_argument('--machine', help='with --kit: the machine it was built for (XSPE_MACHINE)')
    args = ap.parse_args()
    if bool(args.kit) != bool(args.machine):
        ap.error('--kit and --machine go together')
    root = args.root.resolve()
    failures = Failures()
    decl = declarations(root)
    pages = check_pages(root, decl, failures)
    if args.kit:
        if args.machine not in decl or args.machine == 'shared':
            ap.error(f'--machine {args.machine}: no src/sys/{args.machine}/main.lisp')
        kit_failures = Failures()
        check_kit(root, args.kit, args.machine, pages, kit_failures)
        failures = kit_failures  # the checkout's own failures are docs_check's
    else:
        check_settings_read(root, decl, failures)
        check_words(root, failures)
        check_mentions(root, decl, failures)
        check_links(root, documents(root, LINKED), failures)
        check_indexes(root, in_order((root / 'docs').glob('*.md')), failures, args.index)
        check_front_page(root, failures)
    for f in failures:
        print(f)
    if failures:
        print(f'{len(failures)} failures', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
