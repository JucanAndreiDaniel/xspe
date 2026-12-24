#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 the ScarletNX contributors
"""PreToolUse guard for the hard rules of xspe (CLAUDE.md), ported from ScarletNX's .claude/hooks/guard.py.

Claude Code passes the tool call as JSON on stdin. Exit code 2 blocks the call and shows stderr to Claude.

A Bash command is read the way the shell reads it: split into simple commands at ; & | newlines, parentheses and
backticks outside quotes, each one tokenized with its quotes removed, and the wrappers in front of a command (then,
do, !, env, xargs, timeout, nohup, sudo...) skipped. So `git add "games"` or `then pkill x` doesn't get past a rule,
and a rule's word inside a quoted string (grep 'a|sudo') doesn't trip it. Here-document bodies (commit messages) are
text, not commands.
"""

import ipaddress
import json
import os
import re
import shlex
import sys
import urllib.parse

# Files that belong to a game's or a console's owner, or are made from them (docs/design.md, "Game content"): never
# staged or uploaded. Disc and package images, executables and modules, keys and licences, frame dumps
GAME_EXT = re.compile(
    r'\.(iso|cue|chd|bin|pkg|self|sprx|sdat|edat|rap|dkey|keys|xci|nsp|nca|nso|nro|npdm|tik|mcr|ppm|pmc)$', re.I
)
GAME_DIR = re.compile(r'(^|/)(keys|dumps|kit-fs|frames|PS3_GAME|USRDIR|app_home|exefs|romfs)(/|$)')
# Built console executables and packages that xspe's own tools produce (lv2pack.py, Switch homebrew): allowed to a
# literal RFC 1918, loopback or link-local address on the owner's LAN, never off-LAN and never from a game directory.
LOCAL_DEPLOY_EXT = re.compile(r'\.(pkg|self|nro)$', re.I)
LOCAL_NETS = (
    ipaddress.ip_network('10.0.0.0/8'),
    ipaddress.ip_network('172.16.0.0/12'),
    ipaddress.ip_network('192.168.0.0/16'),
    ipaddress.ip_network('127.0.0.0/8'),
    ipaddress.ip_network('169.254.0.0/16'),
    ipaddress.ip_network('::1/128'),
    ipaddress.ip_network('fc00::/7'),
    ipaddress.ip_network('fe80::/10'),
)
LOCAL_SCHEMES = {'ftp', 'ftps', 'http', 'https', 'tftp'}
CURL_SHORT_FLAGS = set('sSfvkg46NOiI')
CURL_SHORT_OPTS = set('TumHXowFd')
CURL_LONG_FLAGS = {
    '--silent', '--show-error', '--fail', '--fail-with-body', '--verbose', '--insecure', '--globoff', '--ipv4',
    '--ipv6', '--ftp-create-dirs', '--ftp-pasv', '--disable-epsv', '--no-buffer', '--no-progress-meter',
}
CURL_LONG_OPTS = {
    '--upload-file', '--user', '--max-time', '--connect-timeout', '--header', '--request', '--output', '--write-out',
    '--url', '--form', '--data', '--data-binary', '--data-urlencode', '--json',
}

# Generated or fetched trees: change the generator or the pin that produces them instead
PROTECTED_PATHS = re.compile(r'(^|/)(\.cache|build[^/]*)/|(^|/)src/isa/[^/]+/gen/')

SEPARATORS = ';&|()\n`'
# Words that run the command after them: skipped, with their options, to find the command itself
WRAPPERS = set(
    'then do else elif if while until ! { } time nohup env exec command builtin xargs timeout nice ionice stdbuf setsid '
    'unbuffer sudo doas'.split()
)
UPLOADERS = {'curl', 'wget', 'scp', 'rsync', 'rclone', 'sftp', 'gh'}

MSG_GAME = (
    'Nothing of a game or of a console\'s firmware goes into git or leaves this machine (docs/design.md, "Game '
    'content"), and `git add -f` would bypass .gitignore. Stage only source files, by name.'
)
MSG_BROAD = 'Stage files by name (git add path...), not with -A, -u, ., *, :/ or commit -a.'
MSG_PUSH = (
    'Force-push only your own rebased PR branch, with both `--force-with-lease` and `--force-if-includes` '
    '(CLAUDE.md). Never use --force, -f, +ref or --mirror.'
)
MSG_PUSH_MAIN = 'Never push to main. Push a branch and open a pull request.'
MSG_PKILL = 'pkill and killall match the shell that runs them. Use `pgrep -a NAME`, then `kill PID`.'
MSG_PGREP_KILL = (
    'kill with pgrep -f matches the shell that runs the command, because its command line holds the pattern. '
    'List the processes with `pgrep -a NAME`. Then run `kill PID` with the numbers in a separate command.'
)
MSG_CTEST = (
    'Name the tests a run runs: ctest -R, -L, -I or --tests-from-file with a real selection, or tools/ci/run-tests.py '
    'with a commit range, -R, -L or names (docs/tests.md, "Running tests"). A whole-suite run (no selection, -R ., '
    'make test, ninja test, --target test) is not allowed.'
)
MSG_SUDO = 'Do not use sudo. The user installs system packages. Tell the user what you need and why.'
MSG_UPLOAD = 'Disc images, executables, keys and dumps of a game never leave this machine.'


