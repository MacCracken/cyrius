#!/bin/sh
# 6.7.20 — under CYRIUS_TARGET_EFI=1 every syscall the PE backend reroutes to a DLL is refused at
# compile time, at the call, by name — `<import> (<dll>): UEFI resolves no DLL imports; this call
# has no EFI route (CYRIUS_TARGET_EFI=1)` — whatever the DLL (the user's D14, 2026-12-13;
# CHANGELOG [6.7.20]).
#
# ⛔ WHY: `_pe_register_import` (src/backend/pe/emit.cyr) refused only a kernel32 import in EFI
# mode (and the compile died there, naming no source position). A ProcessPrng (bcryptprimitives),
# CommandLineToArgvW (shell32), CreateDXGIFactory1 (dxgi) or WSAStartup / WSASocketW (ws2_32)
# reroute built at rc 0 with empty stderr: the EFI application has no import directory (UEFI
# firmware resolves no DLL) and its code called through an IAT slot that is not there.
#
# THE AXES ($CYCC, default build/cycc)
#   R  the issue's repros, verbatim, one import per DLL id 0-4 (kernel32 GetStdHandle, shell32,
#      dxgi, bcryptprimitives, ws2_32 twice), under CYRIUS_TARGET_EFI=1: rc 1, no image on stdout,
#      the message naming the import and its DLL at the `syscall` token.
#   N  the call shapes, at the `syscall` token: in a fn body (a bundle — write: GetStdHandle +
#      WriteFile + GetLastError — is one report), over three lines, a var-number call (its runtime
#      switch imports CloseHandle), a nested call (the inner one is met first), a generic called at
#      two types. Said once per compile, as the kernel32 refusal was — the first such call met, then
#      a note that every one is refused — and the compile goes on: a later error is still reported.
#   W  the same R programs under CYRIUS_TARGET_WIN=1: rc 0, the import listed under its DLL (read
#      from the PE by a reader this gate builds); under wine (when installed — said by name
#      otherwise) each runs and exits 0, the write printing "hi".
#   E  an EFI image with no reroute is untouched: rc 0, no stderr, no import directory.
#
# MUTATION LEDGER — measured 2026-12-13 (6.7.20 lane rpe, unit R2); the rows each one turns RED,
# every other row GREEN:
#   the compiler at 573514539 (only kernel32 refused; `_die`)        R1-R6 N1-N7 (W E green)
#   `_pe_register_import` guards `dll_id == 0` only (new message)     R1-R5 N1 N3 N5 N6 N7
#   `_pe_efi_refuse` heads at the cursor, not `_sc_site_ti`           R1-R6 N1-N7
#   `_pe_efi_refuse` without its once-per-compile latch               N1 N5 (six, two reports)
#   `_pe_efi_refuse` ends in `_die(1)` (the compile stops)            N6
# Exit 77 = could not run (the SKIP protocol).
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: efi_reroutes_refused: cannot resolve ROOT"; exit 1; }
cd "$ROOT" || { echo "FAIL: efi_reroutes_refused: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: efi_reroutes_refused: no compiler at $CC"; exit 77; }

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: efi_reroutes_refused: mktemp -d failed"; exit 1; }
# A PRIVATE wine prefix under $D (never ~/.wine), torn down with its server dir on exit — the
# defer_every_return_path.sh helper.
WP="$D/wine"
WHM="$D/whome"
_wine_down() {
    [ -d "$WP" ] || return 0
    _ws="/tmp/.wine-$(id -u)/server-$(stat -c '%D' "$WP" 2>/dev/null)-$(printf '%x' "$(stat -c '%i' "$WP" 2>/dev/null || echo 0)")"
    WINEPREFIX="$WP" wineserver -k >/dev/null 2>&1 || true
    WINEPREFIX="$WP" wineserver -w >/dev/null 2>&1 || true
    rm -rf "$_ws" || true
}
trap '_wine_down; rm -rf "$D"' EXIT INT TERM
pass=0; fail=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }

