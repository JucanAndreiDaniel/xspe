#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright 2026 the ScarletNX contributors
# The test of guard.py: the commands and edits it stops (exit 2) and the ones it lets go (exit 0).
cd "$(dirname "$0")" || exit 1
fail=0
bash_case() { # want command
    printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$2" | python3 guard.py 2>/dev/null
    got=$?
    [ "$got" -eq "$1" ] || { echo "FAIL: '$2' exits $got, not $1"; fail=1; }
}
edit_case() { # want path
    printf '{"tool_name":"Edit","tool_input":{"file_path":"/repo/%s"}}' "$2" | CLAUDE_PROJECT_DIR=/repo python3 guard.py 2>/dev/null
    got=$?
    [ "$got" -eq "$1" ] || { echo "FAIL: an edit of '$2' exits $got, not $1"; fail=1; }
}
bash_case 2 'git add -A'
bash_case 2 'git add .'
bash_case 2 'git commit -am x'
bash_case 2 'git add -f build/kit.c'
bash_case 2 'git add tests/game.iso'
bash_case 2 'git add keys/a.dkey'
bash_case 2 'git push --force origin topic'
bash_case 2 'git push origin +topic'
bash_case 2 'git push origin main'
bash_case 2 'git push origin HEAD:main'
bash_case 2 'pkill kit'
bash_case 2 'kill $(pgrep -f kit)'
bash_case 2 'sudo pkg install ecl'
bash_case 2 'scp game.iso host:'
bash_case 0 'git add src/isa/a64/alu.lisp tests/golden/a64_sem.out'
bash_case 0 'git push -u origin topic'
bash_case 0 'git commit -m \"lv2: a fix\"'
bash_case 0 'grep -n sudo docs/run.md'
bash_case 0 'pgrep -a kit'
edit_case 2 'src/isa/vk/gen/cmds.lisp'
edit_case 2 'build/gen/build.lisp'
edit_case 2 '.cache/cpm/x.c'
edit_case 0 'src/isa/vk/sem.lisp'
edit_case 0 'tools/vkgen/vkgen.c'
[ $fail -eq 0 ] && echo "guard.py: each case passed"
exit $fail
