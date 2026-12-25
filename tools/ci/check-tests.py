#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check-tests.py - refuse unregistered test files under tests/ and golden files ending in an unasked nonzero exit.

Two static invariants enforced in ci-sync and ctest (tests_check):
  1. Every test source/script file under tests/ (.lisp, .c, .cc, .cpp, .m, .mm, .py, .sh, .ps1, and
     .cmake files other than tests/CMakeLists.txt) must be run by a CMake list (directly, via
     file(GLOB), foreach path expansion, unittest discover, or a same-directory helper referenced by a
     registered test), unless listed in the shrinking allowlist tools/ci/unregistered-tests-ok.txt.
     Stale allowlist entries are also refused.
  2. Every golden .out file under tests/ whose final line is "[exit N]" with N != 0 must be explicitly
     marked EXPECT_NONZERO (or -DEXPECT_NONZERO=ON) in its CMake test registration. Stale literal
     EXPECT_NONZERO annotations on [exit 0] goldens are also refused.

Usage:
  python3 tools/ci/check-tests.py [ROOT]
"""

from __future__ import annotations

import fnmatch
import os
import re
import subprocess
import sys
from pathlib import Path

ALLOWLIST = 'tools/ci/unregistered-tests-ok.txt'
TEST_EXTS = {'.lisp', '.c', '.cc', '.cpp', '.m', '.mm', '.py', '.sh', '.ps1', '.cmake'}
EXIT_RE = re.compile(r'\[exit ([^\n\]]+)\]\s*$')
TOKEN_RE = re.compile(r'[A-Za-z0-9_.-]+')
INTERP_RE = re.compile(r'([A-Za-z0-9_.-]*)\$\{([A-Za-z0-9_]+)\}([A-Za-z0-9_.-]*)')
PATH_INTERP_RE = re.compile(r'([A-Za-z0-9_./-]*tests/[A-Za-z0-9_./{}$+-]+)')
CMD_RE = re.compile(r'([A-Za-z_][A-Za-z0-9_]*)\s*\(')
VAR_ONLY_RE = re.compile(r'\$\{([A-Za-z0-9_]+)\}')


def list_repo_files(root: Path) -> list[str]:
    if (root / '.git').exists():
        res = subprocess.run(
            ['git', '-C', str(root), 'ls-files'],
            capture_output=True, text=True, check=True,
        )
        return [line for line in res.stdout.splitlines() if line]
    out: list[str] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d != '.git' and not d.startswith('build'))
        for fn in sorted(filenames):
            rel = os.path.relpath(os.path.join(dirpath, fn), root).replace(os.sep, '/')
            out.append(rel)
    return out


def strip_cmake_comments(text: str) -> str:
    out: list[str] = []
    in_quote = False
    escape = False
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if in_quote:
            out.append(ch)
            if escape:
                escape = False
            elif ch == '\\':
                escape = True
            elif ch == '"':
                in_quote = False
            i += 1
        elif ch == '"':
            in_quote = True
            out.append(ch)
            i += 1
        elif ch == '#':
            while i < n and text[i] != '\n':
                i += 1
        else:
            out.append(ch)
            i += 1
    return ''.join(out)


def split_cmake_args(body: str) -> list[str]:
    args: list[str] = []
    cur: list[str] = []
    in_quote = False
    escape = False
    have_tok = False
    for ch in body:
        if in_quote:
            if escape:
                cur.append(ch)
                escape = False
            elif ch == '\\':
                escape = True
            elif ch == '"':
                in_quote = False
            else:
                cur.append(ch)
        elif ch == '"':
            in_quote = True
            have_tok = True
        elif ch.isspace():
            if have_tok:
                args.append(''.join(cur))
                cur = []
                have_tok = False
        else:
            cur.append(ch)
            have_tok = True
    if have_tok:
        args.append(''.join(cur))
    return args


def iter_cmake_calls(cleaned: str) -> list[tuple[str, list[str]]]:
    calls: list[tuple[str, list[str]]] = []
    i = 0
    n = len(cleaned)
    while i < n:
        m = CMD_RE.search(cleaned, i)
        if not m:
            break
        cmd = m.group(1).lower()
        start = m.end()
        depth = 1
        in_quote = False
        escape = False
        j = start
        while j < n and depth > 0:
            ch = cleaned[j]
            if in_quote:
                if escape:
                    escape = False
                elif ch == '\\':
                    escape = True
                elif ch == '"':
                    in_quote = False
            elif ch == '"':
                in_quote = True
            elif ch == '(':
                depth += 1
            elif ch == ')':
                depth -= 1
            j += 1
        body = cleaned[start:j - 1]
        calls.append((cmd, split_cmake_args(body)))
        i = j
    return calls


def normalize_rel(path: str) -> str:
    parts: list[str] = []
    for p in path.replace('\\', '/').split('/'):
        if not p or p == '.':
            continue
        if p == '..' and parts:
            parts.pop()
        else:
            parts.append(p)
    return '/'.join(parts)


def subst_vars(s: str, cur_dir: str, env: dict[str, str]) -> str:
    s = s.replace('${CMAKE_CURRENT_LIST_DIR}', cur_dir)
    s = s.replace('${CMAKE_CURRENT_SOURCE_DIR}', cur_dir)
    s = s.replace('${PROJECT_SOURCE_DIR}/', '')
    s = s.replace('${PROJECT_SOURCE_DIR}', '')
    s = s.replace('${XSPE_GOLDEN_DIR}', 'tests/golden')
    s = s.replace('${xspe_tests}', 'tests')
    for k, v in env.items():
        s = s.replace('${' + k + '}', v)
    return normalize_rel(s)


def expand_glob_pattern(
    pattern: str,
    files_by_dir: dict[str, list[str]],
    test_repo_files: list[str],
    recursive: bool,
) -> list[str]:
    # Never expand unresolved variables or patterns outside tests/
    if '${' in pattern:
        return []
    pat = normalize_rel(pattern)
    if not pat.startswith('tests/'):
        return []
    if recursive:
        if '/*' in pat:
            prefix, tail = pat.split('/*', 1)
            tail = tail.lstrip('/')
            if '*' in prefix:
                return []
            return [
                f for f in test_repo_files
                if f.startswith(prefix + '/') and fnmatch.fnmatch(os.path.basename(f), tail)
            ]
        return []
    pdir = os.path.dirname(pat)
    pbase = os.path.basename(pat)
    if '*' in pdir:
        # Single wildcard directory component (e.g., tests/isa/*/*.lisp)
        parts = pat.split('/')
        return [
            f for f in test_repo_files
            if len(f.split('/')) == len(parts)
            and all(fnmatch.fnmatch(fp, pp) for fp, pp in zip(f.split('/'), parts))
        ]
    return [f for f in files_by_dir.get(pdir, ()) if fnmatch.fnmatch(os.path.basename(f), pbase)]


def read_allowlist(root: Path) -> list[str]:
    p = root / ALLOWLIST
    if not p.is_file():
        return []
    entries: list[str] = []
    for raw in p.read_text(encoding='utf-8').splitlines():
        line = raw.split('#', 1)[0].strip()
        if line:
            entries.append(line)
    return entries


def analyze_cmake_tree(
    root: Path,
    repo_files: list[str],
    cmake_files: list[str],
):
    test_repo_files = [f for f in repo_files if f.startswith('tests/')]
    files_by_dir: dict[str, list[str]] = {}
    for f in test_repo_files:
        files_by_dir.setdefault(os.path.dirname(f), []).append(f)

    glob_matched: set[str] = set()
    dir_tokens: dict[str, set[str]] = {}
    dir_patterns: dict[str, set[tuple[str, str]]] = {}
    # Cross-directory path templates like tests/isel/sq/${prog}.c or tests/isel/${dir}/${prog}.c:
    # (literal_prefix_dir, ext, template_parts, tokens_in_that_cmake_file)
    path_templates: list[tuple[str, str, list[str], set[str]]] = []
    cmake_refs: dict[str, set[str]] = {}
    declared_nonzero: set[str] = set()
    declared_nonzero_literal: set[str] = set()

    def record_path_template(raw: str, toks: set[str]) -> None:
        if '${' not in raw or 'tests/' not in raw:
            return
        sub = raw[raw.find('tests/'):]
        # Strip trailing punctuation if grabbed from prose/args
        sub = sub.rstrip(')"\',;')
        parts = [p for p in sub.split('/') if p and p != '.']
        if not parts or parts[0] != 'tests':
            return
        last = parts[-1]
        _, ext = os.path.splitext(last)
        if ext not in TEST_EXTS:
            return
        lit_prefix: list[str] = []
        for p in parts[:-1]:
            if '${' in p:
                break
            lit_prefix.append(p)
        path_templates.append(('/'.join(lit_prefix), ext, parts, toks))

    for cf in cmake_files:
        text = (root / cf).read_text(encoding='utf-8', errors='replace')
        cleaned = strip_cmake_comments(text)
        cur_dir = os.path.dirname(cf)

        toks = set(TOKEN_RE.findall(cleaned))
        dir_tokens.setdefault(cur_dir, set()).update(toks)
        for pre, _var, suf in INTERP_RE.findall(cleaned):
            dir_patterns.setdefault(cur_dir, set()).add((pre, suf))
        for raw_tpl in PATH_INTERP_RE.findall(cleaned):
            record_path_template(raw_tpl, toks)
        for tok in re.findall(r'[A-Za-z0-9_.-]+\.cmake', cleaned):
            cmake_refs.setdefault(tok, set()).add(cf)

        if not cf.startswith('tests/'):
            continue

        calls = iter_cmake_calls(cleaned)
        str_vars: dict[str, str] = {}
        list_vars: dict[str, list[str]] = {}
        loop_stack: list[tuple[str, list[str], dict[str, list[str]]]] = []

        for cmd, args in calls:
            if cmd == 'set' and len(args) >= 2:
                vname = args[0]
                if len(args) == 2:
                    str_vars[vname] = subst_vars(args[1], cur_dir, str_vars)
                list_vars[vname] = [subst_vars(a, cur_dir, str_vars) for a in args[1:]]

            elif cmd == 'file' and len(args) >= 3 and args[0] in ('GLOB', 'GLOB_RECURSE'):
                recursive = args[0] == 'GLOB_RECURSE'
                out_var = args[1]
                rel_base: str | None = None
                pats: list[str] = []
                idx = 2
                while idx < len(args):
                    a = args[idx]
                    if a == 'RELATIVE' and idx + 1 < len(args):
                        rel_base = subst_vars(args[idx + 1], cur_dir, str_vars)
                        idx += 2
                    elif a == 'LIST_DIRECTORIES' and idx + 1 < len(args):
                        idx += 2
                    elif a == 'CONFIGURE_DEPENDS':
                        idx += 1
                    else:
                        pats.append(a)
                        idx += 1
                matched: list[str] = []
                for pat in pats:
                    exp = subst_vars(pat, cur_dir, str_vars)
                    if '*' in exp:
                        matched.extend(expand_glob_pattern(exp, files_by_dir, test_repo_files, recursive))
                glob_matched.update(matched)
                if rel_base:
                    prefix = rel_base.rstrip('/') + '/'
                    list_vars[out_var] = [
                        m[len(prefix):] if m.startswith(prefix) else m for m in matched
                    ]
                else:
                    list_vars[out_var] = matched

            elif cmd == 'foreach' and args:
                lvar = args[0]
                vals: list[str] = []
                if len(args) >= 3 and args[1] == 'IN':
                    if args[2] == 'LISTS':
                        for lv in args[3:]:
                            vals.extend(list_vars.get(lv, []))
                    elif args[2] == 'ITEMS':
                        vals.extend(args[3:])
                else:
                    for tok in args[1:]:
                        m = VAR_ONLY_RE.fullmatch(tok)
                        if m and m.group(1) in list_vars:
                            vals.extend(list_vars[m.group(1)])
                        else:
                            vals.append(tok)
                loop_stack.append((lvar, vals, {}))

            elif cmd == 'endforeach':
                if loop_stack:
                    loop_stack.pop()

            elif cmd == 'get_filename_component' and len(args) >= 3 and args[2] in ('NAME_WE', 'NAME'):
                dst_var, src_tok, mode = args[0], args[1], args[2]
                m = VAR_ONLY_RE.fullmatch(src_tok)
                if m and loop_stack and loop_stack[-1][0] == m.group(1):
                    derived: list[str] = []
                    for item in loop_stack[-1][1]:
                        base = os.path.basename(item)
                        derived.append(os.path.splitext(base)[0] if mode == 'NAME_WE' else base)
                    loop_stack[-1][2][dst_var] = derived

            elif cmd == 'add_test':
                if 'unittest' in args and 'discover' in args:
                    s_dir = None
                    pat = 'test*.py'
                    for k, a in enumerate(args):
                        if a == '-s' and k + 1 < len(args):
                            s_dir = subst_vars(args[k + 1], cur_dir, str_vars)
                        elif a == '-p' and k + 1 < len(args):
                            pat = args[k + 1]
                    if s_dir:
                        glob_matched.update(
                            expand_glob_pattern(f'{s_dir}/{pat}', files_by_dir, test_repo_files, False)
                        )

                for a in args:
                    if '${' in a:
                        record_path_template(subst_vars(a, cur_dir, str_vars), toks)
            has_nz = False
            expected_tpl: str | None = None
            if cmd == 'ctil_golden' and len(args) >= 4 and args[3] == 'EXPECT_NONZERO':
                has_nz = True
                expected_tpl = args[2]
            elif cmd == 'xspe_eval_test' and len(args) >= 2 and args[1] == 'EXPECT_NONZERO':
                has_nz = True
                expected_tpl = f'tests/golden/{args[0]}.out'
            elif cmd in ('xspe_cc_test', 'xcc_cxx_test') and len(args) >= 4 and 'EXPECT_NONZERO' in args[3:]:
                has_nz = True
                expected_tpl = f'tests/golden/{args[0]}.out'
            elif cmd == 'xcc_cxxck_test' and len(args) >= 3 and 'EXPECT_NONZERO' in args[2:]:
                has_nz = True
                expected_tpl = f'tests/golden/{args[0]}.out'
            elif cmd == 'add_test' and any(
                a in ('-DEXPECT_NONZERO=ON', '-DEXPECT_NONZERO=1', '-DEXPECT_NONZERO=TRUE')
                for a in args
            ):
                has_nz = True
                for a in args:
                    if a.startswith('-DEXPECTED='):
                        expected_tpl = a[len('-DEXPECTED='):]
                        break

            if has_nz and expected_tpl:
                active_envs: list[dict[str, str]] = [dict(str_vars)]
                used_loop = False
                for lvar, vals, derived in loop_stack:
                    vars_in_scope = [lvar, *derived.keys()]
                    if any(('${' + v + '}') in expected_tpl for v in vars_in_scope):
                        used_loop = True
                        next_envs: list[dict[str, str]] = []
                        for env in active_envs:
                            for idx, val in enumerate(vals):
                                e2 = dict(env)
                                e2[lvar] = val
                                for dk, dvs in derived.items():
                                    if idx < len(dvs):
                                        e2[dk] = dvs[idx]
                                next_envs.append(e2)
                        active_envs = next_envs
                for env in active_envs:
                    resolved = subst_vars(expected_tpl, cur_dir, env)
                    declared_nonzero.add(resolved)
                    if not used_loop:
                        declared_nonzero_literal.add(resolved)

    return glob_matched, dir_tokens, dir_patterns, path_templates, cmake_refs, declared_nonzero, declared_nonzero_literal


def matches_path_template(filepath: str, tpl_parts: list[str], toks: set[str]) -> bool:
    fparts = filepath.split('/')
    if len(fparts) != len(tpl_parts):
        return False
    for fp, tp in zip(fparts, tpl_parts):
        if '${' not in tp:
            if fp != tp:
                return False
        else:
            m = INTERP_RE.fullmatch(tp)
            if not m:
                return False
            pre, _v, suf = m.group(1), m.group(2), m.group(3)
            if not (fp.startswith(pre) and fp.endswith(suf)):
                return False
            mid = fp[len(pre):len(fp) - len(suf) if suf else len(fp)]
            if not mid or mid not in toks:
                return False
    return True


def check_repo(root: Path) -> list[str]:
    repo_files = list_repo_files(root)
    repo_set = set(repo_files)
    cmake_files = [
        f for f in repo_files
        if f.endswith('.cmake') or os.path.basename(f) == 'CMakeLists.txt'
    ]
    (
        glob_matched,
        dir_tokens,
        dir_patterns,
        path_templates,
        cmake_refs,
        declared_nonzero,
        declared_nonzero_literal,
    ) = analyze_cmake_tree(root, repo_files, cmake_files)

    all_cmake_tokens: set[str] = set()
    for s in dir_tokens.values():
        all_cmake_tokens.update(s)

    # ---- Check 1: every test file under tests/ is run by a CMake list ----
    test_files = [
        f for f in repo_files
        if f.startswith('tests/')
        and not f.startswith('tests/golden/')
        and f != 'tests/CMakeLists.txt'
        and os.path.splitext(f)[1] in TEST_EXTS
    ]

    registered: set[str] = set()
    unregistered_pass1: list[str] = []

    for f in test_files:
        base = os.path.basename(f)
        d = os.path.dirname(f)
        stem, ext = os.path.splitext(base)

        if ext == '.cmake':
            if base == 'tests.cmake':
                parent = os.path.basename(d)
                rel = f[len('tests/'):]
                if f in glob_matched or parent in all_cmake_tokens or rel in all_cmake_tokens:
                    registered.add(f)
                else:
                    unregistered_pass1.append(f)
            else:
                mentioners = cmake_refs.get(base, set()) - {f}
                if mentioners or f in glob_matched:
                    registered.add(f)
                else:
                    unregistered_pass1.append(f)
            continue

        if f in glob_matched or base in all_cmake_tokens:
            registered.add(f)
            continue

        # Cross-directory path template match (e.g. tests/isel/sq/${prog}.c, tests/isel/${dir}/${prog}.c)
        matched_cross = False
        for lit_prefix, tpl_ext, tpl_parts, toks in path_templates:
            if tpl_ext == ext and f.startswith(lit_prefix + '/') and matches_path_template(f, tpl_parts, toks):
                matched_cross = True
                break
        if matched_cross:
            registered.add(f)
            continue

        cand_dirs = [d]
        cur = d
        for _ in range(3):
            parent = os.path.dirname(cur)
            if not parent or parent == cur:
                break
            cand_dirs.append(parent)
            cur = parent
        if 'tests' not in cand_dirs:
            cand_dirs.append('tests')

        local_toks: set[str] = set()
        local_pats: set[tuple[str, str]] = set()
        for cd in cand_dirs:
            local_toks.update(dir_tokens.get(cd, ()))
            local_pats.update(dir_patterns.get(cd, ()))

        if stem in local_toks:
            registered.add(f)
            continue

        matched_pat = False
        for pre, suf in local_pats:
            if suf.endswith(ext) and base.startswith(pre) and base.endswith(suf):
                mid = base[len(pre):len(base) - len(suf)]
                if mid and mid in local_toks:
                    matched_pat = True
                    break
        if matched_pat:
            registered.add(f)
            continue

        unregistered_pass1.append(f)

    # Second pass: helper files referenced by a registered test script in the same directory
    reg_by_dir: dict[str, list[str]] = {}
    for rf in registered:
        reg_by_dir.setdefault(os.path.dirname(rf), []).append(rf)

    dir_reg_text_cache: dict[str, str] = {}

    def registered_text_in(directory: str) -> str:
        if directory not in dir_reg_text_cache:
            chunks = [
                (root / rf).read_text(encoding='utf-8', errors='replace')
                for rf in reg_by_dir.get(directory, ())
            ]
            dir_reg_text_cache[directory] = '\n'.join(chunks)
        return dir_reg_text_cache[directory]

    unregistered: list[str] = []
    for f in unregistered_pass1:
        base = os.path.basename(f)
        d = os.path.dirname(f)
        if base in registered_text_in(d):
            registered.add(f)
        else:
            unregistered.append(f)

    allow_entries = read_allowlist(root)
    allow_set = set(allow_entries)
    unreg_set = set(unregistered)

    issues: list[str] = []

    for f in sorted(unreg_set - allow_set):
        issues.append(f'unregistered test file: {f} (not run by any CMake list under tests/)')

    seen_allow: set[str] = set()
    for f in allow_entries:
        if f in seen_allow:
            issues.append(f'duplicate entry in {ALLOWLIST}: {f}')
            continue
        seen_allow.add(f)
        if f not in repo_set:
            issues.append(f'stale entry in {ALLOWLIST} (file does not exist): {f}')
        elif f not in unreg_set:
            issues.append(f'stale entry in {ALLOWLIST} (now registered in CMake): {f}')

    # ---- Check 2: every golden .out ending in nonzero [exit N] asks for EXPECT_NONZERO ----
    out_files = [f for f in repo_files if f.startswith('tests/') and f.endswith('.out')]
    exit_codes: dict[str, str] = {}
    for g in out_files:
        p = root / g
        with p.open('rb') as fh:
            fh.seek(0, os.SEEK_END)
            sz = fh.tell()
            fh.seek(max(0, sz - 512))
            tail = fh.read().decode('utf-8', errors='replace')
        m = EXIT_RE.search(tail)
        if m:
            exit_codes[g] = m.group(1)

    for g in sorted(exit_codes):
        code = exit_codes[g]
        if code != '0' and g not in declared_nonzero:
            issues.append(f'golden ends in [exit {code}] without EXPECT_NONZERO: {g}')

    for g in sorted(declared_nonzero_literal):
        if g in exit_codes and exit_codes[g] == '0':
            issues.append(f'stale EXPECT_NONZERO on [exit 0] golden: {g}')

    return issues


def main(argv: list[str]) -> int:
    if len(argv) > 2 or (len(argv) == 2 and argv[1] in ('-h', '--help')):
        print(__doc__.strip())
        return 0 if len(argv) == 2 else 2
    if len(argv) == 2:
        root = Path(argv[1]).resolve()
    else:
        top = subprocess.run(
            ['git', 'rev-parse', '--show-toplevel'],
            capture_output=True, text=True, check=True,
        ).stdout.strip()
        root = Path(top)
    issues = check_repo(root)
    if issues:
        for line in issues:
            print(line)
        print(f'check-tests: {len(issues)} issue(s) found')
        return 1
    print('check-tests: OK')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
