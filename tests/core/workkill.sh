#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# workkill.sh CTIL INPUT... - ctil is killed while its 3 workers search 60 items of half a second each
# (tests/core/workkill.lisp, the last INPUT; CTIL_WORKERS=3). Each worker must stop at the item under
# way and say so, and not search the items that are left with nobody to read the results.
ctil=$1
shift
dir=$(mktemp -d) || exit 2
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/marks"
echo "(in-package :core) (defparameter *marks* \"$dir/marks\")" > "$dir/marks.lisp"
# the workers hold the fifo's other end: cat ends when the last of them has ended
mkfifo "$dir/err"
cat "$dir/err" > "$dir/err.txt" &
reader=$!
n=$#
i=1
for f; do
    # the directory's file before the test's own file, the last input
    [ $i -eq $n ] && set -- "$@" "$dir/marks.lisp"
    set -- "$@" "$f"
    i=$((i + 1))
done
shift $n
"$ctil" --eval "$@" > /dev/null 2> "$dir/err" &
pid=$!
# until an item began: a worker runs
i=0
while [ -z "$(ls "$dir/marks")" ]; do
    i=$((i + 1))
    if [ $i -gt 600 ] || ! kill -0 $pid 2> /dev/null; then
        echo "workkill: no item began: $(cat "$dir/err.txt")"
        exit 1
    fi
    sleep 0.1
done
if ! kill $pid 2> /dev/null; then
    echo "workkill: ctil ended before the kill"
    exit 1
fi
wait $pid 2> /dev/null
wait $reader
began=$(ls "$dir/marks" | wc -l)
said=$(grep -c 'a worker stops with items left' "$dir/err.txt")
echo "items begun: $began of 60; workers that said that they stop: $said"
if [ "$said" -lt 1 ] || [ "$began" -ge 60 ]; then
    echo "workkill: the workers went on after ctil ended"
    cat "$dir/err.txt"
    exit 1
fi
