#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""suite-set.py: the machine's suite a change needs (docs/tests.md, "Continuous integration").

  suite-set.py --machine M --changed FILE --head-build DIR [--base-build DIR] [--full REASON]
               [--github-output FILE]

FILE lists the changed paths, one per line (git diff --name-only BASE...HEAD). DIR is the change's build tree
for machine M, configured; --base-build the same machine's tree configured from BASE. The answer:

- the machine runs when a changed path is one its build or its tests read, in either tree, or when its test
  list or a test's command line differs between the trees; ps3 always runs;
- a heavy test (HEAVY) runs when a changed path is one it reads in either tree, or when it is new or its
  command line changed; the others leave the suite (the exclude regex);
- what a test reads: the source files and folders its command line names, the ctil binary's sources
  (tools/ctil/), for a file the build makes, what the build reads to make it, and for a file the configure
  step writes, its text (compared between the trees); what the build reads:
  `ninja -t inputs all`, and the files the configure step read when the build.ninja it wrote differs;
- a change to the CI itself (.github/, tools/ci/) runs everything, as --full does;
- without --base-build, or for a heavy test whose inputs cannot be read, the area rule decides (AREA_HEAVY,
  AREA_SHARED), and the output says so.

Prints the decision and the rule behind each part; --github-output appends run= and exclude= to FILE.
A build tree's map is kept in it (suite-map.json) while its build.ninja, its test list and this script stay the same."""
import argparse, hashlib, json, os, subprocess, sys

# over 5 minutes each on the reference runner (4 cores): the rest of the suite always runs
HEAVY = ['isel_prove', 'isel_synth', 'isel_egraph', 'isel_ppu', 'rec_enc', 'rec_diff', 'rec_bench', 'all_areas']
# the area rule, where a test's inputs cannot be read
AREA_HEAVY = ['src/isel/', 'src/rec/', 'src/isa/', 'src/core/', 'tools/ctil/',
              'tests/isel/', 'tests/rec/', 'tests/isa/', 'tests/core/']
AREA_SHARED = ['src/core/', 'tools/ctil/', 'src/isa/', 'src/lib/', 'cmake/', 'tests/core/', 'tests/isa/',
               'tests/lib/', 'tests/lower/', 'tests/reader/', 'tests/eval/', 'tests/reject/']
CI_SELF = ['.github/', 'tools/ci/']
# -D values that name the trees or an output, not an input
NOT_INPUTS = {'SRC', 'BIN', 'OUT', 'ACCEPT', 'MODE', 'PREFIX', 'NAME'}


def run(cmd, cwd=None):
    r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError('%s failed (%d): %s' % (' '.join(cmd), r.returncode, r.stderr.strip()[:400]))
    return r.stdout


def cache_value(build, key):
    for line in open(os.path.join(build, 'CMakeCache.txt'), encoding='utf-8', errors='replace'):
        if line.startswith(key + ':'):
            return line.split('=', 1)[1].strip()
    raise RuntimeError('%s has no %s in its CMakeCache.txt' % (build, key))


