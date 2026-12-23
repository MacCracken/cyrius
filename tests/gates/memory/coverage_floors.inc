# tests/gates/memory/coverage_floors.inc — which public fns of the core lib/ the corpus entered, and
# the floors that figure may not fall below. Sourced, with ROOT set, by coverage_mode_corpus.sh (the
# corpus's own records) and coverage_floors_reader.sh (fixtures, and this file's `# mutant:` lines).
#
#   _cf_union <dump>...                      the dumps' records, each once, as one dump (on stdout)
#   _cf_measure <cli> <root> <union> <dir>   the figures of <root>/lib under that union: <dir>/table
#   _cf_judge <dir> <floors file>            the verdict: RED lines in <dir>/red, notes in <dir>/notes
#
# THE READER IS `cyrius coverage` ITSELF, so a fn counts here exactly when it counts there: by its
# declaration, `<file>:<line> <name>` (by name alone lib/sync.cyr read 15 of 15 for the 5 its Linux arm
# holds). The CLI builds and runs a corpus and reads what the programs leave; here that corpus is one
# program, and its "compiler" (a shell script in a throwaway home) emits a script that leaves the
# union. No second parser of fns, `mod`s, `private` files or records.
#
# WHAT IS COUNTED. Every lib/ module with a public fn, but
#   - a fold (docs/ecosystem.md's table): its own repo tests it;
#   - another target's peer, a file named for the target (lib/alloc_macos.cyr) that this host entered
#     nowhere: `peer` lines, with the target;
#   - a fn in an `#ifdef CYRIUS_TARGET_AGNOS` / `_CX` arm: no host here runs those two targets. `arm`
#     lines, by name.
# A Windows or macOS arm IS counted: a host runs it, and its module's line says so.
#
# <dir>/table: `core <module> <entered> <public>`, `peer <module> <public> <target>`,
# `arm <module> <target> <name>`, `miss <module> <name>`. CHANGELOG [6.7.22]

_cf_union() {
    echo '# cyrius-coverage 1'
    sed -n 's/^[1-9][0-9]* /1 /p; /^- /p' "$@" | LC_ALL=C sort -u
}

