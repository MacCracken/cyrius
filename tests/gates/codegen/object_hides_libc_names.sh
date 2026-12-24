#!/bin/sh
# Gate: an `object;` build does not export libc-reserved names as preemptible symbols.
#
# ⛔ THE INCIDENT (samvada, 2026-09-09). `object;` mode exported every public fn as a GLOBAL
# symbol with DEFAULT visibility. Linked against a C library, the C library's OWN calls bound to
# cyrius's implementation — and the contracts are inverted in both directions:
#
#     C:      void *memchr(const void *s, int c, size_t n)   -> pointer, or NULL
#     cyrius: fn memchr(s, c, n) -> i64                      -> OFFSET, or -1
#
# "Not found" hands C a non-NULL 0xFFFFFFFFFFFFFFFF so it proceeds as if it found something;
# "found at offset 0" hands C a NULL so it concludes not-found. samvada's process HUNG inside
# `sd_bus_call_method`; `objcopy -L memchr` alone fixed it.
#
# ⚠ WHY IT WAS EASY TO MISS. The link SUCCEEDS — libc's copy is weak or in a not-yet-loaded .so,
# so there is no duplicate-symbol error. The failure surfaces inside a C function the cyrius
# author never called. And it is conditional on REACHABILITY: if nothing pulls `memchr` into the
# object it is eliminated and there is no bug, so a project links cleanly for months and then
# breaks because unrelated code made the symbol reachable.
#
# ⚠ THE OBVIOUS DERIVATION POINTS AT THE WRONG SYMBOL. Comparing the object's globals against
# libc's DYNAMIC exports returns only `getenv`, because glibc's memchr/memcpy/strlen are IFUNCs
# and do not match a naive type filter. Localizing `getenv` changes nothing; `memchr` is the one.
#
# ⭐ STV_HIDDEN, NOT STB_LOCAL. ELF requires all LOCAL symbols to precede all GLOBAL ones, with
# sh_info naming the first global — flipping the binding of an arbitrary subset would break that
# invariant and require reordering the whole table. HIDDEN keeps the binding GLOBAL (ordering
# untouched) and `ld` makes it local at link time, which is the property actually wanted.
#
# ⭐ AXIS 2 IS THE ANTI-VACUOUS ONE. Hiding EVERY symbol would pass axis 1 and silently break
# every consumer that links a cyrius object for its own entry points — including mabda, whose C
# launcher calls `_cyrius_init` and `mabda_main()` directly.
#
# ⭐ AXIS 5 KEEPS THE LIST FROM FALLING BEHIND THE STDLIB. Axis 1's list is fixed, so a stdlib fn
# that takes a libc name later passes it unseen: 6.7.19's `memmove` was exported DEFAULT until its
# review linked a C caller to it. Axis 5 re-derives the intersection (every public fn lib/*.cyr
# defines x every symbol the host's libc.so.6 defines) and requires each name in axis 1's list.
# Mutation (6.7.19): memmove out of axis 1's list -> axis 5 RED; the 6.7.18 cycc -> axis 1 RED.
set -eu

ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
CYCC=${CYCC:-"$ROOT/build/cycc"}
WORK=$(mktemp -d) && [ -d "$WORK" ] || { echo "FAIL: object_hides_libc_names: mktemp -d failed (TMPDIR=${TMPDIR:-/tmp})"; exit 1; }
trap 'rm -rf "$WORK"' EXIT
fail() { echo "FAIL: object_hides_libc_names: $1"; exit 1; }
[ -x "$CYCC" ] || fail "no cycc at $CYCC"
command -v readelf >/dev/null 2>&1 || { echo "SKIP: object_hides_libc_names (no readelf)"; exit 77; }
cd "$ROOT"