class Tree:
    """what one configured build tree reads: per test, and for the build"""

    def __init__(self, build):
        self.build = os.path.realpath(build)
        self.src = os.path.realpath(cache_value(self.build, 'CMAKE_HOME_DIRECTORY'))
        key = self._key()
        path = os.path.join(self.build, 'suite-map.json')
        m = None
        if os.path.exists(path):
            m = json.load(open(path))
            if m.get('key') != key:
                m = None
        if m is None:
            m = self._make()
            m['key'] = key
            with open(path, 'w') as f:
                json.dump(m, f)
        self.tests = m['tests']
        self.files = set(m['files'])
        self.prefixes = m['prefixes']
        self.configure = set(m['configure'])
        self.ninja = m['ninja']

    def _key(self):
        """build.ninja, the test list as ctest prints it and this script: a change to any remakes the map"""
        h = hashlib.sha256(open(os.path.join(self.build, 'build.ninja'), 'rb').read())
        h.update(open(os.path.abspath(__file__), 'rb').read())
        self.ctest_json = run(['ctest', '--test-dir', self.build, '--show-only=json-v1'])
        h.update(self.ctest_json.encode())
        return h.hexdigest()

    def inbuild(self, p):
        return p == self.build or p.startswith(self.build + os.sep)

    def rel(self, p):
        """P's path in the source tree, or None for a file outside it or in the build tree (which may be inside it)"""
        p = os.path.normpath(p if os.path.isabs(p) else os.path.join(self.build, p))
        if self.inbuild(p):
            return None
        if p == self.src or p.startswith(self.src + os.sep):
            return os.path.relpath(p, self.src)
        return None

    def norm(self, text):
        """TEXT with the build tree's path, then the source tree's, written as $B and $S"""
        return text.replace(self.build, '$B').replace(self.src, '$S')

    def _configure_inputs(self):
        out = run(['ninja', '-C', self.build, '-t', 'query', 'build.ninja'])
        files = set()
        for line in out.splitlines():
            line = line.strip().lstrip('|').strip()
            r = self.rel(line) if line.startswith('/') else None
            if r:
                files.add(r)
        return files

    def _built_inputs(self, path):
        """what the build reads to make the build-tree file PATH (ninja's inputs), or None when the build does not
        make it (the configure step wrote it)"""
        try:
            out = run(['ninja', '-C', self.build, '-t', 'inputs', os.path.relpath(path, self.build)])
        except RuntimeError:
            return None
        got = {self.rel(l) for l in out.splitlines() if l.strip()}
        got.discard(None)
        return got or None

    def _digest(self, path):
        """the text of a file the configure step wrote (every file of a folder), the trees' paths aside"""
        h = hashlib.sha256()
        names = sorted(os.listdir(path)) if os.path.isdir(path) else ['']
        for n in names:
            f = os.path.join(path, n) if n else path
            if os.path.isfile(f):
                h.update(n.encode())
                h.update(self.norm(open(f, 'rb').read().decode('utf-8', 'replace')).encode())
        return h.hexdigest()

    def _make(self):
        configure = self._configure_inputs()
        build = {self.rel(l) for l in run(['ninja', '-C', self.build, '-t', 'inputs', 'all']).splitlines() if l.strip()}
        build.discard(None)
        tests = {}
        j = json.loads(self.ctest_json)
        ctil = os.path.join('tools', 'ctil', 'ctil')
        for t in j['tests']:
            cmd = t.get('command') or []
            files, prefixes, argv, written = set(), set(), [], {}
            for i, a in enumerate(cmd):
                argv.append(self.norm(a))
                if i == 0:
                    continue
                key, vals = None, [a]
                if a.startswith('-D') and '=' in a:
                    key, v = a[2:].split('=', 1)
                    vals = v.split(';')
                if key in NOT_INPUTS:
                    continue
                for v in vals:
                    v = v[2:] if v.startswith('-I') else v
                    if not v.startswith('/'):
                        continue
                    if self.inbuild(os.path.normpath(v)):
                        if v.endswith(os.sep + ctil):
                            prefixes.add('tools/ctil/')
                            continue
                        built = None if os.path.isdir(v) else self._built_inputs(v)
                        if built is not None:
                            files |= built
                        elif os.path.exists(v):
                            written[self.norm(v)] = self._digest(v)
                        continue
                    r = self.rel(v)
                    if r is not None:
                        if os.path.isdir(os.path.join(self.src, r)):
                            prefixes.add(r.rstrip('/') + '/')
                        else:
                            files.add(r)
            tests[t['name']] = {'argv': argv, 'files': sorted(files), 'prefixes': sorted(prefixes),
                                'written': written, 'readable': bool(files or prefixes)}
        allp = set()
        for t in tests.values():
            build |= set(t['files'])
            allp |= set(t['prefixes'])
        ninja = hashlib.sha256(self.norm(open(os.path.join(self.build, 'build.ninja')).read()).encode()).hexdigest()
        return {'tests': tests, 'files': sorted(build), 'prefixes': sorted(allp), 'configure': sorted(configure),
                'ninja': ninja}


def hits(changed, files, prefixes):
    return sorted(c for c in changed if c in files or any(c.startswith(p) for p in prefixes))