# ── the reader: a PE on stdin → its import table, `<dll>!<name>` per entry ────────────────
cat > "$D/rd.cyr" <<'EOF'
var _b[262144];
var _n = 0;
var _sec = 0;
var _nsec = 0;
fn u16(o): i64 { return load8(&_b + o) | (load8(&_b + o + 1) << 8); }
fn u32(o): i64 { return u16(o) | (u16(o + 2) << 16); }
fn u64(o): i64 { return u32(o) | (u32(o + 4) << 32); }
fn off(rva): i64 {
    var i = 0;
    while (i < _nsec) {
        var s = _sec + i * 40;
        var vs = u32(s + 8);
        if (vs < u32(s + 16)) { vs = u32(s + 16); }
        if (rva >= u32(s + 12)) { if (rva < u32(s + 12) + vs) { return rva - u32(s + 12) + u32(s + 20); } }
        i = i + 1;
    }
    syscall(60, 3);
    return 0;
}
fn put(o): i64 {
    var k = 0;
    while (load8(&_b + o + k) != 0) { k = k + 1; }
    syscall(1, 1, &_b + o, k);
    return 0;
}
fn main(): i64 {
    var r = syscall(0, 0, &_b, 2097152);
    while (r > 0) {
        _n = _n + r;
        r = syscall(0, 0, &_b + _n, 2097152 - _n);
    }
    if (_n < 64) { return 2; }
    if (u16(0) != 0x5A4D) { return 2; }
    var pe = u32(0x3C);
    _nsec = u16(pe + 6);
    var opt = pe + 24;
    _sec = opt + u16(pe + 20);
    var imp = u32(opt + 120);
    if (imp == 0) { return 0; }
    var d = off(imp);
    while (u32(d + 12) != 0) {
        var dn = off(u32(d + 12));
        var t = off(u32(d));
        while (u64(t) != 0) {
            put(dn);
            syscall(1, 1, "!", 1);
            put(off(u64(t) & 0x7FFFFFFF) + 2);
            syscall(1, 1, "\n", 1);
            t = t + 8;
        }
        d = d + 20;
    }
    return 0;
}
var r = main();
syscall(60, r);
EOF
if ! "$CC" < "$D/rd.cyr" > "$D/rd" 2> "$D/rd.err" || [ ! -s "$D/rd" ]; then
    echo "FAIL: efi_reroutes_refused: the import-table reader did not build: $(head -c 300 "$D/rd.err")"
    exit 1
fi
chmod +x "$D/rd"

# efi <stem> <source, printf format> — build it under CYRIUS_TARGET_EFI=1; rc in $rc
efi() {
    printf "$2" > "$D/$1.cyr"
    rc=0
    CYRIUS_TARGET_EFI=1 "$CC" < "$D/$1.cyr" > "$D/$1.efi" 2> "$D/$1.err" || rc=$?
}
# refused <stem> <axis> <text the error must hold> — rc 1, no image, the text in stderr
refused() {
    if [ "$rc" != 1 ]; then bad "$2: rc $rc, want 1 (refused): $(head -c 300 "$D/$1.err")"
    elif [ -s "$D/$1.efi" ]; then bad "$2: rc 1 but an image was written"
    elif ! grep -qF -- "$3" "$D/$1.err"; then bad "$2: the error does not say \`$3\`: $(head -c 300 "$D/$1.err")"
    else ok
    fi
}
M='UEFI resolves no DLL imports; this call has no EFI route (CYRIUS_TARGET_EFI=1)'

