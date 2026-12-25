#!/bin/sh
# Gate: sys_setgroups, sys_setresgid and sys_setresuid take the privilege away that they name, and nothing gives it back,
# as the KERNEL tells it: /proc/<pid>/status of the program that dropped, read by another one (6.8.3).
#
# WHY. No test ran the three. Their numbers were held to the kernel's tables; the order of their arguments, and that
# anything is gone afterwards, by nothing. A drop that does not happen looks like one that did: the program runs on.
#
# HOW. A user namespace with a range of ids (`unshare --user --map-auto --map-root-user`), so that a program started by an
# ordinary user is root there and can become others. util-linux's own setpriv is asked first whether that root may set its
# ids at all: Ubuntu's AppArmor gives an unprivileged namespace and takes every capability away in it (CI's runners).
#
# ROWS (Linux only; without the range of ids, or the right, a named SKIP, exit 77)
#   D  a program sets the groups {1000, 27}, the group ids 11 12 13 and the user ids 21 22 23. The kernel has exactly
#      those: the order of the arguments is seen, and no group is left over from before
#   B  then the way back: sys_setuid(0), sys_setresuid(0, 0, 0), sys_setgid(0) and sys_setgroups are -1 each
#   T  tests/tcyr/crossos/privilege_wrappers.tcyr as that root: green, and its rows for root run
#   U  the same file as an ordinary user in a namespace that has that user's id alone (a rootless container), and in one
#      with no id at all: green. An id the namespace does not have is refused with -22 there, not with -1
#   M  what D reads with nothing dropped is root: 0 0 0 0. So D can be red
# The same calls without a namespace: the rows A and W of that .tcyr. CHANGELOG [6.8.3]
# mutant: resuid_swaps_real_and_effective lib/syscalls_linux_common.cyr sys_setresuid "SYS_SETRESUID, ruid, euid, suid" => "SYS_SETRESUID, euid, ruid, suid" -> "D the kernel's Uid line"
# mutant: resgid_drops_the_saved_id lib/syscalls_linux_common.cyr sys_setresgid "SYS_SETRESGID, rgid, egid, sgid" => "SYS_SETRESGID, rgid, egid, 0 - 1" -> "D the kernel's Gid line"
# mutant: setgroups_sets_one_group lib/syscalls_linux_common.cyr sys_setgroups "SYS_SETGROUPS, size, list" => "SYS_SETGROUPS, 1, list" -> "D the kernel's Groups line"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
case $CC in /*) ;; *) CC="$ROOT/$CC" ;; esac
G=privilege_drop_takes_effect
if [ "$(uname -s)" != Linux ]; then echo "SKIP: $G — Linux only (setresuid, user namespaces)"; exit 77; fi
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
for t in unshare setpriv newuidmap newgidmap; do
    command -v $t > /dev/null 2>&1 || { echo "SKIP: $G — no $t here (util-linux; the uidmap package of a Debian)"; exit 77; }
done
[ -r /etc/subuid ] || { echo "SKIP: $G — no /etc/subuid, so no range of ids to map"; exit 77; }
CAT=$(command -v cat)
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
ulimit -c 0
fails=0
check() {
    if [ "$2" = "$3" ]; then echo "  ok: $1 ($3)"
    else echo "  FAIL: $1 — expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
# $1 a source, $2 the program: "yes" or why not.
build() {
    rc=0
    "$CC" < "$1" > "$2" 2> "$2.err" || rc=$?
    chmod +x "$2" 2> /dev/null
    if [ "$rc" = 0 ] && [ -s "$2" ]; then echo yes
    else echo "no (rc $rc: $(grep -v 'unreachable fns' "$2.err" | tr '\n' ' ' | cut -c1-200))"; fi
}
in_ns() { unshare --user --map-auto --map-root-user "$@"; }

# The right itself, by another program's word.
rc=0; in_ns setpriv --reuid=21 --regid=11 --groups=27 true > "$D/us.err" 2>&1 || rc=$?
if [ "$rc" != 0 ]; then
    why=$(tr '\n' ' ' < "$D/us.err" | sed 's/ *$//' | cut -c1-160)
    echo "SKIP: $G — no user namespace here whose root may set its ids (unshare --map-auto, setpriv: $why)"
    exit 77
fi

# argv[1]: a cat; argv[2] "drop", or "stay" for M. It drops, starts that cat on its own status, and tries the way back.
cat > "$D/p.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/alloc.cyr"
include "lib/string.cyr"
include "lib/fmt.cyr"
include "lib/args.cyr"
alloc_init();
args_init();
fn say(name, v): i64 {
    sys_write(1, name, strlen(name));
    fmt_int(v);
    sys_write(1, "\n", 1);
    return 0;
}
var cat = argv(1);
if (streq(argv(2), "drop") == 1) {
    var g[8];
    store32(&g, 1000);
    store32(&g + 4, 27);
    say("setgroups=", sys_setgroups(2, &g));
    say("setresgid=", sys_setresgid(11, 12, 13));
    say("setresuid=", sys_setresuid(21, 22, 23));
}
var path[64];
memcpy(&path, "/proc/", 6);
var n = fmt_int_buf(sys_getpid(), &path + 6);
memcpy(&path + 6 + n, "/status", 8);
var pid = sys_fork();
if (pid == 0) {
    var av: i64[3];
    av[0] = "cat";
    av[1] = &path;
    av[2] = 0;
    var ev: i64[1];
    ev[0] = 0;
    sys_execve(cat, &av, &ev);
    sys_exit(9);
}
var st[8];
sys_waitpid(pid, &st, 0);
if (streq(argv(2), "drop") == 1) {
    say("setuid0=", sys_setuid(0));
    say("setresuid0=", sys_setresuid(0, 0, 0));
    say("setgid0=", sys_setgid(0));
    say("setgroups0=", sys_setgroups(0, 0));
}
say("end=", 1);
sys_exit(0);
EOF
check "the program builds" yes "$(build "$D/p.cyr" "$D/p")"
in_ns "$D/p" "$CAT" drop > "$D/drop" 2>&1
in_ns "$D/p" "$CAT" stay > "$D/stay" 2>&1
val() { sed -n "s/^$2=//p" "$D/$1" | head -1; }
# The ids of a status line, one blank between two of them.
line() { sed -n "s/^$2:[ 	]*//p" "$D/$1" | head -1 | tr -s ' \t' '  ' | sed 's/ *$//'; }