_cf_measure() {
    _cfd=$4
    rm -rf "$_cfd"; mkdir -p "$_cfd/p/tests/tcyr" "$_cfd/home/bin" "$_cfd/tmp"
    cp -R "$2/lib" "$_cfd/p/lib"
    cp "$3" "$_cfd/union"
    printf '[package]\nname = "floors"\nversion = "0.0.0"\n' > "$_cfd/p/cyrius.cyml"
    printf 'syscall(60, 0);\n' > "$_cfd/p/tests/tcyr/union.tcyr"
    cat > "$_cfd/home/bin/cycc" <<CFEOF
#!/bin/sh
cat > /dev/null
printf '#!/bin/sh\ncat "%s" >> "%s"\n' "$_cfd/union" "\$CYRIUS_COVERAGE_FILE"
CFEOF
    chmod +x "$_cfd/home/bin/cycc"
    CF_RC=0
    ( cd "$_cfd/p" && env -i PATH="${PATH:-/usr/bin:/bin}" HOME="$_cfd/tmp" TMPDIR="$_cfd/tmp" CYRIUS_HOME="$_cfd/home" \
        CYRIUS_RESOLVED=1 timeout 300 "$1" coverage --full --exec -v ) > "$_cfd/report" 2> "$_cfd/err" || CF_RC=$?
    sed -n 's/^| `\(lib\/[^`]*\.cyr\)` |.*/\1/p' "$2/docs/ecosystem.md" > "$_cfd/folds"
    ( cd "$_cfd/p" && find lib -name '*.cyr' | LC_ALL=C sort ) > "$_cfd/files"
    while read -r _cff; do _cf_arms "$_cfd/p/$_cff" "$_cff"; done < "$_cfd/files" > "$_cfd/arms"
    awk -v folds="$_cfd/folds" -v files="$_cfd/files" -v arms="$_cfd/arms" '
        function target(p) {
            if (p ~ /_agnos\.cyr$/) return "agnos"
            if (p ~ /_cx\.cyr$/) return "cx"
            if (p ~ /_macos\.cyr$/) return "macOS"
            if (p ~ /_(win|windows)\.cyr$/) return "Windows"
            if (p ~ /_aarch64_linux\.cyr$/) return "aarch64"
            if (p ~ /_riscv64_linux\.cyr$/) return "riscv64"
            return ""
        }
        BEGIN {
            while ((getline l < folds) > 0) F[l] = 1
            while ((getline l < files) > 0) {
                b = l; sub(/.*\//, "", b)
                if (b in P) print "twice " b
                P[b] = l
            }
            while ((getline l < arms) > 0) { split(l, a, " "); A[a[1], a[3]] = A[a[1], a[3]] " " a[2] }
        }
        /^-- Un/ { un = 0 }
        /^-- Unexecuted \(/ { un = 1; next }
        !un && / executed$/ && $1 in P {
            split($4, e, "/"); m = P[$1]
            if (m in F) next
            O[++n] = m; N[m] = e[1]; M[m] = e[2]
        }
        un && /^  lib\/.*: / {
            m = $1; sub(/:$/, "", m)
            if (!(m in M)) next
            k = (target(m) != "" && N[m] == 0) ? 0 : split(A[m, $2], t, " ")
            if (k > 0) {
                # one arm per miss: the first not yet taken
                i = ++took[m, $2]
                if (i <= k) { AR[++na] = "arm " m " " t[i] " " $2; M[m]--; next }
            }
            X[++nx] = m " " $2
        }
        END {
            for (i = 1; i <= n; i++) {
                m = O[i]
                if (target(m) != "" && N[m] == 0) { peer[m] = 1; print "peer " m " " M[m] " " target(m) }
                else print "core " m " " N[m] " " M[m]
            }
            for (i = 1; i <= na; i++) print AR[i]
            for (i = 1; i <= nx; i++) { split(X[i], a, " "); if (!(a[1] in peer)) print "miss " X[i] }
        }' "$_cfd/report" | LC_ALL=C sort > "$_cfd/table"
}

# `<module> <target> <name>` for each fn of file <$1> inside an `#ifdef CYRIUS_TARGET_AGNOS` / `_CX` arm.
_cf_arms() {
    awk -v m="$2" '
        /^[ \t]*#(ifdef|ifndef|if)([ \t]|$)/ { T[++d] = ($1 == "#ifdef" && $2 == "CYRIUS_TARGET_AGNOS") ? "agnos" : ($1 == "#ifdef" && $2 == "CYRIUS_TARGET_CX") ? "cx" : ""; next }
        /^[ \t]*#(else|elif)/ { if (d > 0) T[d] = ""; next }
        /^[ \t]*#endif/ { if (d > 0) d--; next }
        /^(pub |public )?fn [A-Za-z]/ {
            for (i = 1; i <= d; i++) if (T[i] != "") {
                s = $0; sub(/^(pub |public )?fn /, "", s); sub(/[^A-Za-z0-9_].*/, "", s)
                print m, T[i], s; break
            }
        }' "$1"
}

# A floors file: `#` comments, `core <percent>.<tenth>`, and `<module> <entered>/<public> [reason]`.
# A module is RED when more of its public fns were never entered than its line allows (public less
# entered), so a fn added with no test is RED and a tested one removed is not. Under 60 % it needs its
# reason. The core total is every counted module's, entered over public.
_cf_judge() {
    if [ "${CF_RC:-1}" != 0 ]; then
        echo "the coverage report exited ${CF_RC:-unset}: $(grep -m1 '^error' "$1/err" 2> /dev/null)" > "$1/red"; : > "$1/notes"
        return 0
    fi
    awk -v tab="$1/table" -v red="$1/red" -v notes="$1/notes" '
        function bad(s) { print s > red }
        function pct(a, b,    t) { t = int(a * 1000 / b); return int(t / 10) "." (t % 10) }
        BEGIN {
            printf "" > red; printf "" > notes
            while ((getline l < tab) > 0) {
                split(l, a, " ")
                if (a[1] == "core") { O[++n] = a[2]; N[a[2]] = a[3]; M[a[2]] = a[4]; sn += a[3]; sm += a[4] }
                if (a[1] == "miss") X[a[2]] = X[a[2]] " " a[3]
                if (a[1] == "twice") bad("two lib/ files are named " a[2] ": the report prints base names, so neither can be read")
            }
        }
        /^[ \t]*(#|$)/ { next }
        $1 == "core" && NF == 2 && $2 ~ /^[0-9]+\.[0-9]$/ { if (total != "") bad("line " NR ": a second `core` line"); total = $2; next }
        $1 ~ /^lib\/.*\.cyr$/ && $2 ~ /^[0-9]+\/[0-9]+$/ {
            m = $1; split($2, f, "/")
            if (m in seen) { bad(m ": two lines (a second at line " NR ")"); next }
            seen[m] = 1
            if (!(m in M)) { bad(m ": its line names no core module with a public fn (a fold, a peer, or gone)"); next }
            left = M[m] - N[m]; may = f[2] - f[1]
            if (left > may) bad(m ": " N[m] "/" M[m] " entered, under its floor " $2 ": " left " public fn(s) never entered, " may " allowed. Never entered:" X[m])
            if (left < may) print m ": " N[m] "/" M[m] " entered, better than its floor " $2 " - raise the line" > notes
            if (N[m] * 100 < M[m] * 60 && NF < 3) bad(m ": " N[m] "/" M[m] " entered (" pct(N[m], M[m]) " %), under 60 % with no reason on its line")
            if (N[m] * 100 >= M[m] * 60 && NF > 2) print m ": " pct(N[m], M[m]) " % entered - its reason can go" > notes
            next
        }
        { bad("line " NR ": neither `core <percent>` nor `<module> <entered>/<public> [reason]`: " $0) }
        END {
            for (i = 1; i <= n; i++) if (!(O[i] in seen)) bad(O[i] ": no floor; add `" O[i] " " N[O[i]] "/" M[O[i]] "`")
            if (total == "") bad("no `core <percent>` line")
            else if (sm == 0) bad("no core module was measured")
            else {
                split(total, t, ".")
                if (sn * 1000 < (t[1] * 10 + t[2]) * sm) bad("core: " sn "/" sm " entered (" pct(sn, sm) " %), under its floor " total " %")
                print "core: " sn "/" sm " entered (" pct(sn, sm) " %; floor " total " %) over " n " modules" > (red ".sum")
            }
        }' "$2"
    mv -f "$1/red.sum" "$1/sum" 2> /dev/null || echo "core: not measured" > "$1/sum"
}
