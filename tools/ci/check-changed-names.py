#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check-changed-names.py: does a change leave a machine without a name that it loads? (.github/workflows/fast-check.yml)

  names --keep DIR BASE HEAD   reads the files as text (lisp_names.py) and names the machine cases that a change may have broken, in DIR/plan.json
  head  --keep DIR --ctil CTIL loads them with the change checked out; DIR/red.json has those that ctil refuses two times
  base  --ctil CTIL --red JSON loads the red ones with the base checked out: exit 1 for each that is green there, so only for what the change broke
  main  --keep DIR             reads main, checked out, and keeps what the others begin with

The text only points and ctil decides. What has no sure answer (a timeout, a tool that breaks) is called undecided and is never red: a false
alarm costs more than a miss, and the check before a landing (check-machines.py) loads every machine all the same. It does not see two changes
that break only together, nor a machine that the kept main does not have yet."""

import argparse
import collections
import importlib.util
import json
import os
import pickle
import re
import signal
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import lisp_names  # noqa: E402

CASES = 3  # the most machine cases that a change loads
LIMIT = 90  # the seconds that one may take
KEPT = 300  # so many files read anew are worth keeping main again
# cmake, saying each file that it reads
TRACED = '#!/bin/sh\nexec cmake --trace --trace-format=json-v1 --trace-redirect="$PWD/trace" "$@"\n'


def git(root, *args):
    return subprocess.run(['git', '-C', str(root), *args], capture_output=True, text=True, check=True).stdout


def say(text):
    print(text, flush=True)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as f:
            f.write(text + '\n\n')


def tell(name, value):
    """an output of the workflow's step"""
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write(f'{name}={value}\n')


def files_at(root, rev):
    """{path: blob} of the folders that a case's list can name"""
    return {
        path: meta.split()[2]
        for meta, path in (line.split('\t', 1) for line in git(root, 'ls-tree', '-r', rev, 'src', 'cmake', 'tools').splitlines())
    }


def lisp_of(files):
    return {path: blob for path, blob in files.items() if path.endswith('.lisp') and path.startswith(('src/', 'tools/ctil/'))}


def summaries(root, blobs):
    out = {}
    with subprocess.Popen(['git', '-C', str(root), 'cat-file', '--batch'], stdin=subprocess.PIPE, stdout=subprocess.PIPE) as p:
        for blob in blobs:
            p.stdin.write(blob.encode() + b'\n')
            p.stdin.flush()
            size = int(p.stdout.readline().split()[2])
            out[blob] = lisp_names.summary(p.stdout.read(size).decode('utf-8', 'replace'))
            p.stdout.read(1)
        p.stdin.close()
    return out


def read(root, blobs, known):
    """KNOWN with the summaries of BLOBS; how many were read"""
    need = sorted(set(blobs) - set(known))
    jobs = os.cpu_count() or 1
    if len(need) < 200:
        known.update(summaries(root, need))
    else:
        with ProcessPoolExecutor(jobs) as pool:
            for some in pool.map(summaries, [root] * jobs, [need[i::jobs] for i in range(jobs)]):
                known.update(some)
    return len(need)


def machines(root):
    """the tree's own check-machines.py, whose cases and lists these are"""
    spec = importlib.util.spec_from_file_location('check_machines', root / 'tools/ci/check-machines.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def list_case(cm, root, work, cmake, case):
    """[name, its files, '' or why they are not known] of a kept case in the tree that is checked out; None when cmake does not end"""
    folder = work / re.sub(r'\W', '_', case['name'])
    folder.mkdir(parents=True, exist_ok=True)
    try:
        _, files, why = cm.resolve(root, cmake, folder, work / 'resolve.cmake', case['machine'], case['gpu'], 60)
    except subprocess.TimeoutExpired:
        return None
    here = [os.path.relpath(f, root) for f in files if Path(f).is_relative_to(root)]
    return [case['name'], [f for f in here if os.path.basename(f) not in case['left_out']], why[:300]]


def keep_main(root, keep):
    """writes KEEP/main.json, each case with its files and what cmake read for them, and KEEP/names.pickle, each file's names"""
    start = time.time()
    keep.mkdir(parents=True, exist_ok=True)
    files = files_at(root, 'HEAD')
    known = load_names(keep)
    count = read(root, lisp_of(files).values(), known)
    old = json.loads((keep / 'main.json').read_text()) if (keep / 'main.json').exists() else []
    # as good as new while every file that cmake read is what it was
    fresh = (
        bool(old)
        and all(files.get(path) == blob for case in old for path, blob in case['read'].items())
        and old[0]['machines'] == machine_files(files)
    )
    if not fresh:
        cm = machines(root)
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp).resolve()
            (work / 'resolve.cmake').write_text(cm.RESOLVE_CMAKE)
            traced = work / 'traced.sh'
            traced.write_text(TRACED)
            traced.chmod(0o755)
            jobs = os.cpu_count() or 1
            cases = [*cm.DEFAULT_CASES, *cm.every_mode(root, 'cmake', work, work / 'resolve.cmake', 60, jobs)]
            cases = [dict(name=f'{machine}:{gpu}', machine=machine, gpu=gpu, left_out=sorted(left_out)) for machine, gpu, left_out in cases]
            with ThreadPoolExecutor(jobs) as pool:
                lists = list(pool.map(lambda case: list_case(cm, root, work, str(traced), case), cases))
            for case, got in zip(cases, lists):
                case['files'] = got[1] if got else []
                case['machines'] = machine_files(files)
                case['read'] = {}
                for trace in (work / re.sub(r'\W', '_', case['name'])).rglob('trace'):
                    for path in set(re.findall(r'"file":"([^"]+)"', trace.read_text(errors='replace'))):
                        path = os.path.relpath(os.path.realpath(path), root)
                        if path in files:
                            case['read'][path] = files[path]
        (keep / 'main.json').write_text(json.dumps(cases))
    wanted = set(lisp_of(files).values())
    (keep / 'names.pickle').write_bytes(pickle.dumps((lisp_names.VERSION, {blob: known[blob] for blob in wanted}), 5))
    tell('changed', '1' if not fresh or count >= KEPT else '')
    say(f'main is kept: {count} files read, the lists {"as they were" if fresh else "made anew"}, {time.time() - start:.0f} s')


