#!/bin/sh
# The repro of docs/development/issues/archived/2026-12-23-five-folds-leave-a-third-architecture-out-of-38-ladders.md: run it
# from a cyrius checkout; $1: a scratch directory to create. Needs build/cycc and build/cycc_aarch64, qemu-aarch64.
set -u; W=$1; [ ! -e "$W" ] || { echo "$W exists: give a directory to create"; exit 2; }; mkdir -p "$W"
# 1. the census, with the folds counted: a copy of the tree whose fold table names none of them
mkdir -p "$W/c/docs"; cp -R lib src cyrius.cyml "$W/c/"
{ grep -v '^| `lib/' docs/ecosystem.md; echo '| `lib/none.cyr` | none |'; } > "$W/c/docs/ecosystem.md"
build/cycc < programs/dev/stdlib_inventory.cyr > "$W/inv" 2>/dev/null; chmod +x "$W/inv"
"$W/inv" --gaps --repo "$W/c" | grep -E '^lib/(bayan|sakshi|sankoch|sigil|vani)[.]' | sed 's/:.*//' | sort | uniq -c
# 2. an architecture no ladder names: x86-64's code under another name
for a in PLANTED X86; do
    sed "s/PP_PREDEFINE(S, \"CYRIUS_ARCH_X86\")/PP_PREDEFINE(S, \"CYRIUS_ARCH_$a\")/" src/main.cyr | build/cycc > "$W/cc_$a" 2>/dev/null
    chmod +x "$W/cc_$a"
done
P='s/^\( *#ifn*def\) CYRIUS_ARCH_X86$/\1 CYRIUS_ARCH_PLANTED/'
mkdir "$W/p"; cp -R lib "$W/p/lib"
for f in syscalls atomic thread thread_local; do sed "$P" lib/$f.cyr > "$W/p/lib/$f.cyr"; done
for f in sakshi sigil vani tls bayan sankoch; do
    printf 'include "lib/%s.cyr"\nsyscall(60, 0);\n' $f > "$W/p/t.cyr"
    ( cd "$W/p" && "$W/cc_PLANTED" < t.cyr > t 2> t.err ); echo "$f: rc $? $(grep -m1 '^error' "$W/p/t.err")"
done
# 3. the publish-once fast paths: how many fences each takes. atomic_fence counts its calls, sakshi has x86_64's arms
sed "$P" lib/sakshi.cyr > "$W/p/lib/sakshi.cyr"
for d in p x; do
    [ $d = x ] && cp -R lib "$W/x-lib" && mkdir "$W/x" && mv "$W/x-lib" "$W/x/lib"
    sed -i 's/^fn atomic_fence(): i64 {$/var _fences = 0;\nfn atomic_fence(): i64 {\n    _fences = _fences + 1;/' "$W/$d/lib/atomic.cyr"
    cat > "$W/$d/t.cyr" <<'C'
include "lib/bayan.cyr"
include "lib/sigil.cyr"
include "lib/sankoch.cyr"
include "lib/fmt.cyr"
fn row(name, n): i64 { print(name, strlen(name)); print_num(n); print("\n", 1); return 0; }
alloc_init();
sha512_global_init();
ed25519_init();
var a = _fences; _d_once_acquired();      row("  bayan  _d_once_acquired      ", _fences - a);
a = _fences;     _sigil_once_acquired();  row("  sigil  _sigil_once_acquired  ", _fences - a);
a = _fences;     sha512_global_init();    row("  sigil  sha512_global_init    ", _fences - a);
a = _fences;     ed25519_init();          row("  sigil  ed25519_init          ", _fences - a);
syscall(60, 0);
C
done
( cd "$W/p" && "$W/cc_PLANTED" < t.cyr > t 2> t.err ); echo "fences, a third architecture (rc $?):"; chmod +x "$W/p/t"; "$W/p/t"
( cd "$W/x" && "$OLDPWD/build/cycc_aarch64" < t.cyr > t 2> t.err ); echo "fences, aarch64 (rc $?):"; chmod +x "$W/x/t"; qemu-aarch64 "$W/x/t"
