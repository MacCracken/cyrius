#!/bin/sh
# tool_writes_never_truncate.sh — v6.6.6. A tool that REPLACES a file the user or the tree owns
# writes it crash-safe (temp + fsync + rename), and a short write is an ERROR — never a truncated
# file and an exit 0.
#
# ⛔ THE DEFECT (found by 6.6.6 bite 12, reproduced at the bite-12 tree). programs/
# gen_unicode_data.cyr wrote the three TRACKED lib/unicode/_*_data.cyr tables with
# `file_write_all` — open(O_TRUNC), then ONE write — and printed the count without checking it.
# On a full disk all three tables were truncated to 2048 bytes and the tool said
# `wrote … (2048 bytes)` and exited 0 (committed sizes 59010 / 96988 / 156750).
#
# ⚠ HOW A FULL DISK IS REPRODUCED WITHOUT A MOUNT. RLIMIT_FSIZE with SIGXFSZ ignored (a shell
# `trap ''` survives exec) gives the writer exactly a full disk's sequence: the write that
# crosses the limit comes back SHORT, the next one fails EFBIG. `ulimit -f` counts 512-byte
# blocks under /bin/sh-as-bash (POSIX mode) and 1024-byte blocks under bash proper; every limit
# below is chosen to hold under BOTH units.
#
# AXES
#   1. gen_unicode_data, unconstrained, regenerates the committed tables (five since 6.7.23) byte-for-byte
#      into an OUTDIR (anti-vacuous: the rows below would otherwise test a tool that writes
#      nothing, and this is also the only place anything re-derives these tables).
#   1c. (6.7.23) the tables do not depend on the order of the UCD's lines: UnicodeData.txt cut in two
#      and put back second half first gives the same tables. The generator's sorts copied a record
#      through 8 slots and a compatibility record has 20, so there the normalizer's were wrong.
#   1d. (6.7.23) a UCD file of another revision is refused by name: tables made from two would disagree.
#   1e. (6.7.23) a table that grows needs nothing by hand: 1,000 more compatibility records (past the
#      4,096 the generator had room for) are all in the table, and the generated fn answers the pieces
#      they added. Unicode 18.0.0 gave the lowercase table a piece the hand-written list lacked.
#   1f. (6.7.23) a DerivedGeneralCategory.txt that leaves a code point out is refused by name: a category
#      range has no end of its own, so the one before the gap would answer for it.
#   1g. (6.7.23) a property the UCD file does not give (renamed, or moved to another file) is refused by name:
#      its table would answer 0 for every character.
#   1h. (6.8.9) without Unicode's license.txt beside the data the tool is refused by name and writes no table: each one
#      has the notice in its header.
#   2. Under a 4-block limit (every table is larger) it exits NON-ZERO, names the file, leaves
#      every seeded table byte-for-byte, and leaves no temp behind.
#   3. Under a 150-block limit (76,800 or 153,600 bytes — above the first table, below the
#      third) it fails PART-WAY: every table is either complete or exactly as seeded, never a
#      prefix, and at least one is left as seeded.
#   4. STATIC over programs/**/*.cyr (programs/checks/ aside) + cbt/**/*.cyr: every
#      `file_write_all(P, …)` and every O_TRUNC
#      open (spelled O_TRUNC, 0x241 or 577) is keyed "<file>|<P>" and must be on an allowlist of
#      temps / child-output captures / the linker's checked output, each with its reason; an
#      entry matching no live site fails too. Self-tested on 4 shapes. The same sweep found the
#      defect in 14 more writers (cyrfmt --write, cyriusly's cyrius.cyml + `current`, cbt's
#      cyrius.lock, vendored lib/<dep>.cyr copy, .cyrius-toolchain, toml->cyml migration,
#      distlib bundle / modules / index.cyml / .deps sidecar, the api-surface snapshot,
#      cyrsign's .sig, cyrsign-efi's output, cyrius-init's scaffold files, ark's database).
#      Since the bite-13 review it also keys every APPEND (file_append_locked, or an open with
#      O_APPEND / 0x441 / 1089): an unchecked append tears the record on a full disk (measured:
#      cyrius-init cut the user's starship.toml mid-string and printed "added"), so the only
#      allowlisted appends are the two checked whole-record helpers that roll a short write back
#      (and hc_run's `>>` redirect, a child's output capture).
#      6.7.18: the scan reads programs/ RECURSIVELY — it read programs/*.cyr flat, so the helpers
#      in programs/dev/, programs/folds/ and programs/release/ (6.7.17: the helpers became cyrius)
#      were outside it; floors on the files read in all and under programs' subdirectories.
#   5-7. DYNAMIC, the replaced-file writers under a 2-block limit: `cyrfmt --write` (the user's
#      source), `cyrius deps --lock` (cyrius.lock), `cyrius distlib` (the committed bundle) —
#      each exits non-zero with the file byte-for-byte and no temp beside it, and unconstrained
#      writes the expected bytes (the formatted text from stdout mode; 80 lock lines for 80 lib
#      files; 120 bundled fns). Tools are built from the tree into $D, never the live store.
#   8. (6.6.6 bite 13 review) a replace keeps what the USER set: `cyrfmt --write` on a 0660
#      source and through a symlink to a 0600 one, and `deps --lock` through a symlinked 0660
#      cyrius.lock — each mode unchanged (under umask 022), each link still a link, and the file
#      it names holds the new bytes. lib/io.cyr file_write_atomic keeps the mode; file_replace_
#      atomic / cbt's _aw_open_replace also write through the link. The vendored lib/<dep>.cyr
#      copy deliberately does NOT follow a link (the v6.5.37 corruption).
#
# MUTATION LEDGER (measured 6.6.6, each in a scratch copy of the tree):
#   a. _ucd_write back to `file_write_all`, result unchecked   -> axis 2 FAIL (rc 0, 2048-byte
#                                                                 tables) and axis 3 FAIL
#   b. programs/gen_unicode_data.cyr as of 6.6.5                -> axis 1 FAIL (no OUTDIR: writes
#                                                                 lib/unicode under its cwd)
#   c. programs/cyrfmt.cyr as of 6.6.5                          -> axis 4 FAIL (cyrfmt.cyr|path)
#                                                                 + axis 5 FAIL (source 3684 -> 1024 B)
#   d. cbt/deps.cyr as of 6.6.5                                 -> axis 4 FAIL (4 keys) + axis 6
#                                                                 FAIL (rc 0, lock 6484 -> 1024 B)
#   e. cbt/commands.cyr as of 6.6.5                             -> axis 4 FAIL (4 keys) + axis 7
#                                                                 FAIL (bundle 4132 -> 1024 B)
#   f. ark / cyrius-init / cyrius_api_surface / cyriusly /      -> axis 4 FAIL, 8 keys, one per
#      cyrsign / cyrsign-efi as of 6.6.5                           reverted writer
#   g. cyrfmt + lib/io.cyr + cbt core/deps as first committed  -> axis 8 FAIL (mode 0640 -> 0644;
#      (13b: file_write_atomic, plain _aw_open)                    link replaced, target unformatted;
#                                                                 lock link replaced, 80 of 81 lines)
#   h. _io_keep_mode dropped from file_write_atomic             -> axis 8 FAIL (0660 -> 0640, 6.7.22)
#   i. cyrius.lock back on plain _aw_open                       -> axis 8 FAIL (lock link replaced)
#   j. _io_keep_mode dropped from cbt's _aw_open                -> axis 8 FAIL (lock 0660 -> 0640)
#   k. cyrfmt back on file_write_atomic                         -> axis 8 FAIL (link replaced)
#   l. programs/ark.cyr as first committed (13b)                -> axis 4 FAIL (ark|ARK_DB_PATH,
#                                                                 ark|ARK_LOG_PATH; ark|path dead)
#   m. programs/cyrius-init.cyr as first committed (13b)        -> axis 4 FAIL (cyrius-init|conf,
#                                                                 cyrius-init|gi; |path dead)
#   n. the append half of the axis-4 detector disabled          -> axis 4 self-test FAIL
#   o. (6.6.6 bite 26c) the `cbt/commands.cyr|cc4_t` entry      -> axis 4 FAIL (allowlist entry
#      restored                                                    matches no live site)
#   p. (6.7.18) the parent's programs/dev/helper_common.cyr     -> axis 4 FAIL (helper_common|
#      (hc_write_new = file_write_all; _hc_open_out's flags        pathc, helper_common|?, and
#      on their own line) and no sibci.cyr allowlist entry         sibci|logp)
#   q. (6.7.18) the scan back to `ls programs/*.cyr`            -> axis 4 FAIL (the subdirectory
#                                                                 floor: 0 files read there)
# Real tree -> PASS.
#
# ⚠ 6.6.6 bite 26c — THIS AXIS WAS RED AT 67ea9c17 AND IS NOW GREEN HONESTLY, not by
# widening. Two keys, decided on their merits:
#   - `cbt/build.cyr|dst` was a NEW site (bite 19's `_copy_binary`, the macOS self-host
#     step) that nobody had ruled on. It is a staging copy of a compiler binary into the
#     CLI's own private temp directory, every write already checked and an empty source
#     already refused — temp+rename there would rename a temp onto a temp — so it is
#     allowlisted with that reason rather than "made crash-safe".
#   - `cbt/commands.cyr|cc4_t` matched no live site: bite 23 routed `cmd_soak` through
#     `_self_host_step` -> `_pulsar_raw_compile`, whose own temp is the already-listed
#     `cbt/pulsar.cyr|tmp`. Deleted, which is what the dead-entry arm exists to force.
# Re-run by programs/dev/mutate.cyr (6.7.22): h, j, k, and cyrfmt's replace back on a truncating write.
# mutant: sort_slots programs/gen_unicode_data.cyr _sort_records "var scratch: i64[_UC_REC_SLOTS];" => "var scratch[64];" -> "axis 1c: _normalize_data.cyr"
# mutant: two_revisions programs/gen_unicode_data.cyr gen_casefold "if (_ucd_is_version(\"CaseFolding\", cf_buf, cf_len) == 0) { return 1; }" => "" -> "axis 1d"
# mutant: fixed_records programs/gen_unicode_data.cyr gen_normalize "var compat_recs = alloc(ud_lines * _UC_REC_SLOTS * 8);" => "var compat_recs = alloc(4096 * 160);" -> "axis 1e"
# mutant: gap_kept programs/gen_unicode_data.cyr gen_categories "if (load64(merged + ri * 24) != next) { break; }" => "" -> "axis 1f"
# mutant: empty_property programs/gen_unicode_data.cyr _emit_property "    if (n == 0) {" => "    if (n < 0) {" -> "axis 1g"
# mutant: piece_list programs/gen_unicode_data.cyr _emit_piece_fn "while (i < piece_count) {" => "while (i < piece_count && i < 5) {" -> "axis 1e"
# mutant: no_notice programs/gen_unicode_data.cyr - "if (_ucd_load_notice() != 0) { syscall(SYS_EXIT, 1); }" => "_ucd_load_notice();" -> "axis 1h"
# mutant: mode_dropped lib/io.cyr file_write_atomic "_io_keep_mode(fd, path);" => "" -> "axis 8: cyrfmt --write reset the source's mode"
# mutant: lock_mode_dropped cbt/core.cyr _aw_open "_io_keep_mode(fd, path);" => "" -> "axis 8: deps --lock reset the lock's mode"
# mutant: link_replaced programs/cyrfmt.cyr _cf_replace "rc = _io_replace_atomic_in(\".\", path, buf, len);" => "rc = file_write_atomic(path, buf, len);" -> "axis 8: cyrfmt --write REPLACED the symlink"
# mutant: truncating_replace programs/cyrfmt.cyr _cf_replace "rc = _io_replace_atomic_in(root, path + cut + 1, buf, len);" => "rc = file_write_all(path, buf, len);" -> "axis 5: cyrfmt --write TRUNCATED the source"
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
cd "$ROOT" || exit 2
D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: tool_writes_never_truncate: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$D"' EXIT
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "FAIL: no compiler at $CC"; exit 1; }
TABLES="_categories_data.cyr _casefold_data.cyr _normalize_data.cyr _properties_data.cyr _cased_data.cyr"
NT=$(echo $TABLES | wc -w | tr -d ' ')
for t in $TABLES; do
    [ -s "lib/unicode/$t" ] || { echo "FAIL: lib/unicode/$t missing or empty — the committed tables are the expected values"; exit 1; }