def machine_files(files):
    """what the cases themselves are made from: another machine or another check-machines.py makes others"""
    return sorted([path, files[path]] for path in files if path.endswith('/machine.cmake') or path == 'tools/ci/check-machines.py')


def load_names(keep):
    if not (keep / 'names.pickle').exists():
        return {}
    version, known = pickle.loads((keep / 'names.pickle').read_bytes())
    return known if version == lisp_names.VERSION else {}


def newer(at_base, base, at_head, head):
    """{finding: names of the cases} that HEAD has and BASE does not, in cases that BASE has: without a green base nothing is ever red"""
    have = {name for name, _, why in base if not why}
    out = {}
    for finding, cases in at_head.items():
        old = {base[i][0] for i in range(len(base)) if at_base.get(finding, 0) >> i & 1}
        new = [head[i][0] for i in range(len(head)) if cases >> i & 1 and head[i][0] in have - old]
        if new:
            out[finding] = new
    return out


def changed(root, keep, base, head):
    """({finding: cases} that are the change's, the kept cases that it reaches)"""
    diff = set(git(root, 'diff', '--name-only', '--no-renames', base, head, '--', 'src', 'cmake', 'tools').splitlines())
    lisp = {path for path in diff if path.endswith('.lisp')}
    build = {path for path in diff if path.endswith(('.cmake', 'CMakeLists.txt')) or path == 'tools/ci/check-machines.py'}
    cases = [case for case in json.loads((keep / 'main.json').read_text()) if lisp & set(case['files']) or build & set(case['read'])]
    if not cases:
        return {}, cases
    names = load_names(keep)
    trees = {rev: files_at(root, rev) for rev in (base, head)}
    read(root, [blob for files in trees.values() for blob in lisp_of(files).values()], names)

    def lists(rev, some):
        """cmake is asked only when a file that it read has changed since main was kept"""
        git(root, 'checkout', '-q', '-f', '--detach', rev)
        cm = machines(root)
        with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(os.cpu_count()) as pool:
            work = Path(tmp).resolve()
            (work / 'resolve.cmake').write_text(cm.RESOLVE_CMAKE)

            def one(case):
                if case['read'] and all(trees[rev].get(path) == blob for path, blob in case['read'].items()):
                    return [case['name'], case['files'], '']
                return list_case(cm, root, work, 'cmake', case)

            return [got for got in pool.map(one, some) if got]

    def found(rev, some):
        files = lisp_of(trees[rev])
        return lisp_names.findings(files, names, [[name, [f for f in listed if f in files], why] for name, listed, why in some])

    after = lists(head, cases)
    at_head = found(head, after)
    # the base first with main's lists, which costs nothing, or with the change's when the change makes none
    before = [[case['name'], case['files'], ''] for case in cases] if build else after
    new = newer(found(base, before), before, at_head, after)
    if new and build:
        named = {name for some in new.values() for name in some}
        before = lists(base, [case for case in cases if case['name'] in named])
        new = newer(found(base, before), before, at_head, after)
        git(root, 'checkout', '-q', '-f', '--detach', head)
    return new, cases


def choose(new, cases):
    """the names of the cases to load, those first that show the most for the files that they load; how many findings are left"""
    # a recompiler's case samples plans besides: about three times the work
    cost = {case['name']: (len(case['files']) + 1) * (3 if '+rec' in case['gpu'] else 1) for case in cases}
    left = [set(some) for some in new.values()]
    out = []
    while left and len(out) < CASES:
        shows = collections.Counter(name for some in left for name in some)
        out.append(min(sorted(shows), key=lambda name: cost[name] / shows[name]))
        left = [some for some in left if out[-1] not in some]
    return out, len(left)


