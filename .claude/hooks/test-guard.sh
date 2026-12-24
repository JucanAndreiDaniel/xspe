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
bash_case 2 'git push --force-with-lease origin topic'
bash_case 2 'git push --force-if-includes origin topic'
bash_case 2 'git push -f --force-with-lease --force-if-includes origin topic'
bash_case 2 'git push --force-with-lease --force-if-includes origin HEAD:main'
bash_case 2 'git push --force-with-lease --force-if-includes origin +topic'
bash_case 2 'pkill kit'
bash_case 2 'kill $(pgrep -f kit)'
bash_case 2 'sudo pkg install ecl'
bash_case 2 'scp game.iso host:'
bash_case 2 'scp game.iso 192.168.0.2:/tmp/'
bash_case 2 'scp probe.pkg host:/tmp/'
bash_case 2 'scp probe.pkg 8.8.8.8:/tmp/'
bash_case 2 'scp -J jump probe.pkg 192.168.0.2:/tmp/'
bash_case 2 'scp -o ProxyCommand=x probe.pkg 192.168.0.2:/tmp/'
bash_case 2 'curl -T probe.pkg ftp://example.com/probe.pkg'
bash_case 2 'curl -T probe.pkg ftp://8.8.8.8/probe.pkg'
bash_case 2 'curl -T probe.pkg ftp://0.0.0.0/probe.pkg'
bash_case 2 'curl -T probe.pkg ftp://192.168.0.2@example.com/probe.pkg'
bash_case 2 'curl -T probe.pkg ftp://192.168.0.2/probe.pkg https://example.com/up'
bash_case 2 'curl -L -T probe.pkg http://192.168.0.2/up'
bash_case 2 'curl -x http://192.168.0.1:8080 -T probe.pkg ftp://192.168.0.2/probe.pkg'
bash_case 2 'curl -T game.iso ftp://192.168.0.2/game.iso'
bash_case 2 'curl -T keys/probe.pkg ftp://192.168.0.2/probe.pkg'
bash_case 2 'curl -T PS3_GAME/USRDIR/EBOOT.BIN ftp://192.168.0.2/EBOOT.BIN'
bash_case 2 'curl -T probe.pkg -T game.iso ftp://192.168.0.2/up'
bash_case 2 'rsync -e ssh probe.pkg 192.168.0.2:/tmp/'
bash_case 2 'gh release upload v1 probe.pkg'
bash_case 0 'curl -T probe.pkg ftp://192.168.0.2/dev_hdd0/packages/probe.pkg && curl -sS http://192.168.0.2/install.ps3/dev_hdd0/packages/probe.pkg'
bash_case 0 'curl -sS --max-time 30 -T build/probe.self ftp://10.0.0.5/probe.self'
bash_case 0 'curl -T build/kit.nro http://172.16.0.10:8080/kit.nro'
bash_case 0 'curl -T probe.pkg ftp://[fe80::1]/probe.pkg'
bash_case 0 'scp -p probe.pkg 192.168.0.2:/tmp/'
bash_case 0 'scp -P 2222 build/probe.self user@[fc00::2]:/tmp/'
bash_case 2 'ctest --test-dir build'
bash_case 2 'ctest --test-dir build -j6 -E slow'
bash_case 2 'ctest --test-dir build -R .'
bash_case 2 'timeout 600 ctest --test-dir build -j6'
bash_case 2 'ninja -C build test'
bash_case 2 'cmake --build build --target test'
bash_case 0 'ctest --test-dir build -R ^vk_bans$ -j6'
bash_case 0 'ctest --test-dir build -L golden'
bash_case 0 'ctest --test-dir build -N'
bash_case 0 'timeout 600 ctest --test-dir build -R ^isel_tile$'
bash_case 0 'cmake --build build --target ctil'
bash_case 0 'git add src/isa/a64/alu.lisp tests/golden/a64_sem.out'
bash_case 0 'git push -u origin topic'
bash_case 0 'git push --force-with-lease --force-if-includes origin topic'
bash_case 0 'git push --force-with-lease=topic:0a3715ba9 --force-if-includes origin topic2:topic'
bash_case 0 'git commit -m \"lv2: a fix\"'
bash_case 0 'grep -n sudo docs/run.md'
bash_case 0 'pgrep -a kit'
edit_case 2 'src/isa/vk/gen/cmds.lisp'
edit_case 2 'build/gen/build.lisp'
edit_case 2 '.cache/cpm/x.c'
edit_case 0 'src/isa/vk/sem.lisp'
edit_case 0 'tools/isagen/vk.lisp'
[ $fail -eq 0 ] && echo "guard.py: each case passed"
exit $fail