done

# ── build the generator from the tree (raw cycc: includes resolve against $ROOT) ──
GEN="$D/gen_unicode_data"
"$CC" < programs/gen_unicode_data.cyr > "$GEN" 2> "$D/build.err"; brc=$?
if [ "$brc" -ne 0 ] || [ ! -s "$GEN" ]; then
    echo "FAIL: programs/gen_unicode_data.cyr does not build (rc=$brc):"; tail -3 "$D/build.err" | sed 's/^/      /'; exit 1
fi
chmod +x "$GEN"
# The generator reads tests/data/ucd/ relative to its cwd. It runs in $D/run over a COPY of
# those inputs, never in $ROOT: a regressed tool that ignored OUTDIR would otherwise rewrite
# the tree's lib/unicode under the size limit — the very damage this gate exists to catch.
mkdir -p "$D/run/tests/data" && cp -R tests/data/ucd "$D/run/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/run"; exit 1; }

# _seed <dir> — a copy of the committed tables with a sentinel line appended, so "left as it
# was" (== seed) is distinguishable from "rewritten with the same content" (== committed)
_seed() {
    mkdir -p "$1" || return 1
    for t in $TABLES; do
        { cat "lib/unicode/$t" && echo "# SENTINEL — must survive a failed regeneration"; } > "$1/$t" || return 1
    done
}

