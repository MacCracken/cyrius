#!/bin/sh
# 6.7.20 — `#pe_import("<dll>", "<name>")` imports `<name>` from `<dll>`: each DLL a program names
# gets its own import descriptor (the user's D13, 2026-12-13; CHANGELOG [6.7.20]).
#
# ⛔ WHY: through 6.7.19 the `#pe_import` handler (src/frontend/parse/stmt.cyr) skipped the DLL
# string and queued every name with dll id 0, so `#pe_import("user32.dll", "MessageBoxA")` built at
# rc 0 with MessageBoxA listed under kernel32.dll — and Windows refused to load the program
# (measured on cass: exit 0xC0000139, STATUS_ENTRYPOINT_NOT_FOUND). The import table is the
# observable, so every axis reads it from the built PE with a reader this gate compiles for the
# host (no objdump needed, nothing SKIPs): one `=<dll>` line per import descriptor, then one
# `<dll>!<name>` line per entry of its run, in table order. The behaviour on hardware is
# tests/tcyr/crossos/pe_import_dll_honoured.tcyr (cass, wine: the program loads and calls a user32,
# a kernel32 and a ws2_32 function through the slots the loader bound).
#
# THE AXES ($CYCC, default build/cycc; CYRIUS_TARGET_WIN=1 unless named)
#   A  the issue's verbatim repro: rc 0, no stderr, MessageBoxA under a user32.dll descriptor and
#      kernel32.dll holding ExitProcess alone.
#   B  three DLLs and a reroute: user32 MessageBoxA, kernel32 GetTickCount, ws2_32 htons and a write
#      — each name under its DLL, three descriptors, the write's stdio names under kernel32.
#   C  one entry per name: a name twice from one DLL (spelled kernel32.dll / KERNEL32.DLL / kernel32),
#      `ExitProcess` from kernel32, and a name the write reroute imports — #pe_import before the
#      reroute and after it — each listed once.
#   D  one DLL, many spellings: USER32.DLL, user32, User32.dll make ONE descriptor named as first
#      written; WS2_32 joins the ws2_32.dll descriptor a reroute (WSAStartup) opened; `foo.bar` and
#      `foo.bar.dll` are two DLLs (a name with a `.` gets no `.dll`).
#   E  refused by name, rc 1, the message naming the directive: a name from two DLLs (two
#      #pe_import lines; #pe_import then the write reroute, refused at the call — headed at its
#      `syscall` token, at a line's start and inside an expression; the reroute then #pe_import;
#      ExitProcess from user32.dll); an empty DLL name; an empty import name; a NUL in either; any
#      #pe_import under CYRIUS_TARGET_EFI=1 (UEFI resolves no DLL imports, D14).
#   F  the descriptor cap: 59 DLLs beside the five build (60 descriptors with kernel32), d<k>.dll
#      importing f<k>; a 60th is refused by name.
#   G  off a PE the directive is read and ignored: the axis-E clash and an empty name build and
#      exit 0 as an x86 ELF.
#
# MUTATION LEDGER — measured 2026-12-13 (6.7.20 lane rpe, unit R1); the rows each one turns RED,
# every other row GREEN:
#   the compiler at 22830e640 (the handler skipping the DLL)     A B C1-C3 D1-D3 E1-E9 (E2b too) F F60 (G green)
#   `_pe_user_import` queues dll id 0 for every DLL              A B D1-D3 E1 E2 E2b F
#   `_pe_imp_dll_of` never finds a name (no dedupe, no clash)    C1-C3 D1 E1-E4 (E2b too)
#   `_pe_dll_eq` compares bytes (case kept, no `.dll` rule)      C1 D1 D2
#   `_pe_imp_clash` heads at the cursor, past the call's `)` (R2)  E2 E2b
#   `_pe_layout` walks the five built-in ids only                A B D1 D3 F
# Exit 77 = could not run (the SKIP protocol).
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: pe_import_dll_honoured: cannot resolve ROOT"; exit 1; }
cd "$ROOT" || { echo "FAIL: pe_import_dll_honoured: cannot cd to $ROOT"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
[ -x "$CC" ] || { echo "SKIP: pe_import_dll_honoured: no compiler at $CC"; exit 77; }

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pe_import_dll_honoured: mktemp -d failed"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
pass=0; fail=0
ok()  { pass=$((pass + 1)); }
bad() { printf '  FAIL: %s\n' "$1"; fail=$((fail + 1)); }

# ── the reader: a PE on stdin → its import table ─────────────────────────────────────────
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
        syscall(1, 1, "=", 1);
        put(dn);
        syscall(1, 1, "\n", 1);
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
    echo "FAIL: pe_import_dll_honoured: the import-table reader did not build: $(head -c 300 "$D/rd.err")"
    exit 1
fi
chmod +x "$D/rd"

# pe <stem> <source, printf format> — build it for PE; rc in $rc, the import table in $D/<stem>.imp
pe() {
    printf "$2" > "$D/$1.cyr"
    rc=0
    CYRIUS_TARGET_WIN=1 "$CC" < "$D/$1.cyr" > "$D/$1.exe" 2> "$D/$1.err" || rc=$?
    : > "$D/$1.imp"
    if [ "$rc" = 0 ]; then "$D/rd" < "$D/$1.exe" > "$D/$1.imp" 2> /dev/null || { echo "BADPE" > "$D/$1.imp"; }; fi
}
# want <stem> <axis> <exact import table, one line per `\n`>
want() {
    printf "$3" > "$D/$1.want"
    if [ "$rc" != 0 ]; then bad "$2: did not build (rc $rc): $(head -c 300 "$D/$1.err")"
    elif cmp -s "$D/$1.want" "$D/$1.imp"; then ok
    else bad "$2: import table:
$(sed 's/^/      got  /' "$D/$1.imp")
$(sed 's/^/      want /' "$D/$1.want")"
    fi
}
# refused <stem> <axis> <text the error must hold>
refused() {
    if [ "$rc" != 1 ]; then bad "$2: rc $rc, want 1 (refused)"
    elif ! grep -qF -- "$3" "$D/$1.err"; then bad "$2: the error does not say \`$3\`: $(head -c 300 "$D/$1.err")"
    else ok
    fi
}

# ── A: the issue's repro, verbatim ────────────────────────────────────────────────────────
pe a '#pe_import("user32.dll", "MessageBoxA")\nfn main(): i64 { return 0; }\nvar r = main();\nsyscall(60, r);\n'
want a "A (the repro)" '=kernel32.dll\nkernel32.dll!ExitProcess\n=user32.dll\nuser32.dll!MessageBoxA\n'
[ "$rc" = 0 ] && [ -s "$D/a.err" ] && bad "A: stderr is not empty: $(head -c 200 "$D/a.err")"

# ── B: three DLLs and a reroute ───────────────────────────────────────────────────────────
pe b '#pe_import("user32.dll", "MessageBoxA")\n#pe_import("kernel32.dll", "GetTickCount")\n#pe_import("ws2_32.dll", "htons")\nsyscall(1, 1, "hi\\n", 3);\nsyscall(60, 0);\n'
want b "B (three DLLs)" '=kernel32.dll\nkernel32.dll!ExitProcess\nkernel32.dll!GetTickCount\nkernel32.dll!GetStdHandle\nkernel32.dll!WriteFile\nkernel32.dll!GetLastError\n=ws2_32.dll\nws2_32.dll!htons\n=user32.dll\nuser32.dll!MessageBoxA\n'

# ── C: one entry per name ─────────────────────────────────────────────────────────────────
pe c1 '#pe_import("kernel32.dll", "GetTickCount")\n#pe_import("KERNEL32.DLL", "GetTickCount")\n#pe_import("kernel32", "GetTickCount")\n#pe_import("kernel32.dll", "ExitProcess")\nsyscall(60, 0);\n'
want c1 "C1 (twice from one DLL, ExitProcess)" '=kernel32.dll\nkernel32.dll!ExitProcess\nkernel32.dll!GetTickCount\n'
pe c2 '#pe_import("kernel32.dll", "WriteFile")\nsyscall(1, 1, "hi\\n", 3);\nsyscall(60, 0);\n'
want c2 "C2 (#pe_import, then the reroute)" '=kernel32.dll\nkernel32.dll!ExitProcess\nkernel32.dll!WriteFile\nkernel32.dll!GetStdHandle\nkernel32.dll!GetLastError\n'
pe c3 'syscall(1, 1, "hi\\n", 3);\n#pe_import("kernel32.dll", "WriteFile")\nsyscall(60, 0);\n'
want c3 "C3 (the reroute, then #pe_import)" '=kernel32.dll\nkernel32.dll!ExitProcess\nkernel32.dll!GetStdHandle\nkernel32.dll!WriteFile\nkernel32.dll!GetLastError\n'

# ── D: one DLL, many spellings ────────────────────────────────────────────────────────────
pe d1 '#pe_import("USER32.DLL", "CharUpperA")\n#pe_import("user32", "GetSystemMetrics")\n#pe_import("User32.dll", "CharUpperA")\nsyscall(60, 0);\n'
want d1 "D1 (user32 spellings)" '=kernel32.dll\nkernel32.dll!ExitProcess\n=USER32.DLL\nUSER32.DLL!CharUpperA\nUSER32.DLL!GetSystemMetrics\n'
pe d2 'var s = syscall(0xF01E, 514, 0);\n#pe_import("WS2_32", "htons")\nsyscall(60, 0);\n'
want d2 "D2 (WS2_32 joins the reroute's ws2_32.dll)" '=kernel32.dll\nkernel32.dll!ExitProcess\n=ws2_32.dll\nws2_32.dll!WSAStartup\nws2_32.dll!htons\n'
pe d3 '#pe_import("foo.bar", "f")\n#pe_import("foo.bar.dll", "g")\nsyscall(60, 0);\n'
want d3 "D3 (foo.bar is not foo.bar.dll)" '=kernel32.dll\nkernel32.dll!ExitProcess\n=foo.bar\nfoo.bar!f\n=foo.bar.dll\nfoo.bar.dll!g\n'

# ── E: refused by name ────────────────────────────────────────────────────────────────────
pe e1 '#pe_import("user32.dll", "WriteFile")\n#pe_import("kernel32.dll", "WriteFile")\nsyscall(60, 0);\n'
refused e1 "E1 (two #pe_import lines)" ':2:28: #pe_import("kernel32.dll", "WriteFile"): already imported from user32.dll; a name is imported from one DLL'
pe e2 '#pe_import("user32.dll", "WriteFile")\nsyscall(1, 1, "hi\\n", 3);\nsyscall(60, 0);\n'
refused e2 "E2 (#pe_import, then the reroute)" ':2:1: this call imports WriteFile from kernel32.dll, which #pe_import imports from user32.dll; a name is imported from one DLL'
pe e2b '#pe_import("user32.dll", "WriteFile")\nvar n = syscall(1, 1, "hi\\n", 3) + 1;\nsyscall(60, 0);\n'
refused e2b "E2b (the reroute inside an expression)" ':2:9: this call imports WriteFile from kernel32.dll, which #pe_import imports from user32.dll'
pe e3 'syscall(1, 1, "hi\\n", 3);\n#pe_import("user32.dll", "WriteFile")\nsyscall(60, 0);\n'
refused e3 "E3 (the reroute, then #pe_import)" ':2:26: #pe_import("user32.dll", "WriteFile"): already imported from kernel32.dll'
pe e4 '#pe_import("user32.dll", "ExitProcess")\nsyscall(60, 0);\n'
refused e4 "E4 (ExitProcess from user32)" '#pe_import("user32.dll", "ExitProcess"): already imported from kernel32.dll'
pe e5 '#pe_import("", "WriteFile")\nsyscall(60, 0);\n'
refused e5 "E5 (an empty DLL name)" ':1:12: #pe_import("", "WriteFile"): the DLL name is empty'
pe e6 '#pe_import("user32.dll", "")\nsyscall(60, 0);\n'
refused e6 "E6 (an empty import name)" ':1:26: #pe_import("user32.dll", ""): the import name is empty'
pe e7 '#pe_import("user32.dll\\0x", "A")\nsyscall(60, 0);\n'
refused e7 "E7 (a NUL in the DLL name)" '#pe_import("user32.dll\x00x", "A"): the DLL name holds a NUL byte'
pe e8 '#pe_import("user32.dll", "A\\0B")\nsyscall(60, 0);\n'
refused e8 "E8 (a NUL in the import name)" '#pe_import("user32.dll", "A\x00B"): the import name holds a NUL byte'
printf '#pe_import("kernel32.dll", "GetTickCount")\nsyscall(60, 0);\n' > "$D/e9.cyr"
rc=0; CYRIUS_TARGET_EFI=1 "$CC" < "$D/e9.cyr" > "$D/e9.efi" 2> "$D/e9.err" || rc=$?
refused e9 "E9 (CYRIUS_TARGET_EFI=1)" '#pe_import("kernel32.dll", "GetTickCount"): UEFI resolves no DLL imports (CYRIUS_TARGET_EFI=1)'

# ── F: the descriptor cap ─────────────────────────────────────────────────────────────────
i=1; : > "$D/f.src"; : > "$D/f.want"
printf '=kernel32.dll\nkernel32.dll!ExitProcess\n' > "$D/f.want"
while [ "$i" -le 59 ]; do
    printf '#pe_import("d%s.dll", "f%s")\n' "$i" "$i" >> "$D/f.src"
    printf '=d%s.dll\nd%s.dll!f%s\n' "$i" "$i" "$i" >> "$D/f.want"
    i=$((i + 1))
done
pe f "$(cat "$D/f.src")\nsyscall(60, 0);\n"
if [ "$rc" != 0 ]; then bad "F: 59 DLLs did not build (rc $rc): $(head -c 300 "$D/f.err")"
elif cmp -s "$D/f.want" "$D/f.imp"; then ok
else bad "F: 59 DLLs: the import table is not kernel32 + d1.dll .. d59.dll, one name each"
fi
pe f2 "$(cat "$D/f.src")\n#pe_import(\"d60.dll\", \"f60\")\nsyscall(60, 0);\n"
refused f2 "F (a 60th DLL)" '#pe_import("d60.dll", "f60"): a PE imports from at most 64 DLLs'

# ── G: off a PE the directive is ignored ──────────────────────────────────────────────────
printf '#pe_import("user32.dll", "WriteFile")\n#pe_import("kernel32.dll", "WriteFile")\n#pe_import("", "")\nsyscall(60, 7);\n' > "$D/g.cyr"
grc=0; "$CC" < "$D/g.cyr" > "$D/g.elf" 2> "$D/g.err" || grc=$?
if [ "$grc" != 0 ]; then bad "G: the x86 ELF build refused it (rc $grc): $(head -c 300 "$D/g.err")"
else
    chmod +x "$D/g.elf"; xrc=0; "$D/g.elf" || xrc=$?
    if [ "$xrc" = 7 ]; then ok; else bad "G: the x86 ELF build exited $xrc, want 7"; fi
fi

echo "$pass passed, $fail failed"
[ "$pass" -ge 21 ] || { echo "FAIL: pe_import_dll_honoured: only $pass rows passed (floor 21)"; exit 1; }
[ "$fail" = 0 ] || { echo "FAIL: pe_import_dll_honoured"; exit 1; }
echo "PASS: pe_import_dll_honoured — each DLL #pe_import names is its own descriptor; one entry per name; clashes, empty / NUL names and EFI refused by name"
