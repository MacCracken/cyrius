#!/bin/sh
# 6.7.20 — the PE auto-import registry is ONE table, and its two halves agree: the `PeImp` enum
# and the `_pe_imp_tab` records in src/backend/pe/emit.cyr (CHANGELOG [6.7.20]).
#
# ⛔ WHY: a syscall reroute asks for its Win32 import by id — `_pe_ens(S, PEI_X)`, then
# `_pe_ix(PEI_X)` for the IAT slot — and the id is the index of a record in a string literal. A
# member added at one position and its record at another still compiles, links and loads on
# Windows, and every reroute past the slip calls the WRONG Win32 function. No compile error and no
# PE differential can see it (both sides of a differential read the same table). The per-import
# ensure fns the table replaced (91, with 94 getters and 185 globals) carried each name in the fn
# that registered it; the table carries it once, so this gate is that check. The same holds for a
# record's dll digit: the ensure fns spelled the DLL beside each name, and a digit that names the
# wrong DLL imports the function from a DLL that does not export it — the program does not load.
#
# THE AXES (A-E and G static, no compiler; F three PE builds)
#   A  the enum: `PEI_<X> = <k>;` members, k = 0, 1, 2, … in order, at least FLOOR of them.
#   B  the table: one `<dll digit><+|-><Name>\0` record per line between `var _pe_imp_tab = "`
#      and `";`, as many records as members, and record k's Name upper-cased == member k's X.
#   C  `var _pe_imp_ids: i64[N];` — N == the member count: one imp_idx slot per id.
#   D  every dll digit is an id `_pe_dll_name` maps (0-4), and the LAST record's mark is `-`:
#      a `+` there would walk `_pe_ens` past the end of the literal.
#   E  cybs's constant table holds them: the bootstrap compiler keeps every enum member in a
#      fixed 256-slot table (bootstrap/cybs.cyr parse_enum_def: names at 0x1200000, values at
#      0x1200800, the count at 0x1201000) and checks no bound, so a 257th member overwrites value
#      0 with a name offset, silently. PeImp put 94 members there (165 in all at 6.7.20). The count
#      is every enum member under src/ but the main_*.cyr forks, plus the lib/ files main.cyr
#      includes — a superset of what cybs reads (both arms of main.cyr's Sys #ifdef count: 171).
#   F  three PE builds ($CYCC, default build/cycc; CYRIUS_TARGET_WIN=1): a write imports the
#      stdio bundle (GetStdHandle, WriteFile); a read, the stdio bundle then ReadFile; a mkdir,
#      CreateDirectoryW then the widen bundle (MultiByteToWideChar, GetFullPathNameW) — each name
#      once, in that order after ExitProcess (the hint/name table is laid out in registration order).
#   G  every record's dll digit, read through `_pe_dll_name`, names the DLL Win32 exports the
#      record's name from: ws2_32.dll for the WSA* and all-lower-case socket names, shell32.dll for
#      CommandLineToArgvW, dxgi.dll for CreateDXGIFactory1, bcryptprimitives.dll for ProcessPrng,
#      kernel32.dll for every other name.
#
# MUTATION LEDGER — each run 2026-12-12 against a scratch copy of the tree (6.7.20 lane backref,
# unit K1); every one RED, every other axis GREEN:
#   two adjacent records swapped (ReadFile <-> CloseHandle)          B
#   a member appended without its record                              B, C
#   `var _pe_imp_ids: i64[93];`                                       C
#   the last record's mark `+`                                        D
#   a record's dll digit 7                                            D
#   a 90-member enum appended to src/common/ir.cyr                    E
#   EWRITE_PE's `_pe_ens(S, PEI_GETSTDHANDLE)` dropped                F (the write probe: neither name)
#   `_pe_widen_path` asks for PEI_FLUSHFILEBUFFERS (a wrong id)       F (the mkdir probe)
#   `4-WSAPoll` -> `0-WSAPoll` (kernel32.dll)                         G
#   `1-CommandLineToArgvW` -> `4-CommandLineToArgvW` (ws2_32.dll)     G
#   `0-Sleep` -> `4-Sleep` (ws2_32.dll)                               G
#   `_pe_dll_name`'s id 2 / id 3 arms swapped                         G
#   `_pe_dll_name`'s last return `ws2_32.dll`                         G
# Exit 77 = the gate, or axis F for want of a compiler (6.7.22: that exited 0), could not run (the SKIP protocol).
ROOT=$(cd "$(dirname "$0")/../../.." && pwd) || { echo "FAIL: pe_import_table_order: cannot resolve ROOT"; exit 1; }
cd "$ROOT" || { echo "FAIL: pe_import_table_order: cannot cd to $ROOT"; exit 1; }
command -v awk > /dev/null 2>&1 || { echo "SKIP: pe_import_table_order: no awk"; exit 77; }
PE=src/backend/pe/emit.cyr
CYBS=bootstrap/cybs.cyr
[ -f "$PE" ] || { echo "FAIL: pe_import_table_order: $PE is missing"; exit 1; }
[ -f "$CYBS" ] || { echo "FAIL: pe_import_table_order: $CYBS is missing"; exit 1; }
CC=${CYCC:-"$ROOT/build/cycc"}
FLOOR=90
CYBS_CONSTS=256