# ── axis 1: anti-vacuous — unconstrained, the committed tables come back exactly ──
mkdir -p "$D/ok"
rc=0; ( cd "$D/run" && exec "$GEN" "$D/ok" ) > "$D/a1.out" 2>&1 || rc=$?
a1=0
[ "$rc" -eq 0 ] || { fail "axis 1: the generator failed unconstrained (rc=$rc):"; tail -3 "$D/a1.out" | sed 's/^/      /'; a1=1; }
for t in $TABLES; do
    cmp -s "$D/ok/$t" "lib/unicode/$t" || { fail "axis 1: $t regenerated into OUTDIR differs from the committed table ($(wc -c < "$D/ok/$t" 2>/dev/null || echo 0) vs $(wc -c < "lib/unicode/$t") bytes) — tables stale, or OUTDIR ignored"; a1=1; }
done
[ -e "$D/run/lib" ] && { fail "axis 1: the generator wrote lib/ under its cwd although OUTDIR was given"; a1=1; }
[ "$a1" = 0 ] && echo "  ok: axis 1: unconstrained, gen_unicode_data reproduces all $NT committed tables into OUTDIR"

# ── axis 1b (6.7.9): one operand, never a flag — `--help` was taken as OUTDIR ──
ls -A "$D/run" > "$D/a1b.before"
r1=0; ( cd "$D/run" && exec "$GEN" --help ) > "$D/a1b.out" 2>&1 || r1=$?
r2=0; ( cd "$D/run" && exec "$GEN" "$D/ok" "$D/ok" ) >> "$D/a1b.out" 2>&1 || r2=$?
ls -A "$D/run" > "$D/a1b.after"
if [ "$r1" = 2 ] && [ "$r2" = 2 ] && [ "$(grep -c 'takes one operand, never a flag' "$D/a1b.out")" = 2 ] \
  && cmp -s "$D/a1b.before" "$D/a1b.after"; then
    echo "  ok: axis 1b: \`gen_unicode_data --help\` and a second operand are refused (rc 2, by name), nothing written"
else
    fail "axis 1b: a flag or a second operand was not refused (rc $r1 / $r2; cwd now: $(paste -sd' ' - < "$D/a1b.after"))"
    sed 's/^/      /' "$D/a1b.out" | head -4
fi

# ── axis 1c (6.7.23): the UCD's lines in another order give the same tables ──
mkdir -p "$D/rot/tests/data" "$D/rotout" && cp -R tests/data/ucd "$D/rot/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/rot"; exit 1; }
{ tail -n +20001 tests/data/ucd/UnicodeData.txt; head -n 20000 tests/data/ucd/UnicodeData.txt; } > "$D/rot/tests/data/ucd/UnicodeData.txt"
rc=0; ( cd "$D/rot" && exec "$GEN" "$D/rotout" ) > "$D/a1c.out" 2>&1 || rc=$?
a1c=0
cmp -s "$D/rot/tests/data/ucd/UnicodeData.txt" tests/data/ucd/UnicodeData.txt && { fail "axis 1c: the reordered UnicodeData.txt is the committed one"; a1c=1; }
[ "$rc" -eq 0 ] || { fail "axis 1c: the generator failed on a reordered UnicodeData.txt (rc=$rc):"; tail -3 "$D/a1c.out" | sed 's/^/      /'; a1c=1; }
for t in $TABLES; do
    cmp -s "$D/rotout/$t" "lib/unicode/$t" || { fail "axis 1c: $t depends on the order of UnicodeData.txt's lines"; a1c=1; }
done
[ "$a1c" = 0 ] && echo "  ok: axis 1c: UnicodeData.txt's lines in another order give the same $NT tables"

# ── axis 1d (6.7.23): a file of another revision is refused, by name ──
mkdir -p "$D/mix/tests/data" "$D/mixout" && cp -R tests/data/ucd "$D/mix/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/mix"; exit 1; }
{ echo "# CaseFolding-17.0.0.txt"; tail -n +2 tests/data/ucd/CaseFolding.txt; } > "$D/mix/tests/data/ucd/CaseFolding.txt"
rc=0; ( cd "$D/mix" && exec "$GEN" "$D/mixout" ) > "$D/a1d.out" 2>&1 || rc=$?
if [ "$rc" = 1 ] && grep -q '^error: tests/data/ucd/CaseFolding.txt is not Unicode ' "$D/a1d.out" && [ ! -e "$D/mixout/_casefold_data.cyr" ]; then
    echo "  ok: axis 1d: a CaseFolding.txt of another revision is refused by name, no table made from it"
else
    fail "axis 1d: a CaseFolding.txt of another revision was not refused (rc=$rc):"; tail -3 "$D/a1d.out" | sed 's/^/      /'
fi

