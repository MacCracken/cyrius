#!/bin/sh
# foreign_shims_once.sh — 6.8.1
#
# THE PE AND MACH-O SHIMS A BACKEND NEEDS ARE WRITTEN ONCE, in src/backend/common/foreign_shims.cyr.
#
# WHY. parse/ is shared by every fork and names every target's emitters, so a backend that cannot write a target
# still needs the name. Through 6.8.0 aarch64/emit.cyr and cx/emit.cyr each carried 95 PE shims and three for x86
# Mach-O, x86/emit.cyr and cx/emit.cyr each the eight for arm64 Mach-O: a new reroute was written four times, and
# a copy forgotten was found by whichever fork nobody had built (6.0.54, 6.2.44, 6.4.26, 6.6.5). A fourth backend
# would have been a third copy of ninety-eight lines.
#
# Rows:
#   drivers  every src/main*.cyr (derived, never listed) includes the shim file once
#   inert    every fn in the shim file is a one-line constant, and there are at least FLOOR of them
#   once     no other file under src/ holds a shim: a fn that only returns a constant and has a shim's name, or a
#            name of the family (E*_PE, *_WIN64, EMACHO_*, _macho_*_routes)
#   build    $CYCC compiles every driver with neither an undefined fn (a shim or a marker missing) nor a
#            `duplicate fn` (a shim beside the backend's own emitter)
#
# MUTATION (programs/dev/mutate.cyr runs these): a second copy in cx, and one written over three lines in aarch64;
# a shim removed; aarch64's Mach-O marker gone; cx's marker gone; a driver without the include; a shim that emits.
# mutant: copy_in_cx src/backend/cx/emit.cyr - "fn EFLADDR_X8(S, lli): i64 { return 0; }" => "fn EFLADDR_X8(S, lli): i64 { return 0; }\nfn ENEW_PE(S): i64 { return 0; }" -> "once: src/backend/cx/emit.cyr writes the shim ENEW_PE"
# mutant: copy_in_a64 src/backend/aarch64/emit.cyr - "fn EMACHO_CLOCK_ARM(S): i64 {" => "fn EREAD_PE(S)\n{\n    # none\n    return 0;\n}\nfn EMACHO_CLOCK_ARM(S): i64 {" -> "once: src/backend/aarch64/emit.cyr writes the shim EREAD_PE"
# mutant: shim_gone src/backend/common/foreign_shims.cyr - "fn ERENAMEH_PE(S): i64 { return 0; }" => "" -> "build: src/main_cx.cyr: undefined function 'ERENAMEH_PE'"
# mutant: a64_marker_gone src/backend/aarch64/emit.cyr - "#define BACKEND_HAS_MACHO_ARM64" => "" -> "build: src/main_aarch64.cyr: duplicate fn 'EMACHO_EXIT_ARM'"
# mutant: cx_marker_gone src/backend/cx/emit.cyr - "#define BACKEND_NOT_X86" => "" -> "build: src/main_cx.cyr: undefined function"
# mutant: driver_without src/main_aarch64_macho.cyr - "include \"src/backend/common/foreign_shims.cyr\"" => "" -> "drivers: src/main_aarch64_macho.cyr includes src/backend/common/foreign_shims.cyr 0 times"
# mutant: shim_emits src/backend/common/foreign_shims.cyr - "fn EMACHO_FORK_ARM(S): i64 { return 0; }" => "fn EMACHO_FORK_ARM(S): i64 { EB(S, 0x90); return 0; }" -> "inert: EMACHO_FORK_ARM"
# CHANGELOG [6.8.1]
set -u
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
G=foreign_shims_once
CC=${CYCC:-"$ROOT/build/cycc"}
case "$CC" in /*) ;; *) CC="$PWD/$CC" ;; esac
[ -x "$CC" ] || { echo "FAIL: $G: no compiler at $CC"; exit 1; }
cd "$ROOT" || exit 1
. "$ROOT/tests/gates/gate.inc"
unset CYRIUS_BOUNDS CYRIUS_COVERAGE CYRIUS_DCE CYRIUS_PIE CYRIUS_POISON
T=$(mktemp -d) && [ -d "$T" ] || { echo "FAIL: $G: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$T"' EXIT

SH=src/backend/common/foreign_shims.cyr
FLOOR=106     # 95 for PE, 3 for x86 Mach-O, 8 for arm64 Mach-O
[ -f "$SH" ] || { echo "FAIL: $G: $SH is missing"; exit 1; }

# One line per fn of a file, `<name> <1 when all it does is return a constant>`: the body is read through its lines,
# comments off, so a shim spelled over three is one as well.
_fns() {
    awk '
        function flush() {
            if (nm == "") return
            gsub(/[ \t]+/, " ", b); sub(/^[^{]*\{ ?/, "", b); sub(/ ?\} ?$/, "", b)
            print nm, (b ~ /^return ([0-9]+|0 - [0-9]+) ?; ?$/ ? 1 : 0); nm = ""
        }
        { l = $0; sub(/#.*/, "", l) }
        l ~ /^(pub |private )?fn [A-Za-z_]/ { flush(); s = l; sub(/^(pub |private )?fn /, "", s); nm = s; sub(/[^A-Za-z0-9_].*/, "", nm); b = l
            if (l ~ /\}[ \t]*$/) flush(); next }
        nm != "" { b = b " " l; if (l ~ /^\}/) flush() }
        END { flush() }' "$1"
}