# Reach every one of the 12 reserved names so none is eliminated as unreachable — the bug only
# bites when the symbol is actually emitted, so a probe that does not reach them proves nothing.
cat > "$WORK/o.cyr" <<'EOF'
object;
include "lib/string.cyr"
include "lib/io.cyr"
fn app_touch_all(a, b) {
    var t = 0;
    t = t + memchr(a, 65, 8);
    t = t + strchr(a, 65);
    t = t + strstr(a, b);
    t = t + strlen(a);
    t = t + atoi(a);
    memcpy(a, b, 4);
    memmove(a, b, 4);
    memset(a, 0, 4);
    t = t + getpid();
    t = t + getppid();
    t = t + gettid();
    t = t + getenv(b);
    return t;
}
fn app_public_entry(x) { return x + 1; }
EOF
"$CYCC" < "$WORK/o.cyr" > "$WORK/o.o" 2>"$WORK/o.err" || fail "probe object did not compile: $(head -3 "$WORK/o.err")"
readelf -sW "$WORK/o.o" > "$WORK/syms.txt" 2>/dev/null || fail "readelf failed on the object"

_vis() { awk -v n="$1" '$8==n {print $6; exit}' "$WORK/syms.txt"; }

# ── axis 1: every libc-reserved name the object defines is HIDDEN ───────────────────────
# The list is a property of the LANGUAGE, not of the build host's libc — it was derived from the
# intersection of cyrius's stdlib public fns with a full libc symbol set, and is committed as a
# fixed list in src/backend/x86/fixup.cyr (_fx_libc_reserved).
MISSING=""
RESERVED="memchr memcpy memmove memset strchr strlen strstr atoi getenv getpid getppid gettid"
for n in $RESERVED; do
    v=$(_vis "$n")
    [ -n "$v" ] || { MISSING="$MISSING $n(absent)"; continue; }
    [ "$v" = "HIDDEN" ] || MISSING="$MISSING $n($v)"
done
[ -z "$MISSING" ] || fail "axis 1: these libc-reserved names are not HIDDEN in the object:$MISSING"

# ⚠ ANTI-VACUOUS FLOOR: if the probe stopped reaching these names they would vanish from the
# object and axis 1 would pass by finding nothing to check.
NFOUND=$(awk '$8=="memchr"||$8=="strlen"||$8=="getenv"{c++} END{print c+0}' "$WORK/syms.txt")
[ "$NFOUND" -eq 3 ] || fail "axis 1 floor: expected memchr+strlen+getenv in the object, found $NFOUND — the probe is not reaching them"

# ── axis 2 (ANTI-VACUOUS): the object's OWN public entry points stay exported ────────────
# Hiding everything would satisfy axis 1 and break every consumer that links a cyrius object.
for n in app_touch_all app_public_entry; do
    v=$(_vis "$n")
    [ -n "$v" ] || fail "axis 2: the object no longer exports its own fn '$n' at all"
    [ "$v" = "DEFAULT" ] || fail "axis 2: the object's own fn '$n' has visibility $v, expected DEFAULT — the guard is too broad"
done

# ── axis 3: _cyrius_init must remain callable from C ────────────────────────────────────
# mabda's C launcher calls a cyrius object's `_cyrius_init` before its main. It was STB_LOCAL from
# v4.6.0-alpha2..v5.4.8 and that broke the link with `undefined reference`; v5.4.9 made it GLOBAL.
# This gate must not silently re-break it.
IV=$(_vis "_cyrius_init")
[ -n "$IV" ] || fail "axis 3: _cyrius_init is absent from the object"
[ "$IV" = "DEFAULT" ] || fail "axis 3: _cyrius_init visibility is $IV, expected DEFAULT (mabda's C launcher calls it)"
IB=$(awk '$8=="_cyrius_init"{print $5; exit}' "$WORK/syms.txt")
[ "$IB" = "GLOBAL" ] || fail "axis 3: _cyrius_init binding is $IB, expected GLOBAL"