def is_game_path(arg):
    return bool(GAME_EXT.search(arg) or GAME_DIR.search(arg))


def strip_heredocs(command):
    """The command with the bodies of its here-documents left out."""
    out, pos = [], 0
    for m in re.finditer(r'<<-?[ \t]*([\'"]?)([A-Za-z_][A-Za-z0-9_]*)\1', command):
        if m.start() < pos:
            continue
        body = command.find('\n', m.end())
        if body < 0:
            break
        end = re.compile(r'^[ \t]*%s[ \t]*$' % re.escape(m.group(2)), re.M).search(command, body + 1)
        if not end:
            break
        out.append(command[pos : body + 1])
        pos = end.end()
    out.append(command[pos:])
    return ''.join(out)


def tokens(command):
    lex = shlex.shlex(command, posix=True, punctuation_chars=SEPARATORS)
    lex.whitespace = ' \t\r'
    lex.whitespace_split = True
    try:
        return list(lex)
    except ValueError:  # unbalanced quotes: split at whitespace and separators, quotes dropped
        return re.findall(r'[%s]+|[^\s%s]+' % (re.escape(SEPARATORS), re.escape(SEPARATORS)), command.replace('"', ''))


def simple_commands(command):
    """(wrappers, command word, arguments) for every simple command in a command line, including the ones in a
    command substitution inside double quotes."""
    command = strip_heredocs(command)
    lines = [command] + re.findall(r'\$\(([^()]*)\)', command) + re.findall(r'`([^`]*)`', command)
    for line in lines:
        words = []
        for tok in tokens(line) + [';']:
            if tok and all(ch in SEPARATORS for ch in tok):
                if words:
                    yield split_wrappers(words)
                words = []
            else:
                words.append(tok)


def split_wrappers(words):
    wrappers, i = [], 0
    while i < len(words):
        w = words[i]
        name = os.path.basename(w)
        if re.match(r'^[A-Za-z_][A-Za-z0-9_]*=', w):  # VAR=value before a command
            i += 1
        elif name in WRAPPERS:
            wrappers.append(name)
            i += 1
            # the wrapper's options, and timeout's duration
            while i < len(words) and (words[i].startswith('-') or re.match(r'^[\d.]+[smhd]?$', words[i])):
                i += 1
        else:
            return wrappers, name, words[i + 1 :]
    return wrappers, '', []


def short_flags(arg):
    return arg[1:] if re.match(r'^-[A-Za-z]+$', arg) else ''


def git_subcommand(args):
    """The git subcommand and its arguments, after git's own options (-C dir, -c key=value...)."""
    i = 0
    while i < len(args) and args[i].startswith('-'):
        i += 1 + (args[i] in ('-C', '-c', '--git-dir', '--work-tree', '--namespace', '--config-env'))
    return (args[i], args[i + 1 :]) if i < len(args) else ('', [])


