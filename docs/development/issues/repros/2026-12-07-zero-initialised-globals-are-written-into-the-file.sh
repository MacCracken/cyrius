#!/bin/sh
# repros/2026-12-07-zero-initialised-globals-are-written-into-the-file.sh
#
# A live 64 KiB zero-initialised global. Two programs, default build (no DCE):
#   nobuf  — one i64 global
#   zbuf   — plus `var zbuf: u8[65536];`, used by main
#
# Measured on cyrius 6.7.18:
#   x86_64   nobuf   4464 B   data LOAD filesz 0x000010 memsz 0x001010
#   x86_64   zbuf   70008 B   data LOAD filesz 0x010018 memsz 0x011018
#   aarch64  nobuf  65904 B   data LOAD filesz 0x000010 memsz 0x001010
#   aarch64  zbuf  131440 B   data LOAD filesz 0x010010 memsz 0x011010
# zbuf's data segment (x86_64) holds 65,560 file bytes, all zero.
# `size zbuf` reports them as bss (65,560), since .bss is SHT_NOBITS.
#
# Expected: the zero bytes cost memory only (memsz > filesz), and zbuf's file
# is about the size of nobuf's.
#
# Usage: sh 2026-12-07-zero-initialised-globals-are-written-into-the-file.sh

set -eu
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

cat > "$W/nobuf.cyr" <<'EOF'
var small: i64 = 0;
fn main(): i64 { small = 1; return 0; }
var exit_code = main(); syscall(60, exit_code);
EOF
cat > "$W/zbuf.cyr" <<'EOF'
var small: i64 = 0;
var zbuf: u8[65536];
fn main(): i64 { small = 1; store8(&zbuf + 100, 1); return load8(&zbuf + 100) - 1; }
var exit_code = main(); syscall(60, exit_code);
EOF

cyrius --version | head -1
for arch in x86_64 aarch64; do
    flag=""; [ "$arch" = aarch64 ] && flag="--aarch64"
    for p in nobuf zbuf; do
        ( cd "$W" && cyrius build $flag "$p.cyr" "$p.$arch" >/dev/null 2>&1 )
        printf '%-8s %-6s %7d B   ' "$arch" "$p" "$(wc -c < "$W/$p.$arch")"
        readelf -lW "$W/$p.$arch" | awk '/LOAD/ && / RW / { printf "data LOAD filesz %s memsz %s\n", $5, $6 }'
    done
done
# Zero bytes in x86_64 zbuf's data segment (from its PT_LOAD p_offset, p_filesz).
set -- $(readelf -lW "$W/zbuf.x86_64" | awk '/LOAD/ && / RW / { print $2, $5 }')
printf 'x86_64 zbuf data segment: %d B in the file, %d non-zero\n' "$(($2))" \
    "$(tail -c +$(($1 + 1)) "$W/zbuf.x86_64" | head -c $(($2)) | tr -d '\000' | wc -c)"
