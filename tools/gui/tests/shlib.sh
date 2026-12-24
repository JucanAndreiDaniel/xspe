# SPDX-License-Identifier: GPL-3.0-or-later
# make check: a project with a shared library (tests/shlib), configured and built by the GUI, and the variables that
# say the system (cmk_platform). sh tests/shlib.sh ./xmbtools (from tools/gui). Prints nothing when all is right.
out=$(mktemp -d "${TMPDIR:-/tmp}/gui-check-shlib.XXXXXX") || exit 1
trap 'rm -rf "$out"' EXIT
sys=$(uname -s)
apple= linux= bsd= host=
case $sys in
Darwin) apple=1; host='APPLE=1
' ;;
Linux) linux=1 ;;
DragonFly) bsd=DragonFlyBSD ;;
*BSD) bsd=$sys ;;
esac
# want WHAT WANTED GOT
want() {
	[ "$2" = "$3" ] && return
	printf '%s: wanted\n%s\ngot\n%s\n' "$1" "$2" "$3"
	exit 1
}
want 'a script' "UNIX=1
${host}CMAKE_HOST_UNIX=1
${host:+CMAKE_HOST_$host}CMAKE_HOST_SYSTEM_NAME=$sys" "$("$1" -P tests/platform.cmake 2>&1)"
if ! "$1" --src tests/shlib --build t1 hle --out "$out" > "$out/log" 2>&1; then
	cat "$out/log"
	exit 1
fi
kit=$(sed -n 's/^== made //p' "$out/log")
want 'the kit' "part 42
pointer right
UNIX=1 APPLE=$apple LINUX=$linux BSD=$bsd" "$("$kit" 2>&1)"
if [ "$sys" = Darwin ]; then
	want 'the install name' '@loader_path/libpart.dylib' "$(otool -D "$out/lib/libpart.dylib" | sed -n '$p')"
fi