# ── axis 1e (6.7.23): a table that grows past its pieces ──
mkdir -p "$D/grow/tests/data" "$D/growout" && cp -R tests/data/ucd "$D/grow/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/grow"; exit 1; }
awk 'BEGIN { for (i = 0; i < 1000; i++) printf "%X;GROW;So;0;ON;<font> 0041;;;;N;;;;;\n", 921600 + i }' >> "$D/grow/tests/data/ucd/UnicodeData.txt"
rc=0; ( cd "$D/grow" && exec "$GEN" "$D/growout" ) > "$D/a1e.out" 2>&1 || rc=$?
_count() { sed -n 's/^var _UNICODE_COMPAT_IDX_'"$2"'_COUNT = \([0-9]*\);$/\1/p' "$1"; }
G="$D/growout/_normalize_data.cyr"
was=$(_count lib/unicode/_normalize_data.cyr RECORD); now=$(_count "$G" RECORD); np=$(_count "$G" PIECE)
tail8=$(sed -n 's/^var _UNICODE_COMPAT_DATA = "\(.*\)";$/\1/p' "$G" | tail -c 8001 | fold -w 8 | LC_ALL=C sort | uniq -c | tr -s ' ')
a1e=0
[ "$rc" -eq 0 ] && [ "${np:-0}" -gt "$(_count lib/unicode/_normalize_data.cyr PIECE)" ] && [ "${now:-0}" = $((was + 1000)) ] \
  || { fail "axis 1e: 1,000 more records: rc $rc, ${now:-no} records (wanted $((was + 1000))), ${np:-no} pieces"; a1e=1; }
[ "$tail8" = " 1000 01000041" ] || { fail "axis 1e: the added records are not the table's last 1,000:"; echo "$tail8" | head -3 | sed 's/^/      /'; a1e=1; }
grep -q "if (idx == $((${np:-1} - 1))) { return _UNICODE_COMPAT_IDX_PIECE_$((${np:-1} - 1)); }" "$G" \
  || { fail "axis 1e: no fn answers the piece they added (piece $((${np:-1} - 1)))"; a1e=1; }
[ "$a1e" = 0 ] && echo "  ok: axis 1e: 1,000 more compatibility records are all there, and their pieces ($np) are answered"

# ── axis 1f (6.7.23): a code point with no category is refused ──
mkdir -p "$D/gap/tests/data" "$D/gapout" && cp -R tests/data/ucd "$D/gap/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/gap"; exit 1; }
sed '/^2065 *;/d' tests/data/ucd/DerivedGeneralCategory.txt > "$D/gap/tests/data/ucd/DerivedGeneralCategory.txt"
rc=0; ( cd "$D/gap" && exec "$GEN" "$D/gapout" ) > "$D/a1f.out" 2>&1 || rc=$?
if [ "$rc" = 1 ] && grep -q '^error: DerivedGeneralCategory.txt gives no category to U+002065$' "$D/a1f.out" && [ ! -e "$D/gapout/_categories_data.cyr" ]; then
    echo "  ok: axis 1f: a DerivedGeneralCategory.txt without U+2065 is refused by name, no table made from it"
else
    fail "axis 1f: a DerivedGeneralCategory.txt without U+2065 was not refused (rc=$rc):"; tail -3 "$D/a1f.out" | sed 's/^/      /'
fi

# ── axis 1g (6.7.23): a property with no range in its file is refused ──
mkdir -p "$D/noprop/tests/data" "$D/nopropout" && cp -R tests/data/ucd "$D/noprop/tests/data/ucd" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/noprop"; exit 1; }
sed 's/; White_Space /; White_Spaces /' tests/data/ucd/PropList.txt > "$D/noprop/tests/data/ucd/PropList.txt"
rc=0; ( cd "$D/noprop" && exec "$GEN" "$D/nopropout" ) > "$D/a1g.out" 2>&1 || rc=$?
if [ "$rc" = 1 ] && grep -q '^error: no range of property WHITE_SPACE$' "$D/a1g.out" && [ ! -e "$D/nopropout/_properties_data.cyr" ]; then
    echo "  ok: axis 1g: a PropList.txt without White_Space is refused by name, no table made from it"
else
    fail "axis 1g: a PropList.txt without White_Space was not refused (rc=$rc):"; tail -3 "$D/a1g.out" | sed 's/^/      /'
fi

# ── axis 1h (6.8.9): no table without Unicode's notice ──
mkdir -p "$D/nolic/tests/data" "$D/nolicout" && cp -R tests/data/ucd "$D/nolic/tests/data/ucd" && rm "$D/nolic/tests/data/ucd/license.txt" \
  || { echo "FAIL: cannot stage the UCD inputs into $D/nolic"; exit 1; }
rc=0; ( cd "$D/nolic" && exec "$GEN" "$D/nolicout" ) > "$D/a1h.out" 2>&1 || rc=$?
if [ "$rc" = 1 ] && grep -q '^error: cannot read tests/data/ucd/license.txt' "$D/a1h.out" && [ -z "$(ls -A "$D/nolicout")" ]; then
    echo "  ok: axis 1h: without license.txt the generator is refused by name and writes no table"
else
    fail "axis 1h: tables were made without Unicode's license.txt (rc=$rc):"; tail -3 "$D/a1h.out" | sed 's/^/      /'
fi

# ── axis 2: every table larger than the limit -> non-zero, all kept, no temp left ──
_seed "$D/fsz" || { echo "FAIL: cannot seed $D/fsz"; exit 1; }
_seed "$D/seed" || { echo "FAIL: cannot seed $D/seed"; exit 1; }
rc=0; ( cd "$D/run" && trap '' XFSZ && ulimit -f 4 && exec "$GEN" "$D/fsz" ) > "$D/a2.out" 2>&1 || rc=$?
a2=0
[ "$rc" -ne 0 ] || { fail "axis 2: a SHORT write was reported as success (rc 0):"; sed 's/^/      /' "$D/a2.out" | head -3; a2=1; }
grep -q "write failed: $D/fsz/_categories_data.cyr" "$D/a2.out" || { fail "axis 2: the failure does not name the file it could not write:"; sed 's/^/      /' "$D/a2.out" | head -3; a2=1; }
for t in $TABLES; do
    cmp -s "$D/fsz/$t" "$D/seed/$t" || { fail "axis 2: $t was CHANGED by a failed regeneration ($(wc -c < "$D/fsz/$t") bytes, seeded $(wc -c < "$D/seed/$t"))"; a2=1; }