# ── R: the issue's repros, verbatim ───────────────────────────────────────────────────────
efi r1 'var b[16];\nvar r = syscall(0xF01A, &b, 16);\nsyscall(60, 0);\n'
refused r1 "R1 (ProcessPrng)" ":2:9: ProcessPrng (bcryptprimitives.dll): $M"
efi r2 'var r = syscall(0xF012, 0, 0);\nsyscall(60, 0);\n'
refused r2 "R2 (CreateDXGIFactory1)" ":1:9: CreateDXGIFactory1 (dxgi.dll): $M"
efi r3 'var r = syscall(0xF010, 0, 0);\nsyscall(60, 0);\n'
refused r3 "R3 (CommandLineToArgvW)" ":1:9: CommandLineToArgvW (shell32.dll): $M"
efi r4 'var r = syscall(0xF01E, 0x202, 0);\nsyscall(60, 0);\n'
refused r4 "R4 (WSAStartup)" ":1:9: WSAStartup (ws2_32.dll): $M"
efi r5 'var r = syscall(0xF022, 2, 1, 0, 0, 0, 1);\nsyscall(60, 0);\n'
refused r5 "R5 (WSASocketW)" ":1:9: WSASocketW (ws2_32.dll): $M"
efi r6 'var r = syscall(1, 1, "hi", 2);\nsyscall(60, 0);\n'
refused r6 "R6 (kernel32: the write)" ":1:9: GetStdHandle (kernel32.dll): $M"

# ── N: the call shapes, one report per compile, and the compile goes on ───────────────────
N='note: every syscall the PE backend reroutes to a DLL is refused in a UEFI image; this is the first this compile met'
# one <stem> <axis> — exactly one refusal line and one note in the stderr of a refused build
one() {
    [ "$rc" = 1 ] || return 0
    [ "$(grep -c "$M" "$D/$1.err")" = 1 ] || bad "$2: $(grep -c "$M" "$D/$1.err") refusals, want 1 (the first met)"
    [ "$(grep -cF -- "$N" "$D/$1.err")" = 1 ] || bad "$2: the note is not printed once"
}
efi n1 'var b[16];\nfn f(x): i64 { return x; }\nfn g(): i64 {\n    var r = syscall(0xF01A, &b, f(16));\n    syscall(1, 1, "hi", 2);\n    var s = syscall(\n        0xF01E,\n        0x202, &b);\n    var n = 3;\n    var t = syscall(n, 0);\n    var u = syscall(1, 1, "x", syscall(0xF012, 0, 0));\n    return r + s + t + u;\n}\nvar q = g();\nsyscall(60, q);\n'
refused n1 "N1 (six calls: the first named)" ":4:13: ProcessPrng (bcryptprimitives.dll): $M"
one n1 "N1"
efi n2 'fn g(): i64 {\n    syscall(1, 1, "hi", 2);\n    return 0;\n}\nvar q = g();\nsyscall(60, q);\n'
refused n2 "N2 (a bundle in a fn body)" ":2:5: GetStdHandle (kernel32.dll): $M"
one n2 "N2"
efi n3 'var b[16];\nvar s = syscall(\n    0xF01E,\n    0x202, &b);\nsyscall(60, 0);\n'
refused n3 "N3 (a call over three lines)" ":2:9: WSAStartup (ws2_32.dll): $M"
efi n4 'var n = 3;\nvar t = syscall(n, 0);\nsyscall(60, 0);\n'
refused n4 "N4 (a var-number call)" ":2:9: CloseHandle (kernel32.dll): $M"
efi n5 'var u = syscall(1, 1, "x", syscall(0xF012, 0, 0));\nsyscall(60, 0);\n'
refused n5 "N5 (nested: the inner call is met first)" ":1:28: CreateDXGIFactory1 (dxgi.dll): $M"
one n5 "N5"
efi n6 'var b[16];\nvar r = syscall(0xF01A, &b, 16);\nvar z = nope;\nsyscall(60, 0);\n'
refused n6 "N6 (the compile goes on)" ":2:9: ProcessPrng (bcryptprimitives.dll): $M"
[ "$rc" = 1 ] && ! grep -q "^error:<source>:3:9: undefined variable 'nope'" "$D/n6.err" && bad "N6: the later error is not reported: $(head -c 300 "$D/n6.err")"
efi n7 'var b[16];\nfn rnd<T>(x: T): i64 { return syscall(0xF01A, &b, 16); }\nvar a = rnd<i64>(1);\nvar c = rnd<i32>(2);\nsyscall(60, 0);\n'
refused n7 "N7 (a generic at two types)" ":2:31: ProcessPrng (bcryptprimitives.dll): $M"
one n7 "N7"

