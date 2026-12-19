#!/bin/sh
# manifest_read_whole_file.sh — v6.6.6 bite 17c. A tool that EDITS a file the user owns reads
# the WHOLE file. A fixed read cap over a file you are about to write back is data loss.
#
# ⛔ THE DEFECT. `file_read_all(path, buf, CAP)` returns exactly CAP for a larger file and says
# nothing — the caller cannot tell "the whole file" from "the first CAP bytes". Two tools then
# wrote that buffer back:
#   * programs/cyriusly.cyr `_write_cyml_cyrius_pin` — `alloc(65536)` + a 65535-byte read, edit,
#     write back. Measured on 6.6.5: a 144,090-byte cyrius.cyml came out 65,535 bytes, cut
#     mid-line, and `cyriusly use 9.9.9` printed "Pinned cyrius.cyml to 9.9.9" and exited 0.
#     78,555 bytes of the user's manifest destroyed, silently, by a command that edits ONE line.
#   * cbt/deps/update.cyr `cmd_update` — the cyrius.toml -> cyrius.cyml migration read the toml at
#     32767 bytes, wrote the buffer as the cyml and then `sys_unlink("cyrius.toml")`, deleting
#     the only untruncated copy.
# The same cap in `_print_resolved_version` is not data loss but is the same root cause: a
# `[package]` section starting past 65,535 bytes was invisible, so `cyriusly use` with no
# argument reported the GLOBAL default for a repo that is in fact pinned (measured: a 73,652-byte
# manifest pinned to 7.7.7 reported "cyrius none (~/.cyrius/current — global default)").
#
# ⭐ THE FIX HAS NO CAP TO GET WRONG. `file_read_whole(path, &n)` (lib/io.cyr) reads into a
# buffer that GROWS, so there is no number to pick and nothing to compare a size against. Not a
# bigger cap — a bigger cap is the same defect with a larger threshold. Not stat-then-alloc
# either: Windows has no POSIX stat on this path (`xstat` returns -1 there) and a stat-then-read
# races a concurrent writer. (6.7.19: the size the OPEN fd reports through lseek picks the first
# capacity, so a regular file is read into one buffer of its size — a hint, never a cap: the read
# to end of file is still the only length.)
#
# AXES
#   1. `cyriusly use <v>` over a 144 KB manifest: the file is EXACTLY what an independent
#      re-implementation of the edit produces (an awk one-liner replacing the `cyrius = ` line),
#      byte for byte — the expected value is computed a different way from the actual.
#   2. `cyriusly use` with no argument over a manifest whose `[package]` starts past 64 KB:
#      it reports the pin, not the global default.
#   3. `cyrius update` migrating a >32 KB cyrius.toml: the cyml holds the WHOLE toml plus the
#      `---` separator, and the toml is gone (i.e. the delete is safe because nothing was lost).
#   4. STATIC, programs/ + cbt/: no function that writes a path back — or unlinks it — reads
#      that same path through a fixed numeric cap. DERIVED per function from the source, so a
#      new read-modify-write site is covered the day it lands, and self-tested on the two
#      pre-fix bodies. 6.7.18: programs/ is read RECURSIVELY (it read programs/*.cyr and
#      programs/checks/*.cyr, so programs/dev/, programs/folds/ and programs/release/ — the
#      helpers, cyrius since 6.7.17 — were outside it), with floors on the files read.
#   5. A FAILED READ IS NOT END-OF-FILE (added by the bite-17 review). RUNTIME: over a path that
#      OPENS but cannot be READ — a directory, where read(2) is -EISDIR — `file_read_whole`
#      returns 0 with a NEGATIVE length (the errno, passed through since 6.6.12 — it was
#      overwritten with 0) and `file_read_all` returns a NEGATIVE, neither of them a buffer; and
#      anti-vacuously a real file still comes back whole and byte-identical. STATIC: no
#      accumulating read loop in lib/io.cyr exits on `n <= 0` — the negative branch is separate
#      and comes first, in all five. Self-tested on the pre-fix body.
#      ⚠ WHY THE STATIC HALF EXISTS. The runtime half can only force a read that fails on its
#      FIRST call; the damaging shape is a read that fails AFTER 40 KB, and there is no portable
#      unprivileged way to force one (RLIMIT_FSIZE is writes; a pipe/FIFO gives EOF, not an
#      error; a pty needs a second process). Both cases are the SAME branch, so the static axis
#      is what pins the partial one: re-fold `n <= 0` and it reddens.
#   6. (6.6.7) BOUNDED AND CHECKED. RUNTIME: /dev/zero under `ulimit -v` is 0 / errno (was a
#      NULL write, rc 139) and -EFBIG under file_read_whole_max. STATIC: every allocation in the
#      reader core `_io_read_whole` and in `_env_load` — a `var X = ` site or a plain `X = `
#      assignment (6.7.19: the scan read only `var` sites, so a re-assigned buffer's check was
#      invisible to it) — is tested against 0 before use.
#
# MUTATION LEDGER (measured 6.6.6; each mutant is a COPY of the source in the gate's scratch
# dir, compiled with $CC)
#   a. _write_cyml_cyrius_pin back to alloc(65536) +   -> axes 1 and 4 FAIL (144,090 -> 65,535 B,
#      file_read_all(..., 65535)                          rc 0, "Pinned")
#   b. _print_resolved_version back to the 65535 cap   -> axis 2 FAIL ("cyrius none (global
#                                                         default)" for a pinned repo)
#   c. cmd_update back to alloc(32768) +               -> axes 3 and 4 FAIL (cyml 32,767 B, toml
#      file_read_all("cyrius.toml", ..., 32767)           deleted)
#   d. file_read_whole's grow branch removed           -> axes 1, 2 and 3 FAIL (a 65,536-byte cap
#      (`if (total == cap)`)                              reappears)
#   e. axis-4 detector's write-back rule disabled      -> axis 4 self-test FAIL (cyriusly site)
#   f. axis-4 detector's unlink rule disabled          -> axis 4 self-test FAIL (cbt site)
#   g. file_read_whole's `if (n < 0)` folded back      -> axis 5 FAIL (runtime: the probe gets a
#      into `if (n <= 0)`                                 non-zero buffer with len 0 for a path
#                                                         it could not read — rc 1; and static)
#   h. file_read_all's `if (n < 0)` folded back        -> axis 5 FAIL (runtime rc 5: a read error
#                                                         reported as a 0-byte file; and static)
#   i. file_read_all_r's / the environ loop's          -> axis 5 FAIL (static)
#      negative branch removed
#   j. axis-5 static detector disabled                 -> axis 5 self-test FAIL (the pre-fix
#                                                         body is not reported)
#   k. (6.6.7) the growth alloc's 0 check removed      -> axis 6 FAIL (runtime rc 139; static)
#   l. (6.6.7) _env_load's growth alloc check removed   -> axis 6 FAIL (static)
#   m. (6.6.7) the -EFBIG one-byte probe removed        -> axis 6 FAIL (runtime rc 3)
#   n. (6.6.7) _env_load's open failure caches 0 again  -> axis 6 FAIL (runtime rc 2; static)
#   o. (6.6.12) file_read_whole's `store64(len_out, 0)` -> axes 5 and 6 FAIL (runtime rc 2: the
#      on failure restored                                 errno is overwritten with 0)
#   p. (6.7.18) axis 4 back to the flat                 -> axis 4 FAIL (the floors: 150 files,
#      `programs/*.cyr programs/checks/*.cyr` glob         15 under programs/<dir>/)
#   q. (6.7.19) axis 6's site regex back to `alloc(_via)?\(` -> axis 6 FAIL (2 sites, floor 5: the
#      over _env_load's `_env_map` blocks                     environment block's three are mappings)
#   r. (6.7.19) _env_load's growth `_env_map` check removed -> axis 6 FAIL (static: `unchecked:`)
#   s. (6.7.19) _io_read_whole's empty-file `buf = alloc_via(a, 1)` check removed -> axis 6 FAIL
#      (static: `unchecked:`); with the scan back to `var` sites only it stayed GREEN (and the
#      site count fell to 4, under the floor, once the reader's first alloc became that site)
#   t. (6.7.19) the reader's growth `nb = realloc_via(..)` check removed -> axis 6 FAIL (static:
#      `unchecked:`); with the scan's `realloc_via` alternative dropped it stayed GREEN (the
#      reader grows a buffer it allocated through realloc_via since 6.7.19)
#   u. (6.7.21) _env_load's Linux arm reading the stack's envp removed -> axis 6 FAIL (runtime rc 1,
#      the stack probe); without the probe's `_args_sp0 = 0;` the /proc probe's anti-vacuous rc 1
#      reddens instead (getenv sees the variable from the stack)
# Real tree -> PASS.
# Re-run by programs/dev/mutate.cyr (6.7.22): d, the reader stops at 64 KB and says nothing.
# mutant: cap_64k lib/io.cyr _io_read_whole "var ncap = _io_grow_cap(cap, left, max);" => "if (cap >= 65535) { break; }\n            var ncap = _io_grow_cap(cap, 65535, max);" -> "axis 1: the manifest is not the expected edit"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: manifest_read_whole_file: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: manifest_read_whole_file: no compiler at $CC"; exit 1; }