def decide(machine, changed, head, base=None, full=None):
    """(run, excluded heavy tests, reasons): HEAD and BASE are Tree-like (tests, files, prefixes)"""
    why = []
    ci = hits(changed, set(), CI_SELF)
    if full or ci:
        why.append('full: %s' % (full or 'the CI itself changed (%s)' % ' '.join(ci)))
        return True, [], why
    heavy = [t for t in HEAVY if t in head.tests]
    if base is None:
        area = hits(changed, set(), AREA_HEAVY)
        excl = [] if area else heavy
        why.append('rule: area (no base tree to compare)')
        why.append('heavy tests %s: %s' % ('run' if area else 'left out',
                                           'the change reaches ' + ' '.join(area[:6]) if area
                                           else 'the change reaches none of ' + ' '.join(AREA_HEAVY)))
        own = hits(changed, set(), ['src/sys/%s/' % machine, 'tests/sys/%s/' % machine])
        shared = hits(changed, set(), AREA_SHARED)
        go = machine == 'ps3' or bool(shared or own)
        why.append('%s %s: %s' % (machine, 'runs' if go else 'does not run',
                                  'ps3 always runs' if machine == 'ps3' else
                                  'shared or its own files changed (%s)' % ' '.join((shared + own)[:6]) if go
                                  else 'no shared file and none of its own changed'))
        return go, excl if go else [], why
    # the machine: what its build and tests read; a build file the configure step read counts when the build it
    # wrote (build.ninja, the trees' paths aside) differs
    read = hits(changed, head.files | base.files, sorted(set(head.prefixes) | set(base.prefixes)))
    if head.ninja != base.ninja:
        read = sorted(set(read) | set(hits(changed, head.configure | base.configure, [])))
    added = sorted(set(head.tests) - set(base.tests))
    removed = sorted(set(base.tests) - set(head.tests))
    moved = sorted(t for t in set(head.tests) & set(base.tests)
                   if head.tests[t]['argv'] != base.tests[t]['argv']
                   or head.tests[t].get('written', {}) != base.tests[t].get('written', {}))
    go = machine == 'ps3' or bool(read or added or removed or moved)
    if machine == 'ps3':
        why.append('ps3 runs: it always does')
    elif go:
        parts = []
        if read:
            parts.append('its build or tests read %s' % ' '.join(read[:6]) + (' ...' if len(read) > 6 else ''))
        if added or removed or moved:
            parts.append('its tests changed (%s)' % ' '.join((added + removed + moved)[:6]))
        why.append('%s runs: %s' % (machine, '; '.join(parts)))
    else:
        why.append('%s does not run: no file its build or tests read changed, nor any of its tests' % machine)
    if not go:
        return False, [], why
    excl = []
    for t in heavy:
        h, b = head.tests[t], base.tests.get(t)
        if not h['readable'] or (b is not None and not b['readable']):
            area = hits(changed, set(), AREA_HEAVY)
            why.append('%s %s (area rule: its inputs cannot be read)' % (t, 'runs' if area else 'left out'))
            if not area:
                excl.append(t)
            continue
        if b is None:
            why.append('%s runs: new in this change' % t)
            continue
        if h['argv'] != b['argv']:
            why.append('%s runs: its command line changed' % t)
            continue
        if h.get('written', {}) != b.get('written', {}):
            why.append('%s runs: a file the configure step writes for it changed' % t)
            continue
        r = hits(changed, set(h['files']) | set(b['files']), sorted(set(h['prefixes']) | set(b['prefixes'])))
        if r:
            why.append('%s runs: it reads %s' % (t, ' '.join(r[:4]) + (' ...' if len(r) > 4 else '')))
        else:
            why.append('%s left out: it reads none of the changed files' % t)
            excl.append(t)
    return True, excl, why


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--machine', required=True)
    ap.add_argument('--changed', required=True)
    ap.add_argument('--head-build', required=True)
    ap.add_argument('--base-build')
    ap.add_argument('--full')
    ap.add_argument('--github-output')
    a = ap.parse_args(argv)
    changed = [l.strip() for l in open(a.changed) if l.strip()]
    head = Tree(a.head_build)
    base = Tree(a.base_build) if a.base_build else None
    go, excl, why = decide(a.machine, changed, head, base, a.full)
    print('suite set for %s: %d changed files' % (a.machine, len(changed)))
    for line in why:
        print('  ' + line)
    regex = '|'.join('^%s$' % t for t in excl)
    print('  run: %s; heavy tests left out: %s' % ('yes' if go else 'no', ' '.join(excl) or 'none'))
    if a.github_output:
        with open(a.github_output, 'a') as f:
            f.write('run=%s\nexclude=%s\n' % ('true' if go else 'false', regex))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
