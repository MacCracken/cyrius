# sh boot.sh <tree with build/cycc_aarch64 and lib/> <scratch directory>
# Needs llvm-mc, llvm-objcopy and qemu-system-aarch64. Boots two aarch64 kernels linked at 0xFFFF000043000000 with the lower half unmapped. Right: "S1 @ABEF" on the four k.cyr lines.
# k_fncall.cyr calls a fn through fncall1: it stops at an address whose top bit is 0 (bit 63 marks a closure). Needs cyrius 6.8.6.
set -eu
D=$(cd "$(dirname "$0")" && pwd); T=$(cd "$1" && pwd); W=$(mkdir -p "$2" && cd "$2" && pwd)
llvm-mc -triple=aarch64 -filetype=obj "$D/stub.s" -o "$W/stub.o"; llvm-objcopy -O binary "$W/stub.o" "$W/stub.bin"
for k in k k_fncall; do for pie in 0 1; do for dce in 0 1; do
    ( cd "$T" && CYRIUS_PIE=$pie CYRIUS_DCE=$dce CYRIUS_KERNEL_BASE=0xFFFF000043000000 build/cycc_aarch64 < "$D/$k.cyr" > "$W/k" 2> "$W/e" )
    timeout 20 qemu-system-aarch64 -M virt -cpu cortex-a72 -m 128M -display none -monitor none -no-reboot -serial "file:$W/ser" \
        -device loader,file="$W/stub.bin",addr=0x42000000,force-raw=on -device loader,file="$W/k",addr=0x43000000,force-raw=on \
        -device loader,addr=0x42000000,cpu-num=0 < /dev/null
    echo "$k.cyr pie $pie dce $dce: $(cat "$W/ser")"
done; done; done