# ── W: the same programs build, list the import under its DLL, and run on Windows ─────────
WINE=0
if command -v wine > /dev/null 2>&1; then WINE=1
else echo "  SKIP: W wine legs (wine not installed) — the import tables are still read"; fi
# win <stem> <axis> <dll!name the table must list> <stdout the run prints>
win() {
    wrc=0
    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$1.cyr" > "$D/$1.exe" 2> "$D/$1.werr" || wrc=$?
    if [ "$wrc" != 0 ]; then bad "$2: CYRIUS_TARGET_WIN=1 did not build (rc $wrc): $(head -c 300 "$D/$1.werr")"; return 0; fi
    if [ -s "$D/$1.werr" ]; then bad "$2: CYRIUS_TARGET_WIN=1 stderr is not empty: $(head -c 300 "$D/$1.werr")"; return 0; fi
    "$D/rd" < "$D/$1.exe" > "$D/$1.imp" 2> /dev/null || { bad "$2: the PE's import table did not read"; return 0; }
    grep -qx "kernel32.dll!ExitProcess" "$D/$1.imp" || { bad "$2: kernel32.dll!ExitProcess not imported"; return 0; }
    grep -qx "$3" "$D/$1.imp" || { bad "$2: $3 not imported: $(tr '\n' ' ' < "$D/$1.imp")"; return 0; }
    if [ "$WINE" = 1 ]; then
        xrc=0
        (cd "$D" && WINEPREFIX="$WP" HOME="$WHM" XDG_CACHE_HOME="$WHM/.cache" WINEDEBUG=-all \
            WINEDLLOVERRIDES='winemenubuilder.exe=d;mscoree=d;mshtml=d' timeout 300 wine "$1.exe" > "$1.wout" 2> /dev/null) || xrc=$?
        if [ "$xrc" != 0 ]; then bad "$2: under wine it exited $xrc, want 0"; return 0; fi
        if [ "$(tr -d '\r' < "$D/$1.wout")" != "$4" ]; then bad "$2: under wine it printed '$(tr -d '\r' < "$D/$1.wout")', want '$4'"; return 0; fi
    fi
    ok
}
win r1 "W1 (ProcessPrng)" "bcryptprimitives.dll!ProcessPrng" ""
win r2 "W2 (CreateDXGIFactory1)" "dxgi.dll!CreateDXGIFactory1" ""
win r3 "W3 (CommandLineToArgvW)" "shell32.dll!CommandLineToArgvW" ""
win r4 "W4 (WSAStartup)" "ws2_32.dll!WSAStartup" ""
win r5 "W5 (WSASocketW)" "ws2_32.dll!WSASocketW" ""
win r6 "W6 (the write)" "kernel32.dll!WriteFile" "hi"

# ── E: an EFI image with no reroute is untouched ──────────────────────────────────────────
efi e 'fn f(x): i64 { return x + 1; }\nvar r = f(6);\nsyscall(60, r);\n'
if [ "$rc" != 0 ]; then bad "E: a reroute-free EFI image did not build (rc $rc): $(head -c 300 "$D/e.err")"
elif [ -s "$D/e.err" ]; then bad "E: stderr is not empty: $(head -c 300 "$D/e.err")"
elif ! "$D/rd" < "$D/e.efi" > "$D/e.imp" 2> /dev/null; then bad "E: the image did not read as a PE"
elif [ -s "$D/e.imp" ]; then bad "E: the EFI image has imports: $(tr '\n' ' ' < "$D/e.imp")"
else ok
fi

echo "$pass passed, $fail failed"
[ "$pass" -ge 20 ] || { echo "FAIL: efi_reroutes_refused: only $pass rows passed (floor 20)"; exit 1; }
[ "$fail" = 0 ] || { echo "FAIL: efi_reroutes_refused"; exit 1; }
echo "PASS: efi_reroutes_refused — under CYRIUS_TARGET_EFI=1 a DLL reroute is refused at the call, by name, whatever the DLL; the same programs build and run for Windows"