D=$(mktemp -d) && [ -d "$D" ] || { echo "FAIL: pe_import_table_order: mktemp -d failed"; exit 1; }
trap 'rm -rf "$D"' EXIT INT TERM
FAIL=0; skips=0
bad() { echo "FAIL: pe_import_table_order: $1"; FAIL=1; }
ok()  { echo "  ok: $1"; }

# members: `<k> <X>` per line, in source order
awk '
    /^enum PeImp \{/ { e = 1; next }
    e && /^\}/ { e = 0 }
    e {
        sub(/#.*/, "")
        if ($0 ~ /^[ \t]*PEI_[A-Z0-9_]+[ \t]*=[ \t]*[0-9]+[ \t]*;[ \t]*$/) {
            n = $0; gsub(/[ \t;]/, "", n); split(n, kv, "=")
            print kv[2], substr(kv[1], 5)
        } else if ($0 ~ /[^ \t]/) print "BAD", $0
    }' "$PE" > "$D/members"
# records: `<dll> <mark> <Name>` per line, in source order
awk '
    /^var _pe_imp_tab = "$/ { t = 1; next }
    t && /^";$/ { t = 0 }
    t {
        if ($0 ~ /^[0-9][+-][A-Za-z0-9_]+\\0$/) print substr($0, 1, 1), substr($0, 2, 1), substr($0, 3, length($0) - 4)
        else print "BAD", "-", $0
    }' "$PE" > "$D/records"
nm=$(wc -l < "$D/members" | tr -d ' ')
nr=$(wc -l < "$D/records" | tr -d ' ')

# ── A: the enum ───────────────────────────────────────────────────────────────────────────
if grep -q '^BAD' "$D/members"; then
    bad "A: a line inside enum PeImp is not \`PEI_<X> = <k>;\`: $(grep -m1 '^BAD' "$D/members")"
elif [ "$nm" -lt "$FLOOR" ]; then
    bad "A: enum PeImp has $nm members — below the floor of $FLOOR (did the parse find the enum?)"
elif ! awk '$1 != NR - 1 { exit 1 }' "$D/members"; then
    bad "A: the PeImp members are not numbered 0, 1, 2, … in order: $(awk '$1 != NR - 1 { print "line " NR ": " $0; exit }' "$D/members")"
else
    ok "A: enum PeImp — $nm members, numbered 0..$((nm - 1)) in order"
fi

# ── B: the table against the enum ─────────────────────────────────────────────────────────
if grep -q '^BAD' "$D/records"; then
    bad "B: a line inside _pe_imp_tab is not a \`<digit><+|-><Name>\\0\` record: $(grep -m1 '^BAD' "$D/records")"
elif [ "$nr" != "$nm" ]; then
    bad "B: _pe_imp_tab has $nr records and enum PeImp $nm members — one record per member"
else
    awk '{ print toupper($3) }' "$D/records" > "$D/rnames"
    awk '{ print $2 }' "$D/members" > "$D/mnames"
    if cmp -s "$D/rnames" "$D/mnames"; then
        ok "B: _pe_imp_tab — record k names member k's import, all $nr"
    else
        bad "B: record and member disagree (first: $(paste "$D/mnames" "$D/rnames" | awk '$1 != $2 { print "id " NR - 1 ": PEI_" $1 " vs record " $2; exit }'))"
    fi
fi

# ── C: one imp_idx slot per id ────────────────────────────────────────────────────────────
ns=$(sed -n 's/^var _pe_imp_ids: i64\[\([0-9]*\)\];.*/\1/p' "$PE")
if [ -z "$ns" ]; then
    bad "C: no \`var _pe_imp_ids: i64[N];\` in $PE"
elif [ "$ns" != "$nm" ]; then
    bad "C: _pe_imp_ids has $ns slots for $nm ids"
else
    ok "C: _pe_imp_ids — $ns slots, one per id"
fi

# ── D: dll ids and the last mark ──────────────────────────────────────────────────────────
dll_ok=$(awk '/^fn _pe_dll_name\(id\)/ { f = 1 } f && /if \(id == [0-9]+\)/ { s = $0; sub(/.*id == /, "", s); sub(/\).*/, "", s); print s } f && /^\}/ { exit }' "$PE" | tr '\n' ' ' | sed 's/ *$//')
baddll=$(awk -v ok="0 $dll_ok" 'BEGIN { n = split(ok, a, " "); for (i = 1; i <= n; i++) v[a[i]] = 1 } $1 != "BAD" && !($1 in v) { print NR - 1 ": " $0; exit }' "$D/records")
lastmark=$(tail -n 1 "$D/records" | awk '{ print $2 }')
if [ -n "$baddll" ]; then
    bad "D: record $baddll — a dll id _pe_dll_name does not map (it maps 0 $dll_ok)"
elif [ "$lastmark" != "-" ]; then
    bad "D: the last record's mark is '$lastmark' — a '+' there walks _pe_ens past the table's end"
else
    ok "D: every dll id is one _pe_dll_name maps (0 $dll_ok); the last record ends its bundle"
fi

# ── E: cybs's 256-slot constant table ─────────────────────────────────────────────────────
if ! awk '/^parse_enum_def:/ { f = 1 } f && /add rsi, 0x1200000/ { a = 1 } f && /add rsi, 0x1200800/ { b = 1 } f && /add rsi, 0x1201000/ { c = 1 } /^find_const_index:/ { f = 0 } END { exit !(a && b && c) }' "$CYBS"; then
    bad "E: bootstrap/cybs.cyr's parse_enum_def no longer stores at 0x1200000 / 0x1200800 / 0x1201000 — re-derive the $CYBS_CONSTS-slot cap"
else
    nconst=$(find src -name '*.cyr' ! -name 'main_*.cyr' | { cat; echo lib/alloc.cyr; echo lib/vec.cyr; } | sort | xargs awk '
        /^enum[ \t]/ { e = 1 }
        e {
            s = $0; sub(/#.*/, "", s)
            n += gsub(/[A-Za-z_][A-Za-z0-9_]*[ \t]*=[ \t]*[0-9]/, "", s)
            if (s ~ /\}/) e = 0
        }
        END { print n + 0 }')
    if [ "$nconst" -lt "$nm" ]; then
        bad "E: counted $nconst enum members under src/ — fewer than PeImp's $nm alone (the census is broken)"
    elif [ "$nconst" -gt "$CYBS_CONSTS" ]; then
        bad "E: $nconst enum members under src/ — cybs's constant table holds $CYBS_CONSTS, unchecked (bootstrap/cybs.cyr parse_enum_def)"
    else
        ok "E: $nconst enum members under src/ fit cybs's $CYBS_CONSTS-slot constant table ($((CYBS_CONSTS - nconst)) free)"
    fi
fi

# ── F: a PE build imports what the reroute asked for, in its order ────────────────────────
# `<probe source>|<the import names, in hint/name-table order after ExitProcess>` per row; each
# name must be there exactly once, at a rising offset. A reroute that stopped asking for its import
# (or asked for the wrong id) drops a name or moves one.
if [ ! -x "$CC" ]; then
    echo "  SKIP: F: no compiler at $CC"; skips=$((skips + 1))
else
    fbad=""
    for row in 'syscall(1, 1, "hi\n", 3);|ExitProcess GetStdHandle WriteFile' \
               'var b[16]; var n = syscall(0, 0, &b, 1);|ExitProcess GetStdHandle WriteFile ReadFile' \
               'var r = syscall(83, "pe_import_table_order.d", 493);|ExitProcess CreateDirectoryW MultiByteToWideChar GetFullPathNameW'; do
        src=${row%%|*}; want=${row#*|}
        printf '%s\nsyscall(60, 0);\n' "$src" > "$D/p.cyr"
        if ! CYRIUS_TARGET_WIN=1 "$CC" < "$D/p.cyr" > "$D/p.exe" 2> "$D/p.err" || [ ! -s "$D/p.exe" ]; then
            fbad="$fbad [\`$src\` did not build: $(head -c 200 "$D/p.err")]"
            continue
        fi
        last=-1
        for nme in $want; do
            c=$({ grep -a -o "$nme" "$D/p.exe" || true; } | wc -l | tr -d ' ')
            off=$({ grep -a -b -o "$nme" "$D/p.exe" || true; } | head -n 1 | cut -d: -f1)
            if [ "$c" != 1 ]; then fbad="$fbad [\`$src\`: $nme $c times]"
            elif [ "$off" -le "$last" ]; then fbad="$fbad [\`$src\`: $nme out of order]"
            else last=$off
            fi
        done
    done
    if [ -n "$fbad" ]; then
        bad "F: PE import names (want each once, in order):$fbad"
    else
        ok "F: a write, a read and a mkdir PE build each import their names once, in registration order"
    fi
fi

# ── G: every record imports from the DLL that exports its name ────────────────────────────
# The rule is Win32's, read from the records alone: ws2_32.dll exports the WSA* names and the
# all-lower-case BSD socket names (closesocket, bind, getaddrinfo, …); shell32.dll
# CommandLineToArgvW; dxgi.dll CreateDXGIFactory1; bcryptprimitives.dll ProcessPrng; kernel32.dll
# everything else. A record's digit goes through `_pe_dll_name` (its `if (id == N)` arms, and its
# last `return` for every other id), so a digit slip and a swapped `_pe_dll_name` arm are both
# caught. A reroute importing from a DLL outside these five is a new `_pe_dll_name` arm AND a line
# here AND the rest of the list over src/backend/pe/emit.cyr's auto-imports (PE_UDLL_BASE 5 -> 6:
# the `#pe_import` DLLs start past the built-in ids; CHANGELOG [6.7.20]).
awk '/^fn _pe_dll_name\(id\)/ { f = 1 }
     f && /if \(id == [0-9]+\) \{ return "[A-Za-z0-9_.]+"; \}/ { s = $0; sub(/.*id == /, "", s); n = s; sub(/\).*/, "", n); sub(/[^"]*"/, "", s); sub(/".*/, "", s); print n, s }
     f && /^    return "[A-Za-z0-9_.]+";/ { s = $0; sub(/[^"]*"/, "", s); sub(/".*/, "", s); print "default", s }
     f && /^\}/ { exit }' "$PE" > "$D/dllmap"
if ! grep -q '^default ' "$D/dllmap"; then
    bad "G: cannot read _pe_dll_name's arms from $PE (no final \`return \"<name>.dll\";\`)"
else
    gbad=$(awk '
        NR == FNR { m[$1] = $2; next }
        $1 == "BAD" { next }
        {
            nme = $3
            if (nme == "CommandLineToArgvW") want = "shell32.dll"
            else if (nme == "CreateDXGIFactory1") want = "dxgi.dll"
            else if (nme == "ProcessPrng") want = "bcryptprimitives.dll"
            else if (nme ~ /^WSA/ || nme ~ /^[a-z0-9_]+$/) want = "ws2_32.dll"
            else want = "kernel32.dll"
            got = ($1 in m) ? m[$1] : m["default"]
            if (tolower(got) != want) { print "record " FNR - 1 " (" nme "): dll id " $1 " is " got ", Win32 exports it from " want; exit }
        }' "$D/dllmap" "$D/records")
    if [ -n "$gbad" ]; then
        bad "G: $gbad"
    else
        ok "G: every record's dll id names the DLL that exports it ($(grep -v '^default ' "$D/dllmap" | wc -l | tr -d ' ') _pe_dll_name arms + $(awk '$1 == "default" { print $2 }' "$D/dllmap"))"
    fi
fi

[ "$FAIL" = 0 ] || exit 1
if [ "$skips" -gt 0 ]; then echo "SKIP: pe_import_table_order — $skips leg(s) above could not run; every one that ran passed (exit 77: a SKIP, not a PASS)"; exit 77; fi
echo "PASS: pe_import_table_order"