done
left=$(ls -A "$D/fsz" | LC_ALL=C sort | tr '\n' ' ')
[ "$left" = "$(echo $TABLES | tr ' ' '\n' | LC_ALL=C sort | tr '\n' ' ')" ] || { fail "axis 2: a failed write left files behind: $left"; a2=1; }
[ "$a2" = 0 ] && echo "  ok: axis 2: under RLIMIT_FSIZE (4 blocks) the generator exits $rc, names the file, keeps all $NT tables, leaves no temp"

# ── axis 3: fails PART-WAY -> each table complete or untouched, never a prefix ──
_seed "$D/mid" || { echo "FAIL: cannot seed $D/mid"; exit 1; }
rc=0; ( cd "$D/run" && trap '' XFSZ && ulimit -f 150 && exec "$GEN" "$D/mid" ) > "$D/a3.out" 2>&1 || rc=$?
a3=0; nkept=0; nnew=0
[ "$rc" -ne 0 ] || { fail "axis 3: a part-way failure was reported as success (rc 0)"; a3=1; }
for t in $TABLES; do
    if cmp -s "$D/mid/$t" "$D/seed/$t"; then nkept=$((nkept + 1))
    elif cmp -s "$D/mid/$t" "lib/unicode/$t"; then nnew=$((nnew + 1))
    else fail "axis 3: $t is neither the old table nor the new one ($(wc -c < "$D/mid/$t") bytes) — a partial write replaced it"; a3=1
    fi
done
cmp -s "$D/mid/_categories_data.cyr" "lib/unicode/_categories_data.cyr" || { fail "axis 3: the first table (36,492 B, under the limit in both units) was not written — the limit did not land part-way"; a3=1; }
[ "$nkept" -ge 1 ] || { fail "axis 3: no table was left as seeded — the limit did not bite"; a3=1; }
[ "$(ls -A "$D/mid" | wc -l)" -eq "$NT" ] || { fail "axis 3: a failed write left files behind: $(ls -A "$D/mid" | tr '\n' ' ')"; a3=1; }
[ "$a3" = 0 ] && echo "  ok: axis 3: a part-way failure (150 blocks) leaves $nnew table(s) complete and $nkept exactly as they were, rc $rc"