# ── axis 4: a name that merely LOOKS libc-ish is not hidden ──────────────────────────────
# `memeq` is cyrius-only with no libc counterpart — mabda's hand-maintained objcopy list
# localizes it, which is a no-op there and would be a real regression here. The list must be the
# derived intersection, not a prefix match on mem*/str*.
cat > "$WORK/n.cyr" <<'EOF'
object;
include "lib/string.cyr"
fn app_uses_memeq(a, b) { return memeq(a, b, 4); }
EOF
"$CYCC" < "$WORK/n.cyr" > "$WORK/n.o" 2>/dev/null || fail "axis 4: probe did not compile"
readelf -sW "$WORK/n.o" > "$WORK/nsyms.txt" 2>/dev/null || fail "axis 4: readelf failed"
MV=$(awk '$8=="memeq"{print $6; exit}' "$WORK/nsyms.txt")
[ -n "$MV" ] || fail "axis 4: memeq absent — probe does not reach it"
[ "$MV" = "DEFAULT" ] || fail "axis 4: memeq is $MV — it has NO libc counterpart and must not be hidden (the guard is matching a prefix, not the derived list)"

# ── axis 5: axis 1's list covers every stdlib fn that a libc also defines ─────────────────
# Derived on the host's libc (all defined dynamic symbols, IFUNCs included — a type filter is the
# trap the header names). No libc.so.6 to read (musl, macOS) says so by name; axes 1-4 still ran.
LIBC=""
for p in $(ldd "$(command -v readelf)" 2>/dev/null | awk '$1 ~ /^libc\.so/ {print $3}') \
         /usr/lib/libc.so.6 /lib/x86_64-linux-gnu/libc.so.6 /lib/aarch64-linux-gnu/libc.so.6 \
         /usr/lib64/libc.so.6 /lib64/libc.so.6; do
    [ -f "$p" ] && { LIBC=$p; break; }
done
if [ -n "$LIBC" ]; then
    readelf --dyn-syms -W "$LIBC" 2>/dev/null \
        | awk '$7 != "UND" && NF >= 8 { n = $8; sub(/@.*/, "", n); print n }' | sort -u > "$WORK/libc.txt"
    grep -hoE '^((pub|public) +)?fn +[A-Za-z][A-Za-z0-9_]*' "$ROOT"/lib/*.cyr \
        | awk '{ print $NF }' | sort -u > "$WORK/libfns.txt"
    comm -12 "$WORK/libc.txt" "$WORK/libfns.txt" > "$WORK/both.txt"
    # ⚠ ANTI-VACUOUS FLOOR: a derivation that broke (readelf's layout, the fn regex) would find
    # nothing and pass. Every libc defines these five and the stdlib has all five.
    for n in memchr memcpy memmove strlen getenv; do
        grep -qx "$n" "$WORK/both.txt" || fail "axis 5 floor: '$n' is not in the derived intersection of lib/*.cyr and $LIBC — the derivation is broken"
    done
    UNLISTED=""
    while read -r n; do
        case " $RESERVED " in *" $n "*) ;; *) UNLISTED="$UNLISTED $n" ;; esac
    done < "$WORK/both.txt"
    [ -z "$UNLISTED" ] || fail "axis 5: lib/*.cyr defines these public fns that $LIBC also defines, and they are not reserved:$UNLISTED — add each to _fx_libc_reserved (src/backend/x86/fixup.cyr), to RESERVED and to the probe here"
    AX5="$(wc -l < "$WORK/both.txt" | tr -d ' ') derived from $LIBC, all listed"
else echo "  SKIP: axis 5: no libc.so.6 found to derive the intersection against"; GATE_SKIPS=$((${GATE_SKIPS:-0} + 1))
fi

if [ "${GATE_SKIPS:-0}" -gt 0 ]; then echo "SKIP: object_hides_libc_names — $GATE_SKIPS leg(s) above could not run; every row that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: object_hides_libc_names (5 axes: 12-name coverage, own-exports-preserved, _cyrius_init-callable, no-prefix-overreach; $AX5)"