# ── the drivers ──────────────────────────────────────────────────────────────────────────────
DRV=$(find src -maxdepth 1 -name 'main*.cyr' | sort)
ND=$(printf '%s\n' "$DRV" | grep -c '\.cyr$' || true)
[ "$ND" -ge 7 ] && ok "drivers: $ND read from src/main*.cyr" || bad "drivers: $ND read from src/main*.cyr, floor 7"
for d in $DRV; do
    n=$(grep -cxF "include \"$SH\"" "$d" || true)
    [ "$n" = 1 ] || bad "drivers: $d includes $SH $n times (want once, after its backend's files)"
done

# ── inert ────────────────────────────────────────────────────────────────────────────────────
_fns "$SH" > "$T/shims"
NS=$(wc -l < "$T/shims" | tr -d ' ')
[ "$NS" -ge "$FLOOR" ] && ok "inert: $NS shims read" || bad "inert: $NS shims read from $SH, floor $FLOOR"
while read -r n c; do
    [ "$c" = 1 ] || bad "inert: $n in $SH does more than return a constant (a shim emits nothing)"
done < "$T/shims"

# ── once ─────────────────────────────────────────────────────────────────────────────────────
find src -name '*.cyr' ! -path "$SH" | sort > "$T/files"
nf=0; nr=0
while read -r f; do
    nf=$((nf + 1))
    _fns "$f" > "$T/fns"
    nr=$((nr + $(wc -l < "$T/fns")))
    awk 'NR == FNR { shim[$1] = 1; next }
        $2 == 1 && (($1 in shim) || $1 ~ /^E[A-Z0-9_]*_PE$/ || $1 ~ /_WIN64$/ || $1 ~ /^EMACHO_/ || $1 ~ /^_macho_[a-z0-9_]*routes$/) { print $1 }' \
        "$T/shims" "$T/fns" > "$T/again"
    while read -r n; do bad "once: $f writes the shim $n (it belongs in $SH, one line)"; done < "$T/again"
done < "$T/files"
[ "$nf" -ge 60 ] && [ "$nr" -ge 5000 ] && ok "once: $nr fns in $nf other files of src/ read" \
    || bad "once: only $nr fns in $nf files of src/ read — the reader is blind"

# ── build ────────────────────────────────────────────────────────────────────────────────────
for d in $DRV; do
    rc=0; "$CC" < "$d" > "$T/out" 2> "$T/err" || rc=$?
    miss=$(sed -n "s/.*undefined function '\([^']*\)'.*/undefined function '\1'/p" "$T/err" | sort -u)
    dup=$(sed -n "s/.*duplicate fn '\([^']*\)'.*/duplicate fn '\1'/p" "$T/err" | sort -u)
    printf '%s\n%s\n' "$miss" "$dup" | sed '/^$/d' > "$T/why"
    while read -r w; do bad "build: $d: $w"; done < "$T/why"
    if [ "$rc" != 0 ] || [ ! -s "$T/out" ]; then
        bad "build: $d: rc $rc, $(wc -c < "$T/out" | tr -d ' ') bytes: $(grep -m1 '^error' "$T/err" || true)"
    elif [ ! -s "$T/why" ]; then ok "build: $d"; fi
done

if [ "$GATE_FAILS" -ne 0 ]; then echo "FAIL $G: $GATE_FAILS row(s) red, $GATE_ROWS green"; exit 1; fi
echo "PASS $G: $NS shims in $SH and nowhere else in src/; all $ND drivers include it and build with no name undefined or defined twice"
exit 0