def check_git(args):
    sub, rest = git_subcommand(args)
    if sub in ('add', 'stage'):
        paths, broad, force = [], False, False
        for k, a in enumerate(rest):
            if a == '--':
                paths += rest[k + 1 :]
                break
            if a.startswith('-'):
                force |= a == '--force' or 'f' in short_flags(a)
                broad |= a in ('--all', '--update', '--no-ignore-removal') or a.startswith('--pathspec-from-file')
                broad |= 'A' in short_flags(a) or 'u' in short_flags(a)
            else:
                paths.append(a)
        if force or any(is_game_path(p) for p in paths):
            return MSG_GAME
        if broad or any(p in ('.', './', '..', '*', ':', ':/') or p.startswith((':/', ':(')) for p in paths):
            return MSG_BROAD
    elif sub == 'commit':
        k = 0
        while k < len(rest) and rest[k] != '--':
            a = rest[k]
            k += 1
            if a == '--all':
                return MSG_BROAD
            for n, ch in enumerate(short_flags(a)):
                if ch == 'a':
                    return MSG_BROAD
                if ch in 'mFCct':  # takes a value: the rest of the word, or the next word
                    k += n == len(a) - 2
                    break
    elif sub == 'push':
        lease = any(a == '--force-with-lease' or a.startswith('--force-with-lease=') for a in rest)
        includes = '--force-if-includes' in rest
        for a in rest:
            if a == '--force-if-includes' or a == '--force-with-lease' or a.startswith('--force-with-lease='):
                if not (lease and includes):
                    return MSG_PUSH
            elif a.startswith(('--force', '--mirror')) or 'f' in short_flags(a) or a.startswith('+'):
                return MSG_PUSH
        refs = [a for a in rest if not a.startswith('-')][1:]  # after the remote
        if any(r.rsplit(':', 1)[-1].removeprefix('refs/heads/') in ('main', 'master') for r in refs):
            return MSG_PUSH_MAIN
    return None


def option_values(args, names):
    """Values of the options in names, written as `-X value`, `-Xvalue`, `--name value` or `--name=value`."""
    for k, a in enumerate(args):
        for n in names:
            if a == n and k + 1 < len(args):
                yield args[k + 1]
            elif n.startswith('--') and a.startswith(n + '='):
                yield a[len(n) + 1 :]
            elif not n.startswith('--') and a.startswith(n) and len(a) > len(n):
                yield a[len(n) :]


def is_local_ip(host):
    if not host:
        return False
    try:
        ip = ipaddress.ip_address(host.split('%', 1)[0])
    except ValueError:
        return False
    return any(ip in net for net in LOCAL_NETS)


def is_local_deploy_file(arg):
    return bool(LOCAL_DEPLOY_EXT.search(arg)) and not GAME_DIR.search(arg)


def is_local_url(url):
    p = urllib.parse.urlparse(url)
    return p.scheme.lower() in LOCAL_SCHEMES and is_local_ip(p.hostname)


def curl_local_only(args):
    """Fail-closed check that curl targets only literal local-LAN IP URLs with no proxy, redirect or config file."""
    urls, i, opts_done = [], 0, False
    while i < len(args):
        a = args[i]
        i += 1
        if opts_done:
            urls.append(a)
            continue
        if a == '--':
            opts_done = True
            continue
        if a.startswith('--'):
            k, eq, v = a.partition('=')
            if k == '--url':
                if eq:
                    urls.append(v)
                elif i < len(args):
                    urls.append(args[i])
                    i += 1
                else:
                    return False
            elif k in CURL_LONG_FLAGS and not eq:
                continue
            elif k in CURL_LONG_OPTS:
                if not eq:
                    if i >= len(args):
                        return False
                    i += 1
            else:
                return False
        elif a.startswith('-') and a != '-':
            for n, ch in enumerate(a[1:]):
                if ch in CURL_SHORT_OPTS:
                    if n == len(a) - 2:
                        if i >= len(args):
                            return False
                        i += 1
                    break
                if ch not in CURL_SHORT_FLAGS:
                    return False
        else:
            urls.append(a)
    return bool(urls) and all(is_local_url(u) for u in urls)


def scp_local_only(args):
    """Fail-closed check that scp/rsync copies to a literal local-LAN IP with no SSH proxy or config override."""
    positionals, i = [], 0
    while i < len(args):
        a = args[i]
        i += 1
        if a == '--':
            positionals.extend(args[i:])
            break
        if a.startswith('-'):
            if a in ('-J', '-o', '-F', '-e') or a.startswith(('-J', '-o', '-F', '-e', '--rsh', '--config')):
                return False
            if a in ('-P', '-i', '-l', '-c', '-S', '--port'):
                if i >= len(args):
                    return False
                i += 1
            continue
        positionals.append(a)
    if len(positionals) < 2 or any(':' in p for p in positionals[:-1]):
        return False
    dest = positionals[-1]
    if '@' in dest.split(':', 1)[0]:
        dest = dest.split('@', 1)[1]
    if dest.startswith('['):
        end = dest.find(']:')
        if end < 0:
            return False
        host = dest[1:end]
    elif ':' in dest:
        host = dest.split(':', 1)[0]
    else:
        return False
    return is_local_ip(host)


def is_local_deploy_target(word, args):
    if word == 'curl':
        return curl_local_only(args)
    if word in ('scp', 'rsync'):
        return scp_local_only(args)
    return False


