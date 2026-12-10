#!/bin/sh
# `-D NAME=VALUE` defines a name spelled `NAME=VALUE`; a bare `-D NAME` reads as 0 in `#if`.
# Neither warns. The probe prints which `#if PROBE_LEVEL` arm compiled (the default is 5).
# Usage: sh 2026-12-07-cli-define-name-equals-value-is-silent.sh   (needs `cyrius` on PATH)
set -u
T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1
cat > probe.cyr <<'EOF'
#ifndef PROBE_LEVEL
#define PROBE_LEVEL 5
#endif

fn say(s, n): i64 { syscall(1, 1, s, n); return 0; }

fn main(): i64 {
#if PROBE_LEVEL == 0
    say("arm: PROBE_LEVEL == 0\n", 22);
#endif
#if PROBE_LEVEL == 3
    say("arm: PROBE_LEVEL == 3\n", 22);
#endif
#if PROBE_LEVEL == 5
    say("arm: PROBE_LEVEL == 5 (the #ifndef default)\n", 44);
#endif
#ifdef PROBE_LEVEL=3
    say("defined: a name spelled PROBE_LEVEL=3\n", 38);
#endif
    return 0;
}

var exit_code = main();
syscall(60, exit_code);
EOF

run() {
    echo "== cyrius build $* probe.cyr p"
    rm -f p
    cyrius build "$@" probe.cyr p 2>&1 | grep -v '^compile '
    [ -x p ] && ./p
}
run
run -D PROBE_LEVEL=3
run -DPROBE_LEVEL=3
run -D PROBE_LEVEL
run -D 'PROBE_LEVEL 3'
echo "== CYRIUS_DEFINES=PROBE_LEVEL=3 cyrius build probe.cyr p"
rm -f p
CYRIUS_DEFINES=PROBE_LEVEL=3 cyrius build probe.cyr p 2>&1 | grep -v '^compile '
[ -x p ] && ./p
