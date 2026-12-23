#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The documentation held to the checkout, each failure a line that names its file and line (test docs_check).
No machine is named here: the machines are the folders of src/sys that have a main.lisp, and those whose
machine.cmake names another's (XSPE_MACHINE_MAIN: the Game Boy Color runs the Game Boy's), read when the check runs,
so a new machine is held from the commit that adds it.

- options: the options the emulator binary takes are declared once, in src/run/machine.lisp (every machine's)
  and in each machine's src/sys/<machine>/main.lisp (define-machine-options, src/run/cli.lisp); a machine that
  runs another's main.lisp takes its options and their page. Each
  declaration file has a page: docs/run.md for the shared ones, the machine's own src/sys/<machine>/README.md
  for a machine's. The page has a table under the marker line <!-- options -->, whose header starts
  | Option | Default |. Each declared option has a row, each row's options are declared there, and each row
  says a default. A file that declares none has no such table
- settings: the platform's settings (KIT_<NAME>) are the declarations' :setting forms and the subsystems'
  define-host-setting (src/core/host.lisp), each with the option that sets it (a define-host-setting's :option, else
  --name in lower case, each _ a -). Each is one the resolutes read (CTIL_N(setting)("<NAME>"), or CTIL_ENV("<NAME>")
  where one still reads the environment, in tools/ctil/resolute) or the Lisp of src/ does (host-setting-given,
  host-setting-byte and host-setting-fresh-dir, src/core/setting.lisp), and each one they read is declared. The page of the file that declares them has a table under
  <!-- settings -->, whose header starts | Variable | Option |, with a row for each and no other, and the option
  that sets it; --help's option of a setting has its row there
- modes: a machine's page has the marker line <!-- modes --> and under it a line with the machine's modes in
  code spans, as its src/sys/<machine>/machine.cmake sets them (XSPE_MACHINE_MODES, in its order, then each
  list(APPEND XSPE_MACHINE_MODES ...); hle when it sets none). A machine whose machine.cmake names its own
  main.lisp and, for a mode, another folder's (the PS3's lle runs src/sys/ps3/hw/main.lisp) runs its own: that
  folder is a part of the machine, its page has the table of its options and the machine's page the modes
- words: what a run says first (its CPU, time and scheduler) is said in the same words by src/run/machine.lisp and
  docs/run.md