_build() {   # _build <src> <out>
    "$CC" < "$1" > "$2" 2> "$D/build.err"; brc=$?
    if [ "$brc" -ne 0 ] || [ ! -s "$2" ]; then
        echo "FAIL: $1 does not build (rc=$brc):"; tail -5 "$D/build.err" | sed 's/^/      /'; exit 1
    fi
    grep -q '^warning: undefined function' "$D/build.err" && { echo "FAIL: $1 compiled with undefined functions:"; grep '^warning: undefined' "$D/build.err" | sed 's/^/      /'; exit 1; }
    chmod +x "$2"
}
_build programs/cyriusly.cyr "$D/cyriusly"
_build cbt/cyrius.cyr "$D/cyrius"

# ── axis 1: a 144 KB manifest survives a one-line pin, byte for byte ──
mkdir -p "$D/a1" "$D/home/versions/9.9.9/bin" "$D/home/versions/9.9.9/lib"
{
    printf '[package]\nname = "big"\nversion = "0.1.0"\ncyrius = "1.0.0"\n\n[deps]\n'
    awk 'BEGIN { for (i = 0; i < 3000; i++) printf "padding_line_%06d = \"aaaaaaaaaaaaaaaaaaaaaaa\"\n", i }'
    printf '[end]\nlast = "sentinel"\n'
} > "$D/a1/cyrius.cyml"
orig_sz=$(wc -c < "$D/a1/cyrius.cyml" | tr -d ' ')
[ "$orig_sz" -gt 131072 ] || { echo "FAIL: the axis-1 fixture is only $orig_sz bytes — it must exceed the 65535 cap by a wide margin"; exit 1; }
# the expected result, computed a DIFFERENT way: replace the pin line with awk
awk '{ if ($0 ~ /^cyrius = /) print "cyrius = \"9.9.9\""; else print }' "$D/a1/cyrius.cyml" > "$D/a1.expected"
rc=0; ( cd "$D/a1" && CYRIUS_HOME="$D/home" exec "$D/cyriusly" use 9.9.9 ) > "$D/a1.out" 2>&1 || rc=$?
x=0
[ "$rc" -eq 0 ] || { fail "axis 1: the pin failed (rc=$rc):"; sed 's/^/      /' "$D/a1.out" | head -3; x=1; }
if ! cmp -s "$D/a1/cyrius.cyml" "$D/a1.expected"; then
    fail "axis 1: the manifest is not the expected edit — $(wc -c < "$D/a1/cyrius.cyml" | tr -d ' ') bytes, expected $(wc -c < "$D/a1.expected" | tr -d ' ') (was $orig_sz before the pin)"
    x=1