def names(root, keep, base, head):
    start = time.time()
    if not (keep / 'main.json').exists() or not load_names(keep):
        git(root, 'checkout', '-q', '-f', '--detach', base)
        keep_main(root, keep)
        git(root, 'checkout', '-q', '-f', '--detach', head)
    new, cases = changed(root, keep, base, head)
    plan, left = choose(new, cases)
    for (kind, name, path), some in sorted(new.items())[:60]:
        print(f'  {kind} {name} {path}: {len(some)} cases, {" ".join(some[:3])}')
    text = f'The change reaches {len(cases)} machine cases; {len(new)} names to ask ctil about ({time.time() - start:.0f} s).'
    if plan:
        text += f' It loads {", ".join(plan)}.'
    if left:
        text += f' {left} names are on none of these, and are left to the check before the landing.'
    say(text)
    (keep / 'plan.json').write_text(json.dumps(plan))
    tell('ask', '1' if plan else '')


def ask(root, ctil, case):
    """('green', 'red' or 'undecided', the seconds, what was said)"""
    start = time.time()
    with tempfile.TemporaryDirectory() as tmp:
        command = [
            sys.executable,
            str(root / 'tools/ci/check-machines.py'),
            '--jobs',
            '1',
            '--timeout',
            str(LIMIT),
            '--ctil',
            str(ctil),
            '--work-dir',
            tmp,
            case,
        ]
        with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True) as p:
            try:
                said, _ = p.communicate(timeout=LIMIT)
            except subprocess.TimeoutExpired:
                os.killpg(p.pid, signal.SIGKILL)
                p.communicate()
                return 'undecided', time.time() - start, f'no answer in {LIMIT} s'
    seconds = time.time() - start
    if p.returncode == 0 and re.search(r'^check-machines: 1/1 passed', said, re.M):
        return 'green', seconds, ''
    failed = re.search(r'^FAIL .*gpu=.*\n((?: +.*\n?)*)', said, re.M)
    why = [line.strip() for line in failed[1].splitlines() if line.strip()] if failed else []
    unsure = re.search(r'timed out|not the \S+ this ctil was built from|out of memory|cannot allocate|killed|signal \d', said, re.I)
    if p.returncode != 1 or not why or unsure:
        return 'undecided', seconds, (why or said.strip().splitlines() or ['it said nothing'])[-1][:200]
    return 'red', seconds, '\n'.join(why[:12])


def ask_all(root, ctil, cases):
    if not ctil.is_file():
        return {case: ('undecided', 0, 'there is no ctil of this tree') for case in cases}
    with ThreadPoolExecutor(CASES) as pool:
        return dict(zip(cases, pool.map(lambda case: ask(root, ctil.resolve(), case), cases)))


def with_change(root, keep, ctil):
    plan = json.loads((keep / 'plan.json').read_text())
    got = ask_all(root, ctil, plan)
    red = [case for case in plan if got[case][0] == 'red']
    for case, again in ask_all(root, ctil, red).items():  # red by chance is not red
        if again[0] != 'red':
            got[case] = ('undecided', again[1], 'refused once, and not the second time')
    for case, (answer, seconds, why) in got.items():
        say(f'{case}: {answer} with the change ({seconds:.0f} s)' + (f'\n```\n{why}\n```' if why else ''))
    red = [case for case in plan if got[case][0] == 'red']
    (keep / 'red.json').write_text(json.dumps(red))
    tell('red', json.dumps(red) if red else '')


def without_change(root, ctil, red):
    broken = 0
    for case, (answer, seconds, why) in ask_all(root, ctil, red).items():
        if answer == 'green':
            broken += 1
            say(
                f'**{case}: this change breaks it.** ctil loads it without the change ({seconds:.0f} s), and refuses it with it: what it says is in the job before.'
            )
        elif answer == 'red':
            say(f'{case}: ctil refuses it without the change too.')
        else:
            say(f'{case}: undecided, the base gives no answer: {why}')
    return 1 if broken else 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[2], help='the tree; other commits are checked out in it')
    ap.add_argument('step', choices=['main', 'names', 'head', 'base'])
    ap.add_argument('commits', nargs='*', metavar='COMMIT', help='names: the commit before the change and the one with it')
    ap.add_argument('--keep', type=Path, help='the folder of what is kept of main')
    ap.add_argument('--ctil', type=Path, help='a ctil made from the tree that is checked out')
    ap.add_argument('--red', type=json.loads, help="base: the cases that were red, head's red.json")
    a = ap.parse_args()
    a.root = a.root.resolve()
    if (
        a.step != 'base'
        and not a.keep
        or a.step in ('head', 'base')
        and not a.ctil
        or a.step == 'base'
        and a.red is None
        or a.step == 'names'
        and len(a.commits) != 2
    ):
        ap.error(f'{a.step} needs more: see --help')
    if a.step == 'main':
        keep_main(a.root, a.keep)
    elif a.step == 'names':
        names(a.root, a.keep, *(git(a.root, 'rev-parse', '--verify', f'{c}^{{commit}}').strip() for c in a.commits))
    elif a.step == 'head':
        with_change(a.root, a.keep, a.ctil)
    else:
        return without_change(a.root, a.ctil, a.red)
    return 0


if __name__ == '__main__':
    sys.exit(main())