- mentions: in docs/run.md, README.md, docs/tests.md and the machines' READMEs, an option on a line of a code
  block that runs kit, and a code span that is an option (`--name`, `--name VALUE`), is one a machine
  declares (a setting's option among them), or one of another program this script lists (OTHER_OPTIONS)
- links: each relative link of README.md, docs/ and the READMEs under src/, tools/ and tests/, in Markdown's
  [text](target) and [name]: target, HTML's src= and href=, outside code, names a file or folder that is
  there. Its anchor is a heading of the Markdown it names, as GitHub makes one, or an <a name=> or id= in
  it; on another file, #L<n> or #L<n>-L<m>, lines the file has
- paths: in README.md, AGENTS.md, docs/ and .claude/, a code span that is a path under a folder of ours
  (`src/isa/...`, `cmake/x.cmake`) names a file or folder that is there. Not held: docs/refs.md (other projects'
  sources), docs/handoffs and docs/todo (history and what is still to be written), and the plans of PLANS. What is
  left is in tools/ci/doc-paths-left.txt, DOCUMENT PATH a line, which may only shrink: a line that is no longer
  needed is a failure too
- indexes: a document of docs/ (the notes of docs/handoffs aside) over 100 lines with 3 or more ## and ###
  sections has an ## Index of them, and any such document's ## Index lists its sections as they are. --index
  writes them
- the front page: README.md links every document of docs/ (docs/handoffs aside)
- processors: in docs/processors.md, a row whose In xspe cell says no (a new ISA area needed) for a processor
  named after a folder of src/isa says yes or model, or names that folder in a code span with the reason
- tools: each folder of tools/ has a row in docs/tools.md, whose first cell is the code span `tools/<name>`, and
  each such row names a folder that is there

With --kit, a built binary's --help is held to the two pages too (test kit_help_docs): each option and
setting it lists has its row in docs/run.md's tables or the machine's page's, and each shared row is in it, or is
an option the build left out ((:refuse "--name" "why"), src/run/cli.lisp) that the binary refuses with its why.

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
TOOLS_DOC = 'docs/tools.md'
PROCESSORS_DOC = 'docs/processors.md'
TOOL_ROW = re.compile(r'^\|\s*`tools/([^`/\s]+)`\s*\|')
PATHS = ('README.md', 'AGENTS.md', 'docs', '.claude')  # the documents whose paths in code spans are held
PATHS_NOT = ('docs/refs.md', 'docs/handoffs/', 'docs/todo/', '.claude/skills/ste100/test/')
PLANS = ('docs/plan.md', 'docs/ps3-host.md')  # they name what is to be made
PATHS_LEFT = 'tools/ci/doc-paths-left.txt'
INDEX_LINES = 100  # a document longer than this carries an ## Index
INDEX_SECTIONS = 3  # of at least this many sections
# what a run's first line is made of (src/run/machine.lisp's say-run-mode), said the same way in docs/run.md
RUN_WORDS = (
    'cpu recompiled (--interp: interpreted)',
    'cpu interpreted (--interp)',
    'cpu interpreted (-DXSPE_MACHINE_INTERP=ON)',
    'cpu interpreted (no recompiler for this machine on ',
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
    '--conf': 'tools/gui',
    '--fw': 'tools/emummc',
    '--mariko': 'tools/emummc',
    '--exfat': 'tools/emummc',
    '--fuse-patched': 'tools/emummc',
    '--disassemble': 'llvm-mc',
    '--cpu-caches': 'the aether64 emulator',
    '--base-build': 'tools/ci/affected-tests.py',
    '--with': 'tools/ci/body-sweep.py',
    '--stored': 'tools/ci/body-sweep.py',
    '--fixed': 'tools/ci/body-sweep.py',
    '--never': 'tools/ci/body-sweep.py',
    '--no-value': 'tools/ci/body-sweep.py',
    '--runs': 'tools/ci/cache-verify.py',
    '--budget': 'tools/ci/cache-verify.py',
    '--max-run': 'tools/ci/cache-verify.py',
    '--local-cache': 'tools/ci/run-tests.py',
    '--accept': 'tools/ci/run-tests.py',
    '--dry-run': 'tools/ci/run-tests.py',
    '--wrap': 'tools/ci/run-tests.py',
    '--timeout': 'tools/ci/run-tests.py and ctest',
    '--tests-from-file': 'ctest',
    '--rerun-failed': 'ctest',
}

FENCE = re.compile(r'^\s*(```|~~~)')
HEADING = re.compile(r'^(#{1,6})\s+(.*?)\s*#*\s*$')
INDEX_LINK = re.compile(r'^\s*[*-] \[.*\]\(#[^)]*\)\s*$')
CODE_SPAN = re.compile(r'(`+)(.+?)\1')
OUR_PATH = re.compile(r'(?:src|tools|tests|cmake|docs)/[A-Za-z0-9_./-]*[A-Za-z0-9_/-]')
# a reference definition: its target, an optional title, and nothing else on the line (a line of prose that
# starts with [NAME]: is none)
REFERENCE = re.compile(r'^ {0,3}\[[^\]]+\]:[ \t]*(<[^>]*>|\S+)[ \t]*(?:"[^"]*"|\'[^\']*\'|\([^)]*\))?[ \t]*$', re.M)
HTML_LINK = re.compile(r'\b(?:src|href)\s*=\s*"([^"]*)"')
HTML_ANCHOR = re.compile(r'<a\s[^>]*\bname\s*=\s*"([^"]+)"|\bid\s*=\s*"([^"]+)"')
SCHEME = re.compile(r'^[A-Za-z][A-Za-z0-9+.-]*:')
LINE_ANCHOR = re.compile(r'^L(\d+)(?:-L(\d+))?$')
# (:rest "--" ...): the program's arguments after --, the option "--" (src/run/cli.lisp)
# an option's name: --name, or QEMU's one-letter -m (a shorthand, src/run/machine.lisp)
OPTION_FORM = re.compile(r'\(:(flag|number|setting|paths|path|word|rest|shorthand)\s+"(--[a-z0-9-]*|-[a-z])"(?:\s+"([A-Z0-9_]+)")?')
# a machine's (:shorthand "--hda" VAR "FILE" "what" :through "--hdz"): the shorthands --hda to --hdz, and the
# catalog's (:qemu "--hda" "--hdz" "what") or (:qemu "--cdrom" nil "what"): every shorthand (src/run/machine.lisp)
THROUGH = re.compile(r':through\s+"(--[a-z0-9-]+)"')
RW = re.compile(r':rw\b')
QEMU_FORM = re.compile(r'\(:qemu\s+"(--[a-z0-9-]+|-[a-z])"\s+(?:"(--[a-z0-9-]+)"|nil)')
# a table row's run of options, `--hda FILE` .. `--hdz FILE`: each from the first to the last
RANGE_ROW = re.compile(r'`(--[a-z0-9-]*[a-z])(?: [^`]*)?`\s*(?:\.\.|…)\s*`(--[a-z0-9-]*[a-z])(?: [^`]*)?`')
# a machine's ,@(unit-options 'rsp): the options that src/run/unit.lisp makes of a unit's name, written there with ~(~A~) for it
UNIT_RUN = 'src/run/unit.lisp'
UNIT_FORM = re.compile(r"\(unit-options\s+'([a-z0-9-]+)\)")
UNIT_OPTION = re.compile(r'"(--[a-z-]*~\(~A~\)[a-z-]*)"')
# a machine's (:video-aspect (W...) "what"): the shared --video-aspect with the machine's words, its setting
# VIDEO_ASPECT (src/run/machine.lisp's define-machine-options)
VIDEO_ASPECT_FORM = re.compile(r'\(:video-aspect\s+\(')
# ACPI options (src/run/machine.lisp's *acpi-options*): documented in docs/run.md's shared table, listed in
# --help only for machines whose main.lisp opts in with (:acpi)
ACPI_DEF = re.compile(r'\(defparameter\s+\*acpi-options\*')
ACPI_FORM = re.compile(r'\(:acpi\s*\)')
HOST_SETTING_FORM = re.compile(r'\(define-host-setting\s+"([A-Z0-9_]+)"')
HOST_SETTING_OPTION = re.compile(r':option\s+"(--[a-z0-9-]+)"')
# (:refuse "--name" "why"): an option a build may leave out, refused there with WHY (src/run/cli.lisp)
REFUSE_FORM = re.compile(r'\(:refuse\s+"(--[a-z0-9-]+)"\s+"((?:[^"\\]|\\.)*)"')
ENV_READ = re.compile(r'\bCTIL_ENV\s*\(([^)]+)\)', re.S)
# a resolute's read of a setting from the platform's store (tools/ctil/resolute/common/setting.h)
SETTING_READ = re.compile(r'\bCTIL_N\s*\(\s*setting\s*\)\s*\(\s*"([A-Z0-9_]+)"')
# the Lisp's own read of one (src/core/setting.lisp; copy-setting-bytes is a machine's loop over host-setting-byte)
LISP_SETTING_READ = re.compile(r'\((?:host-setting-(?:given|byte|fresh-dir)|copy-setting-bytes)\s+"([A-Z0-9_]+)"')
ENV_STR = re.compile(r'"([A-Z0-9_]+)"')
OPTION_WORD = re.compile(r'(?<![\w-])--[a-z][a-z0-9-]*')
MARKER = re.compile(r'^<!--\s*(options|settings|modes)\s*-->\s*$')
MODES_SET = re.compile(r'^\s*set\(XSPE_MACHINE_MODES\s+([a-z ]+)\)', re.M)
MODES_ADD = re.compile(r'^\s*list\(APPEND\s+XSPE_MACHINE_MODES\s+([a-z ]+)\)', re.M)
# the files a machine's binary is made from, its main.lisp among them (src/sys/<machine>/machine.cmake)
MAIN_SET = re.compile(r'^\s*set\(XSPE_MACHINE_MAIN\s([^)]*)\)', re.M)
LIST_DIR = '${CMAKE_CURRENT_LIST_DIR}/'
# a line that runs the binary: kit, kit.ps3.cell.hle (<prefix>.<console>.<model>.<mode>, cmake/kit.cmake) or DOS's
# KIT.PS3, not the generated kit.c
KIT_LINE = re.compile(r'(^|[\s/|])kit(\.(?!c\b)[a-z0-9_-]+)*\s', re.I)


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
def check_paths(root, docs, failures):
    """the paths of ours that a document names in code spans, each there or in PATHS_LEFT"""
    left = {}
    listed = root / PATHS_LEFT
    if listed.is_file():
        for k, line in enumerate(listed.read_text(encoding='utf-8').split('\n'), 1):
            words = line.partition('#')[0].split()
            if len(words) == 2:
                left[tuple(words)] = k
            elif words:
                failures.add(PATHS_LEFT, k, f'"{line}" is not DOCUMENT PATH')
    used = set()
    for doc in docs:
        name = doc.relative_to(root).as_posix()
        if name in PLANS or name.startswith(PATHS_NOT):
            continue
        fenced = False
        for k, line in enumerate(doc.read_text(encoding='utf-8').split('\n'), 1):
            if FENCE.match(line):
                fenced = not fenced
            if fenced:
                continue
            for m in CODE_SPAN.finditer(line):
                path = m.group(2)
                if not OUR_PATH.fullmatch(path) or '...' in path or (root / path).exists():
                    continue
                # another project's `src/parse.c` is no path of ours: the folder below src/ is not there
                folder = '/'.join(path.split('/')[:1 if path.startswith('cmake/') else 2])
                if not (root / folder).is_dir():
                    continue
                key = (name, path.rstrip('/'))
                if key in left:
                    used.add(key)
                else:
                    failures.add(name, k, f'`{path}` is not there')
    for key in sorted(set(left) - used):
        failures.add(PATHS_LEFT, left[key], f'{key[0]} names no missing {key[1]}: drop the line')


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


def check_tools(root, failures):
    folders = {d.name for d in (root / 'tools').iterdir() if d.is_dir()} if (root / 'tools').is_dir() else set()
    page = root / TOOLS_DOC
    if not page.is_file():
        if folders:
            failures.add(TOOLS_DOC, 0, f'is missing: each folder of tools/ has its row there ({", ".join(sorted(folders))})')
        return
    rows = {}
    for k, line in enumerate(page.read_text(encoding='utf-8').split('\n'), 1):
        m = TOOL_ROW.match(line)
        if m:
            rows.setdefault(m.group(1), k)
    for name in sorted(folders - set(rows)):
        failures.add(TOOLS_DOC, 0, f'has no row for tools/{name} (a table row whose first cell is `tools/{name}`)')
    for name in sorted(set(rows) - folders):
        failures.add(TOOLS_DOC, rows[name], f'has a row for tools/{name}, and there is no folder tools/{name}')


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


def form_text(code, at):
    """the text of the form that opens at AT, to its closing parenthesis (strings skipped)"""
    depth, quoted, k = 0, False, at
    while k < len(code):
        c = code[k]
        if quoted:
            if c == '\\':
                k += 1
            elif c == '"':
                quoted = False
        elif c == '"':
            quoted = True
        elif c == '(':
            depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                return code[at:k + 1]
        k += 1
    return code[at:]


def option_range(first, last):
    """the option names from FIRST to LAST, differing at one letter (--hda .. --hdz, --hda-rw .. --hdz-rw),
    as cli.lisp's range-names makes them"""
    if not last:
        return [first]
    if len(first) != len(last):
        return [first, last]
    diffs = [i for i, (a, b) in enumerate(zip(first, last)) if a != b]
    if len(diffs) != 1 or first[diffs[0]] > last[diffs[0]]:
        return [first, last]
    i = diffs[0]
    return [first[:i] + chr(c) + first[i + 1 :] for c in range(ord(first[i]), ord(last[i]) + 1)]


def row_names(cell):
    """the options a table row's first cell names: its code spans' first words, a run `--a X` .. `--z X` each"""
    names = [s.split()[0] for s in spans(cell) if s.startswith('--') or re.fullmatch(r'-[a-z]( \S+)?', s)]
    for m in RANGE_ROW.finditer(cell):
        names += [n for n in option_range(m.group(1), m.group(2)) if n not in names]
    return names


def shorthands(root):
    """every shorthand of the catalog in src/run/machine.lisp"""
    path = root / SHARED
    if not path.is_file():
        return set()
    code = lisp_code(path.read_text(encoding='utf-8'))
    return {n for m in QEMU_FORM.finditer(code) for n in option_range(m.group(1), m.group(2))}


class Declared:
    """what a Lisp file declares: options[name] = line, settings[NAME] = (line, the option that sets it or ''),
    refused[name] = the words a build that leaves the option out refuses it with, optin = shared options only
    machines opting in with (:acpi) take"""

    def __init__(self, path):
        self.options, self.settings, self.setting_files, self.refused = {}, {}, {}, {}
        self.optin, self.has_acpi = set(), False
        if not path.is_file():
            return
        code = lisp_code(path.read_text(encoding='utf-8'))
        for m in OPTION_FORM.finditer(code):
            line = code.count('\n', 0, m.start()) + 1
            self.options.setdefault(m.group(2), line)
            if m.group(1) == 'shorthand':
                form = form_text(code, m.start())
                t = THROUGH.search(form)
                names = option_range(m.group(2), t.group(1)) if t else [m.group(2)]
                for n in names:
                    self.options.setdefault(n, line)
                if RW.search(form):
                    for n in names:
                        self.options.setdefault(f'{n}-rw', line)
                    self.options.setdefault('--commit', line)
            if m.group(1) == 'setting':
                self.settings.setdefault(m.group(3), (line, m.group(2)))
        # in a machine's main.lisp only: src/run/machine.lisp names the form where it expands it
        if path.name == 'main.lisp':
            for m in VIDEO_ASPECT_FORM.finditer(code):
                line = code.count('\n', 0, m.start()) + 1
                self.options.setdefault('--video-aspect', line)
            for m in UNIT_FORM.finditer(code):
                line = code.count('\n', 0, m.start()) + 1
                units = next((p / UNIT_RUN for p in path.parents if (p / UNIT_RUN).is_file()), None)
                for option in UNIT_OPTION.findall(units.read_text(encoding='utf-8')) if units else ():
                    self.options.setdefault(option.replace('~(~A~)', m.group(1)), line)
            self.has_acpi = bool(ACPI_FORM.search(code))
        else:
            for m in ACPI_DEF.finditer(code):
                for o in OPTION_FORM.finditer(form_text(code, m.start())):
                    self.optin.add(o.group(2))
        for m in HOST_SETTING_FORM.finditer(code):
            self.settings.setdefault(m.group(1), (code.count('\n', 0, m.start()) + 1, host_setting_option(code, m)))
        for m in REFUSE_FORM.finditer(code):
            self.refused.setdefault(m.group(1), re.sub(r'\\(.)', r'\1', m.group(2)))


def host_setting_option(code, m):
    """the option of the (define-host-setting "NAME" ...) form M finds in CODE: its :option, else src/core/host.lisp's
    host-setting-option, --name in lower case, each _ a -"""
    o = HOST_SETTING_OPTION.search(form_text(code, m.start()))
    return o.group(1) if o else '--' + m.group(1).lower().replace('_', '-')


def declarations(root):
    """{'shared': Declared, '<machine>': Declared, ...} of src/run/machine.lisp (plus subsystem
    define-host-setting declarations across src/) and each 1- or 2-level src/sys/<machine>/main.lisp
    or src/sys/<family>/<board>/main.lisp"""
    shared = Declared(root / SHARED)
    src_dir = root / 'src'
    if src_dir.is_dir():
        for path in in_order(src_dir.rglob('*.lisp')):
            rel = path.relative_to(root).as_posix()
            if rel.startswith('src/sys/') or rel == SHARED:
                continue
            code = lisp_code(path.read_text(encoding='utf-8', errors='replace'))
            for m in HOST_SETTING_FORM.finditer(code):
                name = m.group(1)
                if name not in shared.settings:
                    shared.settings[name] = (code.count('\n', 0, m.start()) + 1, host_setting_option(code, m))
                    shared.setting_files[name] = rel
    out = {'shared': shared}
    sys_dir = root / 'src/sys'
    if sys_dir.is_dir():
        mains = list(sys_dir.glob('*/main.lisp')) + list(sys_dir.glob('*/*/main.lisp'))
        for main in in_order(mains):
            rel = main.parent.relative_to(sys_dir).as_posix()
            out[rel] = Declared(main)
    return out


def machines(root, decl, failures):
    """{machine: the folder of the main.lisp it runs}: each 1- or 2-level folder of src/sys with a main.lisp runs
    its own, and a machine.cmake whose XSPE_MACHINE_MAIN names a main.lisp says whose"""
    out = {name: name for name in decl if name != 'shared'}
    sys_dir = (root / 'src/sys').resolve()
    if not sys_dir.is_dir():
        return out
    cmakes = list(sys_dir.glob('*/machine.cmake')) + list(sys_dir.glob('*/*/machine.cmake'))
    for cmake in in_order(cmakes):
        mrel = cmake.parent.relative_to(sys_dir).as_posix()
        text = cmake.read_text(encoding='utf-8')
        own = False
        for m in MAIN_SET.finditer(text):
            for word in m.group(1).split():
                if not (word.startswith(LIST_DIR) and word.endswith('/main.lisp')):
                    continue
                main = (cmake.parent / word[len(LIST_DIR):]).resolve()
                try:
                    owner_rel = main.parent.relative_to(sys_dir).as_posix()
                except ValueError:
                    owner_rel = None
                if owner_rel is None or owner_rel not in decl:
                    failures.add(
                        cmake.relative_to(root).as_posix(),
                        text.count('\n', 0, m.start()) + 1,
                        f'XSPE_MACHINE_MAIN names {word}, and there is no such main.lisp under src/sys',
                    )
                    continue
                own = own or owner_rel == mrel
                out[mrel] = owner_rel
        if own:
            out[mrel] = mrel  # the other mains it names are its modes' (parts())
    return out


def parts(root, decl):
    """{folder: machine}: the folders whose main.lisp a machine runs in one of its modes, beside its own
    (XSPE_MACHINE_MAIN names both): the machine's page has the modes, the folder's page its options"""
    out = {}
    sys_dir = (root / 'src/sys').resolve()
    if not sys_dir.is_dir():
        return out
    cmakes = list(sys_dir.glob('*/machine.cmake')) + list(sys_dir.glob('*/*/machine.cmake'))
    for cmake in in_order(cmakes):
        mrel = cmake.parent.relative_to(sys_dir).as_posix()
        named = []
        for m in MAIN_SET.finditer(cmake.read_text(encoding='utf-8')):
            for word in m.group(1).split():
                if word.startswith(LIST_DIR) and word.endswith('/main.lisp'):
                    main = (cmake.parent / word[len(LIST_DIR):]).resolve()
                    try:
                        named.append(main.parent.relative_to(sys_dir).as_posix())
                    except ValueError:
                        pass
        if mrel in named:
            for n in named:
                if n != mrel and n in decl:
                    out[n] = mrel
    return out


def resolve_machine_arg(root, runs, spec):
    """Resolve --machine SPEC (1-level, 2-level <family>/<board>, or unique short alias <board>) to (mrel, id)."""
    if spec in runs:
        mrel = spec
    elif '/' not in spec:
        matches = sorted(k for k in runs if '/' in k and k.split('/', 1)[1] == spec)
        if len(matches) == 1:
            mrel = matches[0]
        elif len(matches) > 1:
            raise ValueError(
                f'--machine {spec} is ambiguous: multiple families define {spec!r} ({", ".join(matches)}); '
                'specify <family>/<board>'
            )
        else:
            raise ValueError(
                f'--machine {spec}: no src/sys/{spec}/main.lisp (nor src/sys/*/{spec}/main.lisp), '
                'and no main.lisp its machine.cmake names (XSPE_MACHINE_MAIN)'
            )
    else:
        raise ValueError(
            f'--machine {spec}: no src/sys/{spec}/main.lisp, and no main.lisp its '
            'machine.cmake names (XSPE_MACHINE_MAIN)'
        )
    if '/' not in mrel:
        return mrel, mrel
    family, board = mrel.split('/', 1)
    sys_dir = root / 'src/sys'
    same_board = set()
    if sys_dir.is_dir():
        for pat in ('*/machine.cmake', '*/*/machine.cmake'):
            for p in sys_dir.glob(pat):
                rel = p.parent.relative_to(sys_dir).as_posix()
                if rel.split('/')[-1] == board:
                    same_board.add(rel)
    for k in runs:
        if k.split('/')[-1] == board:
            same_board.add(k)
    machine_id = f'{family}_{board}' if len(same_board) > 1 else board
    return mrel, machine_id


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
    """a declaration file's page against it -> ({option}, {SETTING}, {a setting's option}) as the page documents
    them"""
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
    options, settings, setting_options = {}, {}, set()
    # the options
    if 'options' in found:
        at, header, rows = found['options']
        if not d.options:
            failures.add(doc, at, f'a table under <!-- options -->, and {file} declares no option')
        elif [h.lower() for h in header[:2]] != ['option', 'default']:
            failures.add(doc, at, 'the table under <!-- options --> does not start | Option | Default |')
        else:
            for line, row in rows:
                names = row_names(row[0])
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
                option = next((s.split()[0] for s in spans(row[1]) if s.startswith('--') or re.fullmatch(r'-[a-z]( \S+)?', s)), '')
                if n in settings:
                    failures.add(doc, line, f'KIT_{n} has a row already, at line {settings[n]}')
                settings[n] = line
                if option:
                    setting_options.add(option)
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
            for n, (line, _) in sorted(d.settings.items(), key=lambda kv: (d.setting_files.get(kv[0], file), kv[1][0])):
                if n not in settings:
                    failures.add(
                        d.setting_files.get(n, file),
                        line,
                        f'KIT_{n} has no row in {doc}\'s table under <!-- settings -->',
                    )
    elif d.settings:
        failures.add(
            doc,
            0,
            f'no table under <!-- settings --> for the {len(d.settings)} settings {file} declares '
            f'({", ".join("KIT_" + n for n in sorted(d.settings))})',
        )
    if name != 'shared' and name not in parts(root, decl):
        check_modes(root, name, found, failures)
    return set(options), set(settings), setting_options


def check_modes(root, name, found, failures):
    """a machine's page shows its modes as its machine.cmake sets them; found: check_page's markers of the page"""
    doc, cmake = page(name), f'src/sys/{name}/machine.cmake'
    text = (root / cmake).read_text(encoding='utf-8') if (root / cmake).is_file() else ''
    m = MODES_SET.search(text)
    modes = m.group(1).split() if m else ['hle']
    for add in MODES_ADD.finditer(text):
        modes += add.group(1).split()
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


def check_runner_page(root, name, owner, failures):
    """the page of a machine that runs another's main.lisp: its modes; its options are on the other's page"""
    doc = page(name)
    path = root / doc
    if not path.is_file():
        failures.add(doc, 0, f'is not there: the page of the machine {name}, with its modes (its options are '
                     f'{declared_file(owner)}\'s, on {page(owner)})')
        return
    found = {}
    for kind, at, header, rows in marked(path.read_text(encoding='utf-8')):
        found.setdefault(kind, (at, header, rows))
    check_modes(root, name, found, failures)


def check_pages(root, decl, runs, failures):
    """every declaration file's page -> {name: ({option}, {SETTING}, {a setting's option})}, and the modes of each
    machine that runs
    another's main.lisp (runs: machines())"""
    pages = {name: check_page(root, name, decl, failures) for name in decl}
    for name, owner in sorted(runs.items()):
        if owner != name:
            check_runner_page(root, name, owner, failures)
    return pages


def check_settings_read(root, decl, failures):
    """each setting the resolutes read is declared, each declared one is read, and one name has one option"""
    declared = {}  # NAME -> (file, line, option)
    for name, d in decl.items():
        for s, (line, option) in d.settings.items():
            sfile = d.setting_files.get(s, declared_file(name))
            if s in declared and declared[s][2] != option:
                failures.add(
                    sfile,
                    line,
                    f'the setting {s} is set by {option or "no option"} here and by '
                    f'{declared[s][2] or "no option"} in {declared[s][0]}',
                )
            declared.setdefault(s, (sfile, line, option))
    read = {}  # NAME -> (file, line)
    for path in in_order((root / RESOLUTES).rglob('*.[chm]')):
        text = path.read_text(encoding='utf-8', errors='replace')
        clean = re.sub(r'/\*.*?\*/', lambda m: '\n' * m.group(0).count('\n'), text, flags=re.S)
        clean = re.sub(r'//[^\n]*', '', clean)
        for m in ENV_READ.finditer(clean):
            for s in ENV_STR.findall(m.group(1)):
                read.setdefault(s, (path.relative_to(root).as_posix(), clean.count('\n', 0, m.start()) + 1))
        for m in SETTING_READ.finditer(clean):
            read.setdefault(m.group(1), (path.relative_to(root).as_posix(), clean.count('\n', 0, m.start()) + 1))
    for path in in_order((root / 'src').rglob('*.lisp')):
        text = path.read_text(encoding='utf-8', errors='replace')
        if not LISP_SETTING_READ.search(text):
            continue
        code = lisp_code(text)
        for m in LISP_SETTING_READ.finditer(code):
            read.setdefault(m.group(1), (path.relative_to(root).as_posix(), code.count('\n', 0, m.start()) + 1))
    for s, (file, line) in sorted(read.items()):
        if s not in declared:
            failures.add(
                file,
                line,
                f'KIT_{s} is read here and no machine declares it: a (define-host-setting "{s}" ...) in its '
                f'subsystem Lisp file, or (:setting "--option" "{s}" ...) in {SHARED} or the machine\'s main.lisp '
                f'puts it in --help',
            )
    for s, (file, line, _) in sorted(declared.items()):
        if s not in read:
            failures.add(file, line, f'the setting {s} is declared and no resolute reads it (CTIL_N(setting)("{s}"), '
                         f'or CTIL_ENV("{s}") where a resolute still reads the environment), nor any Lisp of src/ '
                         f'((host-setting-given "{s}") or (host-setting-byte "{s}" ...))')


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
        known |= set(d.options) | {option for _, option in d.settings.values() if option}
    known |= shorthands(root)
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


def check_processors(root, failures):
    """docs/processors.md's rows against src/isa: a processor named after an ISA folder is not 'no' unnamed"""
    path, isa_dir = root / PROCESSORS_DOC, root / 'src/isa'
    if not path.is_file():
        return
    isas = {p.name for p in isa_dir.iterdir() if p.is_dir()} if isa_dir.is_dir() else set()
    header = None
    for k, line in enumerate(path.read_text(encoding='utf-8').split('\n'), 1):
        if not line.lstrip().startswith('|'):
            header = None
            continue
        row = cells(line)
        if header is None:
            header = [c.lower() for c in row]
            continue
        if 'processor' not in header or 'in xspe' not in header or all(set(c) <= set('-: ') for c in row):
            continue
        said = row[header.index('in xspe')] if header.index('in xspe') < len(row) else ''
        if not re.match(r'\**no\b', said):
            continue
        name = row[header.index('processor')]
        for isa in sorted({w.lower() for w in re.split(r'[^A-Za-z0-9]+', name)} & isas):
            if isa not in spans(said):
                failures.add(
                    PROCESSORS_DOC,
                    k,
                    f'{name} says no, and src/isa/{isa} is there: yes or model, or a no that names `{isa}` with the '
                    'reason',
                )


# ---- a built binary's --help ----
def check_kit(root, kit, machine, owner, pages, refused, failures, optin=frozenset()):
    """owner: the folder of the main.lisp the machine runs (machines()), whose page holds its options; refused: the
    shared options a build may leave out, with the words it refuses each with (Declared.refused); optin: shared
    options this machine does not opt into (e.g. *acpi-options* when main.lisp has no (:acpi))"""
    try:
        done = subprocess.run([kit, '--help'], capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        failures.add(kit, 0, f'--help did not run: {e}')
        return
    if done.returncode != 0:
        failures.add(kit, 0, f'--help ended with status {done.returncode}: {done.stderr.strip()}')
        return
    listed = set(re.findall(r'^  (--[a-z0-9-]+|-[a-z])(?= |$)', done.stdout, re.M))
    variables = set(re.findall(r'^  KIT_([A-Z0-9_]+)', done.stdout, re.M)) | set(
        re.findall(r'\[KIT_([A-Z0-9_]+)\]$', done.stdout, re.M)
    )
    where = f'{RUN_DOC} or {page(owner)}'
    for n in sorted(listed - pages['shared'][0] - pages[owner][0] - pages['shared'][2] - pages[owner][2]):
        failures.add(kit, 0, f'--help lists {n}, which has no row under <!-- options --> or <!-- settings --> in {where}')
    for n in sorted(pages['shared'][0] - listed - optin):
        if n not in refused:
            failures.add(RUN_DOC, 0, f'{n} is in the shared table and {kit} --help does not list it')
            continue
        # a build without the option: the binary refuses it with the declaration's words
        try:
            said = subprocess.run([kit, n], capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)
            rc, err = said.returncode, said.stderr.strip()
        except (OSError, subprocess.TimeoutExpired) as e:
            rc, err = None, str(e)
        if rc != 0 and refused[n] in err:
            continue
        failures.add(
            RUN_DOC,
            0,
            f'{n} is in the shared table, {kit} --help does not list it, and {kit} {n} does not refuse it with '
            f'"{refused[n]}" (the build leaving it out): it ended with status {rc}, '
            + (f'saying "{err.splitlines()[-1]}"' if err else 'saying nothing on its error output'),
        )
    for s in sorted(variables - pages['shared'][1] - pages[owner][1]):
        failures.add(kit, 0, f'--help lists KIT_{s}, which has no row under <!-- settings --> in {where}')
    if not re.search(rf'^this build: machine {re.escape(machine)}, mode (hle|mle|lle)[ ,]', done.stdout, re.M):
        failures.add(kit, 0, f'--help has no line "this build: machine {machine}, mode ..."')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--root', type=Path, default=ROOT, help='the checkout (default: this script\'s)')
    ap.add_argument('--index', action='store_true', help='write each ## Index that is missing or stale')
    ap.add_argument(
        '--docs-only',
        action='store_true',
        help='check links, paths, indexes, README front page, docs/processors.md and docs/tools.md only',
    )
    ap.add_argument('--kit', help='a built binary: its --help against docs/run.md')
    ap.add_argument('--machine', help='with --kit: the machine it was built for (XSPE_MACHINE)')
    args = ap.parse_args()
    if bool(args.kit) != bool(args.machine):
        ap.error('--kit and --machine go together')
    if args.docs_only and args.kit:
        ap.error('--docs-only cannot be combined with --kit')
    root = args.root.resolve()
    failures = Failures()
    if args.docs_only:
        check_links(root, documents(root, LINKED), failures)
        check_paths(root, documents(root, PATHS), failures)
        check_indexes(root, in_order((root / 'docs').glob('*.md')), failures, args.index)
        check_front_page(root, failures)
        check_processors(root, failures)
        check_tools(root, failures)
    else:
        decl = declarations(root)
        runs = machines(root, decl, failures)
        pages = check_pages(root, decl, runs, failures)
        if args.kit:
            try:
                mrel, machine_id = resolve_machine_arg(root, runs, args.machine)
            except ValueError as e:
                ap.error(str(e))
            kit_failures = Failures()
            owner = runs[mrel]
            optin = frozenset() if decl[owner].has_acpi else decl['shared'].optin
            check_kit(root, args.kit, machine_id, owner, pages, decl['shared'].refused, kit_failures, optin)
            failures = kit_failures  # the checkout's own failures are docs_check's
        else:
            check_settings_read(root, decl, failures)
            check_words(root, failures)
            check_mentions(root, decl, failures)
            check_links(root, documents(root, LINKED), failures)
            check_paths(root, documents(root, PATHS), failures)
            check_indexes(root, in_order((root / 'docs').glob('*.md')), failures, args.index)
            check_front_page(root, failures)
            check_processors(root, failures)
            check_tools(root, failures)
    for f in failures:
        print(f)
    if failures:
        print(f'{len(failures)} failures', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