# ---- D -------------------------------------------------------------------------------------------
check "the program ran to its end" 1 "$(val drop end)"
check "D sys_setgroups answers 0" 0 "$(val drop setgroups)"
check "D sys_setresgid answers 0" 0 "$(val drop setresgid)"
check "D sys_setresuid answers 0" 0 "$(val drop setresuid)"
check "D the kernel's Uid line: real, effective, saved, and the file system's" "21 22 23 22" "$(line drop Uid)"
check "D the kernel's Gid line" "11 12 13 12" "$(line drop Gid)"
check "D the kernel's Groups line: those two and no other" "27 1000" "$(line drop Groups)"

# ---- B -------------------------------------------------------------------------------------------
check "B sys_setuid(0) afterwards is -1" -1 "$(val drop setuid0)"
check "B sys_setresuid(0, 0, 0) afterwards is -1" -1 "$(val drop setresuid0)"
check "B sys_setgid(0) afterwards is -1" -1 "$(val drop setgid0)"
check "B sys_setgroups afterwards is -1" -1 "$(val drop setgroups0)"

# ---- T -------------------------------------------------------------------------------------------
check "T privilege_wrappers.tcyr builds" yes "$(build tests/tcyr/crossos/privilege_wrappers.tcyr "$D/t")"
rc=0; ( cd "$D" && in_ns ./t ) > "$D/tout" 2>&1 || rc=$?
grep -a 'FAIL' "$D/tout" | sed 's/^/  /' || true
check "T it is green as that root" 0 "$rc"
check "T it reached its rows for root" 1 "$(grep -c '^=== .* R: from root' "$D/tout")"
check "T ...and ran them" 0 "$(grep -c 'not run: R' "$D/tout")"

# ---- U -------------------------------------------------------------------------------------------
# $1 what the namespace has, $2 what the file names as not run there about its own id (a count); the rest: unshare's options.
in_small() {
    what=$1; named=$2; shift 2
    rc=0; ( cd "$D" && unshare --user "$@" ./t ) > "$D/uout" 2>&1 || rc=$?
    grep -a 'FAIL' "$D/uout" | sed 's/^/  /' || true
    check "U it is green in a namespace with $what" 0 "$rc"
    check "U ...where its rows about its own id are named as not run $named time(s)" "$named" "$(grep -c "not run: A one's own id" "$D/uout")"
}
in_small "the caller's id alone" 0 --map-user="$(id -u)" --map-group="$(id -g)"
in_small "no id at all" 1

# ---- M -------------------------------------------------------------------------------------------
check "M with nothing dropped the Uid line is root's" "0 0 0 0" "$(line stay Uid)"
check "M ...and the Gid line" "0 0 0 0" "$(line stay Gid)"

if [ "$fails" -ne 0 ]; then echo "FAIL: $G ($fails row(s))"; exit 1; fi
echo "PASS: $G — setgroups, setresgid and setresuid leave a program the ids they name, by the kernel's own word, and"
echo "  no way back to 0; privilege_wrappers.tcyr is green as a namespace's root"
exit 0