# ── axis 4: STATIC — no truncating write of a user/tree file anywhere in programs/ or cbt/ ──
# Every `file_write_all(P, …)` and every open with O_TRUNC (spelled O_TRUNC, 0x241 or 577) is
# keyed "<file>|<P>". A key must be in the allowlist below, each entry with its reason; an
# entry that no longer matches a live site FAILS, so the list cannot rot into a blanket pass.
# programs/checks/ (the check driver's own scratch files) is out of scope here; every other
# directory under programs/ is read (6.7.18 — the flat programs/*.cyr glob missed dev/, folds/,
# release/).
# 6.6.20 (SEC-05): the `cbt/core.cyr|tmp` entry is gone — _aw_open no longer opens its temp
# O_TRUNC; lib/io.cyr `_io_tmp_open` creates it O_EXCL|O_NOFOLLOW (gate: atomic_temp_exclusive.sh).
ALLOW='programs/cyrld.cyr|out_path|the linker output: every write is checked and fails rc 1 (a build artifact, the class of cycc'"'"'s own output)
cbt/build.cyr|_cc_stderr_to|a child'"'"'s stderr capture
cbt/build.cyr|dst|_copy_binary'"'"'s staging copy of a compiler into the CLI'"'"'s OWN private temp dir (_cbt_tmpexe): not a user or tree file, every write checked (a short one returns rc 1) and an empty source refused, so temp+rename would only rename a temp onto a temp
cbt/commands/capacity.cyr|tmperr|a child'"'"'s stderr capture in the private temp dir
cbt/commands/distlib/verify.cyr|entry|a _cbt_tmpfile probe source (short write checked: it then fails to compile)
cbt/commands/distlib/unit.cyr|dst|distlib'"'"'s verify mirror (dist/.dlverify-<pid>, 6.6.9): a scratch copy of the pinned snapshot, removed after the verify — not a user or tree file; a short write fails the verify
cbt/build.cyr|p|_cbt_tmp_probe'"'"'s 4 KB probe in the CLI'"'"'s OWN private temp dir, unlinked at once (6.6.9: is the temp dir writable?)
cbt/commands/lint.cyr|errf|the lint pre-pass'"'"'s stderr capture, pre-created in the private temp dir by the parent (6.6.9)
cbt/commands/distlib/distlib.cyr|dl_errf|distlib'"'"'s self-check stderr capture (_cbt_tmpfile, 0600), pre-created in the private temp dir by the parent so a compile() that bails early still leaves a file to read (6.6.20 CBT-02)
cbt/commands/distlib/distlib.cyr|p|_distlib_quiet_begin'"'"'s capture of the base-bundle check'"'"'s stderr: a _cbt_tmpfile (0600) in the CLI'"'"'s OWN private temp dir, tracked for the kill handler and unlinked by _distlib_quiet_end / _distlib_quiet_take (6.8.0, a9)
cbt/quality.cyr|tmpf|a _cbt_tmpfile doctest source
cbt/deps/git_cache.cyr|outf|a _cbt_tmpfile capture of git'"'"'s stdout
cbt/deps/git_cache.cyr|errf|a _cbt_tmpfile capture of git'"'"'s stderr
cbt/deps/git_cache.cyr|pl|a _cbt_tmpfile path list (length checked, unlinked on failure)
cbt/deps/local.cyr|outf|a _cbt_tmpfile capture of git'"'"'s stdout (the local-mode working-tree queries, _dep_wt_run)
cbt/deps/local.cyr|errf|a _cbt_tmpfile capture of git'"'"'s stderr (the local-mode working-tree queries, _dep_wt_run)
programs/ark.cyr|path|_ark_append — the whole-record append: every write checked, a short one rolled back with ftruncate
programs/cyrius-init.cyr|path|_append_whole — the whole-record append into the user'"'"'s starship.toml / .gitignore, same rule
programs/dev/helper_common.cyr|redir|hc_run'"'"'s stdout / stderr redirect (_hc_open_out: the shell'"'"'s > and, after hc_run_append(1), >>): a child'"'"'s output capture — every caller names its own stage, scratch or log file, or /dev/null
programs/folds/sibci.cyr|logp|the CI run'"'"'s log, <workdir>/<fold>/ci.log: a child'"'"'s output capture in the work dir sibci removes and re-creates each run
programs/cxvm.cyr|?|_cx_open_flags / _cx_flags_back (6.7.15): a cx GUEST'"'"'s open and fcntl flag bits mapped to the host'"'"'s O_TRUNC / O_APPEND and back — no open on the line, and cxvm writes nothing of its own: the guest'"'"'s own open passed through as it was until 6.7.15'
cat > "$D/trunc.awk" <<'AWK'
# prints "<FILE>|<first arg>" for each truncating write on a non-comment line
{
    line = $0
    sub(/^[ \t]*#.*/, "", line)
    sub(/[ \t]#[^"]*$/, "", line)
    arg = ""
    if (match(line, /file_write_all\([^,]*,/)) {
        arg = substr(line, RSTART + 15, RLENGTH - 16)
    } else if (match(line, /file_append_locked\([^,]*,/)) {
        arg = substr(line, RSTART + 19, RLENGTH - 20)
    } else if (line ~ /O_TRUNC|0x241|, *577[,)]|O_APPEND|0x441|, *1089[,)]/) {
        if (match(line, /(sys_open|file_open)\([^,]*,/)) {
            t = substr(line, RSTART, RLENGTH); sub(/^[a-z_]*\(/, "", t); sub(/,$/, "", t); arg = t
        } else if (match(line, /syscall\((SYS_OPEN|2), *[^,]*,/)) {
            t = substr(line, RSTART, RLENGTH); sub(/^syscall\([A-Z_0-9]*, */, "", t); sub(/,$/, "", t); arg = t
        } else arg = "?"
    }
    if (arg != "") { gsub(/^[ \t]+|[ \t]+$/, "", arg); print FILE "|" arg }
}
AWK
_trunc_sites() {  # _trunc_sites <file> <display-name>
    awk -v FILE="$2" -f "$D/trunc.awk" "$1"
}
# self-test first: each forbidden shape is seen, and an allowlisted look-alike is not flagged
mkdir -p "$D/fx"
printf '    file_write_all("cyrius.cyml", out, out_n);\n' > "$D/fx/a.cyr"
printf '    var fd = sys_open(sigpath, O_WRONLY | O_CREAT | O_TRUNC, 0x1A4);\n' > "$D/fx/b.cyr"
printf '    var fd = syscall(SYS_OPEN, out, 0x241, 0x1ED);\n    var g = sys_open(path, 577, 420);\n' > "$D/fx/c.cyr"
printf '    # file_write_all(path, b, n) in a comment is not a write\n    var fd = file_open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0x1A4);\n' > "$D/fx/d.cyr"
printf '    file_append_locked(conf, block, strlen(block));\n    var fd = sys_open(ARK_LOG_PATH, O_WRONLY | O_CREAT | O_APPEND, 0x1A4);\n' > "$D/fx/e.cyr"
st=0
[ "$(_trunc_sites "$D/fx/a.cyr" programs/x.cyr)" = 'programs/x.cyr|"cyrius.cyml"' ] || { fail "axis 4 self-test: file_write_all not seen: '$(_trunc_sites "$D/fx/a.cyr" programs/x.cyr)'"; st=1; }
[ "$(_trunc_sites "$D/fx/b.cyr" programs/x.cyr)" = 'programs/x.cyr|sigpath' ] || { fail "axis 4 self-test: an O_TRUNC sys_open not seen"; st=1; }
[ "$(_trunc_sites "$D/fx/c.cyr" programs/x.cyr | wc -l)" -eq 2 ] || { fail "axis 4 self-test: the 0x241 / 577 spellings not seen: $(_trunc_sites "$D/fx/c.cyr" programs/x.cyr | tr '\n' ' ')"; st=1; }
[ "$(_trunc_sites "$D/fx/d.cyr" cbt/core.cyr)" = 'cbt/core.cyr|tmp' ] || { fail "axis 4 self-test: comment/look-alike handling wrong: '$(_trunc_sites "$D/fx/d.cyr" cbt/core.cyr)'"; st=1; }
[ "$(_trunc_sites "$D/fx/e.cyr" programs/x.cyr | tr '\n' ' ')" = 'programs/x.cyr|conf programs/x.cyr|ARK_LOG_PATH ' ] || { fail "axis 4 self-test: an unchecked append (file_append_locked / O_APPEND open) not seen: '$(_trunc_sites "$D/fx/e.cyr" programs/x.cyr | tr '\n' ' ')'"; st=1; }
echo "$ALLOW" | cut -d'|' -f1,2 | LC_ALL=C sort -u > "$D/allow.keys"
nfile=0; nsub=0; : > "$D/sites"
for f in $({ find programs -path programs/checks -prune -o -name '*.cyr' -print; find cbt -name '*.cyr'; } | LC_ALL=C sort); do
    nfile=$((nfile + 1))
    case "$f" in programs/*/*) nsub=$((nsub + 1)) ;; esac
    _trunc_sites "$f" "$f" >> "$D/sites"
done
nsite=$(wc -l < "$D/sites" | tr -d ' ')
bad=$(LC_ALL=C sort -u "$D/sites" | LC_ALL=C comm -23 - "$D/allow.keys")
dead=$(LC_ALL=C sort -u "$D/sites" | LC_ALL=C comm -13 - "$D/allow.keys")
a4=$st
if [ "$nfile" -lt 140 ] || [ "$nsub" -lt 15 ] || [ "$nsite" -lt 15 ]; then
    fail "axis 4: scanned $nfile files ($nsub under programs/<dir>/) / $nsite sites (floors 140 / 15 / 15) — the scan read nothing, or not programs/' subdirectories"; a4=1
fi
if [ -n "$bad" ]; then
    echo "$bad" | sed 's/^/FAIL: axis 4: a truncating or appending write of a user or tree file (use file_write_atomic, cbt'"'"'s _aw_open for a stream, or a checked whole-record append): /'
    FAIL=1; a4=1
fi
if [ -n "$dead" ]; then
    echo "$dead" | sed 's/^/FAIL: axis 4: allowlist entry matches no live site (remove it): /'
    FAIL=1; a4=1
fi
[ "$a4" = 0 ] && echo "  ok: axis 4: $nsite truncating/appending writes over $nfile files in programs/ ($nsub in its subdirectories) + cbt/, every one a temp, a child's output, the linker's checked output or a checked whole-record append ($(wc -l < "$D/allow.keys" | tr -d ' ') allowlisted keys, all live; detector self-tested on 5 shapes)"

# ── axes 5-7: the replaced-file writers, run under the size limit ──
# cyrfmt --write replaces the USER'S SOURCE; `cyrius deps --lock` replaces cyrius.lock;
# `cyrius distlib` replaces the committed bundle. Each: unconstrained it writes the expected
# bytes (computed another way); under 2 blocks it exits non-zero, the file is byte-for-byte
# what it was, and no temp is left beside it.
mkdir -p "$D/bin"
"$CC" < programs/cyrfmt.cyr > "$D/bin/cyrfmt" 2> "$D/fmtb.err" && [ -s "$D/bin/cyrfmt" ] \
  || { echo "FAIL: programs/cyrfmt.cyr does not build:"; tail -3 "$D/fmtb.err"; exit 1; }
. "$ROOT/tests/gates/cli_stage.inc"
stage_cli "$D/bin"   # with the compilers axis 7's distlib runs
chmod +x "$D/bin/cyrfmt"
mkdir -p "$D/home"
# 6.6.18 (D4): distlib's sidecar verify is the only authority now, so a run with no stdlib
# snapshot REFUSES instead of publishing unverified. Axis 7's home gets the tree's lib/ as its
# `<home>/lib` snapshot (read-only — the verify mirrors it under dist/).
mkdir -p "$D/home/.cyrius" && ln -s "$ROOT/lib" "$D/home/.cyrius/lib" \
  || { echo "FAIL: cannot stage the distlib snapshot for axis 7"; exit 1; }
_lim() { ( trap '' XFSZ && ulimit -f 2 && exec "$@" ); }

# axis 5: cyrfmt --write
F5="$D/p5/x.cyr"; mkdir -p "$D/p5"
i=1; while [ $i -le 100 ]; do printf 'fn g%d(): i64 {\n        return %d;\n}\n' $i $i; i=$((i + 1)); done > "$F5"
cp "$F5" "$D/x5.orig"
"$D/bin/cyrfmt" "$F5" > "$D/x5.want" 2>/dev/null   # the formatted text, via stdout mode
a5=0
cmp -s "$D/x5.want" "$D/x5.orig" && { fail "axis 5: the fixture is already formatted — --write would not write"; a5=1; }
rc=0; _lim "$D/bin/cyrfmt" --write "$F5" > "$D/a5.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { fail "axis 5: cyrfmt --write reported a short write as success"; a5=1; }
cmp -s "$F5" "$D/x5.orig" || { fail "axis 5: cyrfmt --write TRUNCATED the source it was formatting ($(wc -c < "$F5") bytes, was $(wc -c < "$D/x5.orig"))"; a5=1; }
[ "$(ls -A "$D/p5")" = "x.cyr" ] || { fail "axis 5: a temp was left beside the source: $(ls -A "$D/p5" | tr '\n' ' ')"; a5=1; }
rc=0; "$D/bin/cyrfmt" --write "$F5" > /dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] && cmp -s "$F5" "$D/x5.want"; } || { fail "axis 5: unconstrained, cyrfmt --write did not produce the formatted text (rc=$rc)"; a5=1; }
[ "$a5" = 0 ] && echo "  ok: axis 5: cyrfmt --write under a size limit fails and leaves the source byte-for-byte; unconstrained it writes the formatted text"

# axis 6: cyrius deps --lock
P6="$D/p6"; mkdir -p "$P6/lib"
printf '[package]\nname = "lockp"\nversion = "0.1.0"\n' > "$P6/cyrius.cyml"
i=1; while [ $i -le 80 ]; do echo "fn f$i(): i64 { return $i; }" > "$P6/lib/mod_$i.cyr"; i=$((i + 1)); done
a6=0
rc=0; ( cd "$P6" && HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" exec "$D/bin/cyrius" deps --lock ) > "$D/a6.out" 2>&1 || rc=$?
nlock=$(grep -c '  lib/mod_[0-9]*\.cyr$' "$P6/cyrius.lock" 2>/dev/null || echo 0)
{ [ "$rc" -eq 0 ] && [ "$nlock" -eq 80 ]; } || { fail "axis 6: unconstrained, deps --lock did not lock the 80 lib files (rc=$rc, $nlock lines)"; sed 's/^/      /' "$D/a6.out" | head -3; a6=1; }
cp "$P6/cyrius.lock" "$D/lock.orig"
rc=0; ( cd "$P6" && HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" _lim "$D/bin/cyrius" deps --lock ) > "$D/a6b.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { fail "axis 6: deps --lock reported a short write as success"; a6=1; }
cmp -s "$P6/cyrius.lock" "$D/lock.orig" || { fail "axis 6: deps --lock TRUNCATED cyrius.lock ($(wc -c < "$P6/cyrius.lock") bytes, was $(wc -c < "$D/lock.orig"))"; a6=1; }
[ -z "$(ls -A "$P6" | grep cyrtmp)" ] || { fail "axis 6: a temp was left beside the lock"; a6=1; }
[ "$a6" = 0 ] && echo "  ok: axis 6: cyrius deps --lock under a size limit fails and leaves cyrius.lock byte-for-byte; unconstrained it locks all 80 files"

# axis 7: cyrius distlib
P7="$D/p7"; mkdir -p "$P7/src" "$P7/dist"
printf '[package]\nname = "dlp"\nversion = "0.1.0"\n\n[lib]\nmodules = ["src/a.cyr"]\n' > "$P7/cyrius.cyml"
i=1; while [ $i -le 120 ]; do echo "fn dlp_f$i(): i64 { return $i; }"; i=$((i + 1)); done > "$P7/src/a.cyr"
a7=0
rc=0; ( cd "$P7" && HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" exec "$D/bin/cyrius" distlib ) > "$D/a7.out" 2>&1 || rc=$?
nfn=$(grep -c '^fn dlp_f[0-9]*()' "$P7/dist/dlp.cyr" 2>/dev/null || echo 0)
{ [ "$rc" -eq 0 ] && [ "$nfn" -eq 120 ]; } || { fail "axis 7: unconstrained, distlib did not bundle the 120 fns (rc=$rc, $nfn)"; sed 's/^/      /' "$D/a7.out" | head -3; a7=1; }
cp "$P7/dist/dlp.cyr" "$D/dl.orig"
rc=0; ( cd "$P7" && HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" _lim "$D/bin/cyrius" distlib ) > "$D/a7b.out" 2>&1 || rc=$?
[ "$rc" -ne 0 ] || { fail "axis 7: distlib reported a short write as success"; a7=1; }
cmp -s "$P7/dist/dlp.cyr" "$D/dl.orig" || { fail "axis 7: distlib TRUNCATED the committed bundle ($(wc -c < "$P7/dist/dlp.cyr") bytes, was $(wc -c < "$D/dl.orig"))"; a7=1; }
grep -q 'write failed' "$D/a7b.out" || { fail "axis 7: distlib failed without saying the write failed:"; sed 's/^/      /' "$D/a7b.out" | head -2; a7=1; }
[ "$(ls -A "$P7/dist")" = "dlp.cyr" ] || { fail "axis 7: a temp was left beside the bundle: $(ls -A "$P7/dist" | tr '\n' ' ')"; a7=1; }
[ "$a7" = 0 ] && echo "  ok: axis 7: cyrius distlib under a size limit fails, says so, and leaves the bundle byte-for-byte; unconstrained it bundles all 120 fns"

# ── axis 8: a replace keeps what the USER set on the file (6.6.6 bite 13 review) ──
# The rename that makes these writes crash-safe puts a NEW inode at the path. As first
# committed a 0600 source came back 0644 and a symlinked source was replaced by a regular copy
# while the file it named stayed unformatted — the O_TRUNC writes they replaced kept both.
# Modes are compared with `stat`'s own rendering of the fixture (a different route from the
# tool's STAT_MODE read); a link must still be a link, and its target must hold the new bytes.
_mode() { ls -ln "$1" | cut -c1-10; }
# 6.7.22: 0660, under umask 022, is a mode NEITHER default leaves alone: a temp at 0644 widens it, and one created at
# the file's own mode (6.7.18) comes out 0640 unless the umask's bits are given back. The fixtures were
# 0640 and 0600, which that umask takes nothing from, so dropping _io_keep_mode had stopped going red.
a8=0
P8="$D/p8"; mkdir -p "$P8/real"
cp "$D/x5.orig" "$P8/m660.cyr" && chmod 660 "$P8/m660.cyr"; want660=$(_mode "$P8/m660.cyr")
cp "$D/x5.orig" "$P8/real/src.cyr" && chmod 600 "$P8/real/src.cyr"; want600=$(_mode "$P8/real/src.cyr")
ln -s real/src.cyr "$P8/link.cyr" || { echo "FAIL: axis 8: cannot make the symlink fixture"; exit 1; }
rc=0; ( umask 022 && exec "$D/bin/cyrfmt" --write "$P8/m660.cyr" ) > /dev/null 2>&1 || rc=$?
{ [ "$rc" -eq 0 ] && cmp -s "$P8/m660.cyr" "$D/x5.want"; } || { fail "axis 8: cyrfmt --write did not format the 0660 fixture (rc=$rc)"; a8=1; }
[ "$(_mode "$P8/m660.cyr")" = "$want660" ] || { fail "axis 8: cyrfmt --write reset the source's mode: $(_mode "$P8/m660.cyr"), was $want660"; a8=1; }
rc=0; ( cd "$P8" && umask 022 && exec "$D/bin/cyrfmt" --write link.cyr ) > /dev/null 2>&1 || rc=$?
[ -L "$P8/link.cyr" ] || { fail "axis 8: cyrfmt --write REPLACED the symlink with a regular file (rc=$rc)"; a8=1; }
cmp -s "$P8/real/src.cyr" "$D/x5.want" || { fail "axis 8: cyrfmt --write via a symlink left the file it names unformatted (rc=$rc)"; a8=1; }
[ "$(_mode "$P8/real/src.cyr")" = "$want600" ] || { fail "axis 8: the symlinked source's mode was reset: $(_mode "$P8/real/src.cyr"), was $want600"; a8=1; }
# deps --lock over a symlinked, 0660 cyrius.lock (the lock lives in the user's project)
mkdir -p "$P6/shared"
mv "$P6/cyrius.lock" "$P6/shared/real.lock" && chmod 660 "$P6/shared/real.lock" && ln -s shared/real.lock "$P6/cyrius.lock" \
  || { echo "FAIL: axis 8: cannot make the lock fixture"; exit 1; }
wantl=$(_mode "$P6/shared/real.lock")
echo "fn f81(): i64 { return 81; }" > "$P6/lib/mod_81.cyr"
rc=0; ( cd "$P6" && umask 022 && HOME="$D/home" CYRIUS_HOME="$D/home/.cyrius" exec "$D/bin/cyrius" deps --lock ) > "$D/a8.out" 2>&1 || rc=$?
n8=$(grep -c '  lib/mod_[0-9]*\.cyr$' "$P6/shared/real.lock" 2>/dev/null || echo 0)
[ -L "$P6/cyrius.lock" ] || { fail "axis 8: deps --lock REPLACED the symlinked cyrius.lock (rc=$rc)"; a8=1; }
[ "$n8" -eq 81 ] || { fail "axis 8: deps --lock via a symlink did not relock the file it names (rc=$rc, $n8 of 81 lines)"; a8=1; }
[ "$(_mode "$P6/shared/real.lock")" = "$wantl" ] || { fail "axis 8: deps --lock reset the lock's mode: $(_mode "$P6/shared/real.lock"), was $wantl"; a8=1; }
[ "$a8" = 0 ] && echo "  ok: axis 8: cyrfmt --write and deps --lock keep the file's mode (0660/0600 under umask 022) and write THROUGH a symlink (the link stays, the file it names gets the bytes)"

if [ "$FAIL" != 0 ]; then echo "FAIL: tool_writes_never_truncate"; exit 1; fi
echo "PASS tool_writes_never_truncate (a short write fails loudly and leaves the replaced file whole: gen_unicode_data, cyrfmt --write, deps --lock, distlib; no truncating write of a user or tree file in programs/ or cbt/; a replace keeps the file's mode and writes through a symlink)"
