#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# state.sh - where xmb puts the source clone and the builds (tools/state; docs/design.md, "Where state goes"):
#   state.sh PORTABLE [SPEC]
# the two programs made with no source tree of their own (GUI_SRC empty), as a release's is. SPEC: macOS only.
set -u
portable=$1 spec=${2:-}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/xspe-state-test.XXXXXX") || exit 1
tmp=$(cd "$tmp" && pwd -P)
trap 'chmod -R u+w "${tmp:?}"; rm -rf "${tmp:?}"' EXIT
fails=0
export HOME="$tmp/home" TMPDIR="$tmp/t"
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME
mkdir -p "$HOME" "$TMPDIR" "$tmp/cwd" "$tmp/tar" "$tmp/ro" "$tmp/x.app/Contents/MacOS"
for d in tar ro x.app/Contents/MacOS; do cp "$portable" "$tmp/$d/xspe"; done
[ -z "$spec" ] || { mkdir "$tmp/spec" && cp "$spec" "$tmp/spec/xspe"; }
chmod a-w "$tmp/ro"
cd "$tmp/cwd" || exit 1

case $(uname) in
Darwin) data="$HOME/Library/Application Support/dev.xspe.gui" ;;
*) data="$HOME/.local/share/xspe" ;;
esac

# want NAME PROGRAM DIR: the source tree that PROGRAM takes when no option names one
want() {
	got=$("$2" --sync status 2>/dev/null | sed -n 's/^dir	//p')
	[ "$got" = "$3" ] || { echo "FAIL $1: \"$got\", not \"$3\""; fails=$((fails + 1)); }
}
# a tree with one console, which --list reads
tree() {
	mkdir -p "$1/src/sys/demo"
	echo '# a tree' >"$1/CMakeLists.txt"
	echo 'set(XSPE_MACHINE_TITLE "Demo")' >"$1/src/sys/demo/machine.cmake"
}
fail() { echo "FAIL $1"; fails=$((fails + 1)); }

want 'a folder of the user holds everything' "$tmp/tar/xspe" "$tmp/tar/src"
if [ "$(id -u)" != 0 ]; then
	want 'a read-only folder: the platform data folder' "$tmp/ro/xspe" "$data/src"
fi
if [ "$(uname)" = Darwin ]; then
	want 'a bundle, though it is writable' "$tmp/x.app/Contents/MacOS/xspe" "$data/src"
	for a in "--sync clone --url $tmp/none" '--options demo' '--build demo'; do
		tree "$tmp/x.app/Contents/tree"
		# shellcheck disable=SC2086
		out=$("$tmp/tar/xspe" $a --src "$tmp/x.app/Contents/tree" 2>&1) && fail "$a in a bundle: exit 0"
		case $a$out in
		*'inside an app bundle'* | --sync*'without libgit2'*) ;;
		*) fail "$a in a bundle is not refused by name: $out" ;;
		esac
		[ ! -e "$tmp/x.app/Contents/tree/build-kit" ] || fail "$a wrote into the bundle"
	done
fi
[ -z "$(ls -A "$HOME")" ] || fail 'asking made a folder in HOME'
tree "$data/src"
want 'the clone in the platform data folder' "$tmp/x.app/Contents/MacOS/xspe" \
	"$([ "$(uname)" = Darwin ] && echo "$data/src" || echo "$tmp/x.app/Contents/MacOS/src")"
tree "$tmp/tar/src"
want 'the clone beside the program' "$tmp/tar/xspe" "$tmp/tar/src"
tree "$tmp/cwd/src"
want 'the clone in the working folder' "$tmp/tar/xspe" "$tmp/cwd/src"

if [ -n "$spec" ]; then
	tree "$tmp/spec/src"
	want 'spec: no working folder, no folder of the program' "$tmp/spec/xspe" "$data/src"
	"$tmp/spec/xspe" --list >/dev/null 2>&1 || fail 'spec: --list'
	(unset TMPDIR && "$tmp/spec/xspe" --list 2>&1 >/dev/null) | grep -q TMPDIR || fail 'spec: no TMPDIR is not said'
	mv "$data" "$HOME/Library/Application Support/xspe"
	want 'spec: the clone of an older build' "$tmp/spec/xspe" "$HOME/Library/Application Support/xspe/src"
	"$tmp/spec/xspe" --sync status 2>&1 >/dev/null | grep -q '^using the source tree at ' || fail 'spec: the old clone is not named'
	[ ! -e "$data" ] || fail 'spec: the old clone was copied'
	(unset HOME && "$tmp/spec/xspe" --sync status 2>&1 >/dev/null) | grep -q 'HOME' || fail 'spec: no HOME is not said'
fi
[ -z "$(ls -A "$TMPDIR")" ] || fail "files stay in TMPDIR: $(ls -A "$TMPDIR")"
exit $((fails != 0))
