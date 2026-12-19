#!/bin/sh
# tests/gates/platform/io_rdwr_agnos.sh — v6.4.27 agnos O_RDWR flag-map gate.
# `lib/io.cyr` `file_open` translated the POSIX access mode wrong on agnos: line 80
# folded BOTH O_WRONLY (1) and O_RDWR (2) → AO_WRONLY (0x1), never emitting AO_RDWR
# (0x2). So an O_RDWR open became write-only on agnos and any subsequent read failed
# (patra "cannot read header" reopening its B-tree under sit/mirshi). The access-mode
# bits are identical Linux↔agnos (RDONLY/WRONLY/RDWR = 0/1/2), so they pass through:
#   ao = ao | (flags & 3);
# Asserts: (1) the Linux round-trip (create+write O_RDWR, close, reopen O_RDWR, read)
# exits 42; (2) the agnos-target build compiles clean; (4) source integrity — io.cyr's
# agnos branch passes the access mode through, not a fold-to-WRONLY.
# See 2026-07-08-io-file-open-agnos-rdwr-downgraded-to-wronly.md.
# v6.6.4 (5): the security bits. `file_open` bridged O_DIRECTORY→AO_DIRECTORY but DROPPED
# O_NOFOLLOW and O_EXCL under a comment saying agnos has no such bits — the kernel added
# AO_NOFOLLOW (0x1000) at 1.56.53 and AO_EXCL (0x2000) at 1.56.56 and its ABI doc listed
# both as "the cyrius peer is still owed". So patra's WAL open (`O_RDWR|O_CREAT|O_TRUNC|
# O_NOFOLLOW`) followed a symlink and truncated its target on agnos. Asserts (5): the probe —
# O_NOFOLLOW on a symlink is refused and the plain open of the same path succeeds; O_CREAT|O_EXCL
# on an existing file is refused and O_CREAT alone succeeds — exits 42 on Linux, builds clean
# for agnos, and the source carries both bridge lines and both AO_* constants.
# 6.7.16 — part (3) and (5)'s agnos leg are gone: they RAN the agnos binaries under mirshi, a
# BUILT binary from another project's checkout, and a language does not gate on other projects
# (docs/development/issues/archived/2026-10-19-gates-read-other-projects-checkouts.md). Running
# cyrius-built agnos programs is agnos's own CI's check now; what stays needs only this checkout.
# 6.7.22 (6) - since then nothing saw the flags the agnos kernel is HANDED: with every bit cut at the
# call (`sys_open(path, namelen, ao & 3)`), the bridge lines above it intact, this gate was green. The agnos
# build runs against the in-tree fake kernel (tests/fixtures/agnos_sctrace.cyr: nothing executes, each syscall
# is logged), and each open's flags word is compared with the one worked out here from agnos's numbers. Every
# bit file_open bridges is in one of the eight opens.
#
# MUTATION (programs/dev/mutate.cyr runs these): the v6.4.27 fold back; the bits cut at the call; O_NOFOLLOW's
# bridge gone, then O_APPEND's, then O_DIRECTORY's; the peer's AO_EXCL another bit. CHANGELOG [6.7.22]
# mutant: folded lib/io.cyr file_open "ao = ao | (flags & 3);" => "if ((flags & 3) != 0) { ao = ao | 0x1; }" -> "open 3 (O_RDWR) hands the agnos kernel"
# mutant: cut_at_call lib/io.cyr file_open "return sys_open(path, namelen, ao);" => "return sys_open(path, namelen, ao & 3);" -> "open 4 (O_RDWR | O_NOFOLLOW) hands the agnos kernel"
# mutant: nofollow_dropped lib/io.cyr file_open "    if ((flags & 131072) != 0) { ao = ao | 0x1000; }" => "" -> "open 4 (O_RDWR | O_NOFOLLOW) hands the agnos kernel"
# mutant: append_dropped lib/io.cyr file_open "    if ((flags & 1024) != 0) { ao = ao | 0x400; }" => "" -> "open 7 (O_WRONLY | O_APPEND) hands the agnos kernel"
# mutant: directory_dropped lib/io.cyr file_open "    if ((flags & 65536) != 0) { ao = ao | 0x800; }" => "" -> "open 8 (O_RDONLY | O_DIRECTORY) hands the agnos kernel"
# mutant: excl_bit lib/syscalls_x86_64_agnos.cyr - "    AO_EXCL = 0x2000;" => "    AO_EXCL = 0x8000;" -> "AgnosOpenFlag lost AO_NOFOLLOW/AO_EXCL"
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: io_rdwr_agnos: no compiler at $CC"; exit 1; }
# v6.6.6: a CHECKED mktemp dir, and every probe path lives inside it. The probes used FIXED
# names directly under /tmp (cyrius_agnos_rdwr_gate, cyrius_agnos_sec_{target,link}), so two
# check.sh runs on one box raced on the same files — one run's `rm -f` + `ln -s` landing between
# the other's create and open. The .cyr sources carry @TMP@, instantiated with sed. CHANGELOG [6.6.6]
TMP=$(mktemp -d) && [ -d "$TMP" ] || { echo "FAIL: io_rdwr_agnos: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/rw.cyr.in" <<'EOF'
include "lib/syscalls.cyr"
include "lib/io.cyr"
fn main(): i64 {
    var path = "@TMP@/rdwr_gate";
    var fd = file_open(path, O_RDWR | O_CREAT | O_TRUNC, 0x1A4);
    if (fd < 0) { return 1; }
    if (file_write(fd, "rdwr-data", 9) != 9) { return 2; }
    file_close(fd);
    var fd2 = file_open(path, O_RDWR, 0);        # reopen O_RDWR (was write-only on agnos)
    if (fd2 < 0) { return 3; }
    var buf[16];
    var nr = file_read(fd2, &buf, 9);            # pre-fix agnos: read on write-only fd → -1
    if (nr != 9) { return 4; }
    file_close(fd2);
    if (load8(&buf + 0) != 114) { return 5; }    # 'r'
    # v6.5.1: `xunlink`, NOT `sys_unlink`. The raw `sys_*` wrappers are per-target by
    # design (lib/syscalls_<arch>_<os>.cyr) and agnos's are LENGTH-CARRYING, so agnos
    # spells this `sys_unlink(path, pathlen)` while every other target spells it
    # `sys_unlink(path)`. This gate compiles the same source for BOTH, so reaching past
    # the portable layer to a raw wrapper cannot work. It only ever "compiled clean"
    # because an arity mismatch was a warning; v6.5.1 makes it an error and this line
    # became the first thing it caught. `xunlink` is the portable bridge and already
    # has the agnos branch that measures the path.
    xunlink(path);
    return 42;
}
var r = main();
sys_exit(r);
EOF

# (1) Linux round-trip.
sed "s|@TMP@|$TMP|g" "$TMP/rw.cyr.in" > "$TMP/rw.cyr" && [ -s "$TMP/rw.cyr" ] || { echo "FAIL: cannot write the O_RDWR probe into $TMP"; exit 1; }
"$CC" < "$TMP/rw.cyr" > "$TMP/rw_lin" 2>/dev/null || { echo "FAIL: Linux O_RDWR build"; exit 1; }
# `el=0; … || el=$?`, never `…; el=$?`: the probe exits 42 when it PASSES, and under `bash -e`
# a bare non-zero exit ended the gate there with no verdict (6.7.16).
chmod +x "$TMP/rw_lin"; el=0; "$TMP/rw_lin" >/dev/null 2>&1 || el=$?
[ "$el" = "42" ] || { echo "FAIL: Linux O_RDWR round-trip exit=$el (expect 42)"; exit 1; }

# (2) agnos build compiles clean.
CYRIUS_TARGET_AGNOS=1 "$CC" < "$TMP/rw.cyr" > "$TMP/rw_agnos" 2>/dev/null \
  || { echo "FAIL: agnos O_RDWR build"; exit 1; }
[ -s "$TMP/rw_agnos" ] || { echo "FAIL: the agnos O_RDWR build is EMPTY"; exit 1; }

# (5) v6.6.4: O_NOFOLLOW / O_EXCL reach the kernel as AO_NOFOLLOW / AO_EXCL.
cat > "$TMP/sec.cyr.in" <<'EOF'
include "lib/syscalls.cyr"
include "lib/io.cyr"
fn main(): i64 {
    var tgt = "@TMP@/sec_target";
    var lnk = "@TMP@/sec_link";   # the gate script creates lnk -> tgt beforehand
    var fd = file_open(tgt, O_WRONLY | O_CREAT | O_TRUNC, 0x1A4);
    if (fd < 0) { return 1; }
    file_close(fd);
    # a symlink at lnk -> tgt. agnos cannot create symlinks itself; under mirshi the host
    # can, so the gate script pre-creates it and the binary only checks it is there.
    var s = file_open(lnk, O_RDONLY, 0);
    if (s < 0) { return 2; }                      # control: a plain open FOLLOWS the link
    file_close(s);
    var n = file_open(lnk, O_RDWR | O_NOFOLLOW, 0);
    if (n >= 0) { file_close(n); return 3; }      # O_NOFOLLOW must be REFUSED on a symlink
    var e = file_open(tgt, O_WRONLY | O_CREAT | O_EXCL, 0x1A4);
    if (e >= 0) { file_close(e); return 4; }      # O_CREAT|O_EXCL must be REFUSED on an existing file
    var c = file_open(tgt, O_WRONLY | O_CREAT, 0x1A4);
    if (c < 0) { return 5; }                      # control: O_CREAT alone succeeds
    file_close(c);
    xunlink(tgt);
    return 42;
}
var r = main();
sys_exit(r);
EOF
sed "s|@TMP@|$TMP|g" "$TMP/sec.cyr.in" > "$TMP/sec.cyr" && [ -s "$TMP/sec.cyr" ] || { echo "FAIL: cannot write the O_NOFOLLOW/O_EXCL probe into $TMP"; exit 1; }
"$CC" < "$TMP/sec.cyr" > "$TMP/sec_lin" 2>/dev/null || { echo "FAIL: Linux O_NOFOLLOW/O_EXCL build"; exit 1; }
chmod +x "$TMP/sec_lin"
rm -f "$TMP/sec_link" "$TMP/sec_target"; ln -s "$TMP/sec_target" "$TMP/sec_link"
es=0; "$TMP/sec_lin" >/dev/null 2>&1 || es=$?
[ "$es" = "42" ] || { echo "FAIL: Linux O_NOFOLLOW/O_EXCL probe exit=$es (expect 42; 3=NOFOLLOW followed, 4=EXCL clobbered)"; exit 1; }
CYRIUS_TARGET_AGNOS=1 "$CC" < "$TMP/sec.cyr" > "$TMP/sec_agnos" 2>/dev/null \
  || { echo "FAIL: agnos O_NOFOLLOW/O_EXCL build"; exit 1; }
[ -s "$TMP/sec_agnos" ] || { echo "FAIL: the agnos O_NOFOLLOW/O_EXCL build is EMPTY"; exit 1; }
rm -f "$TMP/sec_link" "$TMP/sec_target"

# (6) the flags word of each open#7, as the agnos kernel gets it.
cat > "$TMP/fl.cyr" <<'EOF'
include "lib/syscalls.cyr"
include "lib/io.cyr"
file_open("/f", O_RDONLY, 0);
file_open("/f", O_WRONLY, 0);
file_open("/f", O_RDWR, 0);
file_open("/f", O_RDWR | O_NOFOLLOW, 0);
file_open("/f", O_WRONLY | O_CREAT | O_EXCL, 0x1A4);
file_open("/f", O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0x180);
file_open("/f", O_WRONLY | O_APPEND, 0);
file_open("/f", O_RDONLY | O_DIRECTORY, 0);
sys_exit(0);
EOF
"$CC" < tests/fixtures/agnos_sctrace.cyr > "$TMP/sct" 2>/dev/null && [ -s "$TMP/sct" ] && chmod +x "$TMP/sct" \
  || { echo "FAIL: the fake-kernel tracer did not build"; exit 1; }
CYRIUS_TARGET_AGNOS=1 "$CC" < "$TMP/fl.cyr" > "$TMP/fl" 2>/dev/null && [ -s "$TMP/fl" ] && chmod +x "$TMP/fl" \
  || { echo "FAIL: the agnos open-flags probe did not build"; exit 1; }
"$TMP/sct" "$TMP/fl" plain > "$TMP/fl.log" 2>&1 || true
# sh, sed and grep alone here: CI runs this gate in a bare agnosticos container.
sed -n 's/^sc 7 [^ ]* [^ ]* \([^ ]*\) .*/\1/p' "$TMP/fl.log" > "$TMP/fl.got"
no=$(grep -c . "$TMP/fl.got" || true)
[ "$no" != 0 ] || { echo "FAIL: the fake kernel traced no open — ptrace refused here? Its output: $(sed -n 1,2p "$TMP/fl.log" | tr '\n' ' ')"; exit 1; }
# agnos's numbers: access mode 0 / 1 / 2, CREAT 0x100, TRUNC 0x200, APPEND 0x400, DIRECTORY 0x800, NOFOLLOW 0x1000,
# EXCL 0x2000, and a create's mode in bits 32.. with MODE 0x4000.
bad=0; k=0
while read -r want what; do
    k=$((k + 1)); got=$(sed -n "${k}p" "$TMP/fl.got")
    [ "$got" = "$((want))" ] || { echo "  FAIL: open $k ($what) hands the agnos kernel flags '$got', not $((want)) ($want)"; bad=1; }
done <<'EOF'
0x0 O_RDONLY
0x1 O_WRONLY
0x2 O_RDWR
0x1002 O_RDWR | O_NOFOLLOW
0x1A400006101 O_WRONLY | O_CREAT | O_EXCL, 0644
0x18000005301 O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600
0x401 O_WRONLY | O_APPEND
0x800 O_RDONLY | O_DIRECTORY
EOF
[ "$bad" = 0 ] && [ "$k" = 8 ] && [ "$no" -eq 8 ] \
  || { echo "FAIL: the agnos kernel does not get the open flags file_open was asked for ($no opens traced, want 8)"; exit 1; }

grep -q 'if ((flags & 131072) != 0) { ao = ao | 0x1000; }' lib/io.cyr \
  || { echo "FAIL: lib/io.cyr agnos branch no longer bridges O_NOFOLLOW -> AO_NOFOLLOW (0x1000)"; exit 1; }
grep -q 'if ((flags & 128) != 0) { ao = ao | 0x2000; }' lib/io.cyr \
  || { echo "FAIL: lib/io.cyr agnos branch no longer bridges O_EXCL -> AO_EXCL (0x2000)"; exit 1; }
grep -q 'AO_NOFOLLOW = 0x1000;' lib/syscalls_x86_64_agnos.cyr && grep -q 'AO_EXCL = 0x2000;' lib/syscalls_x86_64_agnos.cyr \
  || { echo "FAIL: lib/syscalls_x86_64_agnos.cyr AgnosOpenFlag lost AO_NOFOLLOW/AO_EXCL"; exit 1; }

# (4) source integrity — the agnos branch passes the access mode through.
grep -q 'ao = ao | (flags & 3);' lib/io.cyr \
  || { echo "FAIL: lib/io.cyr agnos branch no longer passes the access mode through (re-collapse to WRONLY?)"; exit 1; }
grep -q 'if ((flags & 3) != 0) { ao = ao | 0x1; }' lib/io.cyr \
  && { echo "FAIL: lib/io.cyr still folds O_RDWR→AO_WRONLY (the bug)"; exit 1; }

echo "PASS: io_rdwr_agnos — O_RDWR Linux round-trip=42; both agnos builds clean; io.cyr passes access mode through; O_NOFOLLOW/O_EXCL bridged (Linux probe=42), and eight opens' flags reach the agnos kernel as asked"
exit 0