fi
grep -q '^last = "sentinel"$' "$D/a1/cyrius.cyml" || { fail "axis 1: the tail of the manifest is gone"; x=1; }
[ "$(grep -c '^cyrius = ' "$D/a1/cyrius.cyml")" = "1" ] || { fail "axis 1: $(grep -c '^cyrius = ' "$D/a1/cyrius.cyml") pin lines after the edit, expected 1"; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 1: a $orig_sz-byte cyrius.cyml is pinned byte-for-byte as an independent awk edit produces it"

# ── axis 2: a `[package]` past the old cap is still found ──
mkdir -p "$D/a2" "$D/home/versions/7.7.7/bin"
{
    printf '[preamble]\n'
    awk 'BEGIN { for (i = 0; i < 1600; i++) printf "pad_%06d = \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"\n", i }'
    printf '[package]\nname = "late"\ncyrius = "7.7.7"\n'
} > "$D/a2/cyrius.cyml"
off=$(awk '/^\[package\]$/ { print o; exit } { o += length($0) + 1 }' "$D/a2/cyrius.cyml")
[ "$off" -gt 65535 ] || { echo "FAIL: the axis-2 fixture puts [package] at byte $off — it must start past the 65535 cap"; exit 1; }
rc=0; ( cd "$D/a2" && CYRIUS_HOME="$D/home" exec "$D/cyriusly" use ) > "$D/a2.out" 2>&1 || rc=$?
x=0
grep -q 'cyrius 7.7.7 (pinned in cyrius.cyml)' "$D/a2.out" || { fail "axis 2: the pin at byte $off was not seen:"; sed 's/^/      /' "$D/a2.out" | head -2; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 2: a [package] starting at byte $off is read (pin reported, not the global default)"

# ── axis 3: the toml -> cyml migration keeps the whole toml before deleting it ──
# `update` refreshes lib/ as `lib sync` does (6.7.12, D18): from the manifest's pin, else the CLI's
# own version — this toml pins none, so the snapshot is the tree's VERSION.
UV=$(tr -d '[:space:]' < VERSION)
mkdir -p "$D/a3" "$D/uhome/versions/$UV/lib"
printf '%s\n' "$UV" > "$D/uhome/current"
printf '# one stdlib file so `update` has something to copy\n' > "$D/uhome/versions/$UV/lib/io.cyr"
{
    printf '[package]\nname = "big"\n'
    awk 'BEGIN { for (i = 0; i < 1000; i++) printf "pad_%06d = \"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\"\n", i }'
    printf 'last = "sentinel"\n'
} > "$D/a3/cyrius.toml"
toml_sz=$(wc -c < "$D/a3/cyrius.toml" | tr -d ' ')
[ "$toml_sz" -gt 32767 ] || { echo "FAIL: the axis-3 fixture is only $toml_sz bytes — it must exceed the 32767 cap"; exit 1; }
cp "$D/a3/cyrius.toml" "$D/a3.tomlcopy"
{ cat "$D/a3.tomlcopy"; printf -- '---\n'; } > "$D/a3.expected"
rc=0; ( cd "$D/a3" && CYRIUS_HOME="$D/uhome" exec "$D/cyrius" update ) > "$D/a3.out" 2>&1 || rc=$?
x=0
[ "$rc" -eq 0 ] || { fail "axis 3: cyrius update failed (rc=$rc):"; sed 's/^/      /' "$D/a3.out" | head -5; x=1; }
if ! cmp -s "$D/a3/cyrius.cyml" "$D/a3.expected"; then
    fail "axis 3: the migrated cyrius.cyml is $( [ -f "$D/a3/cyrius.cyml" ] && wc -c < "$D/a3/cyrius.cyml" | tr -d ' ' || echo MISSING) bytes, expected $(wc -c < "$D/a3.expected" | tr -d ' ') (toml was $toml_sz)"
    x=1
fi
[ -f "$D/a3/cyrius.toml" ] && { fail "axis 3: cyrius.toml was not removed after a complete migration"; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 3: a $toml_sz-byte cyrius.toml migrates whole (cyml = toml + separator) before the toml is removed"

# ── axis 4: STATIC — a file you write back (or delete) is read WHOLE ──
# Per function: every `file_read_all(P, ..., <digits>)` whose P is also written back or unlinked
# in the same function is a finding. The path is compared as written (a literal or a variable).
cat > "$D/rmw.awk" <<'AWK'
function flush(  p, i) {
    for (p in cap) {
        if (p in wrote || p in unlinked)
            print file "|" fname "|" p "|" cap[p]
    }
    delete cap; delete wrote; delete unlinked
}
/^(pub )?fn / { flush(); fname = $0; sub(/\(.*/, "", fname); sub(/^(pub )?fn /, "", fname) }
{
    line = $0
    sub(/^[ \t]*#.*/, "", line)
    if (match(line, /file_read_all\([^,]+,[^,]+,[ \t]*[0-9]+[ \t]*\)/)) {
        s = substr(line, RSTART, RLENGTH)
        p = s; sub(/^file_read_all\(/, "", p); sub(/,.*/, "", p); gsub(/[ \t]/, "", p)
        n = s; sub(/.*,[ \t]*/, "", n); sub(/\).*/, "", n)
        cap[p] = n
    }
    if (match(line, /(file_write_all|file_write_atomic|file_replace_atomic)\([^,]+,/)) {
        s = substr(line, RSTART, RLENGTH)
        p = s; sub(/^[a-z_]+\(/, "", p); sub(/,.*/, "", p); gsub(/[ \t]/, "", p)
        wrote[p] = 1
    }
    # 6.6.20: the CLI's project-file replace takes (root, path, ...) — the path is argument 2.
    if (match(line, /_io_replace_atomic_in\([^,]+,[^,]+,/)) {
        s = substr(line, RSTART, RLENGTH)
        p = s; sub(/^[a-z_]+\([^,]+,/, "", p); sub(/,.*/, "", p); gsub(/[ \t]/, "", p)
        wrote[p] = 1
    }
    # 6.7.13: `_cbt_scratch_drop(p)` (cbt/sigclean.cyr) is an unlink too — the kill handler's
    # tracked scratch is removed through it (capacity's cap_err since 6.7.13).
    if (match(line, /(sys_unlink|xunlink|_cbt_scratch_drop)\([^)]+\)/)) {
        s = substr(line, RSTART, RLENGTH)
        p = s; sub(/^[a-z_]+\(/, "", p); sub(/\).*/, "", p); gsub(/[ \t]/, "", p)
        unlinked[p] = 1
    }
}
END { flush() }
AWK
_rmw() { awk -v file="${2:-$1}" -f "$D/rmw.awk" "$1"; }
# A site is allowed only when the file is one the TOOL ITSELF made and a prefix is all it wants
# — a child's stdout/stderr capture, a gate's own scratch. Each entry carries its reason, and an
# entry that no longer matches a live site FAILS, so the list cannot rot into a blanket pass.
ALLOW='programs/checks/cx.cyr|_cx_roundtrip_gate|out1|the gate reads the 8-byte header of a binary IT just emitted, then removes it
programs/checks/deps_init.cyr|_deps_sidecar_gate|sidecar|a sidecar the gate itself generated into its scratch dir
programs/checks/deps_init.cyr|_deps_lock_gate|lock_path|a cyrius.lock the gate itself generated into its scratch dir
programs/checks/platform_efi.cyr|_efi_ovmf_fn_exit_gate|efi_bin|the gate reads the 64-byte header of an EFI image it just built
cbt/commands/lint.cyr|_lint_syntax_prepass|errf|a child compiler'"'"'s stderr capture in the private temp dir
cbt/commands/capacity.cyr|cmd_capacity|tmperr|a child compiler'"'"'s stderr capture in the private temp dir
cbt/deps/git_cache.cyr|_git_rev|tmpf|a capture of git rev-parse'"'"'s stdout (one 40-char line)'
x=0
found=""
nfile=0; nsub=0
for f in $({ find programs -name '*.cyr'; find cbt -name '*.cyr'; } | LC_ALL=C sort); do
    nfile=$((nfile + 1))
    case "$f" in programs/*/*) nsub=$((nsub + 1)) ;; esac
    r=$(_rmw "$f")
    [ -n "$r" ] && found="$found$r
"
done
if [ "$nfile" -lt 160 ] || [ "$nsub" -lt 30 ]; then
    fail "axis 4: read $nfile files, $nsub under programs/<dir>/ (floors 160 / 30) — the scan read nothing, or not programs/' subdirectories"
    x=1
fi
# strip the cap from the key, then subtract the allowlist
printf '%s' "$found" | grep . | sed 's/|[0-9]*$//' | LC_ALL=C sort > "$D/keys.live"
printf '%s\n' "$ALLOW" | grep . | cut -d'|' -f1-3 | LC_ALL=C sort > "$D/keys.allow"
unlisted=$(comm -23 "$D/keys.live" "$D/keys.allow")
stale=$(comm -13 "$D/keys.live" "$D/keys.allow")
if [ -n "$(printf '%s' "$unlisted")" ]; then
    fail "axis 4: a file that is written back or deleted is read through a FIXED cap (use file_read_whole):"
    printf '%s\n' "$unlisted" | grep . | sed 's/^/      /'
    x=1
fi
if [ -n "$(printf '%s' "$stale")" ]; then
    fail "axis 4: an allowlist entry no longer matches a live site — remove it, it is hiding nothing and could hide the next one:"
    printf '%s\n' "$stale" | grep . | sed 's/^/      /'
    x=1
fi
# self-test: the two pre-fix bodies must be REPORTED, or the detector reads green on anything
cat > "$D/prefix.cyr" <<'CYR'
fn _write_cyml_cyrius_pin(ver_cstr): i64 {
    var buf = alloc(65536);
    var n = file_read_all("cyrius.cyml", buf, 65535);
    if (file_replace_atomic("cyrius.cyml", out, out_n) != 0) { return 1; }
    return 0;
}
fn cmd_update(): i64 {
    var toml_buf = alloc(32768);
    var toml_n = file_read_all("cyrius.toml", toml_buf, 32767);
    if (file_replace_atomic("cyrius.cyml", cyml_str, strlen(cyml_str)) != 0) { return 1; }
    sys_unlink("cyrius.toml");
    return 0;
}
fn _reads_only(path): i64 {
    var buf = alloc(4096);
    var n = file_read_all(path, buf, 4095);
    return n;
}
fn _write_pin_in_tree(ver_cstr): i64 {
    var buf = alloc(65536);
    var n = file_read_all("cyrius.cyml", buf, 65535);
    if (_io_replace_atomic_in(".", "cyrius.cyml", out, out_n) != 0) { return 1; }
    return 0;
}
CYR
want='x.cyr|_write_cyml_cyrius_pin|"cyrius.cyml"|65535
x.cyr|_write_pin_in_tree|"cyrius.cyml"|65535
x.cyr|cmd_update|"cyrius.toml"|32767'
got=$(_rmw "$D/prefix.cyr" x.cyr | LC_ALL=C sort)
[ "$got" = "$(printf '%s' "$want" | LC_ALL=C sort)" ] || { fail "axis 4 self-test: the pre-fix bodies judged:"; printf '%s\n' "$got" | sed 's/^/      /'; fail "axis 4 self-test: expected exactly the three read-modify-write sites (and NOT the read-only one)"; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 4: no read-modify-write site in programs/ or cbt/ ($nfile files, $nsub in programs/' subdirectories) reads through a fixed cap outside the $(printf '%s\\n' "$ALLOW" | grep -c .) allowlisted tool-own temps (detector self-tested on the two pre-fix bodies and the 6.6.20 in-tree replace)"

# ── axis 5: a read that FAILS is never handed back as content ──
# The read side of the same defect: `file_read_whole` (and `file_read_all`) exited the loop on
# `n <= 0`, folding a read ERROR into end-of-file, so the bytes read so far came back as if they
# were the file — and all three callers WRITE THAT BUFFER BACK. A directory is the one path that
# opens and cannot be read, on every POSIX target, so it is the probe.
mkdir -p "$D/a5/adir"
printf 'the whole file, every byte of it, and then some more bytes\n' > "$D/a5/real.txt"
real_sz=$(wc -c < "$D/a5/real.txt" | tr -d ' ')
cat > "$D/a5/probe.cyr" <<CYR
include "lib/io.cyr"
fn main(): i64 {
    alloc_init();
    # premise: the directory really does OPEN (else the axis would pass vacuously)
    var dfd = file_open("$D/a5/adir", 0, 0);
    if (dfd < 0) { return 7; }
    file_close(dfd);
    # a read that fails must be "could not read" (0), never "here is the file" (a buffer)
    var n = 1234;
    var b = file_read_whole("$D/a5/adir", &n);
    if (b != 0) { return 1; }
    if (n >= 0) { return 2; }
    # anti-vacuous: a real file still comes back WHOLE
    var m = 1234;
    var c = file_read_whole("$D/a5/real.txt", &m);
    if (c == 0) { return 3; }
    if (m != $real_sz) { return 4; }
    # the fixed-buffer peer reports the failure as a negative, not as a 0-byte file
    var buf = alloc(4096);
    var r = file_read_all("$D/a5/adir", buf, 4096);
    if (r >= 0) { return 5; }
    var r2 = file_read_all("$D/a5/real.txt", buf, 4096);
    if (r2 != $real_sz) { return 6; }
    return 0;
}
var rc = main();
syscall(60, rc);
CYR
_build "$D/a5/probe.cyr" "$D/a5/probe"
prc=0; ( ulimit -c 0; "$D/a5/probe" ) || prc=$?
x=0
case "$prc" in
    0) ;;
    1) fail "axis 5: file_read_whole handed back a BUFFER for a path it could not read — a failed read is being reported as content"; x=1 ;;
    2) fail "axis 5: file_read_whole reported a length >= 0 for a path it could not read — the errno was dropped (6.6.12: it is passed through)"; x=1 ;;
    3) fail "axis 5: file_read_whole returned 0 for a readable file (anti-vacuous check)"; x=1 ;;
    4) fail "axis 5: file_read_whole did not return all $real_sz bytes of a readable file"; x=1 ;;
    5) fail "axis 5: file_read_all returned >= 0 for a path it could not read — a read error folded into end-of-file"; x=1 ;;
    6) fail "axis 5: file_read_all did not return $real_sz for a readable file (anti-vacuous check)"; x=1 ;;
    7) fail "axis 5: a directory does not open read-only here, so the probe cannot force a failing read — the axis must not read green"; x=1 ;;
    *) fail "axis 5: the probe exited $prc (a crash, or a code this gate does not know)"; x=1 ;;
esac
# STATIC: no accumulating read loop in lib/io.cyr exits on `n <= 0`. This is what pins the
# PARTIAL case — a read that fails after 40 KB — which no portable unprivileged runtime probe
# can force (see the axis note in the header). Same branch, so re-folding it reddens here.
cat > "$D/folds.awk" <<'AWK'
{ L[NR] = $0 }
END {
    for (i = 1; i <= NR; i++) {
        line = L[i]
        if (line ~ /^[ \t]*#/) continue
        if (!match(line, /var[ \t]+[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*(file_read|sys_read)\(/)) continue
        id = substr(line, RSTART, RLENGTH); sub(/^var[ \t]+/, "", id); sub(/[ \t]*=.*/, "", id)
        nsites++
        ok = 0
        for (j = i + 1; j <= NR && j <= i + 8; j++) {
            t = L[j]
            if (t ~ /^[ \t]*#/ || t ~ /^[ \t]*$/) continue
            if (t ~ ("if[ \t]*\\([ \t]*" id "[ \t]*<=[ \t]*0")) break
            if (t ~ ("if[ \t]*\\([ \t]*" id "[ \t]*<[ \t]*0")) ok = 1
            break
        }
        if (!ok) print i ": " line
    }
    print "SITES " nsites > "/dev/stderr"
}
AWK
_read_folds() { awk -f "$D/folds.awk" "$1" 2> "$D/folds.n"; }
# self-test: the pre-fix loop must be reported and the fixed one must not
printf '    var n = file_read(fd, buf + total, cap - total);\n    if (n <= 0) { go = 0; }\n    else { total = total + n; }\n' > "$D/fold.prefix.cyr"
printf '    var n = file_read(fd, buf + total, cap - total);\n    # a comment in between\n    if (n < 0) { file_close(fd); return n; }\n    if (n == 0) { go = 0; }\n' > "$D/fold.clean.cyr"
[ -n "$(_read_folds "$D/fold.prefix.cyr")" ] || { fail "axis 5 self-test: the pre-fix \`n <= 0\` loop was not reported — the detector is blind"; x=1; }
[ -z "$(_read_folds "$D/fold.clean.cyr")" ] || { fail "axis 5 self-test: the fixed loop was reported: $(_read_folds "$D/fold.clean.cyr")"; x=1; }
folds=$(_read_folds lib/io.cyr)
nsites=$(awk '{ print $2 }' "$D/folds.n")
[ -n "$folds" ] && { fail "axis 5: a read loop in lib/io.cyr treats a NEGATIVE read as end-of-file (check \`< 0\` first, separately from \`== 0\`):"; printf '%s\n' "$folds" | sed 's/^/      /'; x=1; }
[ "${nsites:-0}" -ge 5 ] || { fail "axis 5: only ${nsites:-0} read sites found in lib/io.cyr (floor 5) — the scan read nothing"; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 5: a path that cannot be read yields 0 and a negative errno (file_read_whole) and a negative (file_read_all), a readable one all $real_sz bytes, and all $nsites read loops in lib/io.cyr keep a negative read distinct from EOF"

# ── axis 6 (6.6.7): the reader is BOUNDED and every allocation it makes is CHECKED ──
# The growth alloc was unchecked and doubled with no ceiling: at 1 GiB it asked for
# alloc(2^31 + 1) > ALLOC_MAX, got 0, and the memcpy wrote through NULL — ANY file of 1 GiB or
# more SIGSEGV'd (measured: 2^30 - 1 bytes read, 2^30 exactly rc 139; after the fix 2^30 reads
# whole in ~6 s — too heavy for this gate, so the clamp is pinned at small sizes by
# tests/tcyr/crossos/file_read_whole_bounded.tcyr). RUNTIME here, the filed repro: /dev/zero
# under `ulimit -v 400000` must come back 0 / a negative errno (was rc 139, a NULL write), and under a
# 1 MiB `file_read_whole_max` it is -EFBIG. STATIC: every `alloc(` / `alloc_via(` /
# `realloc_via(` in the reader core and every `alloc(` / `_env_map(` in `_env_load` is tested
# against 0 on the next code line
# (6.7.19: the environment block is a mapping from `_env_map`, off the heap alloc_reset() rewinds —
# a scan of alloc( alone found 2 sites, under its floor).
mkdir -p "$D/a6"
cat > "$D/a6/probe.cyr" <<'CYR'
include "lib/io.cyr"
fn main(): i64 {
    # The bounded read FIRST: the unbounded one below exhausts the rlimit, and the bump heap
    # never gives its abandoned buffers back.
    var n = 0 - 99;
    var b = file_read_whole_max("/dev/zero", 1048576, &n);
    if (b != 0) { return 3; }
    if (n != 0 - 27) { return 4; }
    n = 0 - 99;
    b = file_read_whole("/dev/zero", &n);
    if (b != 0) { return 1; }
    if (n >= 0) { return 2; }
    return 0;
}
var rc = main();
syscall(60, rc);
CYR
_build "$D/a6/probe.cyr" "$D/a6/probe"
prc=0; ( ulimit -c 0; ulimit -v 400000 2>/dev/null; "$D/a6/probe" ) || prc=$?
x=0
case "$prc" in
    0) ;;
    1|2) fail "axis 6: file_read_whole(\"/dev/zero\") under ulimit -v 400000 did not fail cleanly (rc $prc) — it must be 0 / a negative errno"; x=1 ;;
    3|4) fail "axis 6: file_read_whole_max(\"/dev/zero\", 1 MiB) is not -EFBIG (rc $prc)"; x=1 ;;
    *) fail "axis 6: the /dev/zero probe exited $prc (139 = the growth memcpy wrote through a refused alloc)"; x=1 ;;
esac
cat > "$D/allocs.awk" <<'AWK'
/^fn (_io_read_whole|_env_load|_env_load_vec)\(/ { f = 1 }
f && /^}/ { f = 0 }
f { L[++n] = $0 }
END {
    for (i = 1; i <= n; i++) {
        line = L[i]
        if (line ~ /^[ \t]*#/) continue
        if (!match(line, /(var[ \t]+)?[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*(alloc(_via)?|realloc_via|_env_map)\(/)) continue
        id = substr(line, RSTART, RLENGTH); sub(/^var[ \t]+/, "", id); sub(/[ \t]*=.*/, "", id)
        sites++
        ok = 0
        for (j = i + 1; j <= n; j++) {
            t = L[j]
            if (t ~ /^[ \t]*#/ || t ~ /^[ \t]*$/) continue
            if (t ~ ("if[ \t]*\\([ \t]*" id "[ \t]*==[ \t]*0[ \t]*\\)")) ok = 1
            break
        }
        if (!ok) print "      unchecked: " line
    }
    print "SITES " sites > "/dev/stderr"
}
AWK
unchk=$(awk -f "$D/allocs.awk" lib/io.cyr 2> "$D/allocs.n")
asites=$(awk '{ print $2 }' "$D/allocs.n")
[ -n "$unchk" ] && { fail "axis 6: an allocation in the file_read_whole core / _env_load / _env_load_vec is used without a 0 check:"; printf '%s\n' "$unchk"; x=1; }
[ "${asites:-0}" -ge 6 ] || { fail "axis 6: only ${asites:-0} allocation sites (alloc / alloc_via / realloc_via / _env_map) found in _io_read_whole + _env_load + _env_load_vec (floor 6) — the scan read nothing"; x=1; }
# _env_load's /proc half: EVERY failure leaves the cache unset (-1) so a later getenv retries.
# RUNTIME: `ulimit -n 3` leaves no free descriptor, so the first getenv's open of
# /proc/self/environ fails (anti-vacuous: that getenv must miss, rc 1 otherwise); closing
# stdin frees fd 0, and the retry must now SEE the variable. With the open failure cached as
# an empty environment (6.6.6 .. the first 6.6.7 cut) the second getenv also misses: rc 2.
# 6.7.21: a Linux executable reads its environment from the initial stack (the `_args_sp0`
# anchor its landing stores), so the probe zeroes the anchor first — the /proc path is the
# fallback where no landing ran — and a second probe pins the stack path: under the same
# `ulimit -n 3` its FIRST getenv sees the variable.
cat > "$D/a6/envp.cyr" <<'CYR'
include "lib/io.cyr"
fn main(): i64 {
    _args_sp0 = 0;
    if (getenv("CYFI_PROBE_ENV") != 0) { return 1; }
    file_close(0);
    var v = getenv("CYFI_PROBE_ENV");
    if (v == 0) { return 2; }
    if (streq(v, "yes") == 0) { return 3; }
    return 0;
}
var rc = main();
syscall(60, rc);
CYR
_build "$D/a6/envp.cyr" "$D/a6/envp"
erc=0; ( ulimit -c 0; ulimit -n 3 && CYFI_PROBE_ENV=yes exec "$D/a6/envp" ) < /dev/null || erc=$?
case "$erc" in
    0) ;;
    1) fail "axis 6 (anti-vacuous): getenv saw the variable under \`ulimit -n 3\` — the /proc/self/environ open did not fail, so the retry half tested nothing"; x=1 ;;
    2) fail "axis 6: a FAILED /proc/self/environ open was cached as an empty environment — getenv still misses after a descriptor is free"; x=1 ;;
    *) fail "axis 6: the getenv retry probe exited $erc"; x=1 ;;
esac
cat > "$D/a6/envs.cyr" <<'CYR'
include "lib/io.cyr"
fn main(): i64 {
    var v = getenv("CYFI_PROBE_ENV");
    if (v == 0) { return 1; }
    if (streq(v, "yes") == 0) { return 3; }
    return 0;
}
var rc = main();
syscall(60, rc);
CYR
_build "$D/a6/envs.cyr" "$D/a6/envs"
erc=0; ( ulimit -c 0; ulimit -n 3 && CYFI_PROBE_ENV=yes exec "$D/a6/envs" ) < /dev/null || erc=$?
case "$erc" in
    0) ;;
    1) fail "axis 6: with no free descriptor getenv missed the variable — the initial stack's envp was not read (6.7.21)"; x=1 ;;
    *) fail "axis 6: the getenv stack probe exited $erc"; x=1 ;;
esac
# STATIC: from the /proc open to the cache store, every `return 0` also sets `_env_len = 0 - 1`.
cached=$(awk '/^fn _env_load\(/ { f = 1 } f && /^}/ { f = 0 }
    f && /file_open\("\/proc\/self\/environ"/ { p = 1 }
    p && /_env_blk = buf;/ { p = 0 }
    p && /return 0;/ && !/_env_len = 0 - 1;/ { print "      " $0 }' lib/io.cyr)
[ -n "$cached" ] && { fail "axis 6: an _env_load /proc failure path returns without unsetting the cache (it caches an empty environment):"; printf '%s\n' "$cached"; x=1; }
[ "$x" = 0 ] && echo "  ok: axis 6: /dev/zero is 0/errno under a memory limit and -EFBIG under a 1 MiB max; all $asites allocations in the reader core, _env_load and _env_load_vec are checked; a failed /proc/self/environ open is retried, not cached; with no free fd the stack's envp is read"

[ "$FAIL" = 0 ] || exit 1
echo "PASS: manifest_read_whole_file (6 axes)"