def check_upload(word, args):
    """Whether a command sends a game file somewhere else."""
    if word == 'curl':
        sent = list(option_values(args, ('-T', '--upload-file')))
        for v in option_values(args, ('-F', '--form', '-d', '--data', '--data-binary', '--data-urlencode', '--json')):
            if '@' in v:
                sent.append(v.split('@', 1)[1].split(';')[0])
    elif word == 'wget':
        sent = list(option_values(args, ('--post-file', '--body-file')))
    elif word in ('scp', 'rsync', 'rclone', 'sftp'):
        sent = [a for a in args if not a.startswith('-')][:-1]  # every source; the last one is where they go
    elif word == 'gh' and ' '.join(args[:2]) in ('gist create', 'gist edit', 'release upload', 'release create'):
        # the files: words that are neither options nor an option's value (notes and titles have spaces anyway)
        sent = [a for k, a in enumerate(args[2:], 2) if not a.startswith('-') and not args[k - 1].startswith('-')]
    else:
        return False
    game_sent = [s for s in sent if ' ' not in s and is_game_path(s)]
    if not game_sent:
        return False
    if all(is_local_deploy_file(s) for s in game_sent) and is_local_deploy_target(word, args):
        return False
    return True


CTEST_SELECT = ('-R', '--tests-regex', '-L', '--label-regex', '-I', '--tests-information', '--tests-from-file',
                '--rerun-failed')
CTEST_NO_RUN = ('-N', '--show-only', '--print-labels', '--help', '-h', '--version')
EVERYTHING = {'', '.', '.*', '^.*$', '^.*', '.*$', '.+'}


def ctest_whole(args):
    """Whether ctest ARGS run the whole suite: no selection, or a regular expression that every name matches."""
    if any(a in CTEST_NO_RUN or a.split('=', 1)[0] in CTEST_NO_RUN for a in args):
        return False
    for k, a in enumerate(args):
        key, _, attached = a.partition('=')
        if a in CTEST_SELECT:
            value = args[k + 1] if k + 1 < len(args) else ''
        elif key in CTEST_SELECT and _:
            value = attached
        elif len(a) > 2 and a[:2] in ('-R', '-L', '-I'):
            value = a[2:]
        else:
            continue
        if value.strip('\'"') not in EVERYTHING:
            return False
    return True


def check_tests(word, args):
    """Whether a command runs the whole test suite: ctest anywhere in it (timeout 600 ctest ...), or the test
    target of make, ninja or cmake --build."""
    words = [word] + args
    for k, w in enumerate(words):
        if os.path.basename(w) == 'ctest' and ctest_whole(words[k + 1 :]):
            return True
    if word in ('make', 'ninja', 'gmake') and 'test' in args:
        return True
    return word == 'cmake' and '--build' in args and 'test' in option_values(args, ('--target', '-t'))


def check_bash(command):
    cmds = list(simple_commands(command))
    for wrappers, word, args in cmds:
        if word in ('pkill', 'killall'):
            return MSG_PKILL
        if word in ('sudo', 'doas') or 'sudo' in wrappers or 'doas' in wrappers:
            return MSG_SUDO
        if word == 'git':
            msg = check_git(args)
            if msg:
                return msg
        if word in UPLOADERS and check_upload(word, args):
            return MSG_UPLOAD
        if check_tests(word, args):
            return MSG_CTEST
    # kill $(pgrep -f ...), pgrep -f ... | xargs kill, a loop over pgrep -f
    pgrep_f = any(w == 'pgrep' and any(a == '--full' or 'f' in short_flags(a) for a in args) for _, w, args in cmds)
    if pgrep_f and any(w == 'kill' for _, w, _ in cmds):
        return MSG_PGREP_KILL
    return None


def main():
    call = json.load(sys.stdin)
    tool = call.get('tool_name', '')
    params = call.get('tool_input', {})
    if tool == 'Bash':
        message = check_bash(params.get('command', ''))
        if message:
            print(message, file=sys.stderr)
            sys.exit(2)
    elif tool in ('Edit', 'Write', 'MultiEdit', 'NotebookEdit'):
        path = params.get('file_path') or params.get('notebook_path') or ''
        project = os.environ.get('CLAUDE_PROJECT_DIR', os.getcwd()).rstrip('/') + '/'
        if path.startswith(project) and PROTECTED_PATHS.search(path[len(project) :]):
            print(
                f'{path} is generated or fetched. Change the generator (tools/<x>gen, tools/sailscaf) or the pin in '
                'cpmfile.json, and regenerate (docs/tests.md, "Generated Lisp").',
                file=sys.stderr,
            )
            sys.exit(2)


if __name__ == '__main__':
    main()
