#!/bin/sh
# Stand-in riscv64 compiler (the checkout's src/main_riscv64.cyr in the xb golden): the binary
# exits with the code plus four; BADRV fails the compile.
src=$(cat)
case "$src" in *BADRV*|*BADBAD*) echo "error: rv stub refuses" >&2; exit 4 ;; esac
code=$(printf '%s\n' "$src" | sed -n 's/^EXIT //p' | head -1)
[ -n "$code" ] || code=0
printf '#!/bin/sh\nexit %s\n' "$((code + 4))"
